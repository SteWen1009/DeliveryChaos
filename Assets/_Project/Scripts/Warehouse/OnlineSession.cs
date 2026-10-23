using System;
using System.Collections.Generic;
using System.IO;
using System.Net;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>Ein verbundener Mitspieler (aus Sicht des Hosts).</summary>
    public class RemoteClient
    {
        public int Id;
        public NetLink Connection;
        public string Name = "Spieler";
        public int Color;
        public bool Greeted;
    }

    /// <summary>
    /// Online-Mehrspieler:
    ///
    ///  - Einer ist der HOST. Er fuehrt das Spiel: Pakete, Punkte, Zeit, Computergegner.
    ///  - Die anderen (bis zu drei) treten bei. Zwei Wege, die gleichzeitig offen sind:
    ///      1. SPIELCODE / Spieleliste: ueber einen kostenlosen oeffentlichen MQTT-Server als Vermittler
    ///         (siehe Relay.cs). Funktioniert zwischen beliebigen Netzwerken, ganz ohne Router-Einstellungen.
    ///      2. Direkte IP-Adresse (TCP, Port 7777): fuer dasselbe WLAN / Heimnetz, mit geringster Verzoegerung.
    ///  - Jeder faehrt seinen eigenen Wagen selbst (so fuehlt sich die Steuerung ohne Verzoegerung an)
    ///    und meldet dem Host dessen Position. Der Host schickt allen etwa 20-mal pro Sekunde den
    ///    Zustand der ganzen Runde (alle Wagen, Pakete, Punkte, Zeit).
    ///  - Aufheben und Abliefern entscheidet allein der Host.
    /// </summary>
    public class OnlineSession : MonoBehaviour
    {
        public const int Port = 7777;
        public const int Protocol = 2;
        public const int MaxClients = 4;

        private const float SnapshotInterval = 0.05f;
        private const float StateInterval = 0.033f;
        private const float LobbyInterval = 0.5f;
        private const float PingInterval = 1f;
        private const float HelloTimeout = 9f;

        public NetRole Role { get; private set; }
        public NetPhase Phase { get; private set; }
        public string LastError { get; private set; }
        /// <summary>0 = Host, sonst die Nummer, die der Host diesem Mitspieler gegeben hat.</summary>
        public int MyId { get; private set; }
        /// <summary>Die Farbe, die der Host diesem Mitspieler zugeteilt hat.</summary>
        public int MyColor { get; private set; }
        public string MyName { get; set; } = "Spieler";
        public string HostAddress { get; private set; }
        public readonly List<RemoteClient> Clients = new List<RemoteClient>();
        /// <summary>Was ein Mitspieler vom Host ueber die Wartelobby erfahren hat.</summary>
        public LobbyInfo LobbyView { get; private set; } = new LobbyInfo();
        /// <summary>Offene Spiele auf dem Vermittlungsserver (nur sinnvoll, solange Suche laeuft).</summary>
        public RoomBrowser Browser { get; } = new RoomBrowser();

        /// <summary>Spielcode des eigenen Spiels (erst gueltig, wenn der Vermittlungsserver erreicht ist).</summary>
        public string RoomCode => _relay != null && _relay.Ready ? _relay.Code : null;
        public string RelayStatus => _relay != null ? _relay.Status : "";
        /// <summary>True, wenn Mitspieler im selben Netzwerk per IP beitreten koennen.</summary>
        public bool DirectJoinPossible => _listener != null;

        public int ClientCount => Clients.Count;

        private WarehouseGame _game;
        private TcpListener _listener;
        private RelayHost _relay;
        private NetLink _server;
        private TcpClient _pending;
        private Task _connectTask;
        private RelayClientLink _relayLink;
        private float _connectDeadline;
        private float _helloSentAt;
        private float _nextSnapshot, _nextState, _nextLobby, _nextPing;

        public void Init(WarehouseGame game)
        {
            _game = game;
        }

        private void OnDestroy()
        {
            Stop();
            Browser.Stop();
        }

        // --- Verbindung aufbauen und beenden ---

        /// <summary>Spiel eroeffnen: wartet gleichzeitig auf direkte Verbindungen (IP) und ueber den Vermittlungsserver (Code).</summary>
        public bool StartHost(string name)
        {
            Stop();
            LastError = null;
            MyName = Clean(name);

            try
            {
                _listener = new TcpListener(IPAddress.Any, Port);
                _listener.Start();
            }
            catch (Exception)
            {
                // Port belegt (z.B. zweites Spiel auf demselben PC): dann geht es nur ueber den Spielcode.
                _listener = null;
            }

            _relay = new RelayHost(RoomText);

            Role = NetRole.Host;
            Phase = NetPhase.Connected;
            MyId = 0;
            return true;
        }

        /// <summary>Beitreten: "address" ist ein Spielcode (z.B. HK7Q2D) oder eine IP-Adresse.</summary>
        public void Join(string address, string name)
        {
            Stop();
            LastError = null;
            MyName = Clean(name);
            HostAddress = (address ?? "").Trim();

            if (RoomCodes.TryParse(HostAddress, out int broker, out string code))
            {
                HostAddress = RoomCodes.Pretty(code);
                _relayLink = new RelayClientLink(broker, code);
                // Der oeffentliche Server antwortet manchmal nicht: Der Link versucht es bis zu dreimal.
                _connectDeadline = Time.unscaledTime + 26f;
            }
            else
            {
                try
                {
                    _pending = new TcpClient(AddressFamily.InterNetwork);
                    _connectTask = _pending.ConnectAsync(HostAddress, Port);
                    _connectDeadline = Time.unscaledTime + 6f;
                }
                catch (Exception e)
                {
                    LastError = "Adresse ungueltig: " + e.Message;
                    Stop();
                    return;
                }
            }

            Role = NetRole.Client;
            Phase = NetPhase.Connecting;
        }

        /// <summary>Trennt alles und geht zurueck in den Einzelspieler-Zustand.</summary>
        public void Stop()
        {
            byte[] bye = NetIO.Build(Msg.Bye);

            foreach (var client in Clients)
            {
                client.Connection.Send(bye);
                client.Connection.Close();
            }
            Clients.Clear();

            if (_server != null)
            {
                _server.Send(bye);
                _server.Close();
                _server = null;
            }

            _relayLink?.Close();
            _relayLink = null;

            try { _pending?.Close(); } catch { }
            _pending = null;
            _connectTask = null;

            _relay?.Stop();
            _relay = null;

            try { _listener?.Stop(); } catch { }
            _listener = null;

            Role = NetRole.Offline;
            Phase = NetPhase.Idle;
            LobbyView = new LobbyInfo();
        }

        public void StartBrowsing() { Browser.Start(); }
        public void StopBrowsing() { Browser.Stop(); }

        private static string Clean(string name)
        {
            name = string.IsNullOrWhiteSpace(name) ? "Spieler" : name.Trim().Replace("|", "");
            return name.Length > 14 ? name.Substring(0, 14) : name;
        }

        /// <summary>Text fuer den Eintrag in der Spieleliste: Version, Host, Spieler, Computergegner, Lobby oder Runde.</summary>
        private string RoomText()
        {
            int humans = 0, bots = 0;
            foreach (var entry in _game.Entries)
            {
                if (entry.Kind == EntryKind.Bot) bots++;
                else humans++;
            }

            return "v1|" + MyName + "|" + humans + "|" + bots + "|" + (_game.State == RoundState.Lobby ? "L" : "R");
        }

        /// <summary>Die eigenen Adressen im lokalen Netz - die braucht man nur fuer den direkten Weg.</summary>
        public static List<string> LocalAddresses()
        {
            var result = new List<string>();

            try
            {
                foreach (var address in Dns.GetHostEntry(Dns.GetHostName()).AddressList)
                {
                    if (address.AddressFamily != AddressFamily.InterNetwork) continue;
                    if (IPAddress.IsLoopback(address)) continue;
                    result.Add(address.ToString());
                }
            }
            catch
            {
                // Ohne Namensaufloesung gibt es eben keine Liste.
            }

            return result;
        }

        // --- Takt ---

        private void Update()
        {
            Browser.Update();

            if (_game == null) return;

            if (Role == NetRole.Host) UpdateHost();
            else if (Role == NetRole.Client) UpdateClient();
        }

        // --- Host ---

        private void UpdateHost()
        {
            _relay?.Update();
            AcceptNewClients();

            for (int i = Clients.Count - 1; i >= 0; i--)
            {
                var client = Clients[i];
                client.Connection.Poll();

                while (client.Connection.TryRead(out byte[] body))
                    HandleFromClient(client, body);

                if (client.Connection.Closed)
                {
                    Clients.RemoveAt(i);
                    _game.OnClientLeft(client.Id, client.Name);
                    BroadcastLobby();
                }
            }

            if (_game.State == RoundState.Lobby)
            {
                if (Time.unscaledTime >= _nextLobby)
                {
                    _nextLobby = Time.unscaledTime + LobbyInterval;
                    BroadcastLobby();
                }
            }
            else if (Time.unscaledTime >= _nextSnapshot)
            {
                _nextSnapshot = Time.unscaledTime + SnapshotInterval;
                BroadcastSnapshot();
            }
        }

        private void AcceptNewClients()
        {
            // Direkt (IP)
            if (_listener != null)
            {
                while (_listener.Pending())
                {
                    TcpClient tcp;
                    try { tcp = _listener.AcceptTcpClient(); }
                    catch { break; }

                    TryAddClient(new NetConnection(tcp));
                }
            }

            // Ueber den Vermittlungsserver (Code / Liste)
            if (_relay != null)
            {
                while (_relay.TryAccept(out NetLink link))
                    TryAddClient(link);
            }
        }

        private void TryAddClient(NetLink link)
        {
            if (Clients.Count >= MaxClients || _game.State != RoundState.Lobby)
            {
                string reason = _game.State != RoundState.Lobby ? "Die Runde laeuft schon." : "Das Spiel ist voll.";
                link.Send(NetIO.Build(Msg.Full, w => w.Write(reason)));
                link.Close();
                return;
            }

            Clients.Add(new RemoteClient { Id = NextFreeId(), Connection = link });
        }

        private int NextFreeId()
        {
            for (int id = 1; id <= MaxClients; id++)
            {
                bool used = false;
                foreach (var client in Clients) if (client.Id == id) used = true;
                if (!used) return id;
            }
            return MaxClients;
        }

        private void HandleFromClient(RemoteClient client, byte[] body)
        {
            try
            {
                var reader = new BinaryReader(new MemoryStream(body));
                var type = (Msg)reader.ReadByte();

                switch (type)
                {
                    case Msg.Hello:
                    {
                        int version = reader.ReadInt32();
                        string name = Clean(reader.ReadString());
                        int wantedColor = reader.ReadByte();

                        if (version != Protocol)
                        {
                            client.Connection.Send(NetIO.Build(Msg.Full, w => w.Write("Unterschiedliche Spielversionen.")));
                            client.Connection.Close();
                            return;
                        }

                        // Zweites Hello (z.B. wiederholt ueber den Server): nur nochmal bestaetigen.
                        if (!client.Greeted)
                        {
                            int assigned = _game.OnClientJoined(client.Id, name, wantedColor);
                            if (assigned < 0)
                            {
                                client.Connection.Send(NetIO.Build(Msg.Full, w => w.Write("Das Spiel ist voll (maximal 5 Spieler).")));
                                client.Connection.Close();
                                return;
                            }

                            client.Color = assigned;
                            client.Name = name;
                            client.Greeted = true;
                        }

                        int color = client.Color;
                        client.Connection.Send(NetIO.Build(Msg.Welcome, w => { w.Write((byte)client.Id); w.Write((byte)color); }));
                        BroadcastLobby();
                        break;
                    }

                    case Msg.CartState:
                        if (!client.Greeted) return;
                        _game.OnRemoteCartState(client.Id,
                            NetIO.ReadVector3(reader), NetIO.ReadQuaternion(reader), NetIO.ReadVector3(reader),
                            reader.ReadSingle(), reader.ReadBoolean());
                        break;

                    case Msg.Impact:
                        if (!client.Greeted) return;
                        _game.OnRemoteImpact(client.Id, reader.ReadSingle());
                        break;

                    case Msg.Profile:
                        if (!client.Greeted) return;
                        _game.OnClientProfile(client.Id, reader.ReadByte());
                        BroadcastLobby();
                        break;

                    case Msg.Bye:
                        client.Connection.Close();
                        break;

                    // Msg.Ping: hat schon durch seine Ankunft gezeigt, dass der Mitspieler da ist.
                }
            }
            catch (Exception e)
            {
                Debug.LogWarning("[Online] Ungueltige Nachricht von " + client.Name + ": " + e.Message);
            }
        }

        private void SendToAll(byte[] message)
        {
            foreach (var client in Clients)
                if (client.Greeted) client.Connection.Send(message);
        }

        public void BroadcastLobby()
        {
            if (Role != NetRole.Host) return;

            var entries = _game.Entries;
            float duration = _game.DurationSeconds;

            SendToAll(NetIO.Build(Msg.Lobby, w =>
            {
                w.Write((byte)entries.Count);
                foreach (var entry in entries)
                {
                    w.Write(entry.Name);
                    w.Write((byte)entry.Color);
                    w.Write((byte)(entry.Kind == EntryKind.Bot ? 2 : entry.Kind == EntryKind.Remote ? 1 : 0));
                    w.Write((byte)entry.ClientId);
                }
                w.Write(duration);
            }));
        }

        public void BroadcastStart(StartInfo info)
        {
            if (Role != NetRole.Host) return;

            SendToAll(NetIO.Build(Msg.Start, w =>
            {
                w.Write(info.Duration);
                w.Write((byte)info.Participants.Count);
                foreach (var p in info.Participants)
                {
                    w.Write((byte)p.Cart);
                    w.Write(p.IsBot);
                    w.Write(p.Name);
                    w.Write((byte)p.Color);
                    w.Write((byte)p.ClientId);
                }
            }));
        }

        public void BroadcastToLobby()
        {
            if (Role != NetRole.Host) return;
            SendToAll(NetIO.Build(Msg.ToLobby));
        }

        private void BroadcastSnapshot()
        {
            Snapshot snapshot = BuildSnapshot();
            SendToAll(NetIO.Build(Msg.Snapshot, w => NetIO.Write(w, snapshot)));
        }

        private Snapshot BuildSnapshot()
        {
            var snapshot = new Snapshot
            {
                State = _game.State,
                TimeLeft = _game.TimeLeft,
                Countdown = _game.Countdown
            };

            foreach (var player in _game.Players)
            {
                var cart = new CartSnap
                {
                    Cart = player.Index,
                    Points = player.Points,
                    Delivered = player.Delivered,
                    LastDelivery = player.LastDeliveryTime,
                    CarryingId = player.Carrying != null ? player.Carrying.NetId : -1
                };

                if (player.Proxy != null)
                {
                    // Wagen eines Mitspielers: seine zuletzt gemeldeten Werte weiterreichen.
                    cart.Position = player.Proxy.Position;
                    cart.Rotation = player.Proxy.Rotation;
                    cart.Velocity = player.Proxy.Velocity;
                    cart.Steer = player.Proxy.Steer;
                    cart.Grounded = player.Proxy.Grounded;
                }
                else
                {
                    cart.Position = player.Cart.transform.position;
                    cart.Rotation = player.Cart.transform.rotation;
                    cart.Velocity = player.Body != null ? player.Body.linearVelocity : Vector3.zero;
                    cart.Steer = player.Cart.SteerAngle;
                    cart.Grounded = player.Cart.IsGrounded;
                }

                snapshot.Carts.Add(cart);
            }

            foreach (var package in WarehousePackage.All)
            {
                snapshot.Packages.Add(new PackageSnap
                {
                    Id = package.NetId,
                    Number = package.Number,
                    Points = package.Points,
                    Owner = package.Owner,
                    Free = package.IsFree,
                    Position = package.transform.position
                });
            }

            return snapshot;
        }

        /// <summary>Meldung und Klang an einen bestimmten Mitspieler (Aufheben, Abliefern, Fehler ...).</summary>
        public void SendEvent(int clientId, string text, Color color, float seconds, Sfx sfx)
        {
            foreach (var client in Clients)
            {
                if (client.Id != clientId || !client.Greeted) continue;

                client.Connection.Send(NetIO.Build(Msg.Event, w =>
                {
                    w.Write((byte)sfx);
                    w.Write(text ?? "");
                    w.Write(color.r); w.Write(color.g); w.Write(color.b);
                    w.Write(seconds);
                }));
            }
        }

        // --- Mitspieler ---

        private void UpdateClient()
        {
            if (Phase == NetPhase.Connecting)
            {
                UpdateConnecting();
                return;
            }

            if (_server == null) return;

            _server.Poll();
            while (_server != null && _server.TryRead(out byte[] body))
                HandleFromHost(body);

            if (_server != null && _server.Closed)
            {
                string reason = LastError;
                if (string.IsNullOrEmpty(reason) && _relayLink != null) reason = _relayLink.Error;
                if (string.IsNullOrEmpty(reason)) reason = "Die Verbindung zum Host wurde getrennt.";

                Stop();
                LastError = reason;
                _game.OnDisconnectedFromHost();
                return;
            }

            if (_server == null) return;

            // Ohne Willkommensgruss: Es gibt dort wohl kein Spiel mit diesem Code / dieser Adresse.
            if (MyId == 0 && Time.unscaledTime - _helloSentAt > HelloTimeout)
            {
                Fail("Keine Antwort vom Host. Stimmt der Spielcode / die Adresse? Laeuft das Spiel noch?");
                _game.OnDisconnectedFromHost();
                return;
            }

            if (Time.unscaledTime >= _nextPing)
            {
                _nextPing = Time.unscaledTime + PingInterval;
                _server.Send(NetIO.Build(Msg.Ping));
            }

            if (Time.unscaledTime >= _nextState)
            {
                _nextState = Time.unscaledTime + StateInterval;
                SendCartState();
            }
        }

        private void UpdateConnecting()
        {
            // Ueber den Vermittlungsserver
            if (_relayLink != null)
            {
                _relayLink.Poll();

                if (_relayLink.Failed)
                {
                    Fail(_relayLink.Error);
                }
                else if (_relayLink.Ready)
                {
                    BeginHello(_relayLink);
                }
                else if (Time.unscaledTime > _connectDeadline)
                {
                    Fail("Verbindung fehlgeschlagen: Vermittlungsserver antwortet nicht.");
                }
                return;
            }

            // Direkt per IP
            if (_connectTask == null || _pending == null) return;

            if (_connectTask.IsCompleted)
            {
                if (_connectTask.IsFaulted || !_pending.Connected)
                {
                    string why = _connectTask.Exception != null && _connectTask.Exception.InnerException != null
                        ? _connectTask.Exception.InnerException.Message
                        : "keine Antwort";
                    Fail("Verbindung fehlgeschlagen: " + why);
                    return;
                }

                var connection = new NetConnection(_pending);
                _pending = null;
                _connectTask = null;
                BeginHello(connection);
            }
            else if (Time.unscaledTime > _connectDeadline)
            {
                Fail("Verbindung fehlgeschlagen: Zeit abgelaufen (stimmt die Adresse? Ist Port " + Port + " frei?)");
            }
        }

        private void BeginHello(NetLink link)
        {
            _server = link;
            Phase = NetPhase.Connected;
            _helloSentAt = Time.unscaledTime;

            string name = MyName;
            int wantedColor = _game.MainColor;
            _server.Send(NetIO.Build(Msg.Hello, w => { w.Write(Protocol); w.Write(name); w.Write((byte)wantedColor); }));
        }

        private void Fail(string message)
        {
            Stop();
            LastError = message;
        }

        private void HandleFromHost(byte[] body)
        {
            try
            {
                var reader = new BinaryReader(new MemoryStream(body));
                var type = (Msg)reader.ReadByte();

                switch (type)
                {
                    case Msg.Welcome:
                        MyId = reader.ReadByte();
                        MyColor = reader.ReadByte();
                        _game.OnWelcome(MyColor);
                        break;

                    case Msg.Lobby:
                    {
                        var info = new LobbyInfo();
                        int count = reader.ReadByte();
                        for (int i = 0; i < count; i++)
                        {
                            info.Entries.Add(new LobbyEntryInfo
                            {
                                Name = reader.ReadString(),
                                Color = reader.ReadByte(),
                                Kind = reader.ReadByte(),
                                ClientId = reader.ReadByte()
                            });
                        }
                        info.Duration = reader.ReadSingle();
                        LobbyView = info;
                        break;
                    }

                    case Msg.Start:
                    {
                        var info = new StartInfo { Duration = reader.ReadSingle() };
                        int count = reader.ReadByte();
                        for (int i = 0; i < count; i++)
                        {
                            info.Participants.Add(new ParticipantInfo
                            {
                                Cart = reader.ReadByte(),
                                IsBot = reader.ReadBoolean(),
                                Name = reader.ReadString(),
                                Color = reader.ReadByte(),
                                ClientId = reader.ReadByte()
                            });
                        }
                        _game.BeginRoundClient(info);
                        break;
                    }

                    case Msg.Snapshot:
                        _game.ApplySnapshot(NetIO.ReadSnapshot(reader));
                        break;

                    case Msg.Event:
                    {
                        var sfx = (Sfx)reader.ReadByte();
                        string text = reader.ReadString();
                        var color = new Color(reader.ReadSingle(), reader.ReadSingle(), reader.ReadSingle());
                        float seconds = reader.ReadSingle();
                        _game.OnNetEvent(text, color, seconds, sfx);
                        break;
                    }

                    case Msg.ToLobby:
                        _game.EnterLobbyClient();
                        break;

                    case Msg.Full:
                        LastError = reader.ReadString();
                        _server.Close();
                        break;

                    case Msg.Bye:
                        if (string.IsNullOrEmpty(LastError)) LastError = "Der Host hat das Spiel beendet.";
                        _server.Close();
                        break;
                }
            }
            catch (Exception e)
            {
                Debug.LogWarning("[Online] Ungueltige Nachricht vom Host: " + e.Message);
            }
        }

        private void SendCartState()
        {
            var player = _game.LocalPlayer;
            if (player == null || player.Body == null) return;
            if (_game.State != RoundState.Countdown && _game.State != RoundState.Playing) return;

            Transform t = player.Cart.transform;
            Vector3 velocity = player.Body.linearVelocity;
            float steer = player.Cart.SteerAngle;
            bool grounded = player.Cart.IsGrounded;

            _server.Send(NetIO.Build(Msg.CartState, w =>
            {
                NetIO.Write(w, t.position);
                NetIO.Write(w, t.rotation);
                NetIO.Write(w, velocity);
                w.Write(steer);
                w.Write(grounded);
            }));
        }

        /// <summary>Mitspieler: eine andere Farbe wuenschen. Der Host prueft, ob sie noch frei ist.</summary>
        public void RequestColor(int color)
        {
            if (Role != NetRole.Client || _server == null) return;
            _server.Send(NetIO.Build(Msg.Profile, w => w.Write((byte)color)));
        }

        public void SendImpact(float strength)
        {
            if (Role != NetRole.Client || _server == null) return;
            _server.Send(NetIO.Build(Msg.Impact, w => w.Write(strength)));
        }
    }
}

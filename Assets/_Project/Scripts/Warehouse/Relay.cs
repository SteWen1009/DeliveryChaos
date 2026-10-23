using System;
using System.Collections.Generic;
using System.Text;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Spielcodes und Themen fuer die Vermittlung ueber oeffentliche MQTT-Server.
    /// Ein Code hat 6 Zeichen: Das erste sagt, welcher Server benutzt wird (H = HiveMQ, E = EMQX,
    /// M = Mosquitto), die anderen fuenf sind zufaellig. So findet jeder Mitspieler mit dem Code
    /// den richtigen Server, auch wenn der Host wegen einer Stoerung auf einen anderen ausweichen musste.
    /// </summary>
    public static class RoomCodes
    {
        public static readonly string[] Brokers = { "broker.hivemq.com", "broker.emqx.io", "test.mosquitto.org" };
        public const int BrokerPort = 1883;

        private static readonly char[] Prefix = { 'H', 'E', 'M' };
        // Ohne verwechselbare Zeichen (I, L, O, 0, 1).
        private const string Alphabet = "ABCDEFGHJKMNPQRSTUVWXYZ23456789";

        private const string Root = "deliverychaos/v1/";
        public const string RoomFilter = Root + "rooms/+";

        public static string Generate(int broker)
        {
            var sb = new StringBuilder();
            sb.Append(Prefix[broker]);
            for (int i = 0; i < 5; i++) sb.Append(Alphabet[UnityEngine.Random.Range(0, Alphabet.Length)]);
            return sb.ToString();
        }

        /// <summary>Erkennt Eingaben wie "hk7q2d" oder "HK7-Q2D" als Spielcode (sonst ist es wohl eine IP-Adresse).</summary>
        public static bool TryParse(string input, out int broker, out string code)
        {
            broker = -1;
            code = null;
            if (string.IsNullOrWhiteSpace(input)) return false;

            var sb = new StringBuilder();
            foreach (char c in input.Trim().ToUpperInvariant())
                if (c != '-' && c != ' ') sb.Append(c);

            string text = sb.ToString();
            if (text.Length != 6) return false;

            broker = Array.IndexOf(Prefix, text[0]);
            if (broker < 0) return false;

            for (int i = 1; i < text.Length; i++)
                if (Alphabet.IndexOf(text[i]) < 0) return false;

            code = text;
            return true;
        }

        /// <summary>Schreibweise zum Vorlesen: HK7-Q2D.</summary>
        public static string Pretty(string code)
        {
            return string.IsNullOrEmpty(code) || code.Length != 6 ? code : code.Substring(0, 3) + "-" + code.Substring(3);
        }

        public static string UpTopic(string code) { return Root + code + "/up"; }
        public static string DownTopic(string code, uint sid) { return Root + code + "/dn/" + sid.ToString("x8"); }
        public static string RoomTopic(string code) { return Root + "rooms/" + code; }
    }

    // --- Host: nimmt Mitspieler ueber den Vermittlungsserver an ---

    /// <summary>
    /// Der Host meldet sein Spiel beim Vermittlungsserver an (als Eintrag in der Spieleliste) und hoert
    /// auf ein eigenes Thema. Jeder Mitspieler wird als "virtuelle Verbindung" (RelayHostLink) sichtbar,
    /// sodass der Rest des Spiels nicht merkt, ob jemand direkt oder ueber den Server kommt.
    /// </summary>
    public class RelayHost
    {
        private const float RoomInterval = 4f;

        private readonly Func<string> _roomText;
        private readonly Dictionary<uint, RelayHostLink> _links = new Dictionary<uint, RelayHostLink>();
        private readonly Queue<RelayHostLink> _fresh = new Queue<RelayHostLink>();

        private MqttConnection _mqtt;
        private int _broker;
        private int _failures;
        private bool _subscribed;
        private float _nextRoomPublish;
        private float _retryAt;

        public string Code { get; private set; }
        public bool Ready { get; private set; }
        public string Status { get; private set; } = "verbinde ...";

        public RelayHost(Func<string> roomText)
        {
            _roomText = roomText;
            StartBroker(0);
        }

        private void StartBroker(int broker)
        {
            _broker = broker;
            Code = RoomCodes.Generate(broker);
            Ready = false;
            _subscribed = false;
            Status = "verbinde ...";

            _mqtt = new MqttConnection(RoomCodes.Brokers[broker], RoomCodes.BrokerPort, RoomCodes.RoomTopic(Code));
        }

        public void Update()
        {
            if (_mqtt == null)
            {
                // Alle Server nicht erreichbar: nach einer Pause erneut probieren.
                if (Time.unscaledTime >= _retryAt) StartBroker(0);
                return;
            }

            _mqtt.Update();

            if (_mqtt.Status == MqttConnection.Phase.Failed)
            {
                _failures++;
                string error = _mqtt.Error;
                Debug.LogWarning("[Relay] Host: " + RoomCodes.Brokers[_broker] + " fehlgeschlagen: " + error);
                _mqtt = null;
                Ready = false;

                if (_failures < RoomCodes.Brokers.Length)
                {
                    StartBroker((_broker + 1) % RoomCodes.Brokers.Length);
                }
                else
                {
                    _failures = 0;
                    Status = "nicht erreichbar (" + error + ")";
                    _retryAt = Time.unscaledTime + 10f;
                }
                return;
            }

            if (_mqtt.Status == MqttConnection.Phase.Ready)
            {
                if (!_subscribed)
                {
                    _mqtt.Subscribe(RoomCodes.UpTopic(Code));
                    _subscribed = true;
                    Ready = true;
                    Status = "bereit";
                    _failures = 0;
                    _nextRoomPublish = 0f;
                }

                if (Time.unscaledTime >= _nextRoomPublish)
                {
                    _nextRoomPublish = Time.unscaledTime + RoomInterval;
                    _mqtt.Publish(RoomCodes.RoomTopic(Code), Encoding.UTF8.GetBytes(_roomText()), retain: true);
                }
            }

            string upTopic = RoomCodes.UpTopic(Code);
            while (_mqtt.Incoming.Count > 0)
            {
                var message = _mqtt.Incoming.Dequeue();
                if (message.Topic != upTopic || message.Payload.Length < 5) continue;

                uint sid = BitConverter.ToUInt32(message.Payload, 0);
                var frame = new byte[message.Payload.Length - 4];
                Buffer.BlockCopy(message.Payload, 4, frame, 0, frame.Length);

                if (!_links.TryGetValue(sid, out RelayHostLink link))
                {
                    link = new RelayHostLink(this, sid);
                    _links[sid] = link;
                    _fresh.Enqueue(link);
                }

                link.Push(frame);
            }

            // Beendete Verbindungen aufraeumen.
            List<uint> gone = null;
            foreach (var pair in _links)
            {
                if (!pair.Value.Closed) continue;
                if (gone == null) gone = new List<uint>();
                gone.Add(pair.Key);
            }

            if (gone != null) foreach (uint sid in gone) _links.Remove(sid);
        }

        /// <summary>Ein Mitspieler hat sich ueber den Server gemeldet.</summary>
        public bool TryAccept(out NetLink link)
        {
            link = null;
            if (_fresh.Count == 0) return false;

            link = _fresh.Dequeue();
            return true;
        }

        internal void PublishTo(uint sid, byte[] frame)
        {
            if (_mqtt != null && Ready) _mqtt.Publish(RoomCodes.DownTopic(Code, sid), frame);
        }

        public void Stop()
        {
            if (_mqtt == null) return;

            // Eintrag aus der Spieleliste nehmen (leere, gespeicherte Nachricht), dann sauber trennen.
            foreach (var link in _links.Values) link.Close();
            if (Ready) _mqtt.Publish(RoomCodes.RoomTopic(Code), new byte[0], retain: true);
            _mqtt.Close();
            _mqtt = null;
            Ready = false;
        }
    }

    /// <summary>Ein Mitspieler, der ueber den Vermittlungsserver beim Host angekommen ist.</summary>
    public class RelayHostLink : NetLink
    {
        private const float Timeout = 9f;

        private readonly RelayHost _host;
        private readonly uint _sid;
        private readonly Queue<byte[]> _incoming = new Queue<byte[]>();
        private float _lastHeard;
        private bool _closed;

        public RelayHostLink(RelayHost host, uint sid)
        {
            _host = host;
            _sid = sid;
            _lastHeard = Time.unscaledTime;
        }

        public override bool Closed => _closed;
        public override string Remote => "Server " + _sid.ToString("x8");

        internal void Push(byte[] frame)
        {
            _lastHeard = Time.unscaledTime;
            _incoming.Enqueue(frame);
        }

        public override void Send(byte[] body)
        {
            if (!_closed) _host.PublishTo(_sid, body);
        }

        public override void Poll()
        {
            // Ueber den Server gibt es kein "Verbindung getrennt": Wer sich nicht mehr meldet, ist weg.
            if (!_closed && Time.unscaledTime - _lastHeard > Timeout) _closed = true;
        }

        public override bool TryRead(out byte[] body)
        {
            body = null;
            if (_incoming.Count == 0) return false;

            body = _incoming.Dequeue();

            // Verabschiedet sich der Mitspieler, gilt die Verbindung als beendet.
            if (body.Length > 0 && body[0] == (byte)Msg.Bye) _closed = true;
            return true;
        }

        public override void Close()
        {
            if (_closed) return;

            _host.PublishTo(_sid, NetIO.Build(Msg.Bye));
            _closed = true;
        }
    }

    // --- Mitspieler: erreicht den Host ueber den Vermittlungsserver ---

    public class RelayClientLink : NetLink
    {
        private const float Timeout = 10f;

        private const int MaxAttempts = 3;

        private MqttConnection _mqtt;
        private readonly int _broker;
        private readonly string _code;
        private readonly uint _sid;
        private readonly string _downTopic;
        private readonly string _upTopic;
        private readonly Queue<byte[]> _incoming = new Queue<byte[]>();
        private float _lastHeard;
        private bool _heardAnything;
        private bool _closed;
        private int _attempt = 1;
        private float _retryAt;

        public bool Ready { get; private set; }
        public bool Failed { get; private set; }
        public string Error { get; private set; }

        public RelayClientLink(int broker, string code)
        {
            _code = code;
            _sid = (uint)(UnityEngine.Random.Range(1, int.MaxValue) ^ (int)(DateTime.UtcNow.Ticks & 0x7FFFFFFF));
            if (_sid == 0) _sid = 1;

            _upTopic = RoomCodes.UpTopic(code);
            _downTopic = RoomCodes.DownTopic(code, _sid);
            _broker = broker;

            _mqtt = Connect();
        }

        private MqttConnection Connect()
        {
            var connection = new MqttConnection(RoomCodes.Brokers[_broker], RoomCodes.BrokerPort);
            connection.Subscribe(_downTopic);
            return connection;
        }

        public override bool Closed => _closed || Failed;
        public override string Remote => "Server " + _code;

        public override void Send(byte[] body)
        {
            if (Closed) return;

            var payload = new byte[body.Length + 4];
            Buffer.BlockCopy(BitConverter.GetBytes(_sid), 0, payload, 0, 4);
            Buffer.BlockCopy(body, 0, payload, 4, body.Length);
            _mqtt.Publish(_upTopic, payload);
        }

        public override void Poll()
        {
            if (Closed) return;

            // Kurz vor dem naechsten Verbindungsversuch warten.
            if (_retryAt > 0f)
            {
                if (Time.unscaledTime < _retryAt) return;

                _retryAt = 0f;
                _mqtt = Connect();
            }

            _mqtt.Update();

            if (_mqtt.Status == MqttConnection.Phase.Failed)
            {
                // Der oeffentliche Server antwortet manchmal nicht: Noch einmal probieren, solange wir nicht verbunden waren.
                if (!Ready && _attempt < MaxAttempts)
                {
                    Debug.LogWarning("[Relay] Beitritt, Versuch " + _attempt + " fehlgeschlagen: " + _mqtt.Error);
                    _attempt++;
                    _retryAt = Time.unscaledTime + 1f;
                    return;
                }

                Failed = true;
                Error = "Vermittlungsserver nicht erreichbar (" + _mqtt.Error + ")";
                return;
            }

            if (_mqtt.Status == MqttConnection.Phase.Ready && !Ready)
            {
                Ready = true;
                _lastHeard = Time.unscaledTime;
            }

            while (_mqtt.Incoming.Count > 0)
            {
                var message = _mqtt.Incoming.Dequeue();
                if (message.Topic != _downTopic) continue;

                _lastHeard = Time.unscaledTime;
                _heardAnything = true;
                _incoming.Enqueue(message.Payload);
            }

            if (_heardAnything && Time.unscaledTime - _lastHeard > Timeout)
            {
                Error = "Der Host antwortet nicht mehr.";
                Close();
            }
        }

        public override bool TryRead(out byte[] body)
        {
            body = null;
            if (_incoming.Count == 0) return false;

            body = _incoming.Dequeue();
            if (body.Length > 0 && body[0] == (byte)Msg.Bye) _closed = true;
            return true;
        }

        public override void Close()
        {
            if (_closed) return;

            _closed = true;
            _retryAt = 0f;
            _mqtt.Close();
        }
    }

    // --- Liste offener Spiele ---

    public class RoomInfo
    {
        public string Code;
        public string HostName;
        public int Players;
        public int Bots;
        public bool InLobby;
        public float LastSeen;
    }

    /// <summary>
    /// Zeigt, welche Spiele gerade offen sind (Eintraege, die Hosts beim Vermittlungsserver hinterlegen).
    /// Fragt alle drei Server gleichzeitig ab: Ein Host kann auf einen anderen ausgewichen sein, wenn der
    /// erste gerade gestoert war - sein Code verraet, welcher es ist.
    /// </summary>
    public class RoomBrowser
    {
        private const float Fresh = 20f;

        private const int MaxAttempts = 4;

        private readonly Dictionary<string, RoomInfo> _rooms = new Dictionary<string, RoomInfo>();
        private readonly List<MqttConnection> _connections = new List<MqttConnection>();
        private readonly Dictionary<MqttConnection, string> _brokerOf = new Dictionary<MqttConnection, string>();
        private readonly Dictionary<string, int> _attempts = new Dictionary<string, int>();
        private readonly List<KeyValuePair<float, string>> _retries = new List<KeyValuePair<float, string>>();
        private bool _running;
        private int _failed;

        public List<RoomInfo> Rooms { get; } = new List<RoomInfo>();
        public string Status { get; private set; } = "";

        public void Start()
        {
            if (_running) return;

            _running = true;
            _failed = 0;
            _rooms.Clear();
            Rooms.Clear();
            Status = "suche Spiele ...";

            _brokerOf.Clear();
            _attempts.Clear();
            _retries.Clear();

            foreach (string broker in RoomCodes.Brokers) Connect(broker);
        }

        private void Connect(string broker)
        {
            var connection = new MqttConnection(broker, RoomCodes.BrokerPort);
            connection.Subscribe(RoomCodes.RoomFilter);

            _connections.Add(connection);
            _brokerOf[connection] = broker;
            _attempts[broker] = (_attempts.TryGetValue(broker, out int n) ? n : 0) + 1;
        }

        public void Stop()
        {
            foreach (var connection in _connections) connection.Close();
            _connections.Clear();
            _brokerOf.Clear();
            _attempts.Clear();
            _retries.Clear();
            _running = false;
            _rooms.Clear();
            Rooms.Clear();
        }

        public void Update()
        {
            if (!_running) return;

            bool anyReady = false;

            for (int i = _connections.Count - 1; i >= 0; i--)
            {
                var connection = _connections[i];
                connection.Update();

                if (connection.Status == MqttConnection.Phase.Failed)
                {
                    Debug.LogWarning("[Relay] Spieleliste: " + connection.Error);
                    _connections.RemoveAt(i);

                    // Die oeffentlichen Server antworten manchmal nicht: nach kurzer Pause nochmal versuchen.
                    string broker = _brokerOf.TryGetValue(connection, out string known) ? known : null;
                    _brokerOf.Remove(connection);

                    if (broker != null && _attempts.TryGetValue(broker, out int tries) && tries < MaxAttempts)
                        _retries.Add(new KeyValuePair<float, string>(Time.unscaledTime + 2.5f, broker));
                    else
                        _failed++;

                    continue;
                }

                if (connection.Status == MqttConnection.Phase.Ready) anyReady = true;

                while (connection.Incoming.Count > 0)
                    Handle(connection.Incoming.Dequeue());
            }

            // Wiederholungsversuche, deren Pause vorbei ist.
            for (int i = _retries.Count - 1; i >= 0; i--)
            {
                if (Time.unscaledTime < _retries[i].Key) continue;

                string broker = _retries[i].Value;
                _retries.RemoveAt(i);
                Connect(broker);
            }

            // Eintraege, die schon lange nicht mehr aufgefrischt wurden, gelten als verwaist.
            Rooms.Clear();
            foreach (var room in _rooms.Values)
                if (Time.unscaledTime - room.LastSeen < Fresh) Rooms.Add(room);

            Rooms.Sort((a, b) => string.CompareOrdinal(a.Code, b.Code));

            if (_connections.Count == 0 && _retries.Count == 0)
                Status = "Spieleliste nicht erreichbar - Spielcode oder IP eingeben geht trotzdem";
            else
                Status = Rooms.Count > 0 ? "" : (anyReady ? "Keine offenen Spiele gefunden." : "suche Spiele ...");
        }

        private void Handle(MqttMessage message)
        {
            string code = message.Topic.Substring(message.Topic.LastIndexOf('/') + 1);

            // Leere Nachricht = das Spiel wurde geschlossen.
            if (message.Payload.Length == 0)
            {
                _rooms.Remove(code);
                return;
            }

            string[] parts = Encoding.UTF8.GetString(message.Payload).Split('|');
            if (parts.Length < 5 || parts[0] != "v1") return;

            int.TryParse(parts[2], out int players);
            int.TryParse(parts[3], out int bots);

            _rooms[code] = new RoomInfo
            {
                Code = code,
                HostName = parts[1],
                Players = players,
                Bots = bots,
                InLobby = parts[4] == "L",
                LastSeen = Time.unscaledTime
            };
        }
    }
}

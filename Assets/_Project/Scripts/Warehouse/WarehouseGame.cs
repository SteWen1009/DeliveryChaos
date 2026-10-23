using System.Collections.Generic;
using DeliveryChaos.Cart;
using DeliveryChaos.Core;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.SceneManagement;

namespace DeliveryChaos.Warehouse
{
    public enum RoundState { Lobby, Countdown, Playing, Finished }

    public enum EntryKind { Local, Remote, Bot }

    /// <summary>Ein Platz in der Wartelobby (maximal 5): Mensch am eigenen PC, Mensch im Netz oder Computer.</summary>
    public class LobbyEntry
    {
        public EntryKind Kind;
        public string Name;
        public int Color;
        public PlayerSlot Slot;
        /// <summary>0 = Host, 1..4 = Mitspieler im Netz, 255 = sonst.</summary>
        public int ClientId = 255;
    }

    /// <summary>Kurze Einblendung ("+1") ueber dem Wagen nach einer Lieferung.</summary>
    public class Popup
    {
        public Vector3 Position;
        public string Text;
        public Color Color;
        public float Start;
        public int Cart;
    }

    /// <summary>Alles, was zu einem Mitspieler (Mensch am eigenen PC, Mensch im Netz oder Computer) gehoert.</summary>
    public class PlayerData
    {
        public int Index;
        public string Name;
        public int ColorIndex;
        public Color Color => WarehouseColors.PlayerColors[ColorIndex % WarehouseColors.PlayerColorCount];
        public bool IsBot;
        /// <summary>Dieser Wagen wird nicht hier gefahren, sondern von Netzwerkdaten bewegt.</summary>
        public bool IsRemote;
        /// <summary>0 = Host, 1..4 = Mitspieler im Netz, 255 = Computer / lokal.</summary>
        public int ClientId = 255;
        public PlayerSlot Slot;

        public CartController Cart;
        public Rigidbody Body;
        public Camera Camera;
        public Transform CarryPoint;
        public NetCartProxy Proxy;
        public GroundArrow Arrow;
        public Rect Viewport;

        public WarehousePackage Carrying;
        /// <summary>Mitspieler: Kennnummer des getragenen Pakets laut Host (-1 = keins).</summary>
        public int CarryingId = -1;
        /// <summary>Punkte = Summe der gelieferten Pakete (Express dreifach, dazu Serien-Bonus).</summary>
        public int Points;
        public int Delivered;
        public int Streak;
        public float LastDeliveryTime;
        public float PickupBlockedUntil;

        public int PodiumRank = -1;
        public Vector3 PodiumBase;

        public string Message;
        public Color MessageColor;
        public float MessageUntil;
        public float NextWrongMessage;

        public System.Action<float> ImpactHandler;
        public System.Action ResetHandler;

        public void SetMessage(string text, Color color, float seconds = 2.2f)
        {
            Message = text;
            MessageColor = color;
            MessageUntil = Time.unscaledTime + seconds;
        }
    }

    /// <summary>
    /// Spielablauf der Lagerhalle: Wartelobby, Countdown, Runde, Siegerpodest. Drei Rollen:
    ///  - Offline: alles lokal (bis zu vier Spieler im geteilten Bildschirm, dazu Computergegner)
    ///  - Host: fuehrt das Spiel fuer alle; Mitspieler im Netz sind ferngesteuerte Wagen
    ///  - Mitspieler (Client): faehrt nur den eigenen Wagen, alles andere kommt als Zustand vom Host
    /// Insgesamt maximal fuenf Teilnehmer. Jeder hat eine eigene Farbe, einen Namen und seine EIGENEN
    /// Pakete: Wer ein Paket aufheben darf, bestimmt die Farbe seines Strahls.
    /// </summary>
    public class WarehouseGame : MonoBehaviour
    {
        public static WarehouseGame Instance { get; private set; }

        public const int MaxParticipants = 5;

        private const string PrefsName = "DeliveryChaos.Name";
        private const string PrefsColor = "DeliveryChaos.Color";
        private const string PrefsTime = "DeliveryChaos.WH.Time";

        // Ebenen 8-12: Fahnen (fuer die eigene Kamera unsichtbar), 13-17: Richtungspfeile (nur fuer den Besitzer sichtbar).
        private const int FirstFlagLayer = 8;
        private const int FirstArrowLayer = 13;

        private enum PlayerKind { Local, Remote, Bot }

        private class Participant
        {
            public int Cart;
            public PlayerKind Kind;
            public string Name;
            public int Color;
            public int ClientId = 255;
            public PlayerSlot Slot;
        }

        [Header("Szene")]
        [SerializeField] private CartController[] _carts;
        [SerializeField] private Transform[] _startPoints;
        [SerializeField] private Transform[] _packageSpawns;
        [SerializeField] private WarehousePackage _packagePrefab;
        [Tooltip("Aufkleber mit der Zahl 1-8")]
        [SerializeField] private Material[] _packageMaterials;
        [SerializeField] private Material[] _expressMaterials;
        [Tooltip("Leuchtstrahl in der Farbe des Besitzers (pro Spielerfarbe)")]
        [SerializeField] private Material[] _ownerBeamMaterials;
        [Tooltip("Farbplatte unter dem Paket (pro Spielerfarbe)")]
        [SerializeField] private Material[] _plateMaterials;
        [SerializeField] private Material _expressBeamMaterial;
        [SerializeField] private Material _flagMaterial;
        [SerializeField] private Material _gripMaterial;
        [Tooltip("Figur in den acht Spielerfarben")]
        [SerializeField] private Material[] _playerSkins;
        [SerializeField] private GroundArrow _groundArrowPrefab;
        [SerializeField] private Camera _lobbyCamera;
        [SerializeField] private Transform _lobbyFocus;
        [SerializeField] private Camera _podiumCamera;
        [SerializeField] private Transform _podiumFocus;
        [Tooltip("Platz 1-5: die ersten drei auf den Stufen, 4 und 5 daneben")]
        [SerializeField] private Transform[] _podiumSlots;

        [Header("Regeln")]
        [SerializeField] private float _countdownSeconds = 3f;
        [SerializeField] private float[] _durationOptions = { 120f, 180f, 300f };
        [SerializeField] private int _durationIndex = 1;
        [Tooltip("So viele eigene Pakete liegen fuer jeden Spieler bereit.")]
        [SerializeField] private int _packagesPerPlayer = 6;
        [Tooltip("Ab dieser Aufprallgeschwindigkeit (m/s) verliert man sein Paket.")]
        [SerializeField] private float _dropImpactSpeed = 8f;
        [Tooltip("So lange bleibt ein Express-Paket liegen, bevor es verschwindet (Sekunden).")]
        [SerializeField] private float _expressLifetime = 40f;
        [Tooltip("Nach so vielen Sekunden Rundenende wechselt das Bild zum Siegerpodest.")]
        [SerializeField] private float _podiumDelay = 2.4f;

        public RoundState State { get; private set; } = RoundState.Lobby;
        public List<PlayerData> Players { get; } = new List<PlayerData>();
        public List<LobbyEntry> Entries { get; } = new List<LobbyEntry>();
        public List<Popup> Popups { get; } = new List<Popup>();
        public float TimeLeft { get; private set; }
        public float Countdown { get; private set; }
        public bool IsPaused { get; private set; }
        public float FinishedAt { get; private set; }
        public bool PodiumActive { get; private set; }
        public Camera PodiumCamera => _podiumCamera;
        /// <summary>Online: Steuerung per Controller statt Tastatur.</summary>
        public bool OnlineUseGamepad { get; set; }

        public OnlineSession Net { get; private set; }
        public NetRole Role => Net != null ? Net.Role : NetRole.Offline;

        public float DurationSeconds => _durationOptions[_durationIndex];
        public int CartCount => _carts != null ? _carts.Length : MaxParticipants;
        public float DropImpactSpeed => _dropImpactSpeed;
        /// <summary>Anzahl der Spieler mit eigenem Bildschirmbereich an diesem PC.</summary>
        public int HumanCount { get; private set; }

        public LobbyEntry Main => Entries[0];
        public int MainColor => Entries.Count > 0 ? Entries[0].Color : 0;

        /// <summary>Der Spieler, der an diesem PC sitzt (bei geteiltem Bildschirm: der erste).</summary>
        public PlayerData LocalPlayer
        {
            get
            {
                foreach (var p in Players) if (!p.IsRemote && !p.IsBot) return p;
                return null;
            }
        }

        private readonly Dictionary<CartController, PlayerData> _byCart = new Dictionary<CartController, PlayerData>();
        private readonly Dictionary<int, WarehousePackage> _netPackages = new Dictionary<int, WarehousePackage>();
        private readonly Dictionary<int, Material> _gripMaterials = new Dictionary<int, Material>();
        private readonly float[] _nextExpress = new float[MaxParticipants];
        private float _spawnTimer;
        private float _elapsed;
        private float _lobbyAngle;
        private float _podiumTime;
        private int _nextPackageId;
        private int _lastCountdownNumber = -1;

        private void Awake()
        {
            Instance = this;
            Time.timeScale = 1f;

            Net = GetComponent<OnlineSession>();
            if (Net == null) Net = gameObject.AddComponent<OnlineSession>();
            Net.Init(this);

            // Sicherheitsnetz: die Wagen starten inaktiv, auch wenn jemand sie im Editor eingeschaltet hat.
            if (_carts != null)
                foreach (var cart in _carts) cart.gameObject.SetActive(false);

            if (_podiumCamera != null) _podiumCamera.gameObject.SetActive(false);
        }

        private void OnDestroy()
        {
            if (Net != null) Net.Stop();
            if (Instance == this) Instance = null;
            Time.timeScale = 1f;
        }

        private void Start()
        {
            _durationIndex = Mathf.Clamp(PlayerPrefs.GetInt(PrefsTime, _durationIndex), 0, _durationOptions.Length - 1);

            // Der Hauptspieler: Name und Farbe aus den letzten Einstellungen.
            string name = PlayerPrefs.GetString(PrefsName, "");
            if (string.IsNullOrWhiteSpace(name))
            {
                name = "Spieler" + Random.Range(10, 99);
                PlayerPrefs.SetString(PrefsName, name);
            }

            Entries.Clear();
            Entries.Add(new LobbyEntry
            {
                Kind = EntryKind.Local,
                Name = name,
                Color = Mathf.Clamp(PlayerPrefs.GetInt(PrefsColor, 0), 0, WarehouseColors.PlayerColorCount - 1),
                Slot = DefaultMainSlot(),
                ClientId = 255
            });

            // Eine Voreinstellung: ein Computergegner, damit man auch allein spielen kann.
            ChangeBots(1);

            EnterLobby();
        }

        // --- Wartelobby: Eintraege verwalten ---

        private static PlayerSlot DefaultMainSlot()
        {
            var slots = PlayerSlot.Detect(MaxParticipants);
            return slots.Count > 0 ? slots[0] : new PlayerSlot { Kind = SlotKind.KeyboardWasd };
        }

        public int CountOf(EntryKind kind)
        {
            int n = 0;
            foreach (var e in Entries) if (e.Kind == kind) n++;
            return n;
        }

        public bool IsColorFree(int color, LobbyEntry except = null)
        {
            foreach (var e in Entries)
                if (e != except && e.Color == color) return false;
            return true;
        }

        private int FirstFreeColor()
        {
            for (int c = 0; c < WarehouseColors.PlayerColorCount; c++)
                if (IsColorFree(c)) return c;
            return 0;
        }

        /// <summary>Faerbt einen Spieler um - aber jede Farbe darf nur einmal vorkommen.</summary>
        public bool SetEntryColor(LobbyEntry entry, int color)
        {
            if (color < 0 || color >= WarehouseColors.PlayerColorCount) return false;
            if (!IsColorFree(color, entry)) return false;

            entry.Color = color;
            if (entry == Main) PlayerPrefs.SetInt(PrefsColor, color);

            LobbyChanged();
            return true;
        }

        /// <summary>Naechste freie Farbe fuer einen Eintrag (Richtung +1 oder -1).</summary>
        public void CycleColor(LobbyEntry entry, int direction)
        {
            int count = WarehouseColors.PlayerColorCount;

            for (int step = 1; step <= count; step++)
            {
                int candidate = ((entry.Color + direction * step) % count + count) % count;
                if (IsColorFree(candidate, entry))
                {
                    SetEntryColor(entry, candidate);
                    return;
                }
            }
        }

        /// <summary>Mitspieler im Netz: den eigenen Farbwunsch an den Host melden.</summary>
        public void CycleOwnColorOnline(int direction)
        {
            if (Role != NetRole.Client) return;

            var entries = Net.LobbyView.Entries;
            int count = WarehouseColors.PlayerColorCount;

            for (int step = 1; step <= count; step++)
            {
                int candidate = ((Net.MyColor + direction * step) % count + count) % count;

                bool free = true;
                foreach (var e in entries) if (e.ClientId != Net.MyId && e.Color == candidate) free = false;

                if (free)
                {
                    Net.RequestColor(candidate);
                    return;
                }
            }
        }

        public void RequestOwnColorOnline(int color)
        {
            if (Role == NetRole.Client) Net.RequestColor(color);
        }

        public void SetMainName(string name)
        {
            if (string.IsNullOrWhiteSpace(name)) name = "Spieler";
            name = name.Trim();
            Main.Name = name;
            PlayerPrefs.SetString(PrefsName, name);
            LobbyChanged();
        }

        private int InsertIndex(EntryKind kind)
        {
            // Reihenfolge in der Liste: erst Spieler an diesem PC, dann Mitspieler im Netz, dann Computer.
            int index = 0;
            for (int i = 0; i < Entries.Count; i++)
                if ((int)Entries[i].Kind <= (int)kind) index = i + 1;
            return index;
        }

        /// <summary>Weitere Spieler am selben PC (geteilter Bildschirm): +1 fuegt den naechsten freien Eingang hinzu, -1 nimmt den letzten weg.</summary>
        public void ChangeExtraLocals(int delta)
        {
            if (Role != NetRole.Offline) return;

            if (delta > 0)
            {
                if (Entries.Count >= MaxParticipants || CountOf(EntryKind.Local) >= 4) return;

                PlayerSlot slot = NextFreeLocalSlot();
                if (slot == null) return;

                int n = CountOf(EntryKind.Local) + 1;
                Entries.Insert(InsertIndex(EntryKind.Local), new LobbyEntry
                {
                    Kind = EntryKind.Local,
                    Name = "Spieler " + n,
                    Color = FirstFreeColor(),
                    Slot = slot
                });
            }
            else if (delta < 0)
            {
                for (int i = Entries.Count - 1; i > 0; i--)
                {
                    if (Entries[i].Kind != EntryKind.Local) continue;
                    Entries.RemoveAt(i);
                    break;
                }
            }

            RenumberDefaults();
            LobbyChanged();
        }

        private PlayerSlot NextFreeLocalSlot()
        {
            // Gleiche Eingaenge koennen mehrfach vorkommen (nur bei vorgetaeuschten Plaetzen in Tests): dann zaehlen wir mit.
            var detected = PlayerSlot.Detect(MaxParticipants);

            for (int i = 0; i < detected.Count; i++)
            {
                var slot = detected[i];

                int earlier = 0;
                for (int j = 0; j < i; j++)
                    if (detected[j].Kind == slot.Kind && detected[j].Pad == slot.Pad) earlier++;

                int used = 0;
                foreach (var e in Entries)
                    if (e.Kind == EntryKind.Local && e.Slot != null && e.Slot.Kind == slot.Kind && e.Slot.Pad == slot.Pad) used++;

                if (used <= earlier) return slot;
            }

            return null;
        }

        public void ChangeBots(int delta)
        {
            if (delta > 0)
            {
                if (Entries.Count >= MaxParticipants) return;

                int n = CountOf(EntryKind.Bot) + 1;
                Entries.Add(new LobbyEntry { Kind = EntryKind.Bot, Name = "Bot " + n, Color = FirstFreeColor() });
            }
            else if (delta < 0)
            {
                for (int i = Entries.Count - 1; i > 0; i--)
                {
                    if (Entries[i].Kind != EntryKind.Bot) continue;
                    Entries.RemoveAt(i);
                    break;
                }
            }

            RenumberDefaults();
            LobbyChanged();
        }

        /// <summary>Einen Platz an diesem PC (zweiter Spieler oder Computergegner) wieder freigeben.</summary>
        public void RemoveEntry(LobbyEntry entry)
        {
            if (entry == null || entry == Main || entry.Kind == EntryKind.Remote) return;
            if (!Entries.Remove(entry)) return;

            RenumberDefaults();
            LobbyChanged();
        }

        public void ChangeDuration(int delta)
        {
            _durationIndex = (_durationIndex + delta + _durationOptions.Length) % _durationOptions.Length;
            PlayerPrefs.SetInt(PrefsTime, _durationIndex);
            LobbyChanged();
        }

        private void LobbyChanged()
        {
            if (Role == NetRole.Host) Net.BroadcastLobby();
        }

        /// <summary>Nach einer Aenderung bleiben die Nummern der Computergegner lueckenlos (Bot 1, Bot 2 ...).</summary>
        private void RenumberBots()
        {
            int n = 0;
            foreach (var e in Entries)
                if (e.Kind == EntryKind.Bot) e.Name = "Bot " + (++n);
        }

        /// <summary>Standardnamen ohne Luecken: weitere Spieler am PC heissen "Spieler 2", "Spieler 3" ..., Bots "Bot 1" ...</summary>
        private void RenumberDefaults()
        {
            RenumberBots();

            int n = 1;
            foreach (var e in Entries)
                if (e.Kind == EntryKind.Local && e != Entries[0]) e.Name = "Spieler " + (++n);
        }

        // --- Wartelobby: Anzeige und Kamera ---

        public void EnterLobby()
        {
            ShowLobby();
            if (Role == NetRole.Host) Net.BroadcastToLobby();
        }

        /// <summary>Mitspieler: der Host hat uns zurueck in die Wartelobby geholt.</summary>
        public void EnterLobbyClient()
        {
            ShowLobby();
        }

        private void ShowLobby()
        {
            SetPaused(false);
            HidePodium();
            ClearPlayers();
            ClearPackages();

            foreach (var cart in _carts) cart.gameObject.SetActive(false);

            if (_lobbyCamera != null) _lobbyCamera.gameObject.SetActive(true);

            State = RoundState.Lobby;
        }

        private void OrbitLobbyCamera()
        {
            if (_lobbyCamera == null || _lobbyFocus == null) return;

            _lobbyAngle += Time.unscaledDeltaTime * 7f;
            float rad = _lobbyAngle * Mathf.Deg2Rad;
            Vector3 focus = _lobbyFocus.position;
            // In der Arena bleiben (zwischen den Regalbloecken, die hier 10 m hoch sind).
            _lobbyCamera.transform.position = focus + new Vector3(Mathf.Cos(rad) * 12f, 8.5f, Mathf.Sin(rad) * 28f);
            _lobbyCamera.transform.LookAt(focus + Vector3.up * 2.5f);
        }

        // --- Online: Host und Mitspieler ---

        /// <summary>Spiel im Netzwerk eroeffnen. Danach koennen sich Mitspieler per Code oder IP verbinden.</summary>
        public bool StartHosting(string name)
        {
            bool ok = Net.StartHost(name);
            if (!ok) return false;

            // Online sitzt an jedem PC genau ein Mensch: weitere Spieler am selben PC fallen weg.
            for (int i = Entries.Count - 1; i > 0; i--)
                if (Entries[i].Kind == EntryKind.Local) Entries.RemoveAt(i);

            Main.Name = Net.MyName;
            ShowLobby();
            return true;
        }

        public void JoinGame(string address, string name)
        {
            Net.Join(address, name);
            ShowLobby();
        }

        /// <summary>Online beenden (Host oder Mitspieler) und zurueck in die normale Lobby.</summary>
        public void LeaveOnline()
        {
            Net.Stop();

            for (int i = Entries.Count - 1; i > 0; i--)
                if (Entries[i].Kind == EntryKind.Remote) Entries.RemoveAt(i);

            ShowLobby();
        }

        public void OnDisconnectedFromHost()
        {
            ShowLobby();
        }

        /// <summary>Host: ein Mitspieler hat sich gemeldet. Gibt die zugeteilte Farbe zurueck (-1 = kein Platz).</summary>
        public int OnClientJoined(int clientId, string name, int wantedColor)
        {
            if (State != RoundState.Lobby) return -1;

            if (Entries.Count >= MaxParticipants)
            {
                // Platz machen: ein Computergegner weicht.
                int bot = -1;
                for (int i = Entries.Count - 1; i > 0; i--)
                    if (Entries[i].Kind == EntryKind.Bot) { bot = i; break; }

                if (bot < 0) return -1;
                Entries.RemoveAt(bot);
            }

            int color = wantedColor >= 0 && wantedColor < WarehouseColors.PlayerColorCount && IsColorFree(wantedColor)
                ? wantedColor
                : FirstFreeColor();

            Entries.Insert(InsertIndex(EntryKind.Remote), new LobbyEntry
            {
                Kind = EntryKind.Remote,
                Name = name,
                Color = color,
                ClientId = clientId
            });

            RenumberBots();
            return color;
        }

        public void OnClientProfile(int clientId, int color)
        {
            var entry = Entries.Find(e => e.Kind == EntryKind.Remote && e.ClientId == clientId);
            if (entry == null || color < 0 || color >= WarehouseColors.PlayerColorCount) return;
            if (IsColorFree(color, entry)) entry.Color = color;
        }

        public void OnWelcome(int color)
        {
            // Mitspieler: der Host hat uns eine Farbe zugeteilt.
            if (Entries.Count > 0) Entries[0].Color = color;
        }

        public void OnClientLeft(int clientId, string clientName)
        {
            if (State == RoundState.Lobby)
            {
                Entries.RemoveAll(e => e.Kind == EntryKind.Remote && e.ClientId == clientId);
                return;
            }

            // Mitten in der Runde: Ein Computergegner uebernimmt den Wagen, sein Punktestand bleibt.
            var player = Players.Find(p => p.ClientId == clientId && p.IsRemote && !p.IsBot);
            if (player != null) ConvertToBot(player);
        }

        private void ConvertToBot(PlayerData player)
        {
            if (player.Proxy != null)
            {
                player.Proxy.End();
                player.Proxy = null;
            }

            player.IsRemote = false;
            player.IsBot = true;
            player.ClientId = 255;
            player.Name += " (Bot)";

            player.Cart.Impact += player.ImpactHandler;

            var driver = player.Cart.GetComponent<BotDriver>();
            if (driver == null) driver = player.Cart.gameObject.AddComponent<BotDriver>();
            driver.Begin(this, player);

            ApplyInputBlock();
        }

        public void OnRemoteCartState(int clientId, Vector3 position, Quaternion rotation, Vector3 velocity, float steer, bool grounded)
        {
            var player = Players.Find(p => p.ClientId == clientId && p.IsRemote && !p.IsBot);
            if (player != null && player.Proxy != null)
                player.Proxy.SetTarget(position, rotation, velocity, steer, grounded);
        }

        public void OnRemoteImpact(int clientId, float strength)
        {
            var player = Players.Find(p => p.ClientId == clientId && p.IsRemote && !p.IsBot);
            if (player != null) OnImpact(player, strength);
        }

        /// <summary>Mitspieler: eine Meldung (und ein Klang) vom Host fuer den eigenen Spieler.</summary>
        public void OnNetEvent(string text, Color color, float seconds, Sfx sfx)
        {
            var local = LocalPlayer;
            if (local != null && !string.IsNullOrEmpty(text)) local.SetMessage(text, color, seconds);

            // "+1 Paket geliefert!" -> "+1" schwebt ueber dem Wagen.
            if (local != null && sfx == Sfx.Delivered && !string.IsNullOrEmpty(text) && text[0] == '+')
                AddPopup(local, text.Split(' ')[0], color);

            PlaySfx(sfx);
        }

        private static void PlaySfx(Sfx sfx)
        {
            switch (sfx)
            {
                case Sfx.Pickup: GameAudio.PlayPickup(); break;
                case Sfx.Delivered: GameAudio.PlayDelivered(); break;
                case Sfx.Wrong: GameAudio.PlayWrong(); break;
            }
        }

        /// <summary>Meldung und Klang fuer einen Spieler: lokal direkt, im Netz per Nachricht an den Mitspieler.</summary>
        private void Notify(PlayerData player, string text, Color color, float seconds, Sfx sfx)
        {
            if (player.IsRemote)
            {
                if (!player.IsBot && Net != null) Net.SendEvent(player.ClientId, text, color, seconds, sfx);
                return;
            }

            if (!string.IsNullOrEmpty(text)) player.SetMessage(text, color, seconds);
            if (!player.IsBot) PlaySfx(sfx);
        }

        private void AddPopup(PlayerData player, string text, Color color)
        {
            if (player.IsRemote || player.IsBot || player.Cart == null) return;

            Popups.Add(new Popup
            {
                Position = player.Cart.transform.position + Vector3.up * 1.9f,
                Text = text,
                Color = color,
                Start = Time.unscaledTime,
                Cart = player.Index
            });
        }

        // --- Runde beginnen ---

        /// <summary>Startet eine Runde (offline oder als Host) mit allen Eintraegen der Lobby.</summary>
        public void BeginRound()
        {
            if (Role == NetRole.Client) return;

            RenumberBots();

            var list = new List<Participant>();
            int cart = 0;

            foreach (var entry in Entries)
            {
                if (cart >= CartCount) break;

                var participant = new Participant
                {
                    Cart = cart++,
                    Name = entry.Name,
                    Color = entry.Color,
                    ClientId = entry.ClientId
                };

                switch (entry.Kind)
                {
                    case EntryKind.Local:
                        participant.Kind = PlayerKind.Local;
                        participant.Slot = entry == Main && Role != NetRole.Offline ? OnlineLocalSlot() : entry.Slot;
                        participant.ClientId = Role == NetRole.Host && entry == Main ? 0 : 255;
                        break;

                    case EntryKind.Remote:
                        participant.Kind = PlayerKind.Remote;
                        break;

                    default:
                        participant.Kind = PlayerKind.Bot;
                        participant.ClientId = 255;
                        break;
                }

                list.Add(participant);
            }

            BuildRound(list, DurationSeconds);

            _elapsed = 0f;
            for (int i = 0; i < _nextExpress.Length; i++) _nextExpress[i] = Random.Range(18f, 32f);

            // Jeder bekommt seine eigenen Pakete.
            foreach (var player in Players)
                for (int i = 0; i < _packagesPerPlayer; i++) TrySpawnPackage(player.Index, false);

            if (Role == NetRole.Host)
            {
                var info = new StartInfo { Duration = DurationSeconds };
                foreach (var p in list)
                    info.Participants.Add(new ParticipantInfo { Cart = p.Cart, IsBot = p.Kind == PlayerKind.Bot, Name = p.Name, Color = p.Color, ClientId = p.ClientId });
                Net.BroadcastStart(info);
            }
        }

        /// <summary>Mitspieler: Der Host hat die Runde gestartet.</summary>
        public void BeginRoundClient(StartInfo info)
        {
            if (Role != NetRole.Client) return;

            var list = new List<Participant>();
            foreach (var pi in info.Participants)
            {
                bool mine = !pi.IsBot && pi.ClientId == Net.MyId;
                list.Add(new Participant
                {
                    Cart = pi.Cart,
                    Kind = mine ? PlayerKind.Local : pi.IsBot ? PlayerKind.Bot : PlayerKind.Remote,
                    Name = pi.Name,
                    Color = pi.Color,
                    ClientId = pi.ClientId,
                    Slot = mine ? OnlineLocalSlot() : null
                });
            }

            BuildRound(list, info.Duration);
        }

        private PlayerSlot OnlineLocalSlot()
        {
            var slots = PlayerSlot.Detect(MaxParticipants);

            if (OnlineUseGamepad)
                foreach (var slot in slots)
                    if (slot.Kind == SlotKind.Gamepad) return slot;

            return slots.Count > 0 ? slots[0] : new PlayerSlot { Kind = SlotKind.KeyboardWasd };
        }

        /// <summary>Baut die Teilnehmer auf: Wagen aktivieren, Eingabe, Kamera, Farbe, Bots und ferngesteuerte Wagen.</summary>
        private void BuildRound(List<Participant> list, float duration)
        {
            SetPaused(false);
            HidePodium();
            ClearPlayers();
            ClearPackages();

            if (_lobbyCamera != null) _lobbyCamera.gameObject.SetActive(false);

            int locals = 0;
            foreach (var p in list) if (p.Kind == PlayerKind.Local) locals++;
            HumanCount = locals;
            int localIndex = 0;

            for (int i = 0; i < _carts.Length; i++)
            {
                var cart = _carts[i];
                Participant part = list.Find(x => x.Cart == i);
                if (part == null)
                {
                    cart.gameObject.SetActive(false);
                    continue;
                }

                bool local = part.Kind == PlayerKind.Local;
                // Wagen, die vom Netzwerk bewegt werden: auf dem Host die Mitspieler, bei den Mitspielern alle fremden.
                bool proxy = !local && (Role == NetRole.Client || part.Kind == PlayerKind.Remote);
                bool botHere = part.Kind == PlayerKind.Bot && Role != NetRole.Client;

                var player = new PlayerData
                {
                    Index = i,
                    Name = part.Name,
                    ColorIndex = Mathf.Clamp(part.Color, 0, WarehouseColors.PlayerColorCount - 1),
                    IsBot = part.Kind == PlayerKind.Bot,
                    IsRemote = proxy,
                    ClientId = part.ClientId,
                    Slot = part.Slot,
                    Cart = cart
                };

                // Reste einer frueheren Runde (Podest, ferngesteuert) zuruecksetzen.
                cart.RemoteControlled = false;
                var body = cart.GetComponent<Rigidbody>();
                body.isKinematic = false;

                Transform start = _startPoints[i];
                cart.transform.SetPositionAndRotation(start.position, start.rotation);

                if (local)
                    cart.ConfigureInput(part.Slot.Group, part.Slot.Pad, part.Slot.Devices);
                else
                    // Eine Tastengruppe ohne Tasten: Fremde Wagen und Bots hoeren auf keine Taste und keinen Controller.
                    cart.ConfigureInput("Bot", null, new InputDevice[0]);

                cart.InputBlocked = true;
                cart.gameObject.SetActive(true);

                player.Body = body;
                player.Body.linearVelocity = Vector3.zero;
                player.Body.angularVelocity = Vector3.zero;
                player.Body.position = start.position;
                player.Body.rotation = start.rotation;

                var camera = cart.GetComponentInChildren<Camera>(true);
                var listener = cart.GetComponentInChildren<AudioListener>(true);

                if (local)
                {
                    player.Camera = camera;
                    player.Viewport = ViewportFor(localIndex, locals);
                    camera.rect = player.Viewport;
                    camera.enabled = true;

                    // Nur ein Zuhoerer in der Szene, sonst meckert Unity.
                    if (listener != null) listener.enabled = localIndex == 0;
                    localIndex++;
                }
                else
                {
                    // Fremde Wagen und Bots haben kein eigenes Bild.
                    if (camera != null) camera.enabled = false;
                    if (listener != null) listener.enabled = false;
                }

                player.CarryPoint = EnsureCarryPoint(cart);
                ApplyLook(cart, player.ColorIndex);
                Transform flag = EnsureFlag(cart.transform, player.Color);

                // Ebenen: Die eigene Fahne bleibt fuer die eigene Kamera unsichtbar (sie verdeckt sonst die Figur);
                // der Richtungspfeil am Boden ist nur fuer seinen Besitzer sichtbar.
                SetLayerRecursive(flag.gameObject, FirstFlagLayer + i);

                if (local)
                {
                    player.Arrow = CreateArrow(cart, FirstArrowLayer + i);

                    int hidden = 1 << (FirstFlagLayer + i);
                    for (int other = 0; other < MaxParticipants; other++)
                        if (other != i) hidden |= 1 << (FirstArrowLayer + other);

                    player.Camera.cullingMask = ~hidden;
                }

                // Aufprall und "Zuruecksetzen" nur fuer Wagen, die hier wirklich gefahren werden.
                var captured = player;
                player.ImpactHandler = strength => OnLocalImpact(captured, strength);
                player.ResetHandler = () => ResetUpright(captured);
                if (!proxy)
                {
                    cart.Impact += player.ImpactHandler;
                    if (local) cart.RestartRequested += player.ResetHandler;
                }

                var driver = cart.GetComponent<BotDriver>();
                var netProxy = cart.GetComponent<NetCartProxy>();

                if (proxy)
                {
                    if (netProxy == null) netProxy = cart.gameObject.AddComponent<NetCartProxy>();
                    netProxy.Begin(cart);
                    player.Proxy = netProxy;
                    if (driver != null) driver.End();
                }
                else if (botHere)
                {
                    if (netProxy != null) netProxy.End();
                    if (driver == null) driver = cart.gameObject.AddComponent<BotDriver>();
                    driver.Begin(this, player);
                }
                else
                {
                    if (netProxy != null) netProxy.End();
                    if (driver != null) driver.End();
                }

                Players.Add(player);
                _byCart[cart] = player;
            }

            TimeLeft = duration;
            Countdown = _countdownSeconds;
            State = RoundState.Countdown;
        }

        private static Rect ViewportFor(int index, int count)
        {
            if (count <= 1) return new Rect(0f, 0f, 1f, 1f);

            // Zwei Spieler nebeneinander: zwei hohe Bilder haben ein vernuenftiges Seitenverhaeltnis,
            // zwei flache Streifen waeren stark verzerrt.
            if (count == 2) return new Rect(index * 0.5f, 0f, 0.5f, 1f);

            float x = (index % 2) * 0.5f;
            float y = index < 2 ? 0.5f : 0f;
            return new Rect(x, y, 0.5f, 0.5f);
        }

        /// <summary>Mitte des Korbbodens. Haengt am Neige-Punkt des Wagens, damit Pakete die Kurvenlage mitmachen.</summary>
        private static Transform EnsureCarryPoint(CartController cart)
        {
            var existing = cart.GetComponentsInChildren<Transform>(true);
            foreach (var t in existing)
                if (t.name == "CarryPoint") return t;

            var lean = cart.GetComponent<CartLean>();
            Transform parent = lean != null && lean.Pivot != null ? lean.Pivot : cart.transform;

            var point = new GameObject("CarryPoint").transform;
            point.SetParent(parent, false);
            // Mitte des Korbbodens (relativ zum Boden: Korbboden bei -0.08, Wagenursprung liegt 0.45 ueber dem Boden).
            point.localPosition = new Vector3(0f, 0.45f + 0.10f, 0.02f);
            return point;
        }

        /// <summary>Figur und Handgriff in der Spielerfarbe.</summary>
        private void ApplyLook(CartController cart, int colorIndex)
        {
            var figure = cart.GetComponentInChildren<CartPlayer>(true);

            if (figure != null && _playerSkins != null && colorIndex < _playerSkins.Length && _playerSkins[colorIndex] != null)
            {
                foreach (var renderer in figure.GetComponentsInChildren<Renderer>(true))
                {
                    var materials = renderer.sharedMaterials;
                    for (int m = 0; m < materials.Length; m++) materials[m] = _playerSkins[colorIndex];
                    renderer.sharedMaterials = materials;
                }
            }

            if (_gripMaterial == null) return;

            foreach (var t in cart.GetComponentsInChildren<Transform>(true))
            {
                if (t.name != "HandleGrip") continue;

                var renderer = t.GetComponent<Renderer>();
                if (renderer != null) renderer.sharedMaterial = GripMaterial(colorIndex);
            }
        }

        private Material GripMaterial(int colorIndex)
        {
            if (!_gripMaterials.TryGetValue(colorIndex, out Material material))
            {
                material = new Material(_gripMaterial);
                material.SetColor("_BaseColor", WarehouseColors.PlayerColors[colorIndex]);
                _gripMaterials[colorIndex] = material;
            }

            return material;
        }

        private GroundArrow CreateArrow(CartController cart, int layer)
        {
            if (_groundArrowPrefab == null) return null;

            var arrow = Instantiate(_groundArrowPrefab);
            arrow.Init(cart.transform, layer);
            return arrow;
        }

        /// <summary>Farbige Fahne am Heck - so erkennt man die anderen Wagen schon von weitem.</summary>
        private Transform EnsureFlag(Transform cart, Color color)
        {
            var flag = cart.Find("PlayerFlag");
            if (flag == null)
            {
                flag = new GameObject("PlayerFlag").transform;
                flag.SetParent(cart, false);
                flag.localPosition = new Vector3(0f, -0.45f, -1.55f);

                MakePart(PrimitiveType.Cube, "Pole", flag, new Vector3(0f, 1.1f, 0f), new Vector3(0.05f, 2.2f, 0.05f));
                MakePart(PrimitiveType.Cube, "Cloth", flag, new Vector3(0f, 2.0f, 0f), new Vector3(0.75f, 0.45f, 0.03f));
            }

            foreach (var renderer in flag.GetComponentsInChildren<Renderer>())
            {
                var material = new Material(_flagMaterial);
                material.SetColor("_BaseColor", color);
                material.EnableKeyword("_EMISSION");
                material.SetColor("_EmissionColor", color * 0.9f);
                renderer.sharedMaterial = material;
            }

            return flag;
        }

        private static void SetLayerRecursive(GameObject root, int layer)
        {
            root.layer = layer;
            foreach (Transform child in root.transform)
                SetLayerRecursive(child.gameObject, layer);
        }

        private static void MakePart(PrimitiveType type, string name, Transform parent, Vector3 position, Vector3 scale)
        {
            var go = GameObject.CreatePrimitive(type);
            go.name = name;
            Destroy(go.GetComponent<Collider>());
            go.transform.SetParent(parent, false);
            go.transform.localPosition = position;
            go.transform.localScale = scale;
        }

        private void ClearPlayers()
        {
            foreach (var player in Players)
            {
                if (player.Arrow != null) Destroy(player.Arrow.gameObject);
                if (player.Cart == null) continue;

                player.Cart.Impact -= player.ImpactHandler;
                player.Cart.RestartRequested -= player.ResetHandler;
                player.Cart.InputBlocked = true;

                var driver = player.Cart.GetComponent<BotDriver>();
                if (driver != null) driver.End();

                var proxy = player.Cart.GetComponent<NetCartProxy>();
                if (proxy != null) proxy.End();
            }

            Players.Clear();
            _byCart.Clear();
            Popups.Clear();
        }

        private void ClearPackages()
        {
            var all = new List<WarehousePackage>(WarehousePackage.All);
            foreach (var package in all)
                if (package != null) Destroy(package.gameObject);

            _netPackages.Clear();
        }

        // --- Takt ---

        private void Update()
        {
            float dt = Time.deltaTime;

            Popups.RemoveAll(p => Time.unscaledTime - p.Start > 1.5f);

            if (State == RoundState.Lobby)
            {
                OrbitLobbyCamera();
                return;
            }

            // Countdown: bei jeder neuen Zahl ein Tick, hoeher werdend (auch bei den Mitspielern).
            if (State == RoundState.Countdown)
            {
                int number = Mathf.CeilToInt(Countdown);
                if (number != _lastCountdownNumber)
                {
                    _lastCountdownNumber = number;
                    if (number > 0) GameAudio.PlayTick(0.9f + (_countdownSeconds - number) * 0.18f);
                }
            }
            else
            {
                _lastCountdownNumber = -1;
            }

            // Rundenende: nach einem Moment zum Siegerpodest wechseln (bei allen, auch bei den Mitspielern).
            if (State == RoundState.Finished && !PodiumActive && Time.unscaledTime - FinishedAt > _podiumDelay)
                ShowPodium();

            if (PodiumActive) UpdatePodium();

            UpdateGroundArrows();

            // Mitspieler rechnen nichts selbst aus: Zustand, Zeit und Pakete kommen vom Host.
            if (Role == NetRole.Client) return;

            switch (State)
            {
                case RoundState.Countdown:
                    Countdown -= dt;
                    if (Countdown <= 0f) StartPlaying();
                    break;

                case RoundState.Playing:
                    _elapsed += dt;
                    TimeLeft -= dt;
                    ManagePackages(dt);
                    ManageExpress();
                    if (TimeLeft <= 0f) EndRound();
                    break;
            }
        }

        private void StartPlaying()
        {
            State = RoundState.Playing;
            ApplyInputBlock();
        }

        private void EndRound()
        {
            TimeLeft = 0f;
            State = RoundState.Finished;
            FinishedAt = Time.unscaledTime;

            ApplyInputBlock();

            foreach (var player in Players)
                if (player.IsBot && !player.IsRemote) player.Cart.DebugInputOverride = Vector2.zero;
        }

        /// <summary>Gesperrt sind Wagen ausserhalb der laufenden Runde; der eigene Wagen auch waehrend der Pause im Netz.</summary>
        private void ApplyInputBlock()
        {
            bool playing = State == RoundState.Playing;

            foreach (var player in Players)
            {
                if (player.IsRemote) continue;
                player.Cart.InputBlocked = player.IsBot ? !playing : (!playing || IsPaused);
            }
        }

        // --- Richtungspfeile am Boden ---

        private void UpdateGroundArrows()
        {
            foreach (var player in Players)
            {
                if (player.Arrow == null) continue;

                if (State != RoundState.Playing || PodiumActive || player.Cart == null)
                {
                    player.Arrow.Hide();
                    continue;
                }

                if (player.Carrying != null)
                {
                    var station = DeliveryStation.Find(player.Carrying.Number);
                    if (station != null) player.Arrow.Show(station.transform.position, WarehouseColors.ForNumber(player.Carrying.Number));
                    else player.Arrow.Hide();
                    continue;
                }

                WarehousePackage target = NearestOwnPackage(player);
                if (target != null)
                    player.Arrow.Show(target.transform.position, target.IsExpress ? WarehouseColors.Gold : player.Color);
                else
                    player.Arrow.Hide();
            }
        }

        /// <summary>Das naechste freie Paket dieses Spielers (Express lockt aus doppelter Entfernung).</summary>
        public WarehousePackage NearestOwnPackage(PlayerData player)
        {
            WarehousePackage best = null;
            float bestScore = float.MaxValue;
            Vector3 from = player.Cart.transform.position;

            foreach (var package in WarehousePackage.All)
            {
                if (!package.IsFree || package.Owner != player.Index) continue;

                float score = (package.transform.position - from).sqrMagnitude * (package.IsExpress ? 0.25f : 1f);
                if (score < bestScore) { bestScore = score; best = package; }
            }

            return best;
        }

        // --- Pakete (nur Host / offline) ---

        private int FreeCountFor(int owner, bool express)
        {
            int n = 0;
            foreach (var package in WarehousePackage.All)
                if (package.IsFree && package.Owner == owner && package.IsExpress == express) n++;
            return n;
        }

        private void ManagePackages(float dt)
        {
            _spawnTimer -= dt;
            if (_spawnTimer > 0f) return;
            _spawnTimer = 0.25f;

            // Jedem Spieler liegen immer genug eigene Pakete bereit.
            foreach (var player in Players)
            {
                if (FreeCountFor(player.Index, false) + (player.Carrying != null && !player.Carrying.IsExpress ? 0 : 0) < _packagesPerPlayer)
                {
                    TrySpawnPackage(player.Index, false);
                    return;
                }
            }
        }

        /// <summary>Alle paar Dutzend Sekunden bekommt jeder ein Express-Paket, das dreifach zaehlt - aber wieder verschwindet.</summary>
        private void ManageExpress()
        {
            foreach (var package in new List<WarehousePackage>(WarehousePackage.All))
            {
                if (package.IsExpress && package.IsFree && Time.time - package.SpawnedAt > _expressLifetime)
                    Destroy(package.gameObject);
            }

            foreach (var player in Players)
            {
                if (_elapsed < _nextExpress[player.Index]) continue;
                if (HasExpress(player.Index)) continue;

                if (TrySpawnPackage(player.Index, true))
                {
                    _nextExpress[player.Index] = _elapsed + Random.Range(35f, 55f);
                    Notify(player, "EXPRESS-Paket aufgetaucht - zählt dreifach!", WarehouseColors.Gold, 3.5f, Sfx.None);
                }
            }
        }

        private bool HasExpress(int owner)
        {
            foreach (var package in WarehousePackage.All)
                if (package.IsExpress && package.Owner == owner) return true;
            return false;
        }

        private bool TrySpawnPackage(int owner, bool express)
        {
            if (_packageSpawns == null || _packageSpawns.Length == 0 || _packagePrefab == null) return false;

            Vector3 ownerPosition = Vector3.zero;
            foreach (var p in Players) if (p.Index == owner) ownerPosition = p.Cart.transform.position;

            for (int attempt = 0; attempt < 30; attempt++)
            {
                Transform point = _packageSpawns[Random.Range(0, _packageSpawns.Length)];
                if (!SpawnPointFree(point.position)) continue;

                // Erst Paketplaetze in angenehmer Reichweite (10-70 m), spaeter egal.
                float distance = Vector3.Distance(ownerPosition, point.position);
                if (attempt < 18 && (distance < 10f || distance > 70f)) continue;

                int number = PickNumber(owner);
                var package = Instantiate(_packagePrefab, point.position, Quaternion.Euler(0f, Random.Range(0f, 360f), 0f));

                int color = 0;
                foreach (var p in Players) if (p.Index == owner) color = p.ColorIndex;

                if (express)
                    package.Init(number, _expressMaterials[number - 1], _expressBeamMaterial, 3, owner, _plateMaterials[color]);
                else
                    package.Init(number, _packageMaterials[number - 1], _ownerBeamMaterials[color], 1, owner, _plateMaterials[color]);

                package.NetId = _nextPackageId++;
                return true;
            }

            return false;
        }

        private bool SpawnPointFree(Vector3 position)
        {
            foreach (var package in WarehousePackage.All)
            {
                if (!package.IsFree) continue;
                if ((package.transform.position - position).sqrMagnitude < 9f) return false;
            }

            // Nicht direkt vor der Nase eines Spielers auftauchen lassen.
            foreach (var player in Players)
            {
                if ((player.Cart.transform.position - position).sqrMagnitude < 36f) return false;
            }

            return true;
        }

        /// <summary>Die Zahl, die dieser Spieler gerade am seltensten hat - so kommen alle Stationen dran.</summary>
        private static int PickNumber(int owner)
        {
            var counts = new int[WarehouseColors.StationCount];
            foreach (var package in WarehousePackage.All)
                if (package.Owner == owner) counts[package.Number - 1]++;

            int min = int.MaxValue;
            foreach (int c in counts) min = Mathf.Min(min, c);

            var candidates = new List<int>();
            for (int i = 0; i < counts.Length; i++)
                if (counts[i] == min) candidates.Add(i + 1);

            return candidates[Random.Range(0, candidates.Count)];
        }

        public void TryPickup(CartController cart, WarehousePackage package)
        {
            if (Role == NetRole.Client) return;
            if (State != RoundState.Playing) return;
            if (!_byCart.TryGetValue(cart, out PlayerData player)) return;
            if (package.Owner != player.Index) return;            // fremde Pakete bleiben liegen
            if (player.Carrying != null || Time.time < player.PickupBlockedUntil) return;

            player.Carrying = package;
            package.SetCarried(player.CarryPoint);

            string text = package.IsExpress
                ? "EXPRESS-Paket " + package.Number + " - bring es zu Station " + package.Number
                : "Paket " + package.Number + " - bring es zu Station " + package.Number;
            Notify(player, text, package.IsExpress ? WarehouseColors.Gold : WarehouseColors.ForNumber(package.Number), 2.2f, Sfx.Pickup);
        }

        public void TryDeliver(CartController cart, DeliveryStation station)
        {
            if (Role == NetRole.Client) return;
            if (State != RoundState.Playing) return;
            if (!_byCart.TryGetValue(cart, out PlayerData player)) return;
            if (player.Carrying == null) return;

            if (player.Carrying.Number == station.Number)
            {
                int points = player.Carrying.Points;
                Destroy(player.Carrying.gameObject);
                player.Carrying = null;
                player.Delivered++;
                player.Streak++;
                player.LastDeliveryTime = _elapsed;

                // Jede dritte Lieferung in Folge (ohne Paket zu verlieren) gibt einen Punkt extra.
                bool bonus = player.Streak % 3 == 0;
                int total = points + (bonus ? 1 : 0);
                player.Points += total;

                station.Pulse();

                string text = (points > 1 ? "+" + total + " Express geliefert!" : "+" + total + " Paket geliefert!")
                              + (bonus ? "  Serie x" + player.Streak + ": +1 Bonus!" : "");
                Notify(player, text, new Color(0.55f, 1f, 0.55f), 2.4f, Sfx.Delivered);
                AddPopup(player, "+" + total, bonus ? WarehouseColors.Gold : new Color(0.55f, 1f, 0.55f));
            }
            else if (Time.unscaledTime >= player.NextWrongMessage)
            {
                player.NextWrongMessage = Time.unscaledTime + 1.5f;
                Notify(player, "Falsche Station! Dein Paket gehört zur " + player.Carrying.Number,
                    new Color(1f, 0.45f, 0.4f), 2.2f, Sfx.Wrong);
            }
        }

        /// <summary>Aufprall eines Wagens, den dieser PC faehrt: Mitspieler melden ihn dem Host.</summary>
        private void OnLocalImpact(PlayerData player, float strength)
        {
            if (Role == NetRole.Client)
            {
                if (Net != null) Net.SendImpact(strength);
                return;
            }

            OnImpact(player, strength);
        }

        private void OnImpact(PlayerData player, float strength)
        {
            if (Role == NetRole.Client) return;
            if (State != RoundState.Playing || player.Carrying == null) return;
            if (strength < _dropImpactSpeed) return;

            DropPackage(player);
        }

        private void DropPackage(PlayerData player)
        {
            var package = player.Carrying;
            if (package == null) return;

            Vector3 from = player.Cart.transform.position + Vector3.up * 1.5f;
            Vector3 position = player.Cart.transform.position - Vector3.up * 0.4f;
            if (Physics.Raycast(from, Vector3.down, out RaycastHit hit, 6f, ~0, QueryTriggerInteraction.Ignore))
                position = hit.point;

            player.Carrying = null;
            player.Streak = 0;
            // Der Fahrer kann das Paket erst nach einem Moment wieder aufheben, sonst klebt es sofort wieder fest.
            player.PickupBlockedUntil = Time.time + 1.5f;
            package.SetDropped(position);

            Notify(player, "Paket verloren!", new Color(1f, 0.45f, 0.4f), 2.2f, Sfx.Wrong);
        }

        /// <summary>Taste "Zuruecksetzen": den Wagen aufrichten und ein Stueck anheben (falls er feststeckt).</summary>
        private void ResetUpright(PlayerData player)
        {
            if (State != RoundState.Playing) return;

            var body = player.Body;
            body.linearVelocity = Vector3.zero;
            body.angularVelocity = Vector3.zero;
            body.rotation = Quaternion.Euler(0f, body.rotation.eulerAngles.y, 0f);
            body.position += Vector3.up * 0.5f;
        }

        // --- Mitspieler: Zustand vom Host uebernehmen ---

        public void ApplySnapshot(Snapshot snapshot)
        {
            // Erst nach der Start-Nachricht (dann gibt es Spieler); davor ist der Zustand egal.
            if (Role != NetRole.Client || Players.Count == 0) return;

            RoundState previous = State;
            State = snapshot.State;
            TimeLeft = snapshot.TimeLeft;
            Countdown = snapshot.Countdown;

            if (State == RoundState.Finished && previous != RoundState.Finished) FinishedAt = Time.unscaledTime;
            if (State != previous) ApplyInputBlock();

            foreach (var cs in snapshot.Carts)
            {
                var player = Players.Find(p => p.Index == cs.Cart);
                if (player == null) continue;

                player.Points = cs.Points;
                player.Delivered = cs.Delivered;
                player.LastDeliveryTime = cs.LastDelivery;
                player.CarryingId = cs.CarryingId;

                // Auf dem Podest stehen die Wagen still: keine Bewegung mehr uebernehmen.
                if (player.Proxy != null && !PodiumActive)
                    player.Proxy.SetTarget(cs.Position, cs.Rotation, cs.Velocity, cs.Steer, cs.Grounded);
            }

            SyncPackages(snapshot.Packages);
        }

        private void SyncPackages(List<PackageSnap> list)
        {
            if (_packagePrefab == null) return;

            var seen = new HashSet<int>();

            foreach (var snap in list)
            {
                seen.Add(snap.Id);

                if (!_netPackages.TryGetValue(snap.Id, out WarehousePackage package) || package == null)
                {
                    package = Instantiate(_packagePrefab, snap.Position, Quaternion.identity);

                    bool express = snap.Points > 1;
                    int index = Mathf.Clamp(snap.Number, 1, WarehouseColors.StationCount) - 1;
                    int color = 0;
                    foreach (var p in Players) if (p.Index == snap.Owner) color = p.ColorIndex;

                    package.Init(snap.Number,
                        express ? _expressMaterials[index] : _packageMaterials[index],
                        express ? _expressBeamMaterial : _ownerBeamMaterials[color],
                        snap.Points, snap.Owner, _plateMaterials[color]);
                    package.NetId = snap.Id;
                    _netPackages[snap.Id] = package;
                }

                PlayerData carrier = Players.Find(p => p.CarryingId == snap.Id);
                if (carrier != null)
                {
                    if (package.IsFree) package.SetCarried(carrier.CarryPoint);
                    carrier.Carrying = package;
                }
                else if (!package.IsFree)
                {
                    package.SetDropped(snap.Position);
                }
                else
                {
                    package.transform.position = snap.Position;
                }
            }

            foreach (var player in Players)
                if (player.CarryingId < 0) player.Carrying = null;

            var gone = new List<int>();
            foreach (var pair in _netPackages)
                if (!seen.Contains(pair.Key)) gone.Add(pair.Key);

            foreach (int id in gone)
            {
                if (_netPackages[id] != null) Destroy(_netPackages[id].gameObject);
                _netPackages.Remove(id);
            }
        }

        // --- Siegerpodest ---

        private void ShowPodium()
        {
            if (PodiumActive || _podiumCamera == null || _podiumSlots == null || _podiumSlots.Length == 0) return;

            PodiumActive = true;
            _podiumTime = 0f;
            GameAudio.PlayFanfare();

            var ranking = Ranking();
            for (int rank = 0; rank < ranking.Count; rank++)
            {
                var player = ranking[rank];
                Transform slot = _podiumSlots[Mathf.Min(rank, _podiumSlots.Length - 1)];
                player.PodiumRank = rank;

                var driver = player.Cart.GetComponent<BotDriver>();
                if (driver != null) driver.End();
                if (player.Proxy != null) player.Proxy.enabled = false;

                // Der Wagen steht still auf seiner Stufe: keine Physik, keine Eingabe.
                player.Cart.RemoteControlled = true;
                player.Cart.InputBlocked = true;
                player.Body.isKinematic = true;

                Vector3 position = slot.position + Vector3.up * 0.49f;
                player.PodiumBase = position;
                player.Body.position = position;
                player.Body.rotation = slot.rotation;
                player.Cart.transform.SetPositionAndRotation(position, slot.rotation);
                player.Cart.SetRemoteMotion(Vector3.zero, 0f, true);

                if (player.Camera != null) player.Camera.enabled = false;
                if (player.Arrow != null) player.Arrow.Hide();
            }

            _podiumCamera.gameObject.SetActive(true);
        }

        private void UpdatePodium()
        {
            _podiumTime += Time.unscaledDeltaTime;

            // Kamera schwenkt langsam vor dem Podest hin und her.
            if (_podiumCamera != null && _podiumFocus != null)
            {
                float angle = Mathf.Sin(_podiumTime * 0.35f) * 34f;
                Vector3 focus = _podiumFocus.position + Vector3.up * 1.5f;
                _podiumCamera.transform.position = focus + Quaternion.Euler(0f, angle, 0f) * new Vector3(0f, 1.6f, -11.5f);
                _podiumCamera.transform.LookAt(focus + Vector3.up * 1.1f);
            }

            // Der Sieger huepft vor Freude, die anderen wippen leicht.
            foreach (var player in Players)
            {
                if (player.PodiumRank < 0) continue;

                float hop = player.PodiumRank == 0
                    ? Mathf.Abs(Mathf.Sin(_podiumTime * 3.2f)) * 0.55f
                    : player.PodiumRank < 3 ? Mathf.Abs(Mathf.Sin(_podiumTime * 1.6f + player.PodiumRank)) * 0.08f : 0f;

                Vector3 position = player.PodiumBase + Vector3.up * hop;
                player.Body.position = position;
                player.Cart.transform.position = position;
            }
        }

        private void HidePodium()
        {
            PodiumActive = false;
            if (_podiumCamera != null) _podiumCamera.gameObject.SetActive(false);
        }

        /// <summary>Wo (Bildschirm) steht der Spieler auf dem Podest? Fuer die Namensschilder.</summary>
        public bool PodiumScreenPoint(PlayerData player, out Vector2 screen)
        {
            screen = default;
            if (!PodiumActive || _podiumCamera == null || player.Cart == null) return false;

            Vector3 world = player.Cart.transform.position + Vector3.up * 2.6f;
            Vector3 point = _podiumCamera.WorldToScreenPoint(world);
            if (point.z <= 0f) return false;

            screen = new Vector2(point.x, Screen.height - point.y);
            return true;
        }

        // --- Ranking ---

        /// <summary>Platzierung: meiste Punkte, bei Gleichstand wer zuerst fertig war.</summary>
        public List<PlayerData> Ranking()
        {
            var list = new List<PlayerData>(Players);
            list.Sort((a, b) =>
            {
                if (a.Points != b.Points) return b.Points.CompareTo(a.Points);
                if (a.Points == 0) return a.Index.CompareTo(b.Index);
                return a.LastDeliveryTime.CompareTo(b.LastDeliveryTime);
            });
            return list;
        }

        // --- Pause und Szenenwechsel ---

        /// <summary>Nur fuer automatische Tests: sofort ein Express-Paket fuer den ersten Spieler erscheinen lassen.</summary>
        public bool DebugSpawnExpress() { return Players.Count > 0 && TrySpawnPackage(Players[0].Index, true); }

        /// <summary>Nur fuer automatische Tests: Restzeit setzen, um das Rundenende zu erreichen.</summary>
        public void DebugSetTimeLeft(float seconds) { TimeLeft = seconds; }

        public void SetPaused(bool paused)
        {
            IsPaused = paused;

            // Offline steht die Zeit; im Netz laeuft das Spiel weiter, nur der eigene Wagen ist gesperrt.
            Time.timeScale = paused && Role == NetRole.Offline ? 0f : 1f;
            ApplyInputBlock();
        }

        public void LoadMainMenu()
        {
            if (Net != null) Net.Stop();
            Time.timeScale = 1f;
            SceneManager.LoadScene("CityTiles");
        }
    }
}

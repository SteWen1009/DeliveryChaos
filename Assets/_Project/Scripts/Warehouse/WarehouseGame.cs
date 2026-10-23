using System.Collections.Generic;
using DeliveryChaos.Cart;
using DeliveryChaos.Core;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.SceneManagement;

namespace DeliveryChaos.Warehouse
{
    public enum RoundState { Lobby, Countdown, Playing, Finished }

    /// <summary>Alles, was zu einem Mitspieler (Mensch am eigenen PC, Mensch im Netz oder Computer) gehoert.</summary>
    public class PlayerData
    {
        public int Index;
        public string Name;
        public Color Color;
        public bool IsBot;
        /// <summary>Dieser Wagen wird nicht hier gefahren, sondern von Netzwerkdaten bewegt.</summary>
        public bool IsRemote;
        /// <summary>0 = Host, 1..3 = Mitspieler im Netz, 255 = Computer / lokal.</summary>
        public int ClientId = 255;
        public PlayerSlot Slot;

        public CartController Cart;
        public Rigidbody Body;
        public Camera Camera;
        public Transform CarryPoint;
        public NetCartProxy Proxy;
        public Rect Viewport;

        public WarehousePackage Carrying;
        /// <summary>Mitspieler: Kennnummer des getragenen Pakets laut Host (-1 = keins).</summary>
        public int CarryingId = -1;
        /// <summary>Punkte = Summe der gelieferten Pakete (ein Express-Paket zaehlt dreifach).</summary>
        public int Points;
        public int Delivered;
        public float LastDeliveryTime;
        public float PickupBlockedUntil;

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
    /// Spielablauf der Lagerhalle: Lobby, Countdown, Runde, Ranking. Drei Rollen:
    ///  - Offline: alles lokal (bis zu vier Spieler im geteilten Bildschirm, dazu Computergegner)
    ///  - Host: fuehrt das Spiel fuer alle; Mitspieler im Netz sind ferngesteuerte Wagen
    ///  - Mitspieler (Client): faehrt nur den eigenen Wagen, alles andere kommt als Zustand vom Host
    /// Die Wagen stehen fertig, aber inaktiv in der Szene - aktiviert werden nur die der Teilnehmer.
    /// </summary>
    public class WarehouseGame : MonoBehaviour
    {
        public static WarehouseGame Instance { get; private set; }

        private const string PrefsPlayers = "DeliveryChaos.WH.Players";
        private const string PrefsBots = "DeliveryChaos.WH.Bots";
        private const string PrefsTime = "DeliveryChaos.WH.Time";

        private enum PlayerKind { Local, Remote, Bot }

        private class Participant
        {
            public int Cart;
            public PlayerKind Kind;
            public string Name;
            public int ClientId = 255;
            public PlayerSlot Slot;
        }

        [Header("Szene")]
        [SerializeField] private CartController[] _carts;
        [SerializeField] private Transform[] _startPoints;
        [SerializeField] private Transform[] _packageSpawns;
        [SerializeField] private WarehousePackage _packagePrefab;
        [SerializeField] private Material[] _packageMaterials;
        [SerializeField] private Material[] _expressMaterials;
        [SerializeField] private Material[] _beamMaterials;
        [SerializeField] private Material _expressBeamMaterial;
        [SerializeField] private Material _flagMaterial;
        [SerializeField] private Camera _lobbyCamera;
        [SerializeField] private Transform _lobbyFocus;

        [Header("Regeln")]
        [SerializeField] private float _countdownSeconds = 3f;
        [SerializeField] private float[] _durationOptions = { 120f, 180f, 300f };
        [SerializeField] private int _durationIndex = 1;
        [Tooltip("So viele Pakete liegen mindestens herum (plus 2 pro Mitspieler).")]
        [SerializeField] private int _basePackagesInWorld = 18;
        [Tooltip("Ab dieser Aufprallgeschwindigkeit (m/s) verliert man sein Paket.")]
        [SerializeField] private float _dropImpactSpeed = 8f;
        [Tooltip("So lange bleibt ein Express-Paket liegen, bevor es verschwindet (Sekunden).")]
        [SerializeField] private float _expressLifetime = 40f;

        public RoundState State { get; private set; } = RoundState.Lobby;
        public List<PlayerData> Players { get; } = new List<PlayerData>();
        public List<PlayerSlot> Slots { get; private set; } = new List<PlayerSlot>();
        public int SelectedPlayers { get; private set; } = 1;
        public int SelectedBots { get; private set; } = 1;
        public float TimeLeft { get; private set; }
        public float Countdown { get; private set; }
        public bool IsPaused { get; private set; }
        public float FinishedAt { get; private set; }
        /// <summary>Online: Steuerung per Controller statt Tastatur.</summary>
        public bool OnlineUseGamepad { get; set; }

        public OnlineSession Net { get; private set; }
        public NetRole Role => Net != null ? Net.Role : NetRole.Offline;

        public float DurationSeconds => _durationOptions[_durationIndex];
        public int CartCount => _carts != null ? _carts.Length : 4;
        public int MaxPlayers => Mathf.Min(Mathf.Max(1, Slots.Count), CartCount);
        /// <summary>Wie viele Computergegner noch dazupassen (offline: nach den Spielern, online: nach Host und Mitspielern).</summary>
        public int MaxBots => Mathf.Max(0, CartCount - (Role == NetRole.Offline ? SelectedPlayers : 1 + Net.ClientCount));
        public float DropImpactSpeed => _dropImpactSpeed;
        /// <summary>Anzahl der Spieler mit eigenem Bildschirmbereich an diesem PC.</summary>
        public int HumanCount { get; private set; }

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
        private float _spawnTimer;
        private float _elapsed;
        private float _nextExpressAt;
        private float _lobbyAngle;
        private int _nextPackageId;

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
        }

        private void OnDestroy()
        {
            if (Net != null) Net.Stop();
            if (Instance == this) Instance = null;
            Time.timeScale = 1f;
        }

        private void Start()
        {
            // Letzte Einstellungen der Lobby wiederherstellen.
            SelectedPlayers = PlayerPrefs.GetInt(PrefsPlayers, 1);
            SelectedBots = PlayerPrefs.GetInt(PrefsBots, 1);
            _durationIndex = Mathf.Clamp(PlayerPrefs.GetInt(PrefsTime, _durationIndex), 0, _durationOptions.Length - 1);

            RefreshSlots();
            EnterLobby();
        }

        // --- Lobby ---

        public void RefreshSlots()
        {
            Slots = PlayerSlot.Detect(CartCount);
            SelectedPlayers = Mathf.Clamp(SelectedPlayers, 1, MaxPlayers);
            SelectedBots = Mathf.Clamp(SelectedBots, 0, MaxBots);
        }

        public void ChangePlayerCount(int delta)
        {
            RefreshSlots();
            SelectedPlayers = Mathf.Clamp(SelectedPlayers + delta, 1, MaxPlayers);
            SelectedBots = Mathf.Clamp(SelectedBots, 0, MaxBots);
            SaveSettings();
        }

        public void ChangeBots(int delta)
        {
            SelectedBots = Mathf.Clamp(SelectedBots + delta, 0, MaxBots);
            SaveSettings();
        }

        public void ChangeDuration(int delta)
        {
            _durationIndex = (_durationIndex + delta + _durationOptions.Length) % _durationOptions.Length;
            SaveSettings();
        }

        private void SaveSettings()
        {
            PlayerPrefs.SetInt(PrefsPlayers, SelectedPlayers);
            PlayerPrefs.SetInt(PrefsBots, SelectedBots);
            PlayerPrefs.SetInt(PrefsTime, _durationIndex);

            if (Role == NetRole.Host) Net.BroadcastLobby();
        }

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
            ClearPlayers();
            ClearPackages();

            foreach (var cart in _carts) cart.gameObject.SetActive(false);

            if (_lobbyCamera != null) _lobbyCamera.gameObject.SetActive(true);

            State = RoundState.Lobby;
            RefreshSlots();
        }

        private void OrbitLobbyCamera()
        {
            if (_lobbyCamera == null || _lobbyFocus == null) return;

            _lobbyAngle += Time.unscaledDeltaTime * 7f;
            float rad = _lobbyAngle * Mathf.Deg2Rad;
            Vector3 focus = _lobbyFocus.position;
            // Innerhalb der Halle bleiben: Die Decke liegt bei 16 m.
            _lobbyCamera.transform.position = focus + new Vector3(Mathf.Cos(rad) * 75f, 10f, Mathf.Sin(rad) * 40f);
            _lobbyCamera.transform.LookAt(focus + Vector3.up * 2.5f);
        }

        // --- Online: Host und Mitspieler ---

        /// <summary>Spiel im Netzwerk eroeffnen. Danach koennen sich Mitspieler per IP verbinden.</summary>
        public bool StartHosting(string name)
        {
            bool ok = Net.StartHost(name);
            if (ok)
            {
                ShowLobby();
                SelectedBots = Mathf.Clamp(SelectedBots, 0, MaxBots);
            }
            return ok;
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
            ShowLobby();
        }

        public void OnDisconnectedFromHost()
        {
            ShowLobby();
        }

        public void OnClientLeft(int clientId, string clientName)
        {
            if (State == RoundState.Lobby)
            {
                SelectedBots = Mathf.Clamp(SelectedBots, 0, MaxBots);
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

        // --- Runde beginnen ---

        /// <summary>Startet eine Runde (offline oder als Host).</summary>
        public void BeginRound()
        {
            if (Role == NetRole.Client) return;

            RefreshSlots();
            SaveSettings();

            var list = new List<Participant>();
            int cart = 0;

            if (Role == NetRole.Offline)
            {
                int humans = Mathf.Clamp(SelectedPlayers, 1, MaxPlayers);
                for (int i = 0; i < humans; i++)
                    list.Add(new Participant { Cart = cart++, Kind = PlayerKind.Local, Name = "Spieler " + (i + 1), Slot = Slots[i] });
            }
            else
            {
                list.Add(new Participant { Cart = cart++, Kind = PlayerKind.Local, Name = Net.MyName, ClientId = 0, Slot = OnlineLocalSlot() });

                foreach (var client in Net.Clients)
                {
                    if (!client.Greeted || cart >= CartCount) continue;
                    list.Add(new Participant { Cart = cart++, Kind = PlayerKind.Remote, Name = client.Name, ClientId = client.Id });
                }
            }

            int bots = Mathf.Clamp(SelectedBots, 0, CartCount - list.Count);
            for (int b = 0; b < bots; b++)
                list.Add(new Participant { Cart = cart++, Kind = PlayerKind.Bot, Name = "Bot " + (b + 1) });

            BuildRound(list, DurationSeconds);

            _elapsed = 0f;
            _nextExpressAt = Random.Range(20f, 30f);

            int target = _basePackagesInWorld + 2 * Players.Count;
            for (int i = 0; i < target; i++) TrySpawnPackage(false);

            if (Role == NetRole.Host)
            {
                var info = new StartInfo { Duration = DurationSeconds };
                foreach (var p in list)
                    info.Participants.Add(new ParticipantInfo { Cart = p.Cart, IsBot = p.Kind == PlayerKind.Bot, Name = p.Name, ClientId = p.ClientId });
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
                    ClientId = pi.ClientId,
                    Slot = mine ? OnlineLocalSlot() : null
                });
            }

            BuildRound(list, info.Duration);
        }

        private PlayerSlot OnlineLocalSlot()
        {
            var slots = PlayerSlot.Detect(CartCount);

            if (OnlineUseGamepad)
                foreach (var slot in slots)
                    if (slot.Kind == SlotKind.Gamepad) return slot;

            return slots.Count > 0 ? slots[0] : new PlayerSlot { Kind = SlotKind.KeyboardWasd };
        }

        /// <summary>Baut die Teilnehmer auf: Wagen aktivieren, Eingabe, Kamera, Bots und ferngesteuerte Wagen.</summary>
        private void BuildRound(List<Participant> list, float duration)
        {
            SetPaused(false);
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
                    Color = WarehouseColors.PlayerColors[i % WarehouseColors.PlayerColors.Length],
                    IsBot = part.Kind == PlayerKind.Bot,
                    IsRemote = proxy,
                    ClientId = part.ClientId,
                    Slot = part.Slot,
                    Cart = cart
                };

                Transform start = _startPoints[i];
                cart.transform.SetPositionAndRotation(start.position, start.rotation);

                if (local)
                    cart.ConfigureInput(part.Slot.Group, part.Slot.Pad, part.Slot.Devices);
                else
                    // Eine Tastengruppe ohne Tasten: Fremde Wagen und Bots hoeren auf keine Taste und keinen Controller.
                    cart.ConfigureInput("Bot", null, new InputDevice[0]);

                cart.InputBlocked = true;
                cart.gameObject.SetActive(true);

                player.Body = cart.GetComponent<Rigidbody>();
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

                player.CarryPoint = EnsureCarryPoint(cart.transform);
                Transform flag = EnsureFlag(cart.transform, player.Color);

                // Die eigene Fahne bleibt fuer die eigene Kamera unsichtbar, sonst verdeckt sie die Figur.
                // Ebenen 8-11 sind in diesem Projekt unbenutzt.
                int flagLayer = FirstFlagLayer + i;
                SetLayerRecursive(flag.gameObject, flagLayer);
                if (player.Camera != null) player.Camera.cullingMask = ~(1 << flagLayer);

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

        private const int FirstFlagLayer = 8;

        private static Transform EnsureCarryPoint(Transform cart)
        {
            var existing = cart.Find("CarryPoint");
            if (existing != null) return existing;

            var point = new GameObject("CarryPoint").transform;
            point.SetParent(cart, false);
            // Mitte des Korbbodens.
            point.localPosition = new Vector3(0f, 0.10f, 0.02f);
            return point;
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

            if (State == RoundState.Lobby)
            {
                OrbitLobbyCamera();

                // Kommt ein Mitspieler dazu, schrumpft der Platz fuer Computergegner.
                if (Role != NetRole.Client) SelectedBots = Mathf.Min(SelectedBots, MaxBots);
                return;
            }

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

        // --- Pakete (nur Host / offline) ---

        private void ManagePackages(float dt)
        {
            _spawnTimer -= dt;
            if (_spawnTimer > 0f) return;
            _spawnTimer = 0.3f;

            int free = 0;
            foreach (var package in WarehousePackage.All)
                if (package.IsFree && !package.IsExpress) free++;

            if (free < _basePackagesInWorld + 2 * Players.Count)
                TrySpawnPackage(false);
        }

        /// <summary>Alle paar Dutzend Sekunden erscheint ein Express-Paket, das dreifach zaehlt - aber wieder verschwindet.</summary>
        private void ManageExpress()
        {
            bool exists = false;

            foreach (var package in new List<WarehousePackage>(WarehousePackage.All))
            {
                if (!package.IsExpress) continue;
                exists = true;

                // Liegt es zu lange herum, verschwindet es.
                if (package.IsFree && Time.time - package.SpawnedAt > _expressLifetime)
                {
                    Destroy(package.gameObject);
                    exists = false;
                }
            }

            if (exists || _elapsed < _nextExpressAt) return;

            if (TrySpawnPackage(true))
            {
                _nextExpressAt = _elapsed + Random.Range(35f, 50f);

                foreach (var player in Players)
                    if (!player.IsBot)
                        Notify(player, "EXPRESS-Paket aufgetaucht - zählt dreifach!", WarehouseColors.Gold, 3.5f, Sfx.None);
            }
        }

        private bool TrySpawnPackage(bool express)
        {
            if (_packageSpawns == null || _packageSpawns.Length == 0 || _packagePrefab == null) return false;

            for (int attempt = 0; attempt < 24; attempt++)
            {
                Transform point = _packageSpawns[Random.Range(0, _packageSpawns.Length)];
                if (!SpawnPointFree(point.position)) continue;

                int number = PickNumber();
                var package = Instantiate(_packagePrefab, point.position,
                    Quaternion.Euler(0f, Random.Range(0f, 360f), 0f));

                if (express)
                    package.Init(number, _expressMaterials[number - 1], _expressBeamMaterial, 3);
                else
                    package.Init(number, _packageMaterials[number - 1], _beamMaterials[number - 1]);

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
                if ((player.Cart.transform.position - position).sqrMagnitude < 64f) return false;
            }

            return true;
        }

        /// <summary>Die Zahl, die gerade am seltensten herumliegt - so gibt es immer alle Zahlen.</summary>
        private static int PickNumber()
        {
            var counts = new int[WarehouseColors.StationCount];
            foreach (var package in WarehousePackage.All)
                counts[package.Number - 1]++;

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
                player.Points += points;
                player.Delivered++;
                player.LastDeliveryTime = _elapsed;

                station.Pulse();
                Notify(player, points > 1 ? "+" + points + " Express geliefert!" : "+1 Paket geliefert!",
                    new Color(0.55f, 1f, 0.55f), 2.2f, Sfx.Delivered);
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

                if (player.Proxy != null)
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
                    package.Init(snap.Number,
                        express ? _expressMaterials[index] : _packageMaterials[index],
                        express ? _expressBeamMaterial : _beamMaterials[index],
                        snap.Points);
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

        /// <summary>Nur fuer automatische Tests: sofort ein Express-Paket erscheinen lassen.</summary>
        public bool DebugSpawnExpress() { return TrySpawnPackage(true); }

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

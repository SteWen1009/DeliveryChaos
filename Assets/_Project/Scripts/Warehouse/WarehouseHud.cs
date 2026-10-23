using System.Collections.Generic;
using UnityEngine;
using UnityEngine.InputSystem;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Die gesamte Oberflaeche der Lagerhalle (OnGUI): Wartelobby (offline, als Host, als Mitspieler) mit
    /// Namen, Farben und Teilnehmerliste, die Anzeigen in jedem Spielerbild, Punktetafel, Countdown, Pause
    /// und das Siegerpodest am Ende. Bedienung der Menues: Maus, Pfeiltasten/WASD + Enter,
    /// Controller (Steuerkreuz, A) - Esc/B zurueck. F3 zeigt die Bildrate.
    /// </summary>
    public class WarehouseHud : MonoBehaviour
    {
        private enum Mode { None, Lobby, OnlineChoose, OnlineJoin, HostRoom, ClientRoom, Pause, Finished }
        private enum OnlinePage { None, Choose, Join }

        // Zeilen der Wartelobby (Tastatur / Controller waehlen sie der Reihe nach).
        private const int LobbyName = 0, LobbyColor = 1, LobbyLocals = 2, LobbyBots = 3, LobbyTime = 4, LobbyStart = 5, LobbyOnline = 6, LobbyBack = 7;
        private const int HostColor = 0, HostBots = 1, HostTime = 2, HostStart = 3, HostEnd = 4;
        private const int ClientColor = 0, ClientLeave = 1;

        private const float PodiumFallbackDelay = 4.5f;
        private const int MaxRoomRows = 5;
        private const string PrefsName = "DeliveryChaos.Name";
        private const string PrefsIp = "DeliveryChaos.WH.Ip";
        private const string NameField = "nameField";
        private const string IpField = "ipField";

        private class Card
        {
            public string Name;
            public int Color;
            public string Tag;
            public bool IsYou;
            public LobbyEntry Entry;
        }

        private Mode _lastMode = Mode.None;
        private OnlinePage _onlinePage = OnlinePage.None;
        private int _selected;
        private bool _mouseActive;
        private bool _showFps;
        private float _smoothedDelta = 0.016f;

        private string _name;
        private string _ip;
        private string _pendingFocus;
        private string _focusedField = "";
        private string _lastFocusedField = "";
        private GUIStyle _field;
        private GUIStyle _rowLabel;
        private GUIStyle _rowValue;
        private GUIStyle _tagStyle;

        private readonly List<Card> _cards = new List<Card>();
        private LobbyEntry _pendingRemove;
        private LobbyEntry _pendingRecolor;
        private int _pendingPick = -1;

        private static WarehouseGame Game => WarehouseGame.Instance;

        private void Awake()
        {
            _name = PlayerPrefs.GetString(PrefsName, "");
            if (string.IsNullOrWhiteSpace(_name))
            {
                _name = "Spieler" + Random.Range(10, 99);
                PlayerPrefs.SetString(PrefsName, _name);
            }

            _ip = PlayerPrefs.GetString(PrefsIp, "");
        }

        // --- Zustand ---

        private Mode CurrentMode(WarehouseGame game)
        {
            if (game.IsPaused) return Mode.Pause;

            if (game.State == RoundState.Lobby)
            {
                if (game.Role == NetRole.Host) return Mode.HostRoom;
                if (game.Role == NetRole.Client) return Mode.ClientRoom;
                if (_onlinePage == OnlinePage.Choose) return Mode.OnlineChoose;
                if (_onlinePage == OnlinePage.Join) return Mode.OnlineJoin;
                return Mode.Lobby;
            }

            // Das Siegerpodest erscheint kurz nach Rundenende; ohne Podest-Kamera gibt es die Rangliste auf dunklem Grund.
            if (game.State == RoundState.Finished && (game.PodiumActive || Time.unscaledTime - game.FinishedAt > PodiumFallbackDelay))
                return Mode.Finished;

            return Mode.None;
        }

        private static bool IsClient(WarehouseGame game) { return game.Role == NetRole.Client; }

        private int ItemCount(WarehouseGame game, Mode mode)
        {
            switch (mode)
            {
                case Mode.Lobby: return 8;          // Name, Farbe, weitere Spieler, Computergegner, Rundenzeit, Start, Online, Zurueck
                case Mode.OnlineChoose: return 5;   // Name, Steuerung, Hosten, Beitreten, Zurueck
                case Mode.OnlineJoin: return 3 + Mathf.Min(MaxRoomRows, game.Net.Browser.Rooms.Count);   // Code/IP, Verbinden, Zurueck, offene Spiele
                case Mode.HostRoom: return 5;       // Farbe, Computergegner, Rundenzeit, Start, Beenden
                case Mode.ClientRoom: return 2;     // Farbe, Verlassen
                case Mode.Pause: return 2;
                case Mode.Finished: return IsClient(game) ? 1 : 3;
                default: return 0;
            }
        }

        private static string FieldFor(Mode mode, int index)
        {
            if ((mode == Mode.OnlineChoose || mode == Mode.Lobby) && index == 0) return NameField;
            if (mode == Mode.OnlineJoin && index == 0) return IpField;
            return "";
        }

        // --- Eingabe ---

        private void Update()
        {
            var game = Game;
            if (game == null) return;

            _smoothedDelta = Mathf.Lerp(_smoothedDelta, Time.unscaledDeltaTime, 0.05f);

            Mode mode = CurrentMode(game);
            if (mode != _lastMode)
            {
                if (_lastMode == Mode.OnlineJoin) game.Net.StopBrowsing();
                if (mode == Mode.OnlineJoin) game.Net.StartBrowsing();

                _lastMode = mode;
                _selected = DefaultSelection(mode);
                _pendingFocus = FieldFor(mode, _selected);
            }

            bool typing = !string.IsNullOrEmpty(_focusedField);

            var keyboard = Keyboard.current;
            bool up = false, down = false, left = false, right = false, confirm = false, back = false;

            if (keyboard != null)
            {
                // Beim Tippen in ein Textfeld duerfen Buchstaben und Leertaste nicht das Menue bedienen.
                up |= keyboard.upArrowKey.wasPressedThisFrame || (!typing && keyboard.wKey.wasPressedThisFrame);
                down |= keyboard.downArrowKey.wasPressedThisFrame || keyboard.tabKey.wasPressedThisFrame
                        || (!typing && keyboard.sKey.wasPressedThisFrame);
                left |= !typing && (keyboard.leftArrowKey.wasPressedThisFrame || keyboard.aKey.wasPressedThisFrame);
                right |= !typing && (keyboard.rightArrowKey.wasPressedThisFrame || keyboard.dKey.wasPressedThisFrame);
                confirm |= keyboard.enterKey.wasPressedThisFrame || keyboard.numpadEnterKey.wasPressedThisFrame
                           || (!typing && keyboard.spaceKey.wasPressedThisFrame);
                back |= keyboard.escapeKey.wasPressedThisFrame;

                if (keyboard.f3Key.wasPressedThisFrame) _showFps = !_showFps;
            }

            // Jeder angeschlossene Controller darf das Menue bedienen.
            foreach (var pad in Gamepad.all)
            {
                up |= pad.dpad.up.wasPressedThisFrame || pad.leftStick.up.wasPressedThisFrame;
                down |= pad.dpad.down.wasPressedThisFrame || pad.leftStick.down.wasPressedThisFrame;
                left |= pad.dpad.left.wasPressedThisFrame || pad.leftStick.left.wasPressedThisFrame;
                right |= pad.dpad.right.wasPressedThisFrame || pad.leftStick.right.wasPressedThisFrame;
                confirm |= pad.buttonSouth.wasPressedThisFrame;
                back |= pad.buttonEast.wasPressedThisFrame || pad.selectButton.wasPressedThisFrame;
            }

            if (Mouse.current != null && Mouse.current.delta.ReadValue().sqrMagnitude > 0.5f)
                _mouseActive = true;

            if (mode == Mode.None)
            {
                // Waehrend der Runde pausiert Esc (Controller: Back).
                bool inRound = game.State == RoundState.Countdown || game.State == RoundState.Playing;
                bool pausePressed = keyboard != null && keyboard.escapeKey.wasPressedThisFrame;
                foreach (var pad in Gamepad.all) pausePressed |= pad.selectButton.wasPressedThisFrame;

                if (inRound && pausePressed) game.SetPaused(true);
                return;
            }

            // Die Knoepfe am Ende der Runde stehen nebeneinander: links/rechts wie hoch/runter.
            if (mode == Mode.Finished)
            {
                up |= left;
                down |= right;
                left = false;
                right = false;
            }

            int count = ItemCount(game, mode);
            if (up) { SelectIndex(mode, (_selected + count - 1) % count); _mouseActive = false; }
            if (down) { SelectIndex(mode, (_selected + 1) % count); _mouseActive = false; }

            if (left || right)
            {
                int delta = right ? 1 : -1;
                Adjust(game, mode, _selected, delta);
            }

            if (confirm) Activate(game, mode, _selected);
            else if (back) GoBack(game, mode);
        }

        private int DefaultSelection(Mode mode)
        {
            switch (mode)
            {
                case Mode.Lobby: return LobbyStart;
                case Mode.OnlineChoose: return 2;
                case Mode.OnlineJoin: return 0;
                case Mode.HostRoom: return HostStart;
                default: return 0;
            }
        }

        private void SelectIndex(Mode mode, int index)
        {
            if (_selected == index) return;
            _selected = index;
            // Textfelder bekommen die Tastatur, alles andere gibt sie zurueck.
            _pendingFocus = FieldFor(mode, index);
        }

        /// <summary>Links/rechts auf einer Auswahlzeile.</summary>
        private void Adjust(WarehouseGame game, Mode mode, int index, int delta)
        {
            switch (mode)
            {
                case Mode.Lobby:
                    if (index == LobbyColor) game.CycleColor(game.Main, delta);
                    else if (index == LobbyLocals) game.ChangeExtraLocals(delta);
                    else if (index == LobbyBots) game.ChangeBots(delta);
                    else if (index == LobbyTime) game.ChangeDuration(delta);
                    break;

                case Mode.OnlineChoose:
                    if (index == 1) game.OnlineUseGamepad = !game.OnlineUseGamepad && HasGamepad();
                    break;

                case Mode.HostRoom:
                    if (index == HostColor) game.CycleColor(game.Main, delta);
                    else if (index == HostBots) game.ChangeBots(delta);
                    else if (index == HostTime) game.ChangeDuration(delta);
                    break;

                case Mode.ClientRoom:
                    if (index == ClientColor && game.Net.Phase == NetPhase.Connected) game.CycleOwnColorOnline(delta);
                    break;
            }
        }

        private static bool HasGamepad() { return Gamepad.all.Count > 0; }

        private void Activate(WarehouseGame game, Mode mode, int index)
        {
            switch (mode)
            {
                case Mode.Lobby:
                    // Auswahlzeilen: Enter schaltet eins weiter und springt am Ende wieder an den Anfang.
                    if (index == LobbyName) SelectIndex(mode, LobbyStart);
                    else if (index == LobbyColor) game.CycleColor(game.Main, 1);
                    else if (index == LobbyLocals)
                    {
                        if (game.Entries.Count >= WarehouseGame.MaxParticipants || game.CountOf(EntryKind.Local) >= 4)
                            while (game.CountOf(EntryKind.Local) > 1) game.ChangeExtraLocals(-1);
                        else
                            game.ChangeExtraLocals(1);
                    }
                    else if (index == LobbyBots)
                    {
                        if (game.Entries.Count >= WarehouseGame.MaxParticipants)
                            while (game.CountOf(EntryKind.Bot) > 0) game.ChangeBots(-1);
                        else
                            game.ChangeBots(1);
                    }
                    else if (index == LobbyTime) game.ChangeDuration(1);
                    else if (index == LobbyStart) game.BeginRound();
                    else if (index == LobbyOnline) { SaveName(); _onlinePage = OnlinePage.Choose; }
                    else game.LoadMainMenu();
                    break;

                case Mode.OnlineChoose:
                    if (index == 0) { SelectIndex(mode, 2); }
                    else if (index == 1) Adjust(game, mode, 1, 1);
                    else if (index == 2) StartHosting(game);
                    else if (index == 3) { SaveName(); _onlinePage = OnlinePage.Join; }
                    else _onlinePage = OnlinePage.None;
                    break;

                case Mode.OnlineJoin:
                    if (index == 0 || index == 1) StartJoining(game);
                    else if (index == 2) _onlinePage = OnlinePage.Choose;
                    else JoinRoom(game, index - 3);
                    break;

                case Mode.HostRoom:
                    if (index == HostColor) game.CycleColor(game.Main, 1);
                    else if (index == HostBots)
                    {
                        if (game.Entries.Count >= WarehouseGame.MaxParticipants)
                            while (game.CountOf(EntryKind.Bot) > 0) game.ChangeBots(-1);
                        else
                            game.ChangeBots(1);
                    }
                    else if (index == HostTime) game.ChangeDuration(1);
                    else if (index == HostStart) game.BeginRound();
                    else { game.LeaveOnline(); _onlinePage = OnlinePage.Choose; }
                    break;

                case Mode.ClientRoom:
                    if (index == ClientColor)
                    {
                        if (game.Net.Phase == NetPhase.Connected) game.CycleOwnColorOnline(1);
                    }
                    else
                    {
                        game.LeaveOnline();
                        _onlinePage = OnlinePage.Join;
                    }
                    break;

                case Mode.Pause:
                    if (index == 0) game.SetPaused(false);
                    else game.LoadMainMenu();
                    break;

                case Mode.Finished:
                    if (IsClient(game)) { game.LeaveOnline(); _onlinePage = OnlinePage.Choose; }
                    else if (index == 0) game.BeginRound();
                    else if (index == 1) game.EnterLobby();
                    else game.LoadMainMenu();
                    break;
            }
        }

        private void GoBack(WarehouseGame game, Mode mode)
        {
            switch (mode)
            {
                case Mode.Lobby: game.LoadMainMenu(); break;
                case Mode.OnlineChoose: _onlinePage = OnlinePage.None; break;
                case Mode.OnlineJoin: _onlinePage = OnlinePage.Choose; break;
                case Mode.HostRoom: game.LeaveOnline(); _onlinePage = OnlinePage.Choose; break;
                case Mode.ClientRoom: game.LeaveOnline(); _onlinePage = OnlinePage.Join; break;
                case Mode.Pause: game.SetPaused(false); break;
                case Mode.Finished:
                    if (IsClient(game)) { game.LeaveOnline(); _onlinePage = OnlinePage.Choose; }
                    else game.EnterLobby();
                    break;
            }
        }

        private void SaveName()
        {
            _name = string.IsNullOrWhiteSpace(_name) ? "Spieler" : _name.Trim();
            PlayerPrefs.SetString(PrefsName, _name);

            var game = Game;
            if (game != null && game.Entries.Count > 0 && game.Role == NetRole.Offline) game.SetMainName(_name);
        }

        private void StartHosting(WarehouseGame game)
        {
            SaveName();
            game.StartHosting(_name);
        }

        /// <summary>Ein Spiel aus der Liste offener Spiele anklicken.</summary>
        private void JoinRoom(WarehouseGame game, int row)
        {
            var rooms = game.Net.Browser.Rooms;
            if (row < 0 || row >= rooms.Count) return;

            _ip = rooms[row].Code;
            StartJoining(game);
        }

        private void StartJoining(WarehouseGame game)
        {
            if (string.IsNullOrWhiteSpace(_ip)) return;

            SaveName();
            PlayerPrefs.SetString(PrefsIp, _ip.Trim());
            game.JoinGame(_ip, _name);
        }

        // --- Zeichnen ---

        private void OnGUI()
        {
            var game = Game;
            if (game == null) return;

            UiKit.Ensure();
            EnsureStyles();
            GUI.depth = -50;

            // Tastaturfokus fuer die Textfelder (wird in Update angefordert, gilt hier im Layout-Durchlauf).
            if (Event.current.type == EventType.Layout && _pendingFocus != null)
            {
                GUI.FocusControl(_pendingFocus);
                _pendingFocus = null;
            }

            Color previousColor = GUI.color;
            Matrix4x4 previousMatrix = GUI.matrix;

            Mode mode = CurrentMode(game);

            if (game.State == RoundState.Lobby)
            {
                switch (mode)
                {
                    case Mode.OnlineChoose: DrawOnlineChoose(game); break;
                    case Mode.OnlineJoin: DrawOnlineJoin(game); break;
                    case Mode.HostRoom:
                    case Mode.ClientRoom:
                    default: DrawWaitingRoom(game, mode); break;
                }
            }
            else if (mode == Mode.Finished)
            {
                DrawPodium(game);
            }
            else
            {
                DrawRound(game);
            }

            if (mode == Mode.Pause) DrawPause(game);

            if (_showFps) DrawFps();

            if (Event.current.type == EventType.Repaint)
            {
                _focusedField = GUI.GetNameOfFocusedControl();
                if (_focusedField != IpField && _focusedField != NameField) _focusedField = "";
            }

            GUI.matrix = previousMatrix;
            GUI.color = previousColor;
        }

        private void EnsureStyles()
        {
            if (_field != null && _rowLabel != null) return;

            _field = new GUIStyle(GUI.skin.textField)
            {
                fontSize = 24,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleLeft,
                border = new RectOffset(16, 16, 16, 16),
                padding = new RectOffset(20, 16, 4, 4),
                clipping = TextClipping.Clip
            };

            _field.normal.background = UiKit.RoundDark;
            _field.hover.background = UiKit.RoundDark;
            _field.focused.background = UiKit.RoundAccent;
            _field.normal.textColor = Color.white;
            _field.hover.textColor = Color.white;
            _field.focused.textColor = new Color(0.04f, 0.08f, 0.14f);

            _rowLabel = new GUIStyle(UiKit.Heading) { fontSize = 24 };
            _rowValue = new GUIStyle(UiKit.Heading) { alignment = TextAnchor.MiddleCenter, fontSize = 24 };
            _tagStyle = new GUIStyle(UiKit.Small) { alignment = TextAnchor.MiddleLeft, fontSize = 15 };
        }

        private void DrawFps()
        {
            GUI.matrix = Matrix4x4.identity;
            float fps = 1f / Mathf.Max(0.0001f, _smoothedDelta);
            var rect = new Rect(10f, Screen.height - 36f, 190f, 26f);

            UiKit.Fill(rect, new Color(0f, 0f, 0f, 0.55f));
            UiKit.Tint(fps >= 55f ? new Color(0.5f, 1f, 0.5f) : fps >= 30f ? new Color(1f, 0.9f, 0.4f) : new Color(1f, 0.4f, 0.4f));
            GUI.Label(rect, Mathf.RoundToInt(fps) + " FPS   " + (_smoothedDelta * 1000f).ToString("0.0") + " ms", UiKit.Small);
            GUI.color = Color.white;
        }

        private static float MenuScale()
        {
            return Mathf.Clamp(Screen.height / 900f, 0.65f, 1.8f);
        }

        private static void PushMenuMatrix(out float w, out float h)
        {
            float scale = MenuScale();
            GUI.matrix = Matrix4x4.Scale(new Vector3(scale, scale, 1f));
            w = Screen.width / scale;
            h = Screen.height / scale;
        }

        private static void Backdrop(float w, float h, float dim)
        {
            UiKit.Tint(new Color(UiKit.Navy.r, UiKit.Navy.g, UiKit.Navy.b, dim));
            GUI.DrawTexture(new Rect(0f, 0f, w, h), Texture2D.whiteTexture);
            UiKit.Tint(Color.white);
            GUI.DrawTexture(new Rect(0f, 0f, w, h), UiKit.Vignette, ScaleMode.StretchToFill);
        }

        private static void Header(float w, string small, string title)
        {
            UiKit.Shadowed(new Rect(0f, 22f, w, 40f), small, UiKit.Big, UiKit.Accent);
            UiKit.Shadowed(new Rect(0f, 60f, w, 120f), title, UiKit.Title, Color.white);
        }

        private bool HoverSelect(Mode mode, Rect rect, int index)
        {
            if (_mouseActive && rect.Contains(Event.current.mousePosition) && _selected != index)
                SelectIndex(mode, index);
            return _selected == index;
        }

        // --- Wartelobby (offline, Host, Mitspieler) ---

        private void BuildCards(WarehouseGame game, Mode mode)
        {
            _cards.Clear();

            if (mode == Mode.ClientRoom)
            {
                var net = game.Net;
                var entries = net.LobbyView.Entries;

                for (int i = 0; i < entries.Count; i++)
                {
                    var e = entries[i];
                    bool you = e.Kind == 1 && e.ClientId == net.MyId;
                    string tag = e.Kind == 2 ? "Computer" : you ? "Du" : i == 0 ? "Host" : "Mitspieler";
                    _cards.Add(new Card { Name = e.Name, Color = e.Color, Tag = tag, IsYou = you });
                }

                return;
            }

            foreach (var entry in game.Entries)
            {
                string tag;
                switch (entry.Kind)
                {
                    case EntryKind.Bot: tag = "Computer"; break;
                    case EntryKind.Remote: tag = "Mitspieler im Netz"; break;
                    default:
                        string input = entry.Slot != null ? entry.Slot.Label : "";
                        if (entry == game.Main)
                            tag = (game.Role == NetRole.Host ? "Du (Host)" : "Du") + (input.Length > 0 ? " - " + input : "");
                        else
                            tag = input;
                        break;
                }

                _cards.Add(new Card { Name = entry.Name, Color = entry.Color, Tag = tag, IsYou = entry == game.Main, Entry = entry });
            }
        }

        private void DrawWaitingRoom(WarehouseGame game, Mode mode)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, 0.42f);

            float cx = w * 0.5f;
            var net = game.Net;
            bool lobby = mode == Mode.Lobby;
            bool host = mode == Mode.HostRoom;
            bool client = mode == Mode.ClientRoom;
            bool connecting = client && net.Phase == NetPhase.Connecting;

            Header(w,
                lobby ? "D E R   L A G E R - W E T T S T R E I T" : host ? "D E I N   S P I E L   L A E U F T" : "O N L I N E",
                connecting ? "VERBINDE ..." : lobby ? "PAKET-RUSH" : "WARTERAUM");

            float top = 240f;

            if (lobby)
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.82f));
                GUI.Label(new Rect(0f, 176f, w, 30f),
                    "Jeder hat seine eigenen Pakete (Farbe!). Hol sie und bring sie zur Station mit derselben Zahl.", UiKit.BodyCenter);

                if (!string.IsNullOrEmpty(net.LastError))
                {
                    UiKit.Tint(new Color(1f, 0.55f, 0.5f));
                    GUI.Label(new Rect(0f, 204f, w, 26f), net.LastError, UiKit.BodyCenter);
                }
            }
            else if (host)
            {
                // Spielcode: Den sagt man den Mitspielern. Sie finden das Spiel damit (oder in der Liste) in jedem Netzwerk.
                string code = net.RoomCode;
                var codeStyle = new GUIStyle(UiKit.Title) { fontSize = 54 };
                UiKit.Shadowed(new Rect(0f, 168f, w, 66f), code != null ? "Spielcode:  " + RoomCodes.Pretty(code) : "Spielcode ...", codeStyle, UiKit.Gold);

                UiKit.Tint(code != null ? new Color(0.6f, 1f, 0.6f) : new Color(1f, 0.85f, 0.5f));
                GUI.Label(new Rect(0f, 232f, w, 22f),
                    code != null
                        ? "Sag ihn deinen Mitspielern - das Spiel steht auch in der Liste \"Spiel beitreten\"."
                        : "Verbindung zum Vermittlungsserver: " + net.RelayStatus, UiKit.Small);

                var addresses = OnlineSession.LocalAddresses();
                if (net.DirectJoinPossible && addresses.Count > 0)
                {
                    UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
                    GUI.Label(new Rect(0f, 252f, w, 22f),
                        "Im selben WLAN geht auch die IP:  " + string.Join("  |  ", addresses), UiKit.Small);
                }

                top = 290f;
            }
            else
            {
                UiKit.Tint(connecting ? new Color(1f, 1f, 1f, 0.82f) : new Color(0.6f, 1f, 0.6f));
                GUI.Label(new Rect(0f, 176f, w, 30f),
                    connecting ? "Verbinde mit " + net.HostAddress + " ..." : "Verbunden! Der Host startet die Runde.", UiKit.BodyCenter);

                if (!string.IsNullOrEmpty(net.LastError))
                {
                    UiKit.Tint(new Color(1f, 0.55f, 0.5f));
                    GUI.Label(new Rect(0f, 204f, w, 26f), net.LastError, UiKit.BodyCenter);
                }
            }

            const float leftWidth = 600f, rightWidth = 560f, between = 24f;
            float leftX = cx - (leftWidth + between + rightWidth) * 0.5f;
            float rightX = leftX + leftWidth + between;

            _pendingRemove = null;
            _pendingRecolor = null;
            _pendingPick = -1;

            DrawCards(game, mode, leftX, top, leftWidth);

            // --- Rechte Spalte: Einstellungen und Knoepfe ---
            const float bh = 50f, gap = 10f;
            float y = top;
            int clickedItem = -1;
            int adjustLocals = 0, adjustBots = 0, adjustTime = 0;

            if (lobby)
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
                GUI.Label(new Rect(rightX, y - 26f, rightWidth, 24f), "DEIN NAME", new GUIStyle(UiKit.Small) { alignment = TextAnchor.MiddleLeft, fontStyle = FontStyle.Bold });
                DrawTextField(Mode.Lobby, new Rect(rightX, y, rightWidth, bh), LobbyName, NameField, ref _name, 14);

                if (Event.current.type == EventType.Repaint && !string.IsNullOrWhiteSpace(_name) && _name.Trim() != game.Main.Name)
                    game.SetMainName(_name);

                y += bh + gap + 4f;
            }

            if (!connecting)
            {
                int colorIndex = lobby ? LobbyColor : host ? HostColor : ClientColor;
                int current;
                System.Func<int, bool> free;

                if (client)
                {
                    current = net.MyColor;
                    foreach (var c in _cards) if (c.IsYou) current = c.Color;

                    free = color =>
                    {
                        foreach (var c in _cards) if (!c.IsYou && c.Color == color) return false;
                        return true;
                    };
                }
                else
                {
                    current = game.Main.Color;
                    free = color => game.IsColorFree(color, game.Main);
                }

                int picked = DrawColorRow(mode, new Rect(rightX, y, rightWidth, bh), colorIndex, current, free);
                if (picked >= 0) _pendingPick = picked;
                y += bh + gap;
            }

            if (lobby)
            {
                DrawSelectorRow(mode, new Rect(rightX, y, rightWidth, bh), LobbyLocals, "Mitspieler am PC",
                    (game.CountOf(EntryKind.Local) - 1).ToString(), ref adjustLocals, ref clickedItem);
                y += bh + gap;
            }

            if (!client)
            {
                int botsIndex = lobby ? LobbyBots : HostBots;
                int timeIndex = lobby ? LobbyTime : HostTime;

                DrawSelectorRow(mode, new Rect(rightX, y, rightWidth, bh), botsIndex, "Computergegner",
                    game.CountOf(EntryKind.Bot) == 0 ? "keine" : game.CountOf(EntryKind.Bot).ToString(), ref adjustBots, ref clickedItem);
                y += bh + gap;

                DrawSelectorRow(mode, new Rect(rightX, y, rightWidth, bh), timeIndex, "Rundenzeit",
                    Mathf.RoundToInt(game.DurationSeconds / 60f) + " Minuten", ref adjustTime, ref clickedItem);
                y += bh + gap + 6f;

                int startIndex = lobby ? LobbyStart : HostStart;
                var start = new Rect(rightX, y, rightWidth, bh + 6f);
                if (UiKit.DrawButton(start, "Runde starten", HoverSelect(mode, start, startIndex))) clickedItem = startIndex;
                y += bh + 6f + gap;
            }
            else
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
                GUI.Label(new Rect(rightX, y, rightWidth, 32f),
                    "Rundenzeit:  " + Mathf.RoundToInt(net.LobbyView.Duration / 60f) + " Minuten", UiKit.Body);
                y += 44f;
            }

            if (lobby)
            {
                var online = new Rect(rightX, y, rightWidth, bh);
                if (UiKit.DrawButton(online, "Online spielen", HoverSelect(mode, online, LobbyOnline))) clickedItem = LobbyOnline;
                y += bh + gap;

                var back = new Rect(rightX, y, rightWidth, bh);
                if (UiKit.DrawButton(back, "Zurück zum Hauptmenü", HoverSelect(mode, back, LobbyBack))) clickedItem = LobbyBack;
            }
            else if (host)
            {
                var end = new Rect(rightX, y, rightWidth, bh);
                if (UiKit.DrawButton(end, "Spiel beenden", HoverSelect(mode, end, HostEnd))) clickedItem = HostEnd;
            }
            else
            {
                var leave = new Rect(rightX, y, rightWidth, bh + 6f);
                if (UiKit.DrawButton(leave, connecting ? "Abbrechen" : "Verlassen", HoverSelect(mode, leave, ClientLeave))) clickedItem = ClientLeave;
            }

            UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
            string hint = lobby
                ? "Nach oben/unten wählen     links/rechts ändern     Enter bestätigen     Esc zurück     F3 Bildrate"
                : host
                    ? "Mitspieler: Hauptmenü, Mehrspieler, Online spielen, Spiel beitreten - Spielcode eintippen oder in der Liste anklicken."
                    : "Mit links/rechts wechselst du deine Farbe. Der Host startet die Runde.";
            GUI.Label(new Rect(0f, h - 44f, w, 26f), hint, UiKit.Small);

            // Klicks erst nach dem Zeichnen auswerten - sie koennen Szene oder Zustand wechseln.
            if (_pendingRemove != null) game.RemoveEntry(_pendingRemove);
            if (_pendingRecolor != null) game.CycleColor(_pendingRecolor, 1);
            if (_pendingPick >= 0)
            {
                if (client) game.RequestOwnColorOnline(_pendingPick);
                else game.SetEntryColor(game.Main, _pendingPick);
            }

            if (adjustLocals != 0) game.ChangeExtraLocals(adjustLocals);
            if (adjustBots != 0) game.ChangeBots(adjustBots);
            if (adjustTime != 0) game.ChangeDuration(adjustTime);

            if (clickedItem >= 0 && !(lobby && clickedItem < LobbyStart && clickedItem != LobbyName) && !(host && clickedItem < HostStart))
            {
                _selected = clickedItem;
                Activate(game, mode, clickedItem);
            }
        }

        private void DrawCards(WarehouseGame game, Mode mode, float x, float top, float width)
        {
            BuildCards(game, mode);

            UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
            GUI.Label(new Rect(x, top - 26f, width, 24f),
                "SPIELER   " + _cards.Count + " / " + WarehouseGame.MaxParticipants, new GUIStyle(UiKit.Small) { alignment = TextAnchor.MiddleLeft, fontStyle = FontStyle.Bold });

            const float rowHeight = 62f, rowGap = 8f;
            bool canEdit = mode != Mode.ClientRoom;

            for (int i = 0; i < WarehouseGame.MaxParticipants; i++)
            {
                var row = new Rect(x, top + i * (rowHeight + rowGap), width, rowHeight);
                UiKit.Card(row);

                if (i >= _cards.Count)
                {
                    UiKit.Tint(new Color(1f, 1f, 1f, 0.28f));
                    GUI.Label(new Rect(row.x + 22f, row.y, row.width - 40f, row.height),
                        mode == Mode.Lobby ? "frei" : "wartet auf Mitspieler ...", UiKit.Heading);
                    continue;
                }

                var card = _cards[i];
                Color color = WarehouseColors.PlayerColors[Mathf.Clamp(card.Color, 0, WarehouseColors.PlayerColorCount - 1)];

                // Farbfeld: dunkler Rand, darin die Spielerfarbe. Ein Klick (nur Computer / weitere Spieler am PC) wechselt die Farbe.
                var swatch = new Rect(row.x + 12f, row.y + 9f, 44f, 44f);
                UiKit.Fill(new Rect(swatch.x - 2f, swatch.y - 2f, swatch.width + 4f, swatch.height + 4f), card.IsYou ? Color.white : new Color(0f, 0f, 0f, 0.5f));
                UiKit.Fill(swatch, color);

                bool recolorable = canEdit && card.Entry != null && card.Entry.Kind != EntryKind.Remote && !card.IsYou;
                if (recolorable && GUI.Button(swatch, GUIContent.none, GUIStyle.none)) _pendingRecolor = card.Entry;

                UiKit.Tint(UiKit.Light(color));
                GUI.Label(new Rect(row.x + 70f, row.y + 4f, row.width - 130f, 32f), card.Name, UiKit.Heading);
                UiKit.Tint(new Color(1f, 1f, 1f, 0.6f));
                GUI.Label(new Rect(row.x + 70f, row.y + 33f, row.width - 130f, 22f), card.Tag, _tagStyle);

                // Entfernen: nur Computer und weitere Spieler am PC.
                bool removable = canEdit && card.Entry != null && card.Entry != game.Main && card.Entry.Kind != EntryKind.Remote;
                if (removable)
                {
                    var x2 = new Rect(row.xMax - 48f, row.y + 13f, 36f, 36f);
                    UiKit.Tint(Color.white);
                    if (GUI.Button(x2, "X", UiKit.Button)) _pendingRemove = card.Entry;
                }
            }
        }

        /// <summary>Zeile "Farbe": acht Farbfelder; vergebene sind abgedunkelt, die eigene hat einen Rahmen.</summary>
        private int DrawColorRow(Mode mode, Rect row, int index, int current, System.Func<int, bool> free)
        {
            bool selected = HoverSelect(mode, row, index);

            UiKit.Tint(Color.white);
            GUI.Box(row, GUIContent.none, selected ? UiKit.ButtonSelected : UiKit.Button);

            UiKit.Tint(selected ? new Color(0.04f, 0.08f, 0.14f) : Color.white);
            GUI.Label(new Rect(row.x + 22f, row.y, 140f, row.height), "Farbe", _rowLabel);

            const float size = 34f, gap = 6f;
            int count = WarehouseColors.PlayerColorCount;
            float startX = row.xMax - 16f - (count * size + (count - 1) * gap);
            int picked = -1;

            for (int c = 0; c < count; c++)
            {
                var r = new Rect(startX + c * (size + gap), row.y + (row.height - size) * 0.5f, size, size);
                bool mine = c == current;
                bool available = mine || free(c);
                Color color = WarehouseColors.PlayerColors[c];

                if (mine) UiKit.Fill(new Rect(r.x - 3f, r.y - 3f, r.width + 6f, r.height + 6f), selected ? UiKit.Navy : Color.white);
                UiKit.Fill(r, available ? color : new Color(color.r, color.g, color.b, 0.2f));

                if (!available)
                {
                    UiKit.Tint(new Color(1f, 1f, 1f, 0.55f));
                    GUI.Label(r, "x", UiKit.Small);
                }
                else if (!mine && GUI.Button(r, GUIContent.none, GUIStyle.none))
                {
                    picked = c;
                }
            }

            GUI.color = Color.white;
            return picked;
        }

        private void DrawSelectorRow(Mode mode, Rect row, int index, string label, string value, ref int adjust, ref int clicked)
        {
            bool selected = HoverSelect(mode, row, index);

            UiKit.Tint(Color.white);
            // Hintergrund in Button-Optik, aber nur Anzeige: die kleinen Knoepfe rechts sind klickbar.
            GUI.Box(row, GUIContent.none, selected ? UiKit.ButtonSelected : UiKit.Button);

            UiKit.Tint(selected ? new Color(0.04f, 0.08f, 0.14f) : Color.white);
            GUI.Label(new Rect(row.x + 22f, row.y, 250f, row.height), label, _rowLabel);
            GUI.Label(new Rect(row.xMax - 236f, row.y, 170f, row.height), value, _rowValue);

            var minus = new Rect(row.xMax - 280f, row.y + 8f, 44f, row.height - 16f);
            var plus = new Rect(row.xMax - 66f, row.y + 8f, 44f, row.height - 16f);

            UiKit.Tint(Color.white);
            if (GUI.Button(minus, "-", UiKit.Button)) { adjust = -1; clicked = index; }
            if (GUI.Button(plus, "+", UiKit.Button)) { adjust = 1; clicked = index; }
        }

        /// <summary>Textfeld in Menuestil. Ein Klick hinein waehlt die Zeile aus.</summary>
        private void DrawTextField(Mode mode, Rect rect, int index, string controlName, ref string value, int maxLength)
        {
            HoverSelect(mode, rect, index);

            GUI.SetNextControlName(controlName);
            UiKit.Tint(Color.white);
            value = GUI.TextField(rect, value ?? "", maxLength, _field);

            // Hat ein Mausklick das Feld in den Fokus geholt, gilt die Zeile als gewaehlt.
            if (Event.current.type == EventType.Repaint)
            {
                string focused = GUI.GetNameOfFocusedControl();
                if (focused == controlName && _lastFocusedField != controlName) _selected = index;
                _lastFocusedField = focused;
            }
        }

        // --- Online-Menues ---

        private void DrawOnlineChoose(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, 0.5f);

            float cx = w * 0.5f;
            Header(w, "M I T   F R E U N D E N   S P I E L E N", "ONLINE");

            UiKit.Tint(new Color(1f, 1f, 1f, 0.82f));
            GUI.Label(new Rect(0f, 176f, w, 30f),
                "Einer erstellt ein Spiel, die anderen (bis zu 4) verbinden sich mit dem Spielcode. Es braucht nichts einzustellen.", UiKit.BodyCenter);

            if (!string.IsNullOrEmpty(game.Net.LastError))
            {
                UiKit.Tint(new Color(1f, 0.55f, 0.5f));
                GUI.Label(new Rect(0f, 204f, w, 26f), game.Net.LastError, UiKit.BodyCenter);
            }

            const float bw = 560f, bh = 56f, gap = 14f;
            float top = 250f;
            float x = cx - bw * 0.5f;

            // Name
            UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
            GUI.Label(new Rect(x, top - 26f, bw, 24f), "Dein Name", UiKit.Small);
            DrawTextField(Mode.OnlineChoose, new Rect(x, top, bw, bh), 0, NameField, ref _name, 14);

            // Steuerung
            var control = new Rect(x, top + (bh + gap), bw, bh);
            bool selected = HoverSelect(Mode.OnlineChoose, control, 1);
            GUI.Box(control, GUIContent.none, selected ? UiKit.ButtonSelected : UiKit.Button);
            UiKit.Tint(selected ? new Color(0.04f, 0.08f, 0.14f) : Color.white);
            GUI.Label(new Rect(control.x + 22f, control.y, 220f, control.height), "Steuerung", _rowLabel);
            var value = new GUIStyle(UiKit.Heading) { alignment = TextAnchor.MiddleRight, fontSize = 24 };
            GUI.Label(new Rect(control.x + 200f, control.y, control.width - 224f, control.height),
                game.OnlineUseGamepad ? "Controller" : (HasGamepad() ? "Tastatur  (A/D: Controller)" : "Tastatur"), value);
            if (GUI.Button(control, GUIContent.none, GUIStyle.none)) { _selected = 1; Adjust(game, Mode.OnlineChoose, 1, 1); }

            var host = new Rect(x, top + 2 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(host, "Spiel erstellen (Host)", HoverSelect(Mode.OnlineChoose, host, 2)))
            {
                _selected = 2;
                Activate(game, Mode.OnlineChoose, 2);
                return;
            }

            var join = new Rect(x, top + 3 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(join, "Spiel beitreten", HoverSelect(Mode.OnlineChoose, join, 3)))
            {
                _selected = 3;
                Activate(game, Mode.OnlineChoose, 3);
                return;
            }

            var back = new Rect(x, top + 4 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(back, "Zurück", HoverSelect(Mode.OnlineChoose, back, 4)))
            {
                _selected = 4;
                Activate(game, Mode.OnlineChoose, 4);
                return;
            }

            UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
            GUI.Label(new Rect(0f, h - 50f, w, 26f),
                "Hoch / Runter wählen     Enter bestätigen     Esc zurück", UiKit.Small);
        }

        private void DrawOnlineJoin(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, 0.5f);

            float cx = w * 0.5f;
            Header(w, "S P I E L   B E I T R E T E N", "VERBINDEN");

            UiKit.Tint(new Color(1f, 1f, 1f, 0.82f));
            GUI.Label(new Rect(0f, 176f, w, 30f),
                "Such dir unten ein offenes Spiel aus - oder gib den Spielcode (z.B. HK7Q2D) oder eine IP-Adresse ein.", UiKit.BodyCenter);

            if (!string.IsNullOrEmpty(game.Net.LastError))
            {
                UiKit.Tint(new Color(1f, 0.55f, 0.5f));
                GUI.Label(new Rect(0f, 206f, w, 26f), game.Net.LastError, UiKit.BodyCenter);
            }

            const float bw = 640f, bh = 52f, gap = 12f;
            float top = 262f;
            float x = cx - bw * 0.5f;

            UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
            GUI.Label(new Rect(x, top - 26f, bw, 24f), "Spielcode oder IP-Adresse", UiKit.Small);
            DrawTextField(Mode.OnlineJoin, new Rect(x, top, bw, bh), 0, IpField, ref _ip, 40);

            var connect = new Rect(x, top + (bh + gap), bw, bh);
            if (UiKit.DrawButton(connect, "Verbinden", HoverSelect(Mode.OnlineJoin, connect, 1)))
            {
                _selected = 1;
                StartJoining(game);
                return;
            }

            var back = new Rect(x, top + 2 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(back, "Zurück", HoverSelect(Mode.OnlineJoin, back, 2)))
            {
                _selected = 2;
                Activate(game, Mode.OnlineJoin, 2);
                return;
            }

            // --- Offene Spiele ---
            float listTop = top + 3 * (bh + gap) + 34f;
            UiKit.Tint(UiKit.Accent);
            GUI.Label(new Rect(x, listTop - 30f, bw, 26f), "OFFENE SPIELE", UiKit.Heading);

            var rooms = game.Net.Browser.Rooms;
            int rows = Mathf.Min(MaxRoomRows, rooms.Count);

            if (rows == 0)
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.55f));
                string status = game.Net.Browser.Status;
                GUI.Label(new Rect(x, listTop, bw, 30f), string.IsNullOrEmpty(status) ? "..." : status, UiKit.Body);
            }

            for (int i = 0; i < rows; i++)
            {
                var room = rooms[i];
                var rect = new Rect(x, listTop + i * 50f, bw, 44f);

                string text = room.HostName + "   " + room.Players + " Spieler"
                              + (room.Bots > 0 ? " + " + room.Bots + " Bot" + (room.Bots == 1 ? "" : "s") : "")
                              + (room.InLobby ? "" : "   (läuft schon)")
                              + "   " + RoomCodes.Pretty(room.Code);

                var style = new GUIStyle(HoverSelect(Mode.OnlineJoin, rect, 3 + i) ? UiKit.ButtonSelected : UiKit.Button) { fontSize = 20 };
                UiKit.Tint(Color.white);
                if (GUI.Button(rect, text, style))
                {
                    _selected = 3 + i;
                    JoinRoom(game, i);
                    return;
                }
            }

            UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
            GUI.Label(new Rect(0f, h - 50f, w, 26f), "Hoch / Runter wählen     Enter bestätigen     Esc zurück", UiKit.Small);
        }

        // --- Runde ---

        private void DrawRound(WarehouseGame game)
        {
            int humans = game.HumanCount;

            foreach (var player in game.Players)
                if (!player.IsBot && !player.IsRemote) DrawPlayerView(game, player);

            // Trennlinien zwischen den Bildern.
            GUI.matrix = Matrix4x4.identity;
            var line = new Color(0.02f, 0.03f, 0.05f, 1f);
            if (humans == 2)
            {
                UiKit.Fill(new Rect(Screen.width * 0.5f - 2f, 0f, 4f, Screen.height), line);
            }
            else if (humans >= 3)
            {
                UiKit.Fill(new Rect(Screen.width * 0.5f - 2f, 0f, 4f, Screen.height), line);
                UiKit.Fill(new Rect(0f, Screen.height * 0.5f - 2f, Screen.width, 4f), line);
            }

            // Bei drei Spielern ist das vierte Viertel frei: dort steht die Zwischenwertung.
            // Sonst haengt eine kleine Punktetafel unter der Zeit.
            if (humans == 3) DrawScoreboardQuarter(game);
            else if (game.Players.Count > 1) DrawScoreboardPanel(game, humans);

            DrawTimer(game, humans);

            if (game.State == RoundState.Countdown) DrawCountdown(game);
            if (game.State == RoundState.Finished) DrawTimeUp();
        }

        private static Rect GuiRect(Rect viewport)
        {
            return new Rect(
                viewport.x * Screen.width,
                (1f - viewport.y - viewport.height) * Screen.height,
                viewport.width * Screen.width,
                viewport.height * Screen.height);
        }

        private void DrawPlayerView(WarehouseGame game, PlayerData player)
        {
            Rect r = GuiRect(player.Viewport);
            float s = Mathf.Clamp(Mathf.Min(r.width / 800f, r.height / 450f), 0.6f, 1.5f);
            float lw = r.width / s;

            GUI.matrix = Matrix4x4.identity;
            GUI.BeginClip(r);
            GUI.matrix = Matrix4x4.Scale(new Vector3(s, s, 1f));

            // --- Namen der anderen ueber ihren Wagen (zuerst, damit die Anzeigen darueber liegen) ---
            foreach (var other in game.Players)
            {
                if (other == player || other.Cart == null || player.Camera == null) continue;

                Vector3 screen = player.Camera.WorldToScreenPoint(other.Cart.transform.position + Vector3.up * 2.9f);
                if (screen.z <= 0f) continue;

                // WorldToScreenPoint liefert Bildschirmpixel (Ursprung unten links) - in Viewport-Koordinaten umrechnen.
                float px = (screen.x - r.x) / s;
                float py = (Screen.height - screen.y - r.y) / s;
                if (px < 0f || py < 0f || px > lw || py > r.height / s) continue;

                var tag = new Rect(px - 70f, py - 16f, 140f, 30f);
                UiKit.Tint(new Color(0f, 0f, 0f, 0.55f));
                GUI.DrawTexture(tag, Texture2D.whiteTexture);
                UiKit.Fill(new Rect(tag.x, tag.y, 5f, tag.height), other.Color);
                UiKit.Tint(UiKit.Light(other.Color));
                var tagStyle = new GUIStyle(UiKit.Small) { fontStyle = FontStyle.Bold, fontSize = 15 };
                GUI.Label(tag, other.Name + "  " + other.Points, tagStyle);
            }

            // --- Name und Punkte ---
            var namePanel = new Rect(12f, 12f, 230f, 76f);
            UiKit.Card(namePanel);
            UiKit.Fill(new Rect(namePanel.x + 12f, namePanel.y + 12f, 7f, 52f), player.Color);
            UiKit.Tint(UiKit.Light(player.Color));
            GUI.Label(new Rect(namePanel.x + 28f, namePanel.y + 6f, 190f, 30f), player.Name, UiKit.Heading);
            UiKit.Tint(Color.white);
            var points = new GUIStyle(UiKit.Big) { alignment = TextAnchor.MiddleLeft, fontSize = 30 };
            GUI.Label(new Rect(namePanel.x + 28f, namePanel.y + 34f, 190f, 38f), "Punkte: " + player.Points, points);

            // Serie: jede dritte Lieferung ohne Verlust gibt einen Bonuspunkt.
            if (player.Streak >= 2)
            {
                var chip = new Rect(12f, 94f, 150f, 28f);
                UiKit.Tint(Color.white);
                GUI.Box(chip, "Serie x" + player.Streak, UiKit.Chip);
            }

            // --- Was ich gerade trage ---
            var carryPanel = new Rect((lw - 340f) * 0.5f, 12f, 340f, 76f);
            UiKit.Card(carryPanel);
            if (player.Carrying != null)
            {
                int n = player.Carrying.Number;
                bool express = player.Carrying.IsExpress;
                Color c = express ? WarehouseColors.Gold : WarehouseColors.ForNumber(n);

                UiKit.Fill(new Rect(carryPanel.x + 8f, carryPanel.y + 8f, 60f, 60f), WarehouseColors.ForNumber(n));
                UiKit.Tint(Color.white);
                GUI.Label(new Rect(carryPanel.x + 8f, carryPanel.y + 8f, 60f, 60f), n.ToString(), UiKit.Number);
                UiKit.Tint(express ? WarehouseColors.Gold : Color.white);
                GUI.Label(new Rect(carryPanel.x + 80f, carryPanel.y + 6f, 250f, 34f),
                    express ? "EXPRESS - zählt dreifach" : "Bring es zu Station", UiKit.Body);
                UiKit.Tint(UiKit.Light(c));
                var stationStyle = new GUIStyle(UiKit.Big) { alignment = TextAnchor.MiddleLeft };
                GUI.Label(new Rect(carryPanel.x + 80f, carryPanel.y + 34f, 250f, 40f), "Station " + n, stationStyle);
            }
            else
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.85f));
                GUI.Label(carryPanel, "Hol dir ein Paket in deiner Farbe!", UiKit.BodyCenter);
            }

            // --- Kleiner Kompass: Richtung und Entfernung zum Ziel (der grosse Pfeil liegt auf dem Boden) ---
            if (game.State == RoundState.Playing)
                DrawCompass(game, player, new Rect(carryPanel.xMax + 10f, 12f, 92f, 76f));

            // --- Punkte schweben nach oben ---
            DrawPopups(game, player, r, s);

            // --- Meldung ---
            if (Time.unscaledTime < player.MessageUntil && !string.IsNullOrEmpty(player.Message))
            {
                var style = new GUIStyle(UiKit.Heading) { alignment = TextAnchor.MiddleCenter, fontSize = 24 };
                var panel = new Rect((lw - 640f) * 0.5f, 104f, 640f, 48f);
                UiKit.Card(panel);
                UiKit.Tint(UiKit.Light(player.MessageColor));
                GUI.Label(panel, player.Message, style);
            }

            GUI.matrix = Matrix4x4.identity;
            GUI.EndClip();
            GUI.color = Color.white;
        }

        /// <summary>Kleiner Pfeil mit Entfernung: zeigt zur Station (mit Paket) oder zum naechsten eigenen Paket (ohne).</summary>
        private static void DrawCompass(WarehouseGame game, PlayerData player, Rect panel)
        {
            UiKit.Card(panel);
            if (player.Camera == null || player.Cart == null) return;

            Vector3 target;
            Color color;

            if (player.Carrying != null)
            {
                var station = DeliveryStation.Find(player.Carrying.Number);
                if (station == null) return;
                target = station.transform.position;
                color = WarehouseColors.ForNumber(player.Carrying.Number);
            }
            else
            {
                WarehousePackage nearest = game.NearestOwnPackage(player);
                if (nearest == null) return;
                target = nearest.transform.position;
                color = nearest.IsExpress ? WarehouseColors.Gold : player.Color;
            }

            Vector3 toTarget = target - player.Cart.transform.position;
            toTarget.y = 0f;
            float distance = toTarget.magnitude;

            Vector3 forward = player.Camera.transform.forward;
            forward.y = 0f;
            if (forward.sqrMagnitude < 0.0001f || toTarget.sqrMagnitude < 0.0001f) return;

            float angle = Vector3.SignedAngle(forward, toTarget, Vector3.up);
            var center = new Vector2(panel.center.x, panel.y + 30f);

            Matrix4x4 saved = GUI.matrix;
            GUI.matrix = RotatedAbout(saved, angle, center);
            UiKit.Tint(new Color(0f, 0f, 0f, 0.55f));
            GUI.DrawTexture(new Rect(center.x - 22f, center.y - 22f, 44f, 44f), UiKit.Arrow);
            UiKit.Tint(color);
            GUI.DrawTexture(new Rect(center.x - 19f, center.y - 19f, 38f, 38f), UiKit.Arrow);
            GUI.matrix = saved;

            UiKit.Tint(Color.white);
            GUI.Label(new Rect(panel.x, panel.y + 52f, panel.width, 22f), Mathf.RoundToInt(distance) + " m", UiKit.Small);
        }

        /// <summary>"+1" steigt nach einer Lieferung ueber dem Wagen auf und blendet aus.</summary>
        private static void DrawPopups(WarehouseGame game, PlayerData player, Rect view, float s)
        {
            if (player.Camera == null || player.Cart == null) return;

            foreach (var popup in game.Popups)
            {
                if (popup.Cart != player.Index) continue;

                float age = Time.unscaledTime - popup.Start;
                float t = Mathf.Clamp01(age / 1.5f);

                Vector3 world = player.Cart.transform.position + Vector3.up * (1.9f + age * 1.3f);
                Vector3 screen = player.Camera.WorldToScreenPoint(world);
                if (screen.z <= 0f) continue;

                float px = (screen.x - view.x) / s;
                float py = (Screen.height - screen.y - view.y) / s;

                // Kurz ueberschiessen, dann auf Normalgroesse.
                float pop = 1f + Mathf.Sin(Mathf.Clamp01(age / 0.25f) * Mathf.PI) * 0.35f;
                var style = new GUIStyle(UiKit.Big) { fontSize = Mathf.RoundToInt(46f * pop) };
                float fade = 1f - Mathf.Clamp01((t - 0.55f) / 0.45f);

                UiKit.Shadowed(new Rect(px - 110f, py - 34f, 220f, 68f), popup.Text, style, popup.Color, fade);
            }

            GUI.color = Color.white;
        }

        /// <summary>Kleine Punktetafel: allein unter der Zeit, zu mehreren unten in der Bildschirmmitte.</summary>
        private static void DrawScoreboardPanel(WarehouseGame game, int humans)
        {
            GUI.matrix = Matrix4x4.identity;

            var ranking = game.Ranking();
            const float rowHeight = 30f, width = 240f;
            float height = 14f + ranking.Count * rowHeight;

            float x = humans == 1 ? Screen.width - width - 16f : (Screen.width - width) * 0.5f;
            float y = humans == 1 ? 80f : Screen.height - height - 14f;
            var panel = new Rect(x, y, width, height);

            UiKit.Card(panel);

            for (int i = 0; i < ranking.Count; i++)
            {
                var p = ranking[i];
                float ry = panel.y + 7f + i * rowHeight;

                UiKit.Fill(new Rect(panel.x + 12f, ry + 5f, 5f, rowHeight - 10f), p.Color);

                UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
                GUI.Label(new Rect(panel.x + 24f, ry, 24f, rowHeight), (i + 1) + ".", UiKit.Small);
                UiKit.Tint(UiKit.Light(p.Color));
                var name = new GUIStyle(UiKit.Small) { alignment = TextAnchor.MiddleLeft, fontSize = 16, fontStyle = FontStyle.Bold };
                GUI.Label(new Rect(panel.x + 50f, ry, 130f, rowHeight), p.Name, name);
                UiKit.Tint(Color.white);
                var score = new GUIStyle(UiKit.Small) { alignment = TextAnchor.MiddleRight, fontSize = 18, fontStyle = FontStyle.Bold };
                GUI.Label(new Rect(panel.xMax - 70f, ry, 56f, rowHeight), p.Points.ToString(), score);
            }

            GUI.color = Color.white;
        }

        private static void DrawScoreboardQuarter(WarehouseGame game)
        {
            Rect r = new Rect(Screen.width * 0.5f, Screen.height * 0.5f, Screen.width * 0.5f, Screen.height * 0.5f);
            float s = Mathf.Clamp(Mathf.Min(r.width / 800f, r.height / 450f), 0.6f, 1.5f);

            GUI.BeginClip(r);
            GUI.matrix = Matrix4x4.Scale(new Vector3(s, s, 1f));

            float lw = r.width / s;
            UiKit.Fill(new Rect(0f, 0f, lw, r.height / s), new Color(0.04f, 0.05f, 0.08f, 1f));

            UiKit.Tint(UiKit.Accent);
            GUI.Label(new Rect(0f, 20f, lw, 40f), "ZWISCHENSTAND", UiKit.Big);

            var ranking = game.Ranking();
            for (int i = 0; i < ranking.Count; i++)
            {
                var p = ranking[i];
                float y = 70f + i * 50f;
                var row = new Rect(lw * 0.5f - 230f, y, 460f, 44f);

                UiKit.Card(row);
                UiKit.Fill(new Rect(row.x + 12f, row.y + 8f, 7f, 28f), p.Color);
                UiKit.Tint(Color.white);
                GUI.Label(new Rect(row.x + 30f, row.y, 60f, row.height), (i + 1) + ".", UiKit.Heading);
                UiKit.Tint(UiKit.Light(p.Color));
                GUI.Label(new Rect(row.x + 80f, row.y, 220f, row.height), p.Name, UiKit.Heading);
                UiKit.Tint(Color.white);
                var right = new GUIStyle(UiKit.Heading) { alignment = TextAnchor.MiddleRight, fontSize = 26 };
                GUI.Label(new Rect(row.xMax - 140f, row.y, 124f, row.height), p.Points.ToString(), right);
            }

            GUI.matrix = Matrix4x4.identity;
            GUI.EndClip();
            GUI.color = Color.white;
        }

        private static void DrawTimer(WarehouseGame game, int humans)
        {
            int seconds = Mathf.CeilToInt(Mathf.Max(0f, game.TimeLeft));
            string text = (seconds / 60) + ":" + (seconds % 60).ToString("00");

            float width = 150f, height = 54f;

            // Allein: oben rechts. Zu mehreren: genau in der Bildschirmmitte, wo sich die Bilder treffen -
            // dort verdeckt die Zeit keine Spieleranzeige.
            float x = humans == 1 ? Screen.width - width - 16f : (Screen.width - width) * 0.5f;
            float y = humans == 1 ? 16f : Screen.height * 0.5f - height - 4f;
            var rect = new Rect(x, y, width, height);

            bool urgent = game.TimeLeft <= 15f && game.State == RoundState.Playing;
            float pulse = urgent ? 0.5f + 0.5f * Mathf.Sin(Time.unscaledTime * 8f) : 0f;

            UiKit.Card(rect);
            var style = new GUIStyle(UiKit.Big) { fontSize = 36 };
            UiKit.Tint(Color.Lerp(Color.white, new Color(1f, 0.35f, 0.3f), pulse));
            GUI.Label(rect, text, style);
            GUI.color = Color.white;
        }

        private static void DrawCountdown(WarehouseGame game)
        {
            float w = Screen.width, h = Screen.height;
            UiKit.Fill(new Rect(0f, 0f, w, h), new Color(0f, 0f, 0f, 0.25f));

            int n = Mathf.CeilToInt(game.Countdown);
            string text = n > 0 ? n.ToString() : "LOS!";

            // Jede Sekunde faellt die Zahl kurz gross herein.
            float frac = game.Countdown - Mathf.Floor(game.Countdown);
            int size = Mathf.RoundToInt(Mathf.Lerp(150f, 230f, frac) * Mathf.Clamp(Screen.height / 900f, 0.6f, 1.6f));
            var style = new GUIStyle(UiKit.Title) { fontSize = size };

            UiKit.Shadowed(new Rect(0f, 0f, w, h), text, style, Color.white);
            GUI.color = Color.white;
        }

        private static void DrawTimeUp()
        {
            float w = Screen.width, h = Screen.height;
            UiKit.Fill(new Rect(0f, 0f, w, h), new Color(0f, 0f, 0f, 0.3f));

            var style = new GUIStyle(UiKit.Title) { fontSize = Mathf.RoundToInt(110f * Mathf.Clamp(h / 900f, 0.6f, 1.6f)) };
            UiKit.Shadowed(new Rect(0f, 0f, w, h), "ZEIT ABGELAUFEN!", style, Color.white);
            GUI.color = Color.white;
        }

        // --- Siegerpodest ---

        private void DrawPodium(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            float scale = MenuScale();
            float cx = w * 0.5f;
            var ranking = game.Ranking();
            bool podium = game.PodiumActive;

            // Mit Podest: nur ein leichter Rand, die 3D-Szene bleibt zu sehen.
            Backdrop(w, h, podium ? 0.0f : 0.72f);

            var winner = ranking.Count > 0 ? ranking[0] : null;
            bool tie = winner != null && ranking.Count > 1 && ranking[1].Points == winner.Points
                       && Mathf.Approximately(ranking[1].LastDeliveryTime, winner.LastDeliveryTime);
            bool someoneWon = winner != null && winner.Points > 0 && !tie;

            if (podium && someoneWon) DrawConfetti(w, h);

            UiKit.Shadowed(new Rect(0f, 16f, w, 36f), "R U N D E   V O R B E I", UiKit.Big, UiKit.Accent);

            string headline = winner == null || winner.Points == 0
                ? "Niemand hat geliefert."
                : tie ? "Unentschieden!" : winner.Name + " gewinnt!";
            var headlineStyle = new GUIStyle(UiKit.Title) { fontSize = 64 };
            Color headlineColor = someoneWon ? Color.Lerp(winner.Color, Color.white, 0.55f) : Color.white;
            UiKit.Shadowed(new Rect(0f, 42f, w, 90f), headline, headlineStyle, headlineColor);

            // Namensschilder ueber den Wagen auf dem Podest.
            if (podium)
            {
                foreach (var p in ranking)
                {
                    if (!game.PodiumScreenPoint(p, out Vector2 screen)) continue;

                    float vx = screen.x / scale;
                    float vy = screen.y / scale;
                    bool first = p.PodiumRank == 0 && someoneWon;
                    var tag = new Rect(vx - 105f, vy - 58f, 210f, 58f);

                    UiKit.Card(tag);
                    UiKit.Fill(new Rect(tag.x, tag.y + 6f, 6f, tag.height - 12f), p.Color);
                    if (first) UiKit.Fill(new Rect(tag.x, tag.y - 3f, tag.width, 3f), UiKit.Gold);

                    UiKit.Tint(first ? UiKit.Gold : new Color(1f, 1f, 1f, 0.85f));
                    GUI.Label(new Rect(tag.x + 14f, tag.y + 2f, 40f, 34f), (p.PodiumRank + 1) + ".", UiKit.Heading);
                    UiKit.Tint(UiKit.Light(p.Color));
                    GUI.Label(new Rect(tag.x + 48f, tag.y + 2f, tag.width - 52f, 34f), p.Name, UiKit.Heading);
                    UiKit.Tint(Color.white);
                    GUI.Label(new Rect(tag.x + 14f, tag.y + 32f, tag.width - 20f, 22f),
                        p.Points + (p.Points == 1 ? " Punkt" : " Punkte") + "   |   " + p.Delivered + " geliefert", _tagStyle);
                }
            }
            else
            {
                // Ohne Podest: einfache Rangliste in der Mitte.
                float rowWidth = 640f;
                for (int i = 0; i < ranking.Count; i++)
                {
                    var p = ranking[i];
                    var row = new Rect(cx - rowWidth * 0.5f, 190f + i * 72f, rowWidth, 62f);

                    UiKit.Card(row);
                    UiKit.Fill(new Rect(row.x + 14f, row.y + 12f, 8f, 38f), p.Color);
                    UiKit.Tint(UiKit.Gold);
                    GUI.Label(new Rect(row.x + 36f, row.y, 70f, row.height), (i + 1) + ".", new GUIStyle(UiKit.Big) { fontSize = 40 });
                    UiKit.Tint(UiKit.Light(p.Color));
                    GUI.Label(new Rect(row.x + 120f, row.y, 250f, row.height), p.Name, UiKit.Heading);
                    UiKit.Tint(Color.white);
                    GUI.Label(new Rect(row.xMax - 200f, row.y, 190f, row.height),
                        p.Points + (p.Points == 1 ? " Punkt" : " Punkte"), UiKit.Body);
                }
            }

            // Knoepfe nebeneinander unten.
            string[] labels = IsClient(game)
                ? new[] { "Verlassen" }
                : new[] { "Nochmal", game.Role == NetRole.Host ? "Zum Warteraum" : "Zur Lobby", "Hauptmenü" };

            const float bw = 290f, bh = 56f, gap = 16f;
            float totalWidth = labels.Length * bw + (labels.Length - 1) * gap;
            float by = h - bh - 36f;
            int clicked = -1;

            if (IsClient(game))
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.8f));
                GUI.Label(new Rect(0f, by - 34f, w, 26f), "Der Host startet die nächste Runde.", UiKit.Small);
            }

            for (int i = 0; i < labels.Length; i++)
            {
                var rect = new Rect(cx - totalWidth * 0.5f + i * (bw + gap), by, bw, bh);
                if (UiKit.DrawButton(rect, labels[i], HoverSelect(Mode.Finished, rect, i))) clicked = i;
            }

            if (clicked >= 0)
            {
                _selected = clicked;
                Activate(game, Mode.Finished, clicked);
            }
        }

        /// <summary>Konfetti regnet bunt vom Himmel (rein rechnerisch, ohne Partikelsystem).</summary>
        private static void DrawConfetti(float w, float h)
        {
            Matrix4x4 saved = GUI.matrix;
            float t = Time.unscaledTime;

            for (int i = 0; i < 110; i++)
            {
                float a = Hash(i * 1.37f), b = Hash(i * 7.11f + 3f), c = Hash(i * 2.93f + 9f);

                float fall = (t * (0.10f + 0.14f * a) + b) % 1f;
                float x = a * w + Mathf.Sin(t * (1.1f + c) + i) * 26f;
                float y = fall * (h + 40f) - 20f;
                float angle = t * (60f + 240f * c) + i * 37f;

                Color color = WarehouseColors.PlayerColors[i % WarehouseColors.PlayerColorCount];
                if (i % 5 == 0) color = UiKit.Gold;

                GUI.matrix = RotatedAbout(saved, angle, new Vector2(x, y));
                UiKit.Fill(new Rect(x - 5f, y - 8f, 10f, 16f), color);
            }

            GUI.matrix = saved;
            GUI.color = Color.white;
        }

        /// <summary>
        /// Drehung um einen Punkt in den Koordinaten der aktuellen Oberflaeche (vor der Skalierung).
        /// GUIUtility.RotateAroundPivot erwartet den Punkt dagegen in Bildschirmkoordinaten und verrutscht,
        /// sobald GUI.matrix skaliert ist.
        /// </summary>
        private static Matrix4x4 RotatedAbout(Matrix4x4 baseMatrix, float angle, Vector2 pivot)
        {
            return baseMatrix
                   * Matrix4x4.TRS(pivot, Quaternion.Euler(0f, 0f, angle), Vector3.one)
                   * Matrix4x4.TRS(-pivot, Quaternion.identity, Vector3.one);
        }

        private static float Hash(float x)
        {
            float s = Mathf.Sin(x * 12.9898f) * 43758.5453f;
            return s - Mathf.Floor(s);
        }

        // --- Pause ---

        private void DrawPause(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, game.Role == NetRole.Offline ? 0.62f : 0.45f);

            float cx = w * 0.5f;
            UiKit.Shadowed(new Rect(0f, 190f, w, 120f), "PAUSE", UiKit.Title, Color.white);

            if (game.Role != NetRole.Offline)
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
                GUI.Label(new Rect(0f, 300f, w, 26f), "Online läuft das Spiel für alle weiter.", UiKit.BodyCenter);
            }

            string[] labels = { "Weiter", game.Role == NetRole.Offline ? "Hauptmenü" : "Spiel verlassen" };
            const float bw = 380f, bh = 56f, gap = 14f;
            int clicked = -1;

            for (int i = 0; i < labels.Length; i++)
            {
                var rect = new Rect(cx - bw * 0.5f, 350f + i * (bh + gap), bw, bh);
                if (UiKit.DrawButton(rect, labels[i], HoverSelect(Mode.Pause, rect, i))) clicked = i;
            }

            UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
            GUI.Label(new Rect(0f, h - 46f, w, 26f), "Esc / B: weiterspielen", UiKit.Small);

            if (clicked >= 0)
            {
                _selected = clicked;
                Activate(game, Mode.Pause, clicked);
            }
        }
    }
}

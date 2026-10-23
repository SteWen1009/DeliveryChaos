using System.Collections.Generic;
using UnityEngine;
using UnityEngine.InputSystem;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Die gesamte Oberflaeche der Lagerhalle (OnGUI): Lobby mit Einstellungen, Online-Menues,
    /// die Anzeigen in jedem Spielerbild, Punktetafel, Countdown, Pause und die Rangliste am Ende.
    /// Bedienung der Menues: Maus, Pfeiltasten/WASD + Enter, Controller (Steuerkreuz, A) - Esc/B zurueck.
    /// F3 zeigt die Bildrate.
    /// </summary>
    public class WarehouseHud : MonoBehaviour
    {
        private enum Mode { None, Lobby, OnlineChoose, OnlineJoin, HostRoom, ClientRoom, Pause, Finished }
        private enum OnlinePage { None, Choose, Join }

        private const float RankingDelay = 1.6f;
        private const int MaxRoomRows = 5;
        private const string PrefsName = "DeliveryChaos.Name";
        private const string PrefsIp = "DeliveryChaos.WH.Ip";
        private const string NameField = "nameField";
        private const string IpField = "ipField";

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

            if (game.State == RoundState.Finished && Time.unscaledTime - game.FinishedAt > RankingDelay) return Mode.Finished;
            return Mode.None;
        }

        private static bool IsClient(WarehouseGame game) { return game.Role == NetRole.Client; }

        private int ItemCount(WarehouseGame game, Mode mode)
        {
            switch (mode)
            {
                case Mode.Lobby: return 6;          // Spieler, Computergegner, Rundenzeit, Start, Online, Zurueck
                case Mode.OnlineChoose: return 5;   // Name, Steuerung, Hosten, Beitreten, Zurueck
                case Mode.OnlineJoin: return 3 + Mathf.Min(MaxRoomRows, game.Net.Browser.Rooms.Count);   // Code/IP, Verbinden, Zurueck, offene Spiele
                case Mode.HostRoom: return 4;       // Computergegner, Rundenzeit, Start, Beenden
                case Mode.ClientRoom: return 1;     // Verlassen
                case Mode.Pause: return 2;
                case Mode.Finished: return IsClient(game) ? 1 : 3;
                default: return 0;
            }
        }

        private static string FieldFor(Mode mode, int index)
        {
            if (mode == Mode.OnlineChoose && index == 0) return NameField;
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
                case Mode.Lobby: return 3;
                case Mode.OnlineChoose: return 2;
                case Mode.OnlineJoin: return 0;
                case Mode.HostRoom: return 2;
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
                    if (index == 0) game.ChangePlayerCount(delta);
                    else if (index == 1) game.ChangeBots(delta);
                    else if (index == 2) game.ChangeDuration(delta);
                    break;

                case Mode.OnlineChoose:
                    if (index == 1) game.OnlineUseGamepad = !game.OnlineUseGamepad && HasGamepad();
                    break;

                case Mode.HostRoom:
                    if (index == 0) game.ChangeBots(delta);
                    else if (index == 1) game.ChangeDuration(delta);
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
                    if (index == 0) game.ChangePlayerCount(game.SelectedPlayers >= game.MaxPlayers ? -game.MaxPlayers : 1);
                    else if (index == 1) game.ChangeBots(game.SelectedBots >= game.MaxBots ? -game.MaxBots : 1);
                    else if (index == 2) game.ChangeDuration(1);
                    else if (index == 3) game.BeginRound();
                    else if (index == 4) { _onlinePage = OnlinePage.Choose; }
                    else game.LoadMainMenu();
                    break;

                case Mode.OnlineChoose:
                    if (index == 0) { SelectIndex(mode, 2); }
                    else if (index == 1) Adjust(game, mode, 1, 1);
                    else if (index == 2) StartHosting(game);
                    else if (index == 3) { _onlinePage = OnlinePage.Join; }
                    else _onlinePage = OnlinePage.None;
                    break;

                case Mode.OnlineJoin:
                    if (index == 0 || index == 1) StartJoining(game);
                    else if (index == 2) _onlinePage = OnlinePage.Choose;
                    else JoinRoom(game, index - 3);
                    break;

                case Mode.HostRoom:
                    if (index == 0) game.ChangeBots(game.SelectedBots >= game.MaxBots ? -game.MaxBots : 1);
                    else if (index == 1) game.ChangeDuration(1);
                    else if (index == 2) game.BeginRound();
                    else { game.LeaveOnline(); _onlinePage = OnlinePage.Choose; }
                    break;

                case Mode.ClientRoom:
                    game.LeaveOnline();
                    _onlinePage = OnlinePage.Join;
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
            EnsureFieldStyle();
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
                    case Mode.HostRoom: DrawHostRoom(game); break;
                    case Mode.ClientRoom: DrawClientRoom(game); break;
                    default: DrawLobby(game); break;
                }
            }
            else
            {
                DrawRound(game);
            }

            if (mode == Mode.Finished) DrawRanking(game);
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

        private void EnsureFieldStyle()
        {
            if (_field != null) return;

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

        // --- Lobby (lokal) ---

        private void DrawLobby(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, 0.38f);

            float cx = w * 0.5f;

            Header(w, "D E R   L A G E R - W E T T S T R E I T", "PAKET-RUSH");

            UiKit.Tint(new Color(1f, 1f, 1f, 0.82f));
            GUI.Label(new Rect(0f, 176f, w, 30f),
                "Hol ein Paket und bring es zur Station mit derselben Zahl. Wer die meisten liefert, gewinnt.",
                UiKit.BodyCenter);

            if (!string.IsNullOrEmpty(game.Net.LastError))
            {
                UiKit.Tint(new Color(1f, 0.55f, 0.5f));
                GUI.Label(new Rect(0f, 204f, w, 26f), game.Net.LastError, UiKit.BodyCenter);
            }

            // --- Einstellungen und Knoepfe ---
            const float bw = 560f, bh = 50f, gap = 11f;
            float top = 234f;
            float x = cx - bw * 0.5f;
            int clickedItem = -1;
            int adjustPlayers = 0, adjustBots = 0, adjustTime = 0;

            DrawSelectorRow(Mode.Lobby, new Rect(x, top, bw, bh), 0, "Spieler",
                game.SelectedPlayers + " von " + game.MaxPlayers, ref adjustPlayers, ref clickedItem);

            DrawSelectorRow(Mode.Lobby, new Rect(x, top + (bh + gap), bw, bh), 1, "Computergegner",
                game.SelectedBots == 0 ? "keine" : game.SelectedBots.ToString(), ref adjustBots, ref clickedItem);

            DrawSelectorRow(Mode.Lobby, new Rect(x, top + 2 * (bh + gap), bw, bh), 2, "Rundenzeit",
                Mathf.RoundToInt(game.DurationSeconds / 60f) + " Minuten", ref adjustTime, ref clickedItem);

            var start = new Rect(x, top + 3 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(start, "Runde starten", HoverSelect(Mode.Lobby, start, 3))) clickedItem = 3;

            var online = new Rect(x, top + 4 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(online, "Online spielen", HoverSelect(Mode.Lobby, online, 4))) clickedItem = 4;

            var backRect = new Rect(x, top + 5 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(backRect, "Zurück zum Hauptmenü", HoverSelect(Mode.Lobby, backRect, 5))) clickedItem = 5;

            // Klicks erst nach dem Zeichnen auswerten - sie koennen Szene oder Zustand wechseln.
            if (adjustPlayers != 0) game.ChangePlayerCount(adjustPlayers);
            if (adjustBots != 0) game.ChangeBots(adjustBots);
            if (adjustTime != 0) game.ChangeDuration(adjustTime);
            if (clickedItem >= 3)
            {
                _selected = clickedItem;
                Activate(game, Mode.Lobby, clickedItem);
                return;
            }

            // --- Wer spielt womit ---
            float listTop = top + 6 * (bh + gap) + 10f;
            float listWidth = 1240f;
            float lx = cx - listWidth * 0.5f;

            for (int i = 0; i < game.SelectedPlayers && i < game.Slots.Count; i++)
            {
                var slot = game.Slots[i];
                float y = listTop + i * 34f;

                UiKit.Fill(new Rect(lx, y + 4f, 8f, 24f), WarehouseColors.PlayerColors[i]);

                UiKit.Tint(Color.white);
                GUI.Label(new Rect(lx + 18f, y, 150f, 32f), "Spieler " + (i + 1), UiKit.Heading);
                UiKit.Tint(UiKit.Accent);
                GUI.Label(new Rect(lx + 150f, y, 190f, 32f), slot.Label, UiKit.Heading);
                UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
                GUI.Label(new Rect(lx + 340f, y, listWidth - 340f, 32f), slot.Help, UiKit.Body);
            }

            for (int b = 0; b < game.SelectedBots; b++)
            {
                int index = game.SelectedPlayers + b;
                float y = listTop + index * 34f;

                UiKit.Fill(new Rect(lx, y + 4f, 8f, 24f), WarehouseColors.PlayerColors[index % WarehouseColors.PlayerColors.Length]);
                UiKit.Tint(Color.white);
                GUI.Label(new Rect(lx + 18f, y, 150f, 32f), "Bot " + (b + 1), UiKit.Heading);
                UiKit.Tint(UiKit.Accent);
                GUI.Label(new Rect(lx + 150f, y, 190f, 32f), "Computer", UiKit.Heading);
                UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
                GUI.Label(new Rect(lx + 340f, y, listWidth - 340f, 32f), "fährt selbstständig und sucht sich Pakete", UiKit.Body);
            }

            UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
            GUI.Label(new Rect(0f, h - 50f, w, 26f),
                "W / S wählen     A / D ändern     Enter / A bestätigen     Esc zurück     F3 Bildrate", UiKit.Small);
        }

        private void DrawSelectorRow(Mode mode, Rect row, int index, string label, string value, ref int adjust, ref int clicked)
        {
            bool selected = HoverSelect(mode, row, index);

            UiKit.Tint(Color.white);
            // Hintergrund in Button-Optik, aber nur Anzeige: die kleinen Knoepfe rechts sind klickbar.
            GUI.Box(row, GUIContent.none, selected ? UiKit.ButtonSelected : UiKit.Button);

            var textColor = selected ? new Color(0.04f, 0.08f, 0.14f) : Color.white;
            var left = new GUIStyle(UiKit.Heading) { fontSize = 24 };
            UiKit.Tint(textColor);
            GUI.Label(new Rect(row.x + 22f, row.y, 260f, row.height), label, left);

            var valueStyle = new GUIStyle(UiKit.Heading) { alignment = TextAnchor.MiddleCenter, fontSize = 24 };
            GUI.Label(new Rect(row.xMax - 270f, row.y, 160f, row.height), value, valueStyle);

            var minus = new Rect(row.xMax - 320f, row.y + 8f, 44f, row.height - 16f);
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
                "Einer erstellt ein Spiel, die anderen (bis zu 3) verbinden sich mit seiner Adresse.", UiKit.BodyCenter);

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
            var label = new GUIStyle(UiKit.Heading) { fontSize = 24 };
            UiKit.Tint(selected ? new Color(0.04f, 0.08f, 0.14f) : Color.white);
            GUI.Label(new Rect(control.x + 22f, control.y, 220f, control.height), "Steuerung", label);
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

                string text = room.HostName + "   " + room.Players + (room.Players == 1 ? " Spieler" : " Spieler")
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

        private void DrawHostRoom(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, 0.5f);

            float cx = w * 0.5f;
            var net = game.Net;
            Header(w, "D E I N   S P I E L   L A E U F T", "WARTERAUM");

            // Spielcode: Den sagt man den Mitspielern. Sie finden das Spiel damit (oder in der Liste) in jedem Netzwerk.
            UiKit.Tint(new Color(1f, 1f, 1f, 0.82f));
            GUI.Label(new Rect(0f, 170f, w, 28f), "Spielcode - sag ihn deinen Mitspielern:", UiKit.BodyCenter);

            string code = net.RoomCode;
            var codeStyle = new GUIStyle(UiKit.Title) { fontSize = 70 };
            UiKit.Shadowed(new Rect(0f, 190f, w, 84f), code != null ? RoomCodes.Pretty(code) : "...", codeStyle, UiKit.Gold);

            UiKit.Tint(code != null ? new Color(0.6f, 1f, 0.6f) : new Color(1f, 0.85f, 0.5f));
            GUI.Label(new Rect(0f, 272f, w, 24f),
                code != null
                    ? "Dein Spiel steht auch in der Liste \"Spiel beitreten\" - es braucht keine Router-Einstellung."
                    : "Verbindung zum Vermittlungsserver: " + net.RelayStatus, UiKit.Small);

            // Direkter Weg im selben Netzwerk
            var addresses = OnlineSession.LocalAddresses();
            if (net.DirectJoinPossible && addresses.Count > 0)
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
                GUI.Label(new Rect(0f, 294f, w, 22f),
                    "Im selben WLAN / Netzwerk geht auch die IP:  " + string.Join("  |  ", addresses), UiKit.Small);
            }

            // Mitspieler
            float listWidth = 560f;
            float lx = cx - listWidth * 0.5f;
            float y = 330f;

            var names = new List<string> { net.MyName + "  (du, Host)" };
            foreach (var client in net.Clients) if (client.Greeted) names.Add(client.Name);

            for (int i = 0; i < 4; i++)
            {
                var row = new Rect(lx, y + i * 38f, listWidth, 32f);
                UiKit.Card(row);

                if (i < names.Count)
                {
                    UiKit.Fill(new Rect(row.x + 12f, row.y + 5f, 7f, 22f), WarehouseColors.PlayerColors[i]);
                    UiKit.Tint(Color.white);
                    GUI.Label(new Rect(row.x + 30f, row.y, row.width - 40f, row.height), names[i], UiKit.Heading);
                }
                else
                {
                    UiKit.Tint(new Color(1f, 1f, 1f, 0.35f));
                    GUI.Label(new Rect(row.x + 30f, row.y, row.width - 40f, row.height),
                        i - names.Count < game.SelectedBots ? "Computergegner" : "wartet auf Mitspieler ...", UiKit.Heading);
                }
            }

            // Einstellungen und Knoepfe
            const float bw = 560f, bh = 48f, gap = 10f;
            float top = y + 4 * 38f + 12f;
            float x = cx - bw * 0.5f;
            int clickedItem = -1;
            int adjustBots = 0, adjustTime = 0;

            DrawSelectorRow(Mode.HostRoom, new Rect(x, top, bw, bh), 0, "Computergegner",
                game.SelectedBots == 0 ? "keine" : game.SelectedBots.ToString(), ref adjustBots, ref clickedItem);
            DrawSelectorRow(Mode.HostRoom, new Rect(x, top + (bh + gap), bw, bh), 1, "Rundenzeit",
                Mathf.RoundToInt(game.DurationSeconds / 60f) + " Minuten", ref adjustTime, ref clickedItem);

            var start = new Rect(x, top + 2 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(start, "Runde starten", HoverSelect(Mode.HostRoom, start, 2))) clickedItem = 2;

            var end = new Rect(x, top + 3 * (bh + gap), bw, bh);
            if (UiKit.DrawButton(end, "Spiel beenden", HoverSelect(Mode.HostRoom, end, 3))) clickedItem = 3;

            if (adjustBots != 0) game.ChangeBots(adjustBots);
            if (adjustTime != 0) game.ChangeDuration(adjustTime);
            if (clickedItem >= 2)
            {
                _selected = clickedItem;
                Activate(game, Mode.HostRoom, clickedItem);
                return;
            }

            UiKit.Tint(new Color(1f, 1f, 1f, 0.5f));
            GUI.Label(new Rect(0f, h - 44f, w, 26f),
                "Mitspieler: Hauptmenü, Mehrspieler, Online spielen, Spiel beitreten - dann dein Spiel anklicken oder den Code eintippen.", UiKit.Small);
        }

        private void DrawClientRoom(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, 0.5f);

            float cx = w * 0.5f;
            var net = game.Net;

            Header(w, "O N L I N E", net.Phase == NetPhase.Connecting ? "VERBINDE ..." : "WARTERAUM");

            if (net.Phase == NetPhase.Connecting)
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.82f));
                GUI.Label(new Rect(0f, 190f, w, 30f), "Verbinde mit " + net.HostAddress + " ...", UiKit.BodyCenter);
            }
            else
            {
                UiKit.Tint(new Color(0.6f, 1f, 0.6f));
                GUI.Label(new Rect(0f, 184f, w, 30f), "Verbunden! Der Host startet die Runde.", UiKit.BodyCenter);

                float listWidth = 560f;
                float lx = cx - listWidth * 0.5f;
                var names = net.LobbyView.Names;

                for (int i = 0; i < 4; i++)
                {
                    var row = new Rect(lx, 240f + i * 40f, listWidth, 34f);
                    UiKit.Card(row);

                    if (i < names.Count)
                    {
                        UiKit.Fill(new Rect(row.x + 12f, row.y + 6f, 7f, 22f), WarehouseColors.PlayerColors[i]);
                        UiKit.Tint(Color.white);
                        string suffix = i == 0 ? "  (Host)" : (i == net.MyId ? "  (du)" : "");
                        GUI.Label(new Rect(row.x + 30f, row.y, row.width - 40f, row.height), names[i] + suffix, UiKit.Heading);
                    }
                    else
                    {
                        UiKit.Tint(new Color(1f, 1f, 1f, 0.35f));
                        GUI.Label(new Rect(row.x + 30f, row.y, row.width - 40f, row.height),
                            i - names.Count < net.LobbyView.Bots ? "Computergegner" : "frei", UiKit.Heading);
                    }
                }

                UiKit.Tint(new Color(1f, 1f, 1f, 0.75f));
                GUI.Label(new Rect(0f, 410f, w, 28f),
                    "Rundenzeit: " + Mathf.RoundToInt(net.LobbyView.Duration / 60f) + " Minuten", UiKit.BodyCenter);
            }

            var leave = new Rect(cx - 280f, 480f, 560f, 56f);
            if (UiKit.DrawButton(leave, net.Phase == NetPhase.Connecting ? "Abbrechen" : "Verlassen", HoverSelect(Mode.ClientRoom, leave, 0)))
            {
                _selected = 0;
                Activate(game, Mode.ClientRoom, 0);
            }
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
            if (game.State == RoundState.Finished && CurrentMode(game) != Mode.Finished) DrawTimeUp();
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
            GUI.Label(new Rect(namePanel.x + 28f, namePanel.y + 34f, 190f, 38f), "Pakete: " + player.Points, points);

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
                GUI.Label(carryPanel, "Hol dir ein Paket!", UiKit.BodyCenter);
            }

            // --- Pfeil zum Ziel ---
            if (game.State == RoundState.Playing)
                DrawArrow(player, r, s);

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

        /// <summary>Pfeil ueber dem eigenen Wagen: zeigt zur Station (mit Paket) oder zum naechsten Paket (ohne).</summary>
        private static void DrawArrow(PlayerData player, Rect view, float s)
        {
            if (player.Camera == null) return;

            Vector3 target;
            Color color;
            string label;

            if (player.Carrying != null)
            {
                var station = DeliveryStation.Find(player.Carrying.Number);
                if (station == null) return;
                target = station.transform.position;
                color = WarehouseColors.ForNumber(player.Carrying.Number);
                label = "Station " + player.Carrying.Number;
            }
            else
            {
                WarehousePackage nearest = null;
                float best = float.MaxValue;
                Vector3 from = player.Cart.transform.position;

                foreach (var package in WarehousePackage.All)
                {
                    if (!package.IsFree) continue;

                    // Ein Express-Paket zaehlt dreifach und lockt schon aus doppelter Entfernung.
                    float d = (package.transform.position - from).sqrMagnitude * (package.IsExpress ? 0.25f : 1f);
                    if (d < best) { best = d; nearest = package; }
                }

                if (nearest == null) return;
                target = nearest.transform.position;
                color = nearest.IsExpress ? WarehouseColors.Gold : WarehouseColors.ForNumber(nearest.Number);
                label = nearest.IsExpress ? "EXPRESS-Paket" : "nächstes Paket";
            }

            Vector3 toTarget = target - player.Cart.transform.position;
            float distance = new Vector3(toTarget.x, 0f, toTarget.z).magnitude;

            Vector3 forward = player.Camera.transform.forward;
            forward.y = 0f;
            toTarget.y = 0f;
            if (forward.sqrMagnitude < 0.0001f || toTarget.sqrMagnitude < 0.0001f) return;

            float angle = Vector3.SignedAngle(forward, toTarget, Vector3.up);

            // Der Pfeil schwebt ueber dem eigenen Wagen (nicht darauf), mit der Entfernung darueber.
            Vector3 head = player.Camera.WorldToScreenPoint(player.Cart.transform.position + Vector3.up * 2.2f);
            if (head.z <= 0f) return;

            var center = new Vector2((head.x - view.x) / s, (Screen.height - head.y - view.y) / s - 44f);
            center.x = Mathf.Clamp(center.x, 110f, view.width / s - 110f);
            center.y = Mathf.Clamp(center.y, 215f, view.height / s - 60f);

            Matrix4x4 saved = GUI.matrix;

            UiKit.Tint(new Color(0f, 0f, 0f, 0.5f));
            GUIUtility.RotateAroundPivot(angle, center);
            GUI.DrawTexture(new Rect(center.x - 34f, center.y - 34f, 68f, 68f), UiKit.Arrow);
            UiKit.Tint(color);
            GUI.DrawTexture(new Rect(center.x - 30f, center.y - 30f, 60f, 60f), UiKit.Arrow);
            GUI.matrix = saved;

            var panel = new Rect(center.x - 100f, center.y - 66f, 200f, 32f);
            UiKit.Tint(new Color(0f, 0f, 0f, 0.55f));
            GUI.DrawTexture(panel, Texture2D.whiteTexture);
            UiKit.Tint(Color.white);
            GUI.Label(panel, label + "  " + Mathf.RoundToInt(distance) + " m", UiKit.Small);
        }

        /// <summary>Kleine Punktetafel: allein unter der Zeit, zu mehreren unten in der Bildschirmmitte.</summary>
        private static void DrawScoreboardPanel(WarehouseGame game, int humans)
        {
            GUI.matrix = Matrix4x4.identity;

            var ranking = game.Ranking();
            const float rowHeight = 30f, width = 230f;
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
                GUI.Label(new Rect(panel.x + 50f, ry, 120f, rowHeight), p.Name, name);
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
            GUI.Label(new Rect(0f, 28f, lw, 40f), "ZWISCHENSTAND", UiKit.Big);

            var ranking = game.Ranking();
            for (int i = 0; i < ranking.Count; i++)
            {
                var p = ranking[i];
                float y = 90f + i * 52f;
                var row = new Rect(lw * 0.5f - 230f, y, 460f, 46f);

                UiKit.Card(row);
                UiKit.Fill(new Rect(row.x + 12f, row.y + 9f, 7f, 28f), p.Color);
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

        // --- Ranking ---

        private void DrawRanking(WarehouseGame game)
        {
            PushMenuMatrix(out float w, out float h);
            Backdrop(w, h, 0.72f);

            float cx = w * 0.5f;
            var ranking = game.Ranking();

            UiKit.Shadowed(new Rect(0f, 40f, w, 40f), "R U N D E   V O R B E I", UiKit.Big, UiKit.Accent);
            UiKit.Shadowed(new Rect(0f, 78f, w, 110f), "RANGLISTE", UiKit.Title, Color.white);

            if (ranking.Count > 0)
            {
                var winner = ranking[0];
                bool tie = ranking.Count > 1 && ranking[1].Points == winner.Points
                           && Mathf.Approximately(ranking[1].LastDeliveryTime, winner.LastDeliveryTime);

                string headline = winner.Points == 0
                    ? "Niemand hat ein Paket geliefert."
                    : tie ? "Unentschieden!" : winner.Name + " gewinnt!";

                UiKit.Tint(winner.Points == 0 ? Color.white : UiKit.Light(winner.Color));
                GUI.Label(new Rect(0f, 194f, w, 36f), headline, UiKit.Big);
            }

            Color[] medals =
            {
                UiKit.Gold,
                new Color(0.80f, 0.83f, 0.88f),
                new Color(0.80f, 0.52f, 0.30f),
                new Color(0.55f, 0.58f, 0.65f)
            };

            float rowWidth = 640f;
            for (int i = 0; i < ranking.Count; i++)
            {
                var p = ranking[i];
                var row = new Rect(cx - rowWidth * 0.5f, 250f + i * 72f, rowWidth, 62f);

                UiKit.Card(row);
                UiKit.Fill(new Rect(row.x + 14f, row.y + 12f, 8f, 38f), p.Color);

                var place = new GUIStyle(UiKit.Big) { fontSize = 40 };
                UiKit.Tint(medals[Mathf.Min(i, medals.Length - 1)]);
                GUI.Label(new Rect(row.x + 36f, row.y, 70f, row.height), (i + 1) + ".", place);

                UiKit.Tint(UiKit.Light(p.Color));
                GUI.Label(new Rect(row.x + 120f, row.y, 250f, row.height), p.Name, UiKit.Heading);

                UiKit.Tint(Color.white);
                var count = new GUIStyle(UiKit.Big) { alignment = TextAnchor.MiddleRight, fontSize = 38 };
                GUI.Label(new Rect(row.xMax - 280f, row.y, 70f, row.height), p.Points.ToString(), count);
                UiKit.Tint(new Color(1f, 1f, 1f, 0.7f));
                GUI.Label(new Rect(row.xMax - 200f, row.y, 190f, row.height),
                    p.Points == 1 ? "Paket" : "Pakete", UiKit.Body);
            }

            float top = 250f + ranking.Count * 72f + 22f;
            string[] labels = IsClient(game)
                ? new[] { "Verlassen" }
                : new[] { "Nochmal", game.Role == NetRole.Host ? "Zum Warteraum" : "Zur Lobby", "Hauptmenü" };

            const float bw = 460f, bh = 56f, gap = 14f;
            int clicked = -1;

            if (IsClient(game))
            {
                UiKit.Tint(new Color(1f, 1f, 1f, 0.7f));
                GUI.Label(new Rect(0f, top - 8f, w, 26f), "Der Host startet die nächste Runde.", UiKit.Small);
                top += 24f;
            }

            for (int i = 0; i < labels.Length; i++)
            {
                var rect = new Rect(cx - bw * 0.5f, top + i * (bh + gap), bw, bh);
                if (UiKit.DrawButton(rect, labels[i], HoverSelect(Mode.Finished, rect, i))) clicked = i;
            }

            if (clicked >= 0)
            {
                _selected = clicked;
                Activate(game, Mode.Finished, clicked);
            }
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

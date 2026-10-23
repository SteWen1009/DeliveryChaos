using DeliveryChaos.Cart;
using DeliveryChaos.Core;
using DeliveryChaos.Items;
using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.SceneManagement;

namespace DeliveryChaos.UI
{
    /// <summary>
    /// Hauptmenue, Pausemenue und Steuerungsseite. Legt sich beim Start selbst an und
    /// zeichnet wie das HUD ueber Unitys Sofort-GUI (OnGUI), braucht also keine Szene.
    ///
    /// Hauptmenue: Die Welt laeuft dahinter weiter (die Kamera kreist um den Wagen), nur die
    /// Bombe ist eingefroren und der Wagen nimmt keine Eingaben an. "Spielen" setzt alles
    /// zurueck und startet frisch.
    /// Pause: Die Zeit steht (timeScale 0).
    ///
    /// Bedienung: Maus, Tastatur (W/S oder Pfeile, Enter, Esc) und Gamepad (Stick/Steuerkreuz, A, B).
    /// </summary>
    public class GameMenu : MonoBehaviour
    {
        private enum Page { None, Main, Pause, Controls }

        /// <summary>True, solange irgendein Menue offen ist - der Wagen ignoriert dann alle Eingaben.</summary>
        public static bool IsOpen { get; private set; }

        private const string BestKey = "DeliveryChaos.Best";

        private static readonly Color Accent = new Color(0.45f, 0.82f, 1f);
        private static readonly Color Hot = new Color(1f, 0.55f, 0.2f);
        private static readonly Color Navy = new Color(0.04f, 0.06f, 0.10f);

        private Page _page = Page.None;
        private Page _controlsBackTo = Page.Main;
        private int _selected;
        private bool _mouseActive;
        private float _openedAt;
        private float _orbit;
        private bool _orbiting;
        private bool _startedInFirstPerson;
        private int _best;

        private GameManager _game;
        private CartController _cart;
        private CartCameraRig _rig;

        private GUIStyle _title, _titleSmall, _tagline, _body, _small, _header;
        private GUIStyle _button, _buttonSelected, _chip, _panelBox;
        private Texture2D _roundDark, _roundAccent, _roundPanel, _roundChip;
        private Texture2D _vignette, _bomb, _glow;

        private static readonly string[] MainItems = { "Spielen", "Mehrspieler", "Steuerung", "Beenden" };
        private static readonly string[] PauseItems = { "Weiter", "Neustart", "Steuerung", "Hauptmenü", "Beenden" };
        private static readonly string[] ControlsItems = { "Zurück" };

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.SubsystemRegistration)]
        private static void ResetStatics()
        {
            IsOpen = false;
        }

        private static GameMenu _current;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            // AfterSceneLoad gilt nur fuer die erste Szene. Wechselt man spaeter zurueck (aus der
            // Lagerhalle ins Hauptmenue), muss das Menue bei jedem Szenenwechsel neu entstehen.
            SceneManager.sceneLoaded -= OnSceneLoaded;
            SceneManager.sceneLoaded += OnSceneLoaded;
            Create();
        }

        private static void OnSceneLoaded(Scene scene, LoadSceneMode mode)
        {
            Create();
        }

        private static void Create()
        {
            // Test- und Messlaeufe sollen ohne Menue direkt losfahren.
            foreach (var arg in System.Environment.GetCommandLineArgs())
            {
                if (arg == "-benchmark" || arg == "-drivetest" || arg == "-tour"
                    || arg == "-bridgetour" || arg == "-nomenu") return;
            }

            if (_current != null && _current.gameObject.scene == SceneManager.GetActiveScene()) return;
            new GameObject("GameMenu").AddComponent<GameMenu>();
        }

        private void Awake()
        {
            _current = this;
        }

        private void Start()
        {
            _game = FindFirstObjectByType<GameManager>();
            _cart = FindFirstObjectByType<CartController>();
            _rig = FindFirstObjectByType<CartCameraRig>();

            // Szenen ohne Spiel (Testszene) bekommen kein Menue.
            if (_game == null || _cart == null)
            {
                enabled = false;
                return;
            }

            _best = PlayerPrefs.GetInt(BestKey, 0);
            OpenMain(restart: false);
        }

        private void OnDestroy()
        {
            // Nur das aktuelle Menue raeumt auf - ein altes, spaet zerstoertes darf das neue nicht schliessen.
            if (_current != this) return;

            _current = null;
            if (IsOpen) CloseInternal();
        }

        // --- Seiten oeffnen und schliessen ---

        public void OpenMain(bool restart = true)
        {
            // Aus der Pause kommend steht der Wagen irgendwo - frisch an den Start setzen.
            if (restart) _game.Restart();

            IsOpen = true;
            _page = Page.Main;
            Select(0);

            Time.timeScale = 1f;
            Bomb.DebugFreeze = true;
            StartOrbit();
        }

        public void OpenPause()
        {
            IsOpen = true;
            _page = Page.Pause;
            Select(0);
            Time.timeScale = 0f;
        }

        public void OpenControls()
        {
            _controlsBackTo = _page == Page.Pause ? Page.Pause : Page.Main;
            _page = Page.Controls;
            Select(0);
        }

        private void Select(int index)
        {
            _selected = index;
            _openedAt = Time.unscaledTime;
        }

        public void StartGame()
        {
            StopOrbit();
            _game.Restart();
            Bomb.DebugFreeze = false;
            CloseInternal();
        }

        /// <summary>Wechselt in die Lagerhalle (geteilter Bildschirm, 1-4 Spieler).</summary>
        public void StartMultiplayer()
        {
            StopOrbit();
            Bomb.DebugFreeze = false;
            CloseInternal();
            SceneManager.LoadScene("Warehouse");
        }

        private void Resume()
        {
            CloseInternal();
        }

        private void CloseInternal()
        {
            IsOpen = false;
            _page = Page.None;
            Time.timeScale = 1f;
        }

        private void Quit()
        {
#if UNITY_EDITOR
            UnityEditor.EditorApplication.isPlaying = false;
#else
            Application.Quit();
#endif
        }

        // --- Kamera im Hauptmenue: langsam um den Wagen kreisen ---

        private void StartOrbit()
        {
            if (_rig == null || _orbiting) return;

            _startedInFirstPerson = _rig.View == CameraView.FirstPerson;
            if (_startedInFirstPerson) _rig.ToggleView();

            _orbit = 150f;
            _orbiting = true;
        }

        private void StopOrbit()
        {
            if (_rig == null || !_orbiting) return;

            _rig.DebugLook = null;
            if (_startedInFirstPerson && _rig.View == CameraView.ThirdPerson) _rig.ToggleView();
            _orbiting = false;
        }

        // --- Eingabe ---

        private void Update()
        {
            if (_game == null) return;

            if (_game.Score > _best)
            {
                _best = _game.Score;
                PlayerPrefs.SetInt(BestKey, _best);
                PlayerPrefs.Save();
            }

            var keyboard = Keyboard.current;
            var pad = Gamepad.current;

            if (_page == Page.None)
            {
                bool pause = (keyboard != null && keyboard.escapeKey.wasPressedThisFrame)
                             || (pad != null && pad.selectButton.wasPressedThisFrame);

                // Waehrend der Explosion laeuft Zeitlupe - dann nicht anhalten.
                if (pause && _game.State != GameState.Exploding) OpenPause();
                return;
            }

            if (_orbiting && _rig != null)
            {
                _orbit += 14f * Time.unscaledDeltaTime;
                _rig.DebugLook = new Vector2(_orbit, 14f);
            }

            if (Mouse.current != null && Mouse.current.delta.ReadValue().sqrMagnitude > 0.5f)
                _mouseActive = true;

            string[] items = CurrentItems();

            bool up = (keyboard != null && (keyboard.upArrowKey.wasPressedThisFrame || keyboard.wKey.wasPressedThisFrame))
                      || (pad != null && (pad.dpad.up.wasPressedThisFrame || pad.leftStick.up.wasPressedThisFrame));
            bool down = (keyboard != null && (keyboard.downArrowKey.wasPressedThisFrame || keyboard.sKey.wasPressedThisFrame))
                        || (pad != null && (pad.dpad.down.wasPressedThisFrame || pad.leftStick.down.wasPressedThisFrame));
            bool confirm = (keyboard != null && (keyboard.enterKey.wasPressedThisFrame
                                                 || keyboard.numpadEnterKey.wasPressedThisFrame
                                                 || keyboard.spaceKey.wasPressedThisFrame))
                           || (pad != null && pad.buttonSouth.wasPressedThisFrame);
            bool back = (keyboard != null && keyboard.escapeKey.wasPressedThisFrame)
                        || (pad != null && (pad.buttonEast.wasPressedThisFrame || pad.selectButton.wasPressedThisFrame));

            if (up) { _selected = (_selected + items.Length - 1) % items.Length; _mouseActive = false; }
            if (down) { _selected = (_selected + 1) % items.Length; _mouseActive = false; }

            if (confirm) Activate(_selected);
            else if (back) GoBack();
        }

        private string[] CurrentItems()
        {
            switch (_page)
            {
                case Page.Main: return MainItems;
                case Page.Pause: return PauseItems;
                default: return ControlsItems;
            }
        }

        private void GoBack()
        {
            switch (_page)
            {
                case Page.Controls:
                    _page = _controlsBackTo;
                    Select(2);
                    break;
                case Page.Pause:
                    Resume();
                    break;
            }
        }

        private void Activate(int index)
        {
            switch (_page)
            {
                case Page.Main:
                    if (index == 0) StartGame();
                    else if (index == 1) StartMultiplayer();
                    else if (index == 2) OpenControls();
                    else Quit();
                    break;

                case Page.Pause:
                    if (index == 0) Resume();
                    else if (index == 1) { _game.Restart(); Resume(); }
                    else if (index == 2) OpenControls();
                    else if (index == 3) OpenMain();
                    else Quit();
                    break;

                case Page.Controls:
                    GoBack();
                    break;
            }
        }

        // --- Zeichnen ---

        private void OnGUI()
        {
            if (_page == Page.None) return;

            EnsureStyles();
            GUI.depth = -100;

            float scale = Mathf.Clamp(Screen.height / 900f, 0.65f, 1.8f);
            Matrix4x4 previousMatrix = GUI.matrix;
            Color previousColor = GUI.color;
            GUI.matrix = Matrix4x4.Scale(new Vector3(scale, scale, 1f));

            float w = Screen.width / scale;
            float h = Screen.height / scale;
            float fade = Mathf.Clamp01((Time.unscaledTime - _openedAt) / 0.3f);

            DrawBackdrop(w, h, fade);

            switch (_page)
            {
                case Page.Main: DrawMain(w, h, fade); break;
                case Page.Pause: DrawPause(w, h, fade); break;
                case Page.Controls: DrawControls(w, h, fade); break;
            }

            GUI.matrix = previousMatrix;
            GUI.color = previousColor;
        }

        private void DrawBackdrop(float w, float h, float fade)
        {
            float dim = _page == Page.Main ? 0.35f : 0.62f;
            Tint(new Color(Navy.r, Navy.g, Navy.b, dim), fade);
            GUI.DrawTexture(new Rect(0f, 0f, w, h), Texture2D.whiteTexture);

            Tint(Color.white, fade);
            GUI.DrawTexture(new Rect(0f, 0f, w, h), _vignette, ScaleMode.StretchToFill);
        }

        private void DrawMain(float w, float h, float fade)
        {
            float cx = w * 0.5f;
            float t = Time.unscaledTime;

            // Bombe mit flackerndem Funken.
            float bob = Mathf.Sin(t * 2f) * 4f;
            var icon = new Rect(cx - 64f, 58f + bob, 128f, 128f);
            Tint(Color.white, fade);
            GUI.DrawTexture(icon, _bomb);

            float flicker = 0.75f + 0.25f * Mathf.PerlinNoise(t * 14f, 3.1f);
            var spark = new Vector2(icon.x + 88f, icon.y + 16f);
            float glow = 46f * flicker;
            Tint(new Color(1f, 0.55f, 0.15f, 0.9f * flicker), fade);
            GUI.DrawTexture(new Rect(spark.x - glow * 0.5f, spark.y - glow * 0.5f, glow, glow), _glow);
            Tint(new Color(1f, 0.95f, 0.7f, 1f), fade);
            GUI.DrawTexture(new Rect(spark.x - 7f, spark.y - 7f, 14f, 14f), _glow);

            Shadowed(new Rect(0f, 192f, w, 40f), "D  E  L  I  V  E  R  Y", _titleSmall, Accent, fade);
            Shadowed(new Rect(0f, 222f, w, 120f), "CHAOS", _title, Color.white, fade);

            Tint(new Color(1f, 1f, 1f, 0.75f), fade);
            GUI.Label(new Rect(0f, 332f, w, 30f), "Bring das Paket ans Ziel, bevor die Bombe hochgeht.", _tagline);

            DrawButtons(w, 392f, fade);

            if (_best > 0)
            {
                Tint(new Color(Hot.r, Hot.g, Hot.b, 0.95f), fade);
                GUI.Label(new Rect(0f, 392f + MainItems.Length * 70f + 6f, w, 28f),
                    "Bestleistung: " + _best + (_best == 1 ? " Lieferung" : " Lieferungen"), _tagline);
            }

            DrawHint(w, h, "W / S oder Pfeiltasten: wählen     Enter / A: bestätigen", fade);
        }

        private void DrawPause(float w, float h, float fade)
        {
            Shadowed(new Rect(0f, 150f, w, 110f), "PAUSE", _title, Color.white, fade);

            Tint(new Color(1f, 1f, 1f, 0.8f), fade);
            string line = "Lieferungen: " + _game.Score + "     Bestleistung: " + _best;
            GUI.Label(new Rect(0f, 262f, w, 30f), line, _tagline);

            DrawButtons(w, 330f, fade);
            DrawHint(w, h, "Esc / B: weiterspielen", fade);
        }

        private void DrawButtons(float w, float top, float fade)
        {
            string[] items = CurrentItems();
            const float bw = 340f, bh = 56f, gap = 14f;
            int clicked = -1;

            for (int i = 0; i < items.Length; i++)
            {
                var rect = new Rect((w - bw) * 0.5f, top + i * (bh + gap), bw, bh);

                if (_mouseActive && rect.Contains(Event.current.mousePosition) && _selected != i)
                    _selected = i;

                Tint(Color.white, fade);
                if (GUI.Button(rect, items[i], i == _selected ? _buttonSelected : _button))
                    clicked = i;
            }

            // Erst nach dem Zeichnen reagieren - die Aktion kann die Seite wechseln.
            if (clicked >= 0)
            {
                _selected = clicked;
                Activate(clicked);
            }
        }

        private void DrawControls(float w, float h, float fade)
        {
            Shadowed(new Rect(0f, 40f, w, 80f), "STEUERUNG", _titleSmall, Accent, fade);

            Tint(new Color(1f, 1f, 1f, 0.85f), fade);
            GUI.Label(new Rect(0f, 100f, w, 28f),
                "Fahre in den hellblauen Kreis. Jede Lieferung gibt eine neue, kürzere Zündschnur.", _tagline);

            const float panelW = 520f, gap = 30f;
            float x0 = (w - (panelW * 2f + gap)) * 0.5f;
            float y0 = 160f;

            string[,] keyboard =
            {
                { "W / S", "Gas  /  Bremse und Rückwärts" },
                { "A / D", "Lenken (auch im Stand)" },
                { "Leertaste", "Springen" },
                { "Maus gedrückt", "Umschauen" },
                { "C", "Kamera wechseln" },
                { "R", "Neustart" },
                { "M", "Musik an / aus" },
                { "Esc", "Pause" },
            };

            string[,] pad =
            {
                { "RT / LT", "Gas  /  Bremse und Rückwärts" },
                { "Linker Stick", "Lenken (auch im Stand)" },
                { "A", "Springen" },
                { "Rechter Stick", "Umschauen" },
                { "Y", "Kamera wechseln" },
                { "Start", "Neustart" },
                { "Back", "Pause" },
            };

            DrawCard(new Rect(x0, y0, panelW, 70f + keyboard.GetLength(0) * 42f), "TASTATUR", keyboard, fade);
            DrawCard(new Rect(x0 + panelW + gap, y0, panelW, 70f + keyboard.GetLength(0) * 42f), "CONTROLLER", pad, fade);

            DrawButtons(w, y0 + 70f + keyboard.GetLength(0) * 42f + 40f, fade);
            DrawHint(w, h, "Esc / B: zurück", fade);
        }

        private void DrawCard(Rect card, string heading, string[,] rows, float fade)
        {
            Tint(Color.white, fade);
            // Als Box mit Rahmen zeichnen: so bleiben die Ecken scharf, nur die Mitte wird gestreckt.
            GUI.Box(card, GUIContent.none, _panelBox);

            Tint(Accent, fade);
            GUI.Label(new Rect(card.x + 22f, card.y + 14f, card.width - 44f, 34f), heading, _header);

            for (int i = 0; i < rows.GetLength(0); i++)
            {
                float y = card.y + 62f + i * 42f;

                Tint(Color.white, fade);
                GUI.Label(new Rect(card.x + 20f, y, 170f, 34f), rows[i, 0], _chip);

                Tint(new Color(1f, 1f, 1f, 0.9f), fade);
                GUI.Label(new Rect(card.x + 206f, y, card.width - 214f, 34f), rows[i, 1], _body);
            }
        }

        private void DrawHint(float w, float h, string text, float fade)
        {
            Tint(new Color(1f, 1f, 1f, 0.5f), fade);
            GUI.Label(new Rect(0f, h - 46f, w, 26f), text, _small);
        }

        private void Shadowed(Rect rect, string text, GUIStyle style, Color color, float fade)
        {
            Tint(new Color(0f, 0f, 0f, 0.55f), fade);
            GUI.Label(new Rect(rect.x + 3f, rect.y + 4f, rect.width, rect.height), text, style);
            Tint(color, fade);
            GUI.Label(rect, text, style);
        }

        private static void Tint(Color color, float fade)
        {
            GUI.color = new Color(color.r, color.g, color.b, color.a * fade);
        }

        // --- Stile und Texturen (einmalig, in OnGUI weil GUI.skin dort erst bereitsteht) ---

        private void EnsureStyles()
        {
            if (_title != null) return;

            _roundDark = RoundedRect(new Color(0.07f, 0.10f, 0.15f, 0.82f), new Color(1f, 1f, 1f, 0.16f));
            _roundAccent = RoundedRect(Accent, new Color(1f, 1f, 1f, 0.55f));
            _roundPanel = RoundedRect(new Color(0.05f, 0.07f, 0.11f, 0.84f), new Color(1f, 1f, 1f, 0.12f));
            _roundChip = RoundedRect(new Color(1f, 1f, 1f, 0.13f), new Color(1f, 1f, 1f, 0.22f), 32, 8);
            _vignette = CreateVignette();
            _glow = CreateGlow();
            _bomb = CreateBomb();

            _title = Label(112, FontStyle.Bold, TextAnchor.MiddleCenter);
            _titleSmall = Label(34, FontStyle.Bold, TextAnchor.MiddleCenter);
            _tagline = Label(21, FontStyle.Normal, TextAnchor.MiddleCenter);
            _body = Label(20, FontStyle.Normal, TextAnchor.MiddleLeft);
            _header = Label(22, FontStyle.Bold, TextAnchor.MiddleLeft);
            _small = Label(15, FontStyle.Normal, TextAnchor.MiddleCenter);

            _chip = new GUIStyle(GUI.skin.label)
            {
                fontSize = 17,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleCenter,
                wordWrap = false,
                border = new RectOffset(10, 10, 10, 10)
            };
            _chip.normal.background = _roundChip;
            _chip.normal.textColor = Color.white;

            _panelBox = new GUIStyle { border = new RectOffset(16, 16, 16, 16) };
            _panelBox.normal.background = _roundPanel;

            _button = MakeButton(_roundDark, Color.white);
            _buttonSelected = MakeButton(_roundAccent, new Color(0.04f, 0.08f, 0.14f));
        }

        private static GUIStyle Label(int size, FontStyle fontStyle, TextAnchor anchor)
        {
            var style = new GUIStyle(GUI.skin.label)
            {
                fontSize = size,
                fontStyle = fontStyle,
                alignment = anchor,
                wordWrap = false
            };
            style.normal.textColor = Color.white;
            return style;
        }

        private static GUIStyle MakeButton(Texture2D background, Color text)
        {
            var style = new GUIStyle(GUI.skin.button)
            {
                fontSize = 25,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleCenter,
                border = new RectOffset(16, 16, 16, 16)
            };

            // Alle Zustaende gleich: die Hervorhebung steuern wir selbst ueber die Auswahl.
            style.normal.background = background;
            style.hover.background = background;
            style.active.background = background;
            style.focused.background = background;
            style.normal.textColor = text;
            style.hover.textColor = text;
            style.active.textColor = text;
            style.focused.textColor = text;
            return style;
        }

        /// <summary>Abgerundetes Rechteck mit hellem Rand. Wird per Border als 9-Slice gestreckt.</summary>
        private static Texture2D RoundedRect(Color fill, Color border, int size = 48, int radius = 16)
        {
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                hideFlags = HideFlags.HideAndDontSave
            };

            var pixels = new Color[size * size];
            float half = size * 0.5f;

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    // Abstand zum Rand des abgerundeten Rechtecks (negativ = innen).
                    float dx = Mathf.Abs(x + 0.5f - half) - (half - radius);
                    float dy = Mathf.Abs(y + 0.5f - half) - (half - radius);
                    float outside = new Vector2(Mathf.Max(dx, 0f), Mathf.Max(dy, 0f)).magnitude;
                    float distance = outside + Mathf.Min(Mathf.Max(dx, dy), 0f) - radius;

                    float coverage = Mathf.Clamp01(0.5f - distance);
                    float edge = Mathf.Clamp01(1.6f + distance);   // 1 am Rand, 0 weiter innen

                    Color c = Color.Lerp(fill, border, edge * border.a);
                    c.a = Mathf.Lerp(fill.a, Mathf.Max(fill.a, border.a), edge) * coverage;
                    pixels[y * size + x] = c;
                }
            }

            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }

        /// <summary>Dunkle Raender, helle Mitte - lenkt den Blick auf die Menuemitte.</summary>
        private static Texture2D CreateVignette()
        {
            const int size = 128;
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                hideFlags = HideFlags.HideAndDontSave
            };

            var pixels = new Color[size * size];
            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float nx = (x + 0.5f) / size * 2f - 1f;
                    float ny = (y + 0.5f) / size * 2f - 1f;
                    float d = Mathf.Sqrt(nx * nx + ny * ny) / 1.41f;
                    float a = Mathf.SmoothStep(0.25f, 1f, d) * 0.7f;
                    pixels[y * size + x] = new Color(Navy.r, Navy.g, Navy.b, a);
                }
            }

            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }

        /// <summary>Weicher, runder Lichtfleck (weiss, wird per GUI.color eingefaerbt).</summary>
        private static Texture2D CreateGlow()
        {
            const int size = 64;
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                hideFlags = HideFlags.HideAndDontSave
            };

            var pixels = new Color[size * size];
            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float nx = (x + 0.5f) / size * 2f - 1f;
                    float ny = (y + 0.5f) / size * 2f - 1f;
                    float d = Mathf.Clamp01(Mathf.Sqrt(nx * nx + ny * ny));
                    float a = Mathf.Pow(1f - d, 2f);
                    pixels[y * size + x] = new Color(1f, 1f, 1f, a);
                }
            }

            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }

        /// <summary>
        /// Kleine Bombe: dunkle Kugel mit Glanzpunkt, Kappe und gebogener Zuendschnur.
        /// Die Schnur endet bei (88, 16), dort sitzt zur Laufzeit der Funke.
        /// </summary>
        private static Texture2D CreateBomb()
        {
            const int size = 128;
            var tex = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                wrapMode = TextureWrapMode.Clamp,
                filterMode = FilterMode.Bilinear,
                hideFlags = HideFlags.HideAndDontSave
            };

            var pixels = new Color[size * size];
            Vector2 center = new Vector2(60f, 78f);
            const float radius = 42f;

            for (int row = 0; row < size; row++)
            {
                for (int x = 0; x < size; x++)
                {
                    // row zaehlt von oben, die Textur von unten.
                    var p = new Vector2(x + 0.5f, row + 0.5f);
                    Color c = Color.clear;

                    float d = Vector2.Distance(p, center);
                    float body = Mathf.Clamp01(radius - d + 0.5f);
                    if (body > 0f)
                    {
                        // Verlauf: oben links heller, unten rechts dunkler.
                        float shade = Mathf.Clamp01(Vector2.Dot((p - center) / radius, new Vector2(0.6f, 0.8f)) * 0.5f + 0.5f);
                        Color baseColor = Color.Lerp(new Color(0.30f, 0.34f, 0.42f), new Color(0.08f, 0.09f, 0.12f), shade);

                        // Glanzpunkt
                        float gloss = Mathf.Clamp01(1f - Vector2.Distance(p, center + new Vector2(-15f, -17f)) / 14f);
                        baseColor = Color.Lerp(baseColor, Color.white, gloss * gloss * 0.55f);
                        c = new Color(baseColor.r, baseColor.g, baseColor.b, body);
                    }

                    // Kappe oben auf der Kugel
                    if (p.x > 48f && p.x < 72f && p.y > 28f && p.y < 44f)
                        c = new Color(0.20f, 0.22f, 0.27f, 1f);

                    // Zuendschnur: Kurve von der Kappe (60, 29) nach (88, 16)
                    for (int s = 0; s <= 20; s++)
                    {
                        float t = s / 20f;
                        var q = Vector2.Lerp(new Vector2(60f, 29f), new Vector2(88f, 16f), t)
                                + new Vector2(0f, -Mathf.Sin(t * Mathf.PI) * 12f);
                        if (Vector2.Distance(p, q) < 2.2f)
                            c = new Color(0.78f, 0.64f, 0.42f, 1f);
                    }

                    pixels[(size - 1 - row) * size + x] = c;
                }
            }

            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }
    }
}

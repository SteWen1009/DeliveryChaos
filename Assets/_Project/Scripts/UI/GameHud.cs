using DeliveryChaos.Cart;
using DeliveryChaos.Core;
using DeliveryChaos.Items;
using Unity.Profiling;
using UnityEngine;
using UnityEngine.InputSystem;

namespace DeliveryChaos.UI
{
    /// <summary>
    /// Gesamtes HUD über Unitys Sofort-GUI (OnGUI). Bewusst ohne Canvas/TextMeshPro:
    /// OnGUI braucht kein Szenen-Setup, keine Fonts und keine Prefabs, läuft also
    /// zuverlässig ohne zusätzliche Importe.
    /// </summary>
    public class GameHud : MonoBehaviour
    {
        [SerializeField] private GameManager _game;
        [SerializeField] private Minimap _minimap;
        [SerializeField] private Camera _playerCamera;
        [SerializeField] private CartController _cart;

        [Header("Layout")]
        [SerializeField] private float _minimapSize = 230f;
        [SerializeField] private float _margin = 18f;
        [SerializeField] private float _speedoSize = 210f;

        [Header("Farben")]
        [SerializeField] private Color _panelColor = new Color(0.05f, 0.07f, 0.11f, 0.72f);
        [SerializeField] private Color _accentColor = new Color(0.45f, 0.82f, 1f);
        [SerializeField] private Color _dangerColor = new Color(1f, 0.32f, 0.22f);

        private GUIStyle _bigNumber;
        private GUIStyle _label;
        private GUIStyle _title;
        private GUIStyle _button;
        private Texture2D _arrow;
        private Texture2D _ring;

        private float _flash;
        private float _displayedSpeed;
        private float _smoothedDelta = 0.016f;
        private bool _showFps = true;
        private bool _showDetails;

        private const int GraphFrames = 120;
        private readonly float[] _frameTimes = new float[GraphFrames];
        private readonly int[] _stepsPerFrame = new int[GraphFrames];
        private int _graphIndex;
        private int _lastStepCount;

        // Messschalter: einzelne Teile live abschalten, um zu sehen, was die Bildrate kostet.
        private bool _hudVisible = true;
        private bool _shadowsOn = true;
        private bool _minimapOn = true;
        private bool _buildingsOn = true;
        private Light _sun;
        private GameObject _buildings;
        private bool _halfResolution;
        private bool _extraTexturesOff;
        private float _originalRenderScale = 1f;
        private bool _originalOpaque, _originalDepth;
        private bool _renderStateSaved;

        // ProfilerRecorder liest die Zaehler des Unity-Profilers zur Laufzeit aus –
        // damit sieht man Draw Calls und Thread-Zeiten, ohne das Profiler-Fenster zu oeffnen.
        private ProfilerRecorder _batches;
        private ProfilerRecorder _setPass;
        private ProfilerRecorder _triangles;
        private ProfilerRecorder _mainThread;
        private ProfilerRecorder _renderThread;
        private GUIStyle _speedNumber;
        private GUIStyle _tick;
        private GUIStyle _small;

        private void Awake()
        {
            // Fallback: die Minimap kennt den Wagen bereits. So laeuft der Tacho
            // auch in Szenen, die vor dieser Aenderung gebaut wurden.
            if (_cart == null && _minimap != null && _minimap.Target != null)
                _cart = _minimap.Target.GetComponent<CartController>();
        }

        private void OnEnable()
        {
            ExplosionEffect.Triggered += HandleExplosion;

            _batches = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Batches Count");
            _setPass = ProfilerRecorder.StartNew(ProfilerCategory.Render, "SetPass Calls Count");
            _triangles = ProfilerRecorder.StartNew(ProfilerCategory.Render, "Triangles Count");
            _mainThread = ProfilerRecorder.StartNew(ProfilerCategory.Internal, "Main Thread", 15);
            _renderThread = ProfilerRecorder.StartNew(ProfilerCategory.Internal, "Render Thread", 15);
        }
        private void OnDisable()
        {
            ExplosionEffect.Triggered -= HandleExplosion;
            RestoreRenderState();

            // ProfilerRecorder haelt native Ressourcen – immer freigeben.
            _batches.Dispose();
            _setPass.Dispose();
            _triangles.Dispose();
            _mainThread.Dispose();
            _renderThread.Dispose();
        }

        private void HandleExplosion(Vector3 position, float strength) { _flash = 1f; }

        private void Update()
        {
            // Mittelwert ueber die letzten Frames, sonst flackert die Zahl.
            _smoothedDelta = Mathf.Lerp(_smoothedDelta, Time.unscaledDeltaTime, 0.05f);

            HandleMeasureKeys();

            // Frame-Zeit und Anzahl der Physikschritte seit dem letzten Frame merken.
            _graphIndex = (_graphIndex + 1) % GraphFrames;
            _frameTimes[_graphIndex] = Time.unscaledDeltaTime * 1000f;
            int steps = CartController.FixedStepCount;
            _stepsPerFrame[_graphIndex] = steps - _lastStepCount;
            _lastStepCount = steps;

            if (Keyboard.current != null && Keyboard.current.f3Key.wasPressedThisFrame)
            {
                // Reihenfolge: FPS -> FPS mit Details -> aus.
                if (!_showFps) { _showFps = true; _showDetails = false; }
                else if (!_showDetails) _showDetails = true;
                else { _showFps = false; _showDetails = false; }
            }

            // unscaledDeltaTime: der Blitz soll auch in der Zeitlupe normal ausklingen.
            if (_flash > 0f) _flash = Mathf.Max(0f, _flash - Time.unscaledDeltaTime * 1.6f);
        }

        private void EnsureStyles()
        {
            if (_bigNumber != null) return;

            _bigNumber = new GUIStyle(GUI.skin.label)
            {
                fontSize = 46,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleCenter
            };
            _label = new GUIStyle(GUI.skin.label) { fontSize = 18 };
            _title = new GUIStyle(GUI.skin.label)
            {
                fontSize = 52,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleCenter
            };
            _button = new GUIStyle(GUI.skin.button) { fontSize = 22 };
            _speedNumber = new GUIStyle(GUI.skin.label)
            {
                fontSize = 46,
                fontStyle = FontStyle.Bold,
                alignment = TextAnchor.MiddleCenter
            };
            _small = new GUIStyle(GUI.skin.label) { fontSize = 11, alignment = TextAnchor.MiddleLeft };
            _tick = new GUIStyle(GUI.skin.label)
            {
                fontSize = 11,
                alignment = TextAnchor.MiddleCenter
            };

            _arrow = CreateArrowTexture();
            _ring = CreateRingTexture();
        }

        private void OnGUI()
        {
            EnsureStyles();

            if (_game == null) return;

            // Hinter dem Menue soll kein HUD stehen.
            if (GameMenu.IsOpen) return;

            if (!_hudVisible)
            {
                DrawFps();
                return;
            }

            DrawScorePanel();
            DrawBombCountdown();
            DrawMinimap();
            DrawSpeedometer();
            DrawFps();

            if (_game.State == GameState.GameOver) DrawGameOver();

            if (_flash > 0f)
            {
                DrawRect(new Rect(0f, 0f, Screen.width, Screen.height),
                    new Color(1f, 0.85f, 0.6f, _flash * 0.75f));
            }
        }

        private void DrawScorePanel()
        {
            var panel = new Rect(_margin, _margin, 250f, 86f);
            DrawRect(panel, _panelColor);

            GUI.color = Color.white;
            GUI.Label(new Rect(panel.x + 14f, panel.y + 8f, 230f, 28f),
                "Lieferungen: " + _game.Score, _label);

            var bomb = _game.ActiveBomb;
            if (bomb != null && bomb.IsLive)
            {
                GUI.color = Color.Lerp(_accentColor, _dangerColor, bomb.Progress);
                GUI.Label(new Rect(panel.x + 14f, panel.y + 40f, 230f, 32f),
                    "Zuendschnur: " + bomb.Remaining.ToString("0.0") + " s", _label);
            }
            GUI.color = Color.white;
        }

        /// <summary>Die Zahl schwebt im Bild über der Bombe im Wagen.</summary>
        private void DrawBombCountdown()
        {
            var bomb = _game.ActiveBomb;
            if (bomb == null || !bomb.IsLive || _playerCamera == null) return;

            Vector3 world = bomb.transform.position + Vector3.up * 0.18f;
            Vector3 screen = _playerCamera.WorldToViewportPoint(world);

            // z <= 0 heisst: hinter der Kamera - dann nicht zeichnen.
            if (screen.z <= 0f) return;

            float x = screen.x * Screen.width;
            float y = (1f - screen.y) * Screen.height;

            // Kurz vor Schluss pulsiert die Zahl und wird groesser.
            float urgency = bomb.Progress;
            float pulse = 1f + Mathf.Sin(Time.time * Mathf.Lerp(3f, 16f, urgency)) * 0.08f * urgency;

            var rect = new Rect(x - 90f, y + 4f, 180f, 92f);

            DrawRect(new Rect(rect.x + 40f, rect.y + 18f, 100f, 56f),
                new Color(0f, 0f, 0f, 0.45f));

            int previousSize = _bigNumber.fontSize;
            _bigNumber.fontSize = Mathf.RoundToInt(46f * pulse);
            GUI.color = Color.Lerp(Color.white, _dangerColor, urgency);
            GUI.Label(rect, Mathf.CeilToInt(bomb.Remaining).ToString(), _bigNumber);
            GUI.color = Color.white;
            _bigNumber.fontSize = previousSize;
        }

        private void DrawMinimap()
        {
            if (_minimap == null || _minimap.Texture == null) return;

            // Karte unten links, der Tacho sitzt gegenueber unten rechts.
            var rect = new Rect(
                _margin,
                Screen.height - _minimapSize - _margin,
                _minimapSize, _minimapSize);

            DrawRect(new Rect(rect.x - 3f, rect.y - 3f, rect.width + 6f, rect.height + 6f), _panelColor);
            GUI.DrawTexture(rect, _minimap.Texture, ScaleMode.StretchToFill, false);

            DrawTargetMarker(rect);
            DrawPlayerMarker(rect);
        }

        private void DrawTargetMarker(Rect map)
        {
            var target = _game.ActiveTarget;
            if (target == null) return;

            Vector2 uv = _minimap.WorldToMap01(target.transform.position);

            // Ausserhalb der Karte an den Rand klemmen, damit die Richtung sichtbar bleibt.
            bool offMap = uv.x < 0f || uv.x > 1f || uv.y < 0f || uv.y > 1f;
            uv.x = Mathf.Clamp01(uv.x);
            uv.y = Mathf.Clamp01(uv.y);

            float px = map.x + uv.x * map.width;
            // v=0 ist unten, GUI-Y laeuft aber nach unten - deshalb spiegeln.
            float py = map.y + (1f - uv.y) * map.height;

            float size = offMap ? 16f : 24f;
            float pulse = offMap ? 1f : 1f + Mathf.Sin(Time.time * 3f) * 0.12f;
            size *= pulse;

            GUI.color = offMap
                ? new Color(_accentColor.r, _accentColor.g, _accentColor.b, 0.65f)
                : _accentColor;
            GUI.DrawTexture(new Rect(px - size * 0.5f, py - size * 0.5f, size, size), _ring);
            GUI.color = Color.white;

            if (!offMap)
                DrawRect(new Rect(px - 2f, py - 2f, 4f, 4f), _accentColor);
        }

        private void DrawPlayerMarker(Rect map)
        {
            if (_minimap.Target == null) return;

            Vector2 uv = _minimap.WorldToMap01(_minimap.Target.position);
            float px = map.x + uv.x * map.width;
            float py = map.y + (1f - uv.y) * map.height;

            var rect = new Rect(px - 11f, py - 11f, 22f, 22f);
            float yaw = _minimap.Target.eulerAngles.y;

            // Die Karte ist nordausgerichtet, also entspricht die Gierachse des Wagens
            // direkt dem Drehwinkel auf dem Bildschirm.
            Matrix4x4 previous = GUI.matrix;
            GUIUtility.RotateAroundPivot(yaw, new Vector2(px, py));

            GUI.color = new Color(0f, 0f, 0f, 0.55f);
            GUI.DrawTexture(new Rect(rect.x + 1.5f, rect.y + 1.5f, rect.width, rect.height), _arrow);
            GUI.color = Color.white;
            GUI.DrawTexture(rect, _arrow);

            GUI.matrix = previous;
        }

        /// <summary>Dreieck, das nach oben zeigt – als Spielerpfeil auf der Karte.</summary>
        private static Texture2D CreateArrowTexture()
        {
            const int size = 32;
            var texture = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                filterMode = FilterMode.Bilinear,
                wrapMode = TextureWrapMode.Clamp,
                hideFlags = HideFlags.HideAndDontSave
            };

            for (int y = 0; y < size; y++)
            {
                // v = 1 liegt in der GUI oben, deshalb zeigt die Spitze bei y = size-1 nach oben.
                float t = y / (float)(size - 1);
                float halfWidth = (1f - t) * 15f;

                for (int x = 0; x < size; x++)
                {
                    bool inside = Mathf.Abs(x - 15.5f) <= halfWidth && t > 0.12f;
                    texture.SetPixel(x, y, inside ? Color.white : Color.clear);
                }
            }

            texture.Apply();
            return texture;
        }

        /// <summary>Ring als Zielmarkierung – deutlich ruhiger als ein volles Quadrat.</summary>
        private static Texture2D CreateRingTexture()
        {
            const int size = 32;
            var texture = new Texture2D(size, size, TextureFormat.RGBA32, false)
            {
                filterMode = FilterMode.Bilinear,
                wrapMode = TextureWrapMode.Clamp,
                hideFlags = HideFlags.HideAndDontSave
            };

            var center = new Vector2(15.5f, 15.5f);
            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float d = Vector2.Distance(new Vector2(x, y), center);
                    bool inside = d > 9.5f && d < 14.5f;
                    texture.SetPixel(x, y, inside ? Color.white : Color.clear);
                }
            }

            texture.Apply();
            return texture;
        }

        /// <summary>
        /// Rundinstrument unten rechts. Der Bogen besteht aus vielen kleinen, einzeln
        /// gedrehten Segmenten – OnGUI kann keine Kreissegmente zeichnen, deshalb wird
        /// der Bogen aus Rechtecken zusammengesetzt.
        /// </summary>
        private void DrawSpeedometer()
        {
            if (_cart == null) return;

            // Nadel und Zahl leicht glaetten, sonst zappeln sie bei jeder Bodenwelle.
            _displayedSpeed = Mathf.Lerp(_displayedSpeed, _cart.SpeedKmh,
                1f - Mathf.Exp(-9f * Time.unscaledDeltaTime));

            float gaugeMax = Mathf.Max(20f, Mathf.Ceil(_cart.MaxSpeedKmh / 20f) * 20f);
            float fill = Mathf.Clamp01(_displayedSpeed / gaugeMax);

            float size = _speedoSize;
            float cx = Screen.width - _margin - size * 0.5f;
            float cy = Screen.height - _margin - size * 0.30f;
            float radius = size * 0.36f;

            DrawRect(new Rect(cx - size * 0.5f, cy - size * 0.47f, size, size * 0.74f), _panelColor);

            const float startAngle = -118f;
            const float endAngle = 118f;
            const int segments = 46;

            for (int i = 0; i < segments; i++)
            {
                float t = (i + 0.5f) / segments;
                float angle = Mathf.Lerp(startAngle, endAngle, t);

                bool lit = t <= fill;

                if (lit)
                {
                    Color glow = SpeedColor(t);
                    // Breiteres, blasses Segment dahinter: ergibt ein Leuchten,
                    // ohne dass dafuer ein Shader noetig waere.
                    glow.a = 0.30f;
                    DrawArcSegment(cx, cy, radius, angle, 20f, 15f, glow);
                    DrawArcSegment(cx, cy, radius, angle, 16f, 7f, SpeedColor(t));
                }
                else
                {
                    DrawArcSegment(cx, cy, radius, angle, 16f, 6f, new Color(1f, 1f, 1f, 0.08f));
                }
            }

            DrawTicks(cx, cy, radius, gaugeMax, startAngle, endAngle);
            DrawNeedle(cx, cy, radius, Mathf.Lerp(startAngle, endAngle, fill), fill);

            GUI.color = Color.white;
            GUI.Label(new Rect(cx - 55f, cy - 36f, 110f, 52f),
                Mathf.RoundToInt(_displayedSpeed).ToString(), _speedNumber);

            GUI.color = new Color(1f, 1f, 1f, 0.55f);
            GUI.Label(new Rect(cx - 55f, cy + 16f, 110f, 20f), "km/h", _tick);
            GUI.color = Color.white;
        }

        private static void DrawArcSegment(float cx, float cy, float radius, float angle,
            float length, float thickness, Color color)
        {
            float rad = angle * Mathf.Deg2Rad;
            float px = cx + Mathf.Sin(rad) * radius;
            float py = cy - Mathf.Cos(rad) * radius;

            // Ein unrotiertes Rechteck liegt waagrecht – bei Winkel 0 zeigt das Segment
            // nach oben, die Tangente ist also genau waagrecht. Drehen passt damit direkt.
            Matrix4x4 previous = GUI.matrix;
            GUIUtility.RotateAroundPivot(angle, new Vector2(px, py));
            DrawRect(new Rect(px - length * 0.5f, py - thickness * 0.5f, length, thickness), color);
            GUI.matrix = previous;
        }

        private void DrawTicks(float cx, float cy, float radius, float gaugeMax,
            float startAngle, float endAngle)
        {
            GUI.color = new Color(1f, 1f, 1f, 0.45f);

            for (float value = 0f; value <= gaugeMax + 0.1f; value += 20f)
            {
                float t = value / gaugeMax;
                float angle = Mathf.Lerp(startAngle, endAngle, t);
                float rad = angle * Mathf.Deg2Rad;

                float px = cx + Mathf.Sin(rad) * radius * 0.78f;
                float py = cy - Mathf.Cos(rad) * radius * 0.78f;

                GUI.Label(new Rect(px - 16f, py - 8f, 32f, 16f),
                    Mathf.RoundToInt(value).ToString(), _tick);
            }

            GUI.color = Color.white;
        }

        private void DrawNeedle(float cx, float cy, float radius, float angle, float fill)
        {
            // Die Nadel schwebt zwischen Zahl und Bogen, statt mitten durch die Zahl
            // zu laufen.
            float outer = radius * 0.88f;
            float inner = radius * 0.42f;
            float length = outer - inner;

            Matrix4x4 previous = GUI.matrix;
            GUIUtility.RotateAroundPivot(angle, new Vector2(cx, cy));

            Color color = SpeedColor(fill);
            Color glow = color;
            glow.a = 0.35f;

            DrawRect(new Rect(cx - 4f, cy - outer, 8f, length), glow);
            DrawRect(new Rect(cx - 1.5f, cy - outer, 3f, length), color);

            GUI.matrix = previous;
        }

        /// <summary>Farbverlauf des Bogens: ruhiges Blau, dann Bernstein, dann Rot.</summary>
        private Color SpeedColor(float t)
        {
            var amber = new Color(1f, 0.74f, 0.20f);

            return t < 0.6f
                ? Color.Lerp(_accentColor, amber, t / 0.6f)
                : Color.Lerp(amber, _dangerColor, (t - 0.6f) / 0.4f);
        }

        private void HandleMeasureKeys()
        {
            var keyboard = Keyboard.current;
            if (keyboard == null) return;

            if (keyboard.f4Key.wasPressedThisFrame) _hudVisible = !_hudVisible;

            if (keyboard.f5Key.wasPressedThisFrame)
            {
                if (_sun == null) _sun = RenderSettings.sun != null ? RenderSettings.sun : FindFirstObjectByType<Light>();
                _shadowsOn = !_shadowsOn;
                if (_sun != null) _sun.shadows = _shadowsOn ? LightShadows.Soft : LightShadows.None;
            }

            if (keyboard.f6Key.wasPressedThisFrame)
            {
                _minimapOn = !_minimapOn;
                if (_minimap != null) _minimap.enabled = _minimapOn;
            }

            if (keyboard.f8Key.wasPressedThisFrame)
            {
                SaveRenderState();
                _halfResolution = !_halfResolution;
                SetPipelineProperty("renderScale", _halfResolution ? 0.5f : _originalRenderScale);
            }

            if (keyboard.f9Key.wasPressedThisFrame)
            {
                SaveRenderState();
                _extraTexturesOff = !_extraTexturesOff;
                SetPipelineProperty("supportsCameraOpaqueTexture", _extraTexturesOff ? false : _originalOpaque);
                SetPipelineProperty("supportsCameraDepthTexture", _extraTexturesOff ? false : _originalDepth);
            }

            if (keyboard.f7Key.wasPressedThisFrame)
            {
                if (_buildings == null) _buildings = GameObject.Find("Buildings");
                _buildingsOn = !_buildingsOn;
                if (_buildings != null) _buildings.SetActive(_buildingsOn);
            }
        }

        // Die Render-Pipeline-Einstellungen leben im URP-Asset, auf das dieses Skript
        // keine Assembly-Referenz hat. Per Reflection kommt man trotzdem an die oeffentlichen
        // Eigenschaften. Aenderungen am Asset bleiben im Editor nach dem Beenden bestehen,
        // deshalb werden die Originalwerte in OnDisable wiederhergestellt.
        private static UnityEngine.Rendering.RenderPipelineAsset Pipeline =>
            UnityEngine.Rendering.GraphicsSettings.currentRenderPipeline;

        private void SaveRenderState()
        {
            if (_renderStateSaved || Pipeline == null) return;

            _originalRenderScale = GetPipelineProperty("renderScale", 1f);
            _originalOpaque = GetPipelineProperty("supportsCameraOpaqueTexture", true);
            _originalDepth = GetPipelineProperty("supportsCameraDepthTexture", true);
            _renderStateSaved = true;
        }

        private void RestoreRenderState()
        {
            if (!_renderStateSaved) return;

            SetPipelineProperty("renderScale", _originalRenderScale);
            SetPipelineProperty("supportsCameraOpaqueTexture", _originalOpaque);
            SetPipelineProperty("supportsCameraDepthTexture", _originalDepth);
            _renderStateSaved = false;
        }

        private static T GetPipelineProperty<T>(string name, T fallback)
        {
            var property = Pipeline?.GetType().GetProperty(name);
            return property != null ? (T)property.GetValue(Pipeline) : fallback;
        }

        private static void SetPipelineProperty(string name, object value)
        {
            Pipeline?.GetType().GetProperty(name)?.SetValue(Pipeline, value);
        }

        private void DrawFps()
        {
            if (!_showFps) return;

            float fps = 1f / Mathf.Max(0.0001f, _smoothedDelta);
            float ms = _smoothedDelta * 1000f;

            // Gruen ab 55 FPS, gelb ab 30, darunter rot.
            Color color = fps >= 55f ? new Color(0.45f, 0.95f, 0.55f)
                        : fps >= 30f ? new Color(1f, 0.85f, 0.3f)
                        : _dangerColor;

            float height = _showDetails ? 332f : 52f;
            var rect = new Rect(Screen.width - 190f - _margin, _margin, 190f, height);
            DrawRect(rect, _panelColor);

            GUI.color = color;
            GUI.Label(new Rect(rect.x + 12f, rect.y + 4f, 170f, 26f),
                Mathf.RoundToInt(fps) + " FPS", _label);

            GUI.color = new Color(1f, 1f, 1f, 0.55f);
            GUI.Label(new Rect(rect.x + 12f, rect.y + 28f, 170f, 22f),
                ms.ToString("0.0") + " ms   (F3)", _tick);

            if (_showDetails)
            {
                float y = rect.y + 52f;
                DetailLine(rect, ref y, "Batches", _batches.Valid ? _batches.LastValue.ToString("N0") : "-");
                DetailLine(rect, ref y, "SetPass", _setPass.Valid ? _setPass.LastValue.ToString("N0") : "-");
                DetailLine(rect, ref y, "Dreiecke", _triangles.Valid ? (_triangles.LastValue / 1000f).ToString("0") + " k" : "-");
                // ProfilerRecorder liefert diese Zeiten in Nanosekunden.
                DetailLine(rect, ref y, "CPU Main", _mainThread.Valid ? (_mainThread.LastValue / 1000000f).ToString("0.0") + " ms" : "-");
                DetailLine(rect, ref y, "CPU Render", _renderThread.Valid ? (_renderThread.LastValue / 1000000f).ToString("0.0") + " ms" : "-");
                DetailLine(rect, ref y, "F4 HUD", _hudVisible ? "an" : "AUS");
                DetailLine(rect, ref y, "F5 Schatten", _shadowsOn ? "an" : "AUS");
                DetailLine(rect, ref y, "F6 Karte", _minimapOn ? "an" : "AUS");
                DetailLine(rect, ref y, "F7 Haeuser", _buildingsOn ? "an" : "AUS");
                DetailLine(rect, ref y, "F8 halbe Aufl.", _halfResolution ? "JA" : "nein");
                DetailLine(rect, ref y, "F9 Tiefe/Opaque", _extraTexturesOff ? "AUS" : "an");
                DrawFrameGraph(new Rect(rect.x + 8f, y + 6f, rect.width - 16f, 70f));
            }

            GUI.color = Color.white;
        }

        /// <summary>
        /// Eine Saeule pro Frame, Hoehe = Dauer. Gruen unter 16,7 ms (60 FPS), gelb bis
        /// 25 ms, rot darueber. Ein Zickzack aus hohen und niedrigen Saeulen heisst:
        /// die Frames werden ungleichmaessig geliefert, und genau das fuehlt sich als
        /// Ruckeln an – auch wenn der Durchschnitt gut aussieht.
        /// </summary>
        private void DrawFrameGraph(Rect area)
        {
            DrawRect(area, new Color(0f, 0f, 0f, 0.35f));

            const float maxMs = 50f;
            float barWidth = area.width / GraphFrames;

            float sum = 0f, worst = 0f;
            int slow = 0, multiStep = 0, noStep = 0;

            for (int i = 0; i < GraphFrames; i++)
            {
                int index = (_graphIndex + 1 + i) % GraphFrames;
                float ms = _frameTimes[index];
                if (ms <= 0f) continue;

                sum += ms;
                if (ms > worst) worst = ms;
                if (ms > 25f) slow++;
                if (_stepsPerFrame[index] > 1) multiStep++;
                if (_stepsPerFrame[index] == 0) noStep++;

                float h = Mathf.Clamp01(ms / maxMs) * area.height;
                Color c = ms < 17.5f ? new Color(0.4f, 0.9f, 0.5f)
                        : ms < 25f ? new Color(1f, 0.85f, 0.3f)
                        : _dangerColor;

                DrawRect(new Rect(area.x + i * barWidth, area.yMax - h, Mathf.Max(1f, barWidth - 0.5f), h), c);
            }

            // Hilfslinie bei 16,7 ms (= 60 FPS).
            float lineY = area.yMax - (16.7f / maxMs) * area.height;
            DrawRect(new Rect(area.x, lineY, area.width, 1f), new Color(1f, 1f, 1f, 0.5f));

            GUI.color = new Color(1f, 1f, 1f, 0.7f);
            GUI.Label(new Rect(area.x, area.yMax + 1f, area.width, 16f),
                "max " + worst.ToString("0") + " ms  >25ms: " + slow, _small);
            GUI.Label(new Rect(area.x, area.yMax + 15f, area.width, 16f),
                "Physik/Frame: 0x " + noStep + "  2+x " + multiStep, _small);
            GUI.color = Color.white;
        }

        private void DetailLine(Rect panel, ref float y, string label, string value)
        {
            GUI.color = new Color(1f, 1f, 1f, 0.6f);
            GUI.Label(new Rect(panel.x + 12f, y, 90f, 16f), label, _small);
            GUI.color = Color.white;
            GUI.Label(new Rect(panel.x + 90f, y, 90f, 16f), value, _small);
            y += 16f;
        }

        private void DrawGameOver()
        {
            DrawRect(new Rect(0f, 0f, Screen.width, Screen.height), new Color(0.02f, 0.03f, 0.05f, 0.82f));

            const float w = 460f;
            const float h = 350f;
            var panel = new Rect((Screen.width - w) * 0.5f, (Screen.height - h) * 0.5f, w, h);
            DrawRect(panel, _panelColor);

            GUI.color = _dangerColor;
            GUI.Label(new Rect(panel.x, panel.y + 24f, panel.width, 70f), "BOOM", _title);

            GUI.color = Color.white;
            var centered = new GUIStyle(_label) { alignment = TextAnchor.MiddleCenter, fontSize = 22 };
            GUI.Label(new Rect(panel.x, panel.y + 104f, panel.width, 34f),
                "Ausgelieferte Pakete: " + _game.Score, centered);

            var small = new GUIStyle(centered) { fontSize = 16 };
            GUI.Label(new Rect(panel.x, panel.y + 140f, panel.width, 28f),
                "Die Zuendschnur war schneller als du.", small);

            var button = new Rect(panel.x + (panel.width - 220f) * 0.5f, panel.y + 190f, 220f, 52f);
            if (GUI.Button(button, "Nochmal  (R)", _button))
                _game.Restart();

            var menuButton = new Rect(button.x, button.y + 66f, button.width, button.height);
            if (GUI.Button(menuButton, "Hauptmenü", _button))
            {
                var menu = FindFirstObjectByType<GameMenu>();
                if (menu != null) menu.OpenMain();
            }
        }

        private static void DrawRect(Rect rect, Color color)
        {
            Color previous = GUI.color;
            GUI.color = color;
            GUI.DrawTexture(rect, Texture2D.whiteTexture);
            GUI.color = previous;
        }
    }
}

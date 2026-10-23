using System.IO;
using System.Text;
using DeliveryChaos.Cart;
using DeliveryChaos.Items;
using UnityEngine;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Automatischer Leistungstest. Startet nur, wenn das Spiel mit dem Parameter
    /// "-benchmark" gestartet wird: Der Wagen faehrt eine feste Zeit selbststaendig
    /// durch die Stadt, danach werden FPS, Perzentile und Ruckler in "benchmark.txt"
    /// neben dem Programm geschrieben und das Spiel beendet.
    ///
    /// So lassen sich Optimierungen reproduzierbar vergleichen, ohne dass jemand
    /// manuell fahren muss - und ohne die Verfaelschung durch den Editor.
    /// </summary>
    public class PerfBenchmark : MonoBehaviour
    {
        private const float WarmupSeconds = 4f;
        private const float DurationSeconds = 30f;

        private CartController _cart;
        private float[] _frameMs;
        private int[] _steps;
        private int _count;

        private float _elapsed;
        private int _lastStepCount;
        private int _gcStart;
        private float _stuckTimer;
        private float _reverseUntil;

        // Wird nach dem Laden der ersten Szene aufgerufen - dadurch braucht die Szene
        // selbst keine Verdrahtung, der Test haengt sich von aussen an.
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            foreach (var arg in System.Environment.GetCommandLineArgs())
            {
                if (arg == "-benchmark")
                {
                    new GameObject("PerfBenchmark").AddComponent<PerfBenchmark>();
                    return;
                }
            }
        }

        private void Start()
        {
            _cart = FindFirstObjectByType<CartController>();
            _frameMs = new float[20000];
            _steps = new int[20000];

            // Die Bombe waere nach 30 s explodiert und haette den Test unterbrochen.
            Bomb.DebugFreeze = true;
            Time.timeScale = 1f;
        }

        private void Update()
        {
            if (_cart == null) { Finish("Kein CartController gefunden."); return; }

            _elapsed += Time.unscaledDeltaTime;
            Drive();

            if (_elapsed < WarmupSeconds)
            {
                _lastStepCount = CartController.FixedStepCount;
                _gcStart = System.GC.CollectionCount(0);
                return;
            }

            if (_count < _frameMs.Length)
            {
                _frameMs[_count] = Time.unscaledDeltaTime * 1000f;
                int steps = CartController.FixedStepCount;
                _steps[_count] = steps - _lastStepCount;
                _lastStepCount = steps;
                _count++;
            }

            if (_elapsed >= WarmupSeconds + DurationSeconds)
                Finish(null);
        }

        /// <summary>
        /// Schlangenlinien mit Vollgas. Bleibt der Wagen haengen, faehrt er kurz
        /// rueckwaerts - sonst wuerde der Test irgendwann an einer Hauswand stehen.
        /// </summary>
        private void Drive()
        {
            float t = _elapsed;

            if (Mathf.Abs(_cart.ForwardSpeed) < 1.2f && t > 2f) _stuckTimer += Time.unscaledDeltaTime;
            else _stuckTimer = 0f;

            if (_stuckTimer > 1.2f)
            {
                _reverseUntil = t + 1.4f;
                _stuckTimer = 0f;
            }

            Vector2 input = t < _reverseUntil
                ? new Vector2(0.9f, -1f)
                : new Vector2(Mathf.Sin(t * 0.55f) * 0.75f, 1f);

            _cart.DebugInputOverride = input;
        }

        private void Finish(string error)
        {
            Bomb.DebugFreeze = false;
            if (_cart != null) _cart.DebugInputOverride = null;

            var sb = new StringBuilder();

            if (error != null)
            {
                sb.AppendLine("FEHLER: " + error);
            }
            else
            {
                var sorted = new float[_count];
                System.Array.Copy(_frameMs, sorted, _count);
                System.Array.Sort(sorted);

                float sum = 0f;
                int over33 = 0, over50 = 0, noStep = 0, multiStep = 0;
                for (int i = 0; i < _count; i++)
                {
                    sum += _frameMs[i];
                    if (_frameMs[i] > 33.4f) over33++;
                    if (_frameMs[i] > 50f) over50++;
                    if (_steps[i] == 0) noStep++;
                    if (_steps[i] > 1) multiStep++;
                }

                float avg = sum / Mathf.Max(1, _count);
                float p50 = Percentile(sorted, 0.50f);
                float p95 = Percentile(sorted, 0.95f);
                float p99 = Percentile(sorted, 0.99f);

                sb.AppendLine("Grafikkarte:   " + SystemInfo.graphicsDeviceName);
                sb.AppendLine("Aufloesung:    " + Screen.width + " x " + Screen.height + (Screen.fullScreen ? " (Vollbild)" : " (Fenster)"));
                sb.AppendLine("Qualitaet:     " + QualitySettings.names[QualitySettings.GetQualityLevel()]);
                sb.AppendLine("Editor:        " + Application.isEditor);
                sb.AppendLine("Gemessen:      " + _count + " Frames in " + DurationSeconds + " s");
                sb.AppendLine();
                sb.AppendLine("Durchschnitt:  " + avg.ToString("0.0") + " ms  =  " + (1000f / avg).ToString("0") + " FPS");
                sb.AppendLine("Median:        " + p50.ToString("0.0") + " ms");
                sb.AppendLine("95 Prozent:    " + p95.ToString("0.0") + " ms  (nur 5 % der Frames sind langsamer)");
                sb.AppendLine("99 Prozent:    " + p99.ToString("0.0") + " ms  = " + (1000f / p99).ToString("0") + " FPS bei den schlechtesten 1 %");
                sb.AppendLine("Schlechtester: " + sorted[_count - 1].ToString("0.0") + " ms");
                sb.AppendLine();
                sb.AppendLine("Frames > 33 ms (unter 30 FPS): " + over33 + " (" + (100f * over33 / Mathf.Max(1, _count)).ToString("0.0") + " %)");
                sb.AppendLine("Frames > 50 ms (deutlicher Ruckler): " + over50);
                sb.AppendLine("Physik 0 Schritte/Frame: " + noStep + ", 2+ Schritte/Frame: " + multiStep);
                sb.AppendLine("GC-Laeufe waehrend der Messung: " + (System.GC.CollectionCount(0) - _gcStart));
            }

            string path = Path.GetFullPath(Path.Combine(Application.dataPath, "..", "benchmark.txt"));
            File.WriteAllText(path, sb.ToString());
            Debug.Log("[Benchmark] geschrieben: " + path + "\n" + sb);

            Application.Quit();
#if UNITY_EDITOR
            UnityEditor.EditorApplication.isPlaying = false;
#endif
        }

        private static float Percentile(float[] sorted, float p)
        {
            if (sorted.Length == 0) return 0f;
            int index = Mathf.Clamp(Mathf.CeilToInt(p * sorted.Length) - 1, 0, sorted.Length - 1);
            return sorted[index];
        }
    }
}

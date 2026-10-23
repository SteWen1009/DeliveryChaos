using System.Collections;
using System.IO;
using System.Text;
using DeliveryChaos.Cart;
using DeliveryChaos.Items;
using UnityEngine;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Fahrtest zum Abstimmen der Beschleunigung. Startet nur mit "-drivetest":
    /// Vollgas aus dem Stand, danach Bremsen bis zum Stillstand, danach Rueckwaerts.
    /// Die Geschwindigkeit in km/h wird in "drivetest.txt" neben dem Programm geschrieben.
    /// </summary>
    public class DriveTest : MonoBehaviour
    {
        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            foreach (var arg in System.Environment.GetCommandLineArgs())
            {
                if (arg == "-drivetest")
                {
                    new GameObject("DriveTest").AddComponent<DriveTest>();
                    return;
                }
            }
        }

        /// <summary>Haelt eine Lenk-Eingabe und schreibt Drehgeschwindigkeit, Gesamtdrehung und Verschiebung auf.</summary>
        private static IEnumerator Turn(CartController cart, Rigidbody rb, StringBuilder sb, Vector2 input, float[] marks)
        {
            Vector3 start = rb.position;
            float yawTotal = 0f;
            float t = 0f;
            int next = 0;
            cart.DebugInputOverride = input;

            while (next < marks.Length)
            {
                float dt = Time.deltaTime;
                t += dt;
                yawTotal += rb.angularVelocity.y * Mathf.Rad2Deg * dt;

                if (t >= marks[next])
                {
                    float rate = rb.angularVelocity.y * Mathf.Rad2Deg;
                    sb.AppendLine(marks[next].ToString("0.0") + " s: " + rate.ToString("0") + " Grad/s, gedreht "
                                  + yawTotal.ToString("0") + " Grad, Lenkwinkel " + cart.SteerAngle.ToString("0")
                                  + ", verschoben " + (rb.position - start).magnitude.ToString("0.00") + " m");
                    next++;
                }
                yield return null;
            }
        }

        private static IEnumerator ResetCart(CartController cart)
        {
            cart.DebugInputOverride = new Vector2(0f, 0f);
            if (GameManager.Instance != null) GameManager.Instance.Restart();
            Bomb.DebugFreeze = true;
            yield return new WaitForSecondsRealtime(2.5f);
        }

        private IEnumerator Start()
        {
            var cart = FindFirstObjectByType<CartController>();
            if (cart == null) { Application.Quit(); yield break; }

            Bomb.DebugFreeze = true;
            var sb = new StringBuilder();

            // Stehen lassen, bis die Federung ruht.
            yield return new WaitForSecondsRealtime(3f);
            if (GameManager.Instance != null) GameManager.Instance.Restart();
            Bomb.DebugFreeze = true;
            yield return new WaitForSecondsRealtime(1.5f);

            sb.AppendLine("=== VOLLGAS aus dem Stand (W) ===");
            cart.DebugInputOverride = new Vector2(0f, 1f);
            float t = 0f;
            float[] marks = { 0.25f, 0.5f, 1f, 1.5f, 2f, 3f, 4f, 5f, 6f, 8f };
            int next = 0;
            while (next < marks.Length)
            {
                t += Time.deltaTime;
                if (t >= marks[next])
                {
                    sb.AppendLine(marks[next].ToString("0.00") + " s: " + Mathf.Abs(cart.ForwardSpeed * 3.6f).ToString("0") + " km/h");
                    next++;
                }
                yield return null;
            }

            sb.AppendLine();
            sb.AppendLine("=== BREMSEN aus Vollgas (S) ===");
            cart.DebugInputOverride = new Vector2(0f, -1f);
            float brakeStart = Time.time;
            float vStart = cart.ForwardSpeed * 3.6f;
            sb.AppendLine("Start: " + vStart.ToString("0") + " km/h");
            float guard = 0f;
            while (cart.ForwardSpeed > 0.3f && guard < 8f)
            {
                guard += Time.deltaTime;
                yield return null;
            }
            sb.AppendLine("Stillstand nach " + (Time.time - brakeStart).ToString("0.0") + " s");

            sb.AppendLine();
            sb.AppendLine("=== RUECKWAERTS (S gehalten, aus dem Stand) ===");
            cart.DebugInputOverride = new Vector2(0f, 0f);
            yield return new WaitForSecondsRealtime(1f);
            cart.DebugInputOverride = new Vector2(0f, -1f);
            t = 0f; next = 0;
            float[] rMarks = { 0.5f, 1f, 2f, 3f, 5f, 7f };
            float maxRev = 0f;
            while (next < rMarks.Length)
            {
                t += Time.deltaTime;
                maxRev = Mathf.Max(maxRev, -cart.ForwardSpeed * 3.6f);
                if (t >= rMarks[next])
                {
                    sb.AppendLine(rMarks[next].ToString("0.0") + " s: " + (-cart.ForwardSpeed * 3.6f).ToString("0") + " km/h rueckwaerts");
                    next++;
                }
                yield return null;
            }
            sb.AppendLine("Hoechstes Rueckwaertstempo: " + maxRev.ToString("0") + " km/h");

            // --- Drehen im Stand ---
            var rb = cart.GetComponent<Rigidbody>();
            sb.AppendLine();
            sb.AppendLine("=== DREHEN IM STAND (D gehalten) ===");
            yield return ResetCart(cart);
            yield return Turn(cart, rb, sb, new Vector2(1f, 0f), new[] { 0.5f, 1f, 2f });

            // --- Lenken beim Rueckwaertsfahren ---
            sb.AppendLine();
            sb.AppendLine("=== RUECKWAERTS LENKEN (S + D) ===");
            yield return ResetCart(cart);
            cart.DebugInputOverride = new Vector2(0f, -1f);
            yield return new WaitForSecondsRealtime(1.5f);
            sb.AppendLine("Tempo vor dem Lenken: " + (-cart.ForwardSpeed * 3.6f).ToString("0") + " km/h rueckwaerts");
            yield return Turn(cart, rb, sb, new Vector2(1f, -1f), new[] { 0.5f, 1f, 2f });

            // --- Sprunghoehe ---
            sb.AppendLine();
            sb.AppendLine("=== SPRUNG ===");
            yield return ResetCart(cart);
            float baseY = rb.position.y;
            float peak = baseY;
            cart.RequestJump();
            float minY = float.MaxValue, nextLog = 0.5f;
            for (float j = 0f; j < 4f; j += Time.deltaTime)
            {
                peak = Mathf.Max(peak, rb.position.y);
                if (j > 1f) minY = Mathf.Min(minY, rb.position.y);
                if (j >= nextLog)
                {
                    sb.AppendLine("  t=" + j.ToString("0.0") + " s: y=" + rb.position.y.ToString("0.00")
                                  + " vy=" + rb.linearVelocity.y.ToString("0.0") + " Bodenrader=" + (cart.IsGrounded ? "ja" : "nein")
                                  + " Neigung=" + Vector3.Angle(rb.transform.up, Vector3.up).ToString("0"));
                    nextLog += 0.5f;
                }
                yield return null;
            }
            sb.AppendLine("Tiefster Punkt nach dem Absprung: y = " + minY.ToString("0.00"));
            sb.AppendLine("Ruhehoehe y = " + baseY.ToString("0.000") + ", hoechster Punkt y = " + peak.ToString("0.000"));
            sb.AppendLine("Sprunghoehe: " + (peak - baseY).ToString("0.00") + " m");
            sb.AppendLine("Nach der Landung: y = " + rb.position.y.ToString("0.000") + ", Neigung " + Vector3.Angle(rb.transform.up, Vector3.up).ToString("0") + " Grad");

            string path = Path.GetFullPath(Path.Combine(Application.dataPath, "..", "drivetest.txt"));
            File.WriteAllText(path, sb.ToString());
            Debug.Log("[DriveTest]\n" + sb);

            cart.DebugInputOverride = null;
            Application.Quit();
        }
    }
}

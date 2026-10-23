using System.Collections;
using System.IO;
using DeliveryChaos.Cart;
using DeliveryChaos.Items;
using UnityEngine;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Automatische Bildertour. Startet nur mit dem Parameter "-tour [Ordner]":
    /// Der Wagen fuehrt eine feste Abfolge aus (Stehen, Fahren, Kurve, Kamerawechsel)
    /// und speichert in jeder Phase einen Screenshot. Damit laesst sich das Aussehen
    /// pruefen, ohne dass jemand das Spiel bedienen muss.
    /// </summary>
    public class ScreenshotTour : MonoBehaviour
    {
        private string _folder;
        private bool _bridge;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            string[] args = System.Environment.GetCommandLineArgs();

            for (int i = 0; i < args.Length; i++)
            {
                if (args[i] != "-tour" && args[i] != "-bridgetour") continue;

                var tour = new GameObject("ScreenshotTour").AddComponent<ScreenshotTour>();
                tour._bridge = args[i] == "-bridgetour";
                tour._folder = i + 1 < args.Length && !args[i + 1].StartsWith("-")
                    ? args[i + 1]
                    : Path.GetFullPath(Path.Combine(Application.dataPath, "..", "shots"));
                return;
            }
        }

        private IEnumerator Start()
        {
            Directory.CreateDirectory(_folder);

            var cart = FindFirstObjectByType<CartController>();
            var rig = FindFirstObjectByType<CartCameraRig>();
            if (cart == null || rig == null)
            {
                Debug.LogError("[Tour] Wagen oder Kamera nicht gefunden.");
                Application.Quit();
                yield break;
            }

            // Die Bombe soll waehrend der Tour nicht explodieren.
            Bomb.DebugFreeze = true;

            if (_bridge)
            {
                yield return BridgeTour(cart, rig);
                Application.Quit();
                yield break;
            }

            yield return new WaitForSecondsRealtime(3f);
            yield return Shot("1_ego_stehend");

            cart.DebugInputOverride = new Vector2(0f, 1f);
            yield return new WaitForSecondsRealtime(2.2f);
            yield return Shot("2_ego_fahrend");

            cart.DebugInputOverride = new Vector2(0.9f, 1f);
            yield return new WaitForSecondsRealtime(1.4f);
            yield return Shot("3_ego_kurve");

            // Diagnose Ego: Blick nach unten, um Arme und Haende zu sehen.
            cart.DebugInputOverride = new Vector2(0f, 0f);
            yield return new WaitForSecondsRealtime(2.5f);
            rig.DebugLook = new Vector2(0f, 22f);
            yield return new WaitForSecondsRealtime(0.6f);
            yield return Shot("3b_ego_blick_nach_unten");
            rig.DebugLook = null;

            // Wagen zurueck an den Start, sonst steht er nach der Ego-Fahrt an einer Hauswand.
            if (GameManager.Instance != null) GameManager.Instance.Restart();
            Bomb.DebugFreeze = true;
            yield return new WaitForSecondsRealtime(1.0f);

            rig.ToggleView();
            yield return new WaitForSecondsRealtime(1.5f);
            yield return Shot("4_third_stehend");

            // Diagnose Third Person: von der Seite und von oben.
            rig.DebugLook = new Vector2(80f, 10f);
            yield return new WaitForSecondsRealtime(1.2f);
            yield return Shot("4b_third_seite");
            rig.DebugLook = new Vector2(150f, 25f);
            yield return new WaitForSecondsRealtime(1.2f);
            yield return Shot("4c_third_vorne");
            rig.DebugLook = null;
            yield return new WaitForSecondsRealtime(1.0f);

            cart.DebugInputOverride = new Vector2(0f, 1f);
            yield return new WaitForSecondsRealtime(2.2f);
            yield return Shot("5_third_fahrend");

            cart.DebugInputOverride = new Vector2(-0.9f, 1f);
            yield return new WaitForSecondsRealtime(1.4f);
            yield return Shot("6_third_kurve");

            Debug.Log("[Tour] fertig: " + _folder);
            Application.Quit();
        }

        /// <summary>
        /// Setzt den Wagen vor, auf und hinter die Bruecke in der Strasse bei x = -28
        /// (Spalte 16 im 8-m-Raster, Fluss bei z = 80..96) und fotografiert aus mehreren
        /// Blickwinkeln.
        /// </summary>
        private IEnumerator BridgeTour(CartController cart, CartCameraRig rig)
        {
            var body = cart.GetComponent<Rigidbody>();
            rig.ToggleView();

            yield return Place(body, new Vector3(-28f, 1.2f, 56f));
            yield return Shot("b1_anfahrt");

            rig.DebugLook = new Vector2(60f, 14f);
            yield return new WaitForSecondsRealtime(1.0f);
            yield return Shot("b2_anfahrt_seite");
            rig.DebugLook = null;

            yield return Place(body, new Vector3(-28f, 1.2f, 88f));
            yield return Shot("b3_auf_bruecke");

            rig.DebugLook = new Vector2(70f, 18f);
            yield return new WaitForSecondsRealtime(1.0f);
            yield return Shot("b4_bruecke_seite");

            rig.DebugLook = new Vector2(0f, 120f);
            yield return new WaitForSecondsRealtime(1.0f);
            yield return Shot("b5_bruecke_oben");
            rig.DebugLook = null;

            // Ego auf der Bruecke
            rig.ToggleView();
            yield return Place(body, new Vector3(-28f, 1.2f, 70f));
            cart.DebugInputOverride = new Vector2(0f, 1f);
            yield return new WaitForSecondsRealtime(1.1f);
            yield return Shot("b6_ego_bruecke");
            cart.DebugInputOverride = new Vector2(0f, 0f);
        }

        private IEnumerator Place(Rigidbody body, Vector3 position)
        {
            body.linearVelocity = Vector3.zero;
            body.angularVelocity = Vector3.zero;
            body.position = position;
            body.rotation = Quaternion.identity;
            body.transform.SetPositionAndRotation(position, Quaternion.identity);
            yield return new WaitForSecondsRealtime(1.6f);
        }

        private IEnumerator Shot(string name)
        {
            // Erst am Ende des Frames steht das fertige Bild inklusive HUD bereit.
            yield return new WaitForEndOfFrame();
            ScreenCapture.CaptureScreenshot(Path.Combine(_folder, name + ".png"));
            // Die Datei wird erst im naechsten Frame geschrieben.
            yield return new WaitForSecondsRealtime(0.4f);
        }
    }
}

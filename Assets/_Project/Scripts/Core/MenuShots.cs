using System.Collections;
using System.IO;
using DeliveryChaos.UI;
using UnityEngine;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Fotografiert die Menues. Startet nur mit "-menushots Ordner": Hauptmenue, Steuerung,
    /// Pause - danach beendet sich das Programm. Zum Pruefen der Optik ohne Handarbeit.
    /// </summary>
    public class MenuShots : MonoBehaviour
    {
        private string _folder;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            string[] args = System.Environment.GetCommandLineArgs();

            for (int i = 0; i < args.Length; i++)
            {
                if (args[i] != "-menushots") continue;

                var shots = new GameObject("MenuShots").AddComponent<MenuShots>();
                shots._folder = i + 1 < args.Length && !args[i + 1].StartsWith("-")
                    ? args[i + 1]
                    : Path.GetFullPath(Path.Combine(Application.dataPath, "..", "shots"));
                return;
            }
        }

        private IEnumerator Start()
        {
            Directory.CreateDirectory(_folder);

            // Das Menue oeffnet sich in seinem eigenen Start - kurz warten.
            yield return new WaitForSecondsRealtime(3f);
            var menu = FindFirstObjectByType<GameMenu>();
            if (menu == null) { Application.Quit(); yield break; }

            yield return Shot("m1_hauptmenue");

            menu.OpenControls();
            yield return new WaitForSecondsRealtime(0.6f);
            yield return Shot("m2_steuerung");

            menu.OpenMain();
            yield return new WaitForSecondsRealtime(0.6f);
            menu.OpenPause();
            yield return new WaitForSecondsRealtime(0.6f);
            yield return Shot("m3_pause");

            // "Spielen" aus dem Hauptmenue: danach muss das HUD wieder da sein und die Bombe laufen.
            menu.OpenMain();
            yield return new WaitForSecondsRealtime(0.6f);
            menu.StartGame();
            yield return new WaitForSecondsRealtime(2f);
            yield return Shot("m4_spiel");
            var bomb = FindFirstObjectByType<DeliveryChaos.Items.Bomb>();
            Debug.Log("[MenuShots] Menue offen: " + GameMenu.IsOpen + ", Bombe: " + (bomb != null ? bomb.Remaining.ToString("0.0") : "-")
                      + " s, timeScale " + Time.timeScale);

            Application.Quit();
        }

        private IEnumerator Shot(string name)
        {
            yield return new WaitForEndOfFrame();
            ScreenCapture.CaptureScreenshot(Path.Combine(_folder, name + ".png"));
            yield return new WaitForSecondsRealtime(0.5f);
        }
    }
}

using System.Collections.Generic;
using System.IO;
using UnityEditor;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut das Spiel als eigenstaendiges Windows-Programm. Ausserhalb des Editors
    /// laeuft es deutlich fluessiger (kein Editor-Overhead) und laesst sich ohne Unity
    /// weitergeben. Ausgabe liegt bewusst ausserhalb von OneDrive, sonst wuerde der
    /// Ordner mit ~100 MB synchronisiert.
    /// </summary>
    public static class GameBuilder
    {
        public const string OutputFolder = @"C:\Users\User\DeliveryChaosBuild";
        private const string ScenePath = SceneBuildUtility.SceneFolder + "/CityTiles.unity";
        private const string WarehouseScenePath = SceneBuildUtility.SceneFolder + "/Warehouse.unity";

        [MenuItem("Tools/Delivery Chaos/8 - Spiel als Windows-Programm bauen")]
        public static void Build()
        {
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo()) return;
            BuildInternal();
        }

        /// <summary>
        /// Einstieg fuer die Kommandozeile (Unity -batchmode -executeMethod ...).
        /// Ohne Dialoge, beendet Unity danach mit Exit-Code 0 (Erfolg) oder 1.
        /// </summary>
        public static void RebuildAllCli()
        {
            // Erst die Szene neu erzeugen (uebernimmt geaenderte Kamera-/Figurwerte),
            // dann das Programm bauen.
            PlaygroundSceneBuilder.BuildScene();
            WarehouseSceneBuilder.BuildScene();
            TileCityBuilder.BuildScene();
            AssetDatabase.SaveAssets();
            BuildCli();
        }

        public static void BuildCli()
        {
            bool ok = BuildInternal();
            EditorApplication.Exit(ok ? 0 : 1);
        }

        private static bool BuildInternal()
        {
            if (!File.Exists(ScenePath))
            {
                Debug.LogError("Szene fehlt: " + ScenePath + " - erst Menue 3 ausfuehren.");
                return false;
            }

            ConfigurePlayerSettings();

            // Die Template-Szene SampleScene steht noch in den Build Settings. Sie
            // wuerde als erste Szene gestartet - deshalb nur unsere eigene eintragen.
            // Reihenfolge: Stadt zuerst (Startszene), danach die Lagerhalle (Mehrspieler).
            var sceneList = new List<string> { ScenePath };
            if (File.Exists(WarehouseScenePath)) sceneList.Add(WarehouseScenePath);

            EditorBuildSettings.scenes = sceneList.ConvertAll(path => new EditorBuildSettingsScene(path, true)).ToArray();

            Directory.CreateDirectory(OutputFolder);

            var options = new BuildPlayerOptions
            {
                scenes = sceneList.ToArray(),
                locationPathName = Path.Combine(OutputFolder, "DeliveryChaos.exe"),
                target = BuildTarget.StandaloneWindows64,
                options = BuildOptions.None
            };

            Debug.Log("[Build] Start nach " + options.locationPathName);
            BuildReport report = BuildPipeline.BuildPlayer(options);
            BuildSummary summary = report.summary;

            if (summary.result == BuildResult.Succeeded)
            {
                Debug.Log("[Build] ERFOLG: " + (summary.totalSize / 1048576f).ToString("0") + " MB in "
                          + summary.totalTime.TotalSeconds.ToString("0") + " s -> " + options.locationPathName);
                return true;
            }

            Debug.LogError("[Build] FEHLGESCHLAGEN: " + summary.result + ", Fehler: " + summary.totalErrors);
            return false;
        }

        private static void ConfigurePlayerSettings()
        {
            PlayerSettings.productName = "Delivery Chaos";
            PlayerSettings.companyName = "HTL Grieskirchen";

            // Fenster statt Vollbild als Standard: einfacher zu testen und zu schliessen.
            PlayerSettings.fullScreenMode = FullScreenMode.Windowed;
            PlayerSettings.defaultScreenWidth = 1600;
            PlayerSettings.defaultScreenHeight = 900;
            PlayerSettings.resizableWindow = true;
            PlayerSettings.defaultIsNativeResolution = false;

            // Spiel laeuft weiter, wenn das Fenster den Fokus verliert (Benchmark!).
            PlayerSettings.runInBackground = true;

            // Splash-Screen bleibt (Unity Personal verlangt ihn).
        }
    }
}

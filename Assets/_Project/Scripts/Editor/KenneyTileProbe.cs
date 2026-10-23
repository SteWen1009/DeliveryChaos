using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Testfeld für die Kenney-Kacheln. Legt je eine Kachel unrotiert aus und
    /// protokolliert ihre echte Weltgröße. Damit lassen sich zwei Dinge klären,
    /// die man der Datei nicht ansieht: der Importmaßstab und in welche Richtung
    /// eine unrotierte Strasse verläuft.
    /// </summary>
    public static class KenneyTileProbe
    {
        private static readonly string[] Tiles =
        {
            "road-straight",
            "road-bend",
            "road-intersection",
            "road-crossroad",
            "road-end",
            "road-bridge"
        };

        [MenuItem("Tools/Delivery Chaos/9 - Kenney-Kacheln pruefen")]
        public static void Build()
        {
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo()) return;

            EditorSceneManager.NewScene(NewSceneSetup.DefaultGameObjects, NewSceneMode.Single);

            var root = new GameObject("TileProbe").transform;
            float spacing = KenneyLibrary.TileSize * 1.6f;

            var total = new Bounds(Vector3.zero, Vector3.zero);
            bool first = true;

            for (int i = 0; i < Tiles.Length; i++)
            {
                var go = KenneyLibrary.Place(KenneyLibrary.Roads, Tiles[i], root,
                    new Vector3(i * spacing, 0f, 0f));

                if (go == null) continue;
                go.name = i + "_" + Tiles[i];

                if (!KenneyLibrary.TryGetBounds(go, out Bounds b)) continue;

                Debug.Log(Tiles[i] + ": Weltgroesse = " + b.size.ToString("F2")
                          + "  (Maszstab " + KenneyLibrary.TileSize + ")");

                if (first) { total = b; first = false; }
                else total.Encapsulate(b);
            }

            // Zwei gerade Kacheln direkt aneinander: ergeben sie eine durchgehende
            // Strasse, verlaeuft road-straight entlang Z, sonst entlang X.
            var pairRoot = new GameObject("PaarTestZ").transform;
            for (int i = 0; i < 3; i++)
            {
                KenneyLibrary.Place(KenneyLibrary.Roads, "road-straight", pairRoot,
                    new Vector3(-spacing * 2f, 0f, i * KenneyLibrary.TileSize));
            }

            total.Encapsulate(new Bounds(new Vector3(-spacing * 2f, 0f, KenneyLibrary.TileSize), Vector3.one * 20f));

            PlaceTopDownCamera(total);

            Debug.Log("Testfeld gebaut. Reihe links = drei gerade Kacheln hintereinander in Z-Richtung.");
        }

        private static void PlaceTopDownCamera(Bounds area)
        {
            var existing = GameObject.Find("Main Camera");
            if (existing != null) Object.DestroyImmediate(existing);

            var go = new GameObject("ProbeCamera") { tag = "MainCamera" };
            var camera = go.AddComponent<Camera>();

            camera.orthographic = true;
            // Etwas Rand lassen, damit nichts am Bildrand klebt.
            camera.orthographicSize = Mathf.Max(area.extents.x, area.extents.z) * 0.62f;
            camera.clearFlags = CameraClearFlags.SolidColor;
            camera.backgroundColor = new Color(0.12f, 0.14f, 0.17f);

            go.transform.position = new Vector3(area.center.x, 60f, area.center.z);
            go.transform.rotation = Quaternion.Euler(90f, 0f, 0f);
        }
    }
}

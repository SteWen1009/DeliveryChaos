using UnityEditor;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Zugriff auf die importierten Kenney-Modelle (CC0, www.kenney.nl).
    /// Die FBX-Dateien werden als Prefab-Instanzen eingesetzt – das hält die
    /// Szenendatei klein, weil nur eine Referenz statt der ganzen Geometrie
    /// gespeichert wird.
    /// </summary>
    public static class KenneyLibrary
    {
        // Lizenz der Modelle: CC0 (Kenney, www.kenney.nl) - keine Namensnennung noetig.

        public const string Root = "Assets/_Project/ImportedAssets/Kenney";

        public const string Roads = "Roads";
        public const string Commercial = "Commercial";
        public const string Suburban = "Suburban";
        public const string Industrial = "Industrial";
        public const string MiniCharacters = "MiniCharacters";

        /// <summary>
        /// Weltgröße einer Kachel in Metern. Die Modelle sind auf 1 Einheit pro
        /// Kachel ausgelegt; 8 m ergibt eine glaubwürdige zweispurige Straße und
        /// passende Haus- und Baumhöhen.
        /// </summary>
        public const float TileSize = 8f;

        public static GameObject Load(string kit, string name)
        {
            string path = Root + "/" + kit + "/" + name + ".fbx";
            var asset = AssetDatabase.LoadAssetAtPath<GameObject>(path);

            if (asset == null)
                Debug.LogError("Kenney-Modell fehlt: " + path);

            return asset;
        }

        /// <summary>
        /// Setzt ein Modell in die Szene. yaw dreht um die Hochachse,
        /// scale ist der Weltmaßstab (Standard: eine Kachel = TileSize Meter).
        /// </summary>
        public static GameObject Place(string kit, string name, Transform parent,
            Vector3 position, float yaw = 0f, float scale = TileSize)
        {
            var prefab = Load(kit, name);
            if (prefab == null) return null;

            var instance = (GameObject)PrefabUtility.InstantiatePrefab(prefab, parent);
            instance.transform.position = position;
            instance.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            instance.transform.localScale = Vector3.one * scale;

            return instance;
        }

        private static readonly System.Collections.Generic.Dictionary<string, float> _footprints
            = new System.Collections.Generic.Dictionary<string, float>();

        /// <summary>
        /// Groesste waagrechte Ausdehnung eines Modells in Modell-Einheiten (vor der
        /// Skalierung). Wird gebraucht, um Gebaeude so einzupassen, dass sie nicht in
        /// die Nachbarkachel und damit auf die Fahrbahn ragen.
        /// </summary>
        public static float GetFootprint(string kit, string name)
        {
            string key = kit + "/" + name;
            if (_footprints.TryGetValue(key, out float cached)) return cached;

            float result = 1f;
            var prefab = Load(kit, name);

            if (prefab != null)
            {
                bool first = true;
                var combined = new Bounds();

                foreach (var filter in prefab.GetComponentsInChildren<MeshFilter>())
                {
                    if (filter.sharedMesh == null) continue;

                    if (first) { combined = filter.sharedMesh.bounds; first = false; }
                    else combined.Encapsulate(filter.sharedMesh.bounds);
                }

                if (!first) result = Mathf.Max(combined.size.x, combined.size.z);
            }

            _footprints[key] = result;
            return result;
        }

        /// <summary>Weltgröße aller Renderer eines Objekts – zum Prüfen des Maßstabs.</summary>
        public static bool TryGetBounds(GameObject go, out Bounds bounds)
        {
            var renderers = go.GetComponentsInChildren<MeshRenderer>();
            if (renderers.Length == 0)
            {
                bounds = default;
                return false;
            }

            bounds = renderers[0].bounds;
            for (int i = 1; i < renderers.Length; i++)
                bounds.Encapsulate(renderers[i].bounds);

            return true;
        }
    }
}

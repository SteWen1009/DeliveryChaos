using System.IO;
using UnityEditor;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Gemeinsame Helfer für die Szenen-Generatoren: Ordner anlegen, Platzhalter-Materialien
    /// erzeugen, Primitives ohne Collider bauen, private [SerializeField]-Felder setzen.
    /// </summary>
    public static class SceneBuildUtility
    {
        public const string ProjectRoot = "Assets/_Project";
        public const string MaterialFolder = ProjectRoot + "/Materials";
        public const string SceneFolder = ProjectRoot + "/Scenes";
        public const string InputAssetPath = ProjectRoot + "/Input/CartControls.inputactions";

        /// <summary>Legt einen Asset-Ordnerpfad an, falls er noch nicht existiert.</summary>
        public static void EnsureFolder(string assetPath)
        {
            if (AssetDatabase.IsValidFolder(assetPath)) return;

            string parent = Path.GetDirectoryName(assetPath).Replace('\\', '/');
            string leaf = Path.GetFileName(assetPath);

            if (!AssetDatabase.IsValidFolder(parent))
                EnsureFolder(parent);

            AssetDatabase.CreateFolder(parent, leaf);
        }

        /// <summary>
        /// Holt (oder erstellt) ein einfaches URP-Lit-Material in der gewünschten Farbe.
        /// URP braucht den Shader "Universal Render Pipeline/Lit" – der Standard-Shader
        /// aus der Built-in-Pipeline würde hier magenta rendern.
        /// </summary>
        public static Material GetOrCreateMaterial(string name, Color color, float smoothness = 0.1f)
        {
            EnsureFolder(MaterialFolder);
            string path = $"{MaterialFolder}/{name}.mat";

            var existing = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (existing != null) return existing;

            var shader = Shader.Find("Universal Render Pipeline/Lit");
            if (shader == null)
            {
                Debug.LogError("URP-Lit-Shader nicht gefunden. Ist die Universal Render Pipeline aktiv?");
                shader = Shader.Find("Standard");
            }

            var material = new Material(shader) { name = name };
            material.SetColor("_BaseColor", color);
            material.SetFloat("_Smoothness", smoothness);

            AssetDatabase.CreateAsset(material, path);
            return material;
        }

        /// <summary>
        /// Erzeugt ein Primitive als reines Sicht-Objekt. Der automatisch mitgelieferte
        /// Collider wird entfernt – Kollision regeln wir bewusst über eigene Collider.
        /// </summary>
        public static GameObject CreateVisual(PrimitiveType type, string name, Transform parent,
            Vector3 localPosition, Vector3 localScale, Material material, Vector3 localEuler = default)
        {
            var go = GameObject.CreatePrimitive(type);
            go.name = name;

            // Object.DestroyImmediate statt Destroy: im Editor (außerhalb Play Mode)
            // wird Destroy erst am Frame-Ende ausgeführt und greift hier nicht.
            var collider = go.GetComponent<Collider>();
            if (collider != null) Object.DestroyImmediate(collider);

            go.transform.SetParent(parent, false);
            go.transform.localPosition = localPosition;
            go.transform.localScale = localScale;
            go.transform.localEulerAngles = localEuler;

            if (material != null)
                go.GetComponent<MeshRenderer>().sharedMaterial = material;

            return go;
        }

        /// <summary>Erzeugt ein solides Objekt mit Collider (Gebäude, Boden, Hindernis).</summary>
        public static GameObject CreateSolid(PrimitiveType type, string name, Transform parent,
            Vector3 localPosition, Vector3 localScale, Material material, Vector3 localEuler = default)
        {
            var go = GameObject.CreatePrimitive(type);
            go.name = name;
            go.transform.SetParent(parent, false);
            go.transform.localPosition = localPosition;
            go.transform.localScale = localScale;
            go.transform.localEulerAngles = localEuler;
            go.isStatic = true;

            if (material != null)
                go.GetComponent<MeshRenderer>().sharedMaterial = material;

            return go;
        }

        /// <summary>
        /// Setzt ein privates [SerializeField] per SerializedObject – der offizielle Weg,
        /// serialisierte Felder aus Editor-Code zu befüllen (direkter Zugriff geht nicht,
        /// weil das Feld private ist).
        /// </summary>
        public static void SetPrivateReference(Object target, string fieldName, Object value)
        {
            var so = new SerializedObject(target);
            var prop = so.FindProperty(fieldName);
            if (prop == null)
            {
                Debug.LogError($"Feld '{fieldName}' auf {target.GetType().Name} nicht gefunden.");
                return;
            }

            prop.objectReferenceValue = value;
            so.ApplyModifiedPropertiesWithoutUndo();
        }

        public static void SetPrivateFloat(Object target, string fieldName, float value)
        {
            var so = new SerializedObject(target);
            var prop = so.FindProperty(fieldName);
            if (prop == null)
            {
                Debug.LogError($"Feld '{fieldName}' auf {target.GetType().Name} nicht gefunden.");
                return;
            }

            prop.floatValue = value;
            so.ApplyModifiedPropertiesWithoutUndo();
        }
    }
}

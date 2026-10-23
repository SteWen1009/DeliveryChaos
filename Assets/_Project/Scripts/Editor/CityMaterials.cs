using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Farbpalette und Spezial-Materialien der Stadt.
    /// </summary>
    public static class CityMaterials
    {
        /// <summary>Fassadenfarben – gedeckte, leicht warme Töne, die nebeneinander gut aussehen.</summary>
        public static readonly Color[] Facades =
        {
            new Color(0.91f, 0.86f, 0.76f), // Sandstein
            new Color(0.80f, 0.53f, 0.42f), // Terrakotta
            new Color(0.64f, 0.72f, 0.74f), // Taubenblau
            new Color(0.72f, 0.76f, 0.63f), // Salbei
            new Color(0.88f, 0.80f, 0.68f), // Creme
            new Color(0.76f, 0.62f, 0.64f), // Altrosa
            new Color(0.58f, 0.62f, 0.70f), // Schiefer
            new Color(0.86f, 0.72f, 0.50f), // Ocker
            new Color(0.69f, 0.74f, 0.79f), // Hellgrau-Blau
            new Color(0.83f, 0.60f, 0.48f), // Ziegelrot hell
            new Color(0.60f, 0.68f, 0.60f), // Graugruen
            new Color(0.92f, 0.89f, 0.83f), // Kalkweiss
            new Color(0.55f, 0.53f, 0.58f), // Basalt
            new Color(0.87f, 0.77f, 0.58f)  // Honig
        };

        public static readonly Color RoofColor = new Color(0.28f, 0.26f, 0.29f);
        public static readonly Color WindowColor = new Color(0.20f, 0.29f, 0.38f);
        public static readonly Color RoadColor = new Color(0.27f, 0.27f, 0.30f);
        public static readonly Color GrassColor = new Color(0.36f, 0.50f, 0.30f);
        public static readonly Color ZoneColor = new Color(0.35f, 0.78f, 1f, 0.26f);
        public static readonly Color ZoneRingColor = new Color(0.55f, 0.90f, 1f, 0.75f);

        /// <summary>
        /// Halbtransparentes URP-Material. URP stellt die Transparenz nicht über den
        /// Alphawert allein ein – Surface-Type, Blend-Modi, ZWrite, Keyword und
        /// RenderQueue müssen einzeln gesetzt werden, sonst bleibt das Material opak.
        /// </summary>
        public static Material GetOrCreateTransparent(string name, Color color, float emission = 0f)
        {
            SceneBuildUtility.EnsureFolder(SceneBuildUtility.MaterialFolder);
            string path = SceneBuildUtility.MaterialFolder + "/" + name + ".mat";

            var existing = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (existing != null) return existing;

            var shader = Shader.Find("Universal Render Pipeline/Lit");
            var material = new Material(shader) { name = name };

            material.SetColor("_BaseColor", color);
            material.SetFloat("_Surface", 1f);
            material.SetFloat("_Blend", 0f);
            material.SetFloat("_SrcBlend", (float)BlendMode.SrcAlpha);
            material.SetFloat("_DstBlend", (float)BlendMode.OneMinusSrcAlpha);
            material.SetFloat("_ZWrite", 0f);
            material.SetFloat("_AlphaClip", 0f);
            material.EnableKeyword("_SURFACE_TYPE_TRANSPARENT");
            material.DisableKeyword("_ALPHATEST_ON");
            material.renderQueue = (int)RenderQueue.Transparent;

            // Transparente Zonen sollen keine Schatten werfen, sonst wirken sie wie Wände.
            material.SetShaderPassEnabled("ShadowCaster", false);

            if (emission > 0f)
            {
                material.EnableKeyword("_EMISSION");
                material.SetColor("_EmissionColor", new Color(color.r, color.g, color.b) * emission);
            }

            AssetDatabase.CreateAsset(material, path);
            return material;
        }

        /// <summary>Leuchtendes, undurchsichtiges Material – für Feuerball und Blitz.</summary>
        public static Material GetOrCreateEmissive(string name, Color color, float emission)
        {
            SceneBuildUtility.EnsureFolder(SceneBuildUtility.MaterialFolder);
            string path = SceneBuildUtility.MaterialFolder + "/" + name + ".mat";

            var existing = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (existing != null) return existing;

            var material = GetOrCreateTransparent(name + "_base", color);
            var copy = new Material(material) { name = name };
            copy.EnableKeyword("_EMISSION");
            copy.SetColor("_EmissionColor", new Color(color.r, color.g, color.b) * emission);

            AssetDatabase.CreateAsset(copy, path);
            return copy;
        }
    }
}

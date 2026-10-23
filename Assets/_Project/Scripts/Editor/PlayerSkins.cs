using System.IO;
using UnityEditor;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Erzeugt die Farbvarianten der Spielfigur. Die Kenney-Figur nutzt eine Farbpalette (colormap.png);
    /// das Blau von Muetze und Shirt wird hier in sieben weitere Farben getauscht, ohne das Modell
    /// anzufassen. Ergebnis: acht Materialien (Blau, Rot, Gelb, Gruen, Orange, Braun, Lila, Pink).
    /// </summary>
    public static class PlayerSkins
    {
        private const string SourcePath = SceneBuildUtility.ProjectRoot + "/ImportedAssets/Kenney/MiniCharacters/Textures/colormap.png";
        private const string TextureFolder = SceneBuildUtility.ProjectRoot + "/Textures/Players";

        // Das Blau der Palette (Muetze, Shirt) und die Farben, die es ersetzen. Reihenfolge = WarehouseColors.
        private static readonly Color32 SourceBlue = new Color32(103, 148, 217, 255);

        private static readonly Color32[] Targets =
        {
            new Color32(103, 148, 217, 255), // 0 Blau (Original)
            new Color32(222, 66, 62, 255),   // 1 Rot
            new Color32(255, 205, 66, 255),  // 2 Gelb
            new Color32(82, 196, 108, 255),  // 3 Gruen
            new Color32(255, 136, 48, 255),  // 4 Orange
            new Color32(146, 96, 58, 255),   // 5 Braun
            new Color32(160, 108, 232, 255), // 6 Lila
            new Color32(240, 118, 200, 255), // 7 Pink
        };

        public static Material[] Build()
        {
            var materials = new Material[Targets.Length];

            byte[] sourceBytes = File.ReadAllBytes(Path.Combine(Directory.GetCurrentDirectory(), SourcePath));
            var source = new Texture2D(2, 2, TextureFormat.RGBA32, false);
            source.LoadImage(sourceBytes);
            Color32[] pixels = source.GetPixels32();

            for (int i = 0; i < Targets.Length; i++)
            {
                var variant = new Color32[pixels.Length];

                for (int p = 0; p < pixels.Length; p++)
                {
                    Color32 c = pixels[p];
                    int dr = c.r - SourceBlue.r, dg = c.g - SourceBlue.g, db = c.b - SourceBlue.b;
                    bool isBlue = dr * dr + dg * dg + db * db < 38 * 38;

                    variant[p] = isBlue && i > 0 ? new Color32(Targets[i].r, Targets[i].g, Targets[i].b, c.a) : c;
                }

                var texture = new Texture2D(source.width, source.height, TextureFormat.RGBA32, false);
                texture.SetPixels32(variant);
                texture.Apply();

                string assetPath = TextureFolder + "/skin_" + i + ".png";
                string full = Path.Combine(Directory.GetCurrentDirectory(), assetPath);
                Directory.CreateDirectory(Path.GetDirectoryName(full));
                File.WriteAllBytes(full, texture.EncodeToPNG());
                Object.DestroyImmediate(texture);

                AssetDatabase.ImportAsset(assetPath, ImportAssetOptions.ForceUpdate);

                // Wie bei Kenney: harte Pixel, keine Mip-Maps - sonst verschmieren die Farbfelder.
                var importer = (TextureImporter)AssetImporter.GetAtPath(assetPath);
                if (importer != null)
                {
                    importer.filterMode = FilterMode.Point;
                    importer.mipmapEnabled = false;
                    importer.wrapMode = TextureWrapMode.Clamp;
                    importer.SaveAndReimport();
                }

                var loaded = AssetDatabase.LoadAssetAtPath<Texture2D>(assetPath);
                var material = SceneBuildUtility.GetOrCreateMaterial("M_PlayerSkin" + i, Color.white, 0.1f);
                material.SetColor("_BaseColor", Color.white);
                material.SetTexture("_BaseMap", loaded);
                EditorUtility.SetDirty(material);
                materials[i] = material;
            }

            Object.DestroyImmediate(source);
            return materials;
        }
    }
}

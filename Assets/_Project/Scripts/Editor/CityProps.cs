using DeliveryChaos.Core;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Straßenmöblierung: Ampeln, Schilder, Hydranten, Laternen, Bäume, Geländer.
    /// Alles aus Primitives zusammengesetzt – das reicht, damit die Stadt bewohnt wirkt.
    /// </summary>
    public static class CityProps
    {
        private static Material Metal => SceneBuildUtility.GetOrCreateMaterial("M_Metal", new Color(0.34f, 0.36f, 0.39f), 0.65f);
        private static Material DarkMetal => SceneBuildUtility.GetOrCreateMaterial("M_DarkMetal", new Color(0.15f, 0.16f, 0.18f), 0.5f);
        private static Material LightRed => SceneBuildUtility.GetOrCreateMaterial("M_LightRed", new Color(0.90f, 0.15f, 0.12f));
        private static Material LightAmber => SceneBuildUtility.GetOrCreateMaterial("M_LightAmber", new Color(0.95f, 0.70f, 0.12f));
        private static Material LightGreen => SceneBuildUtility.GetOrCreateMaterial("M_LightGreen", new Color(0.20f, 0.80f, 0.35f));
        private static Material SignBlue => SceneBuildUtility.GetOrCreateMaterial("M_SignBlue", new Color(0.13f, 0.32f, 0.62f));
        private static Material SignWhite => SceneBuildUtility.GetOrCreateMaterial("M_SignWhite", new Color(0.90f, 0.91f, 0.92f));
        private static Material HydrantRed => SceneBuildUtility.GetOrCreateMaterial("M_Hydrant", new Color(0.72f, 0.11f, 0.10f));
        private static Material Trunk => SceneBuildUtility.GetOrCreateMaterial("M_Trunk", new Color(0.32f, 0.24f, 0.17f));
        private static Material LeavesA => SceneBuildUtility.GetOrCreateMaterial("M_LeavesA", new Color(0.24f, 0.45f, 0.22f));
        private static Material LeavesB => SceneBuildUtility.GetOrCreateMaterial("M_LeavesB", new Color(0.31f, 0.53f, 0.26f));
        private static Material LampGlass => SceneBuildUtility.GetOrCreateMaterial("M_LampGlass", new Color(1f, 0.93f, 0.72f));

        /// <summary>Dünner Stehcollider, damit man Masten rammen kann, ohne dass sie den Weg blockieren.</summary>
        private static void AddPoleCollider(GameObject root, float height, float radius)
        {
            var collider = root.AddComponent<CapsuleCollider>();
            collider.height = height;
            collider.radius = radius;
            collider.center = new Vector3(0f, height * 0.5f, 0f);
        }

        public static GameObject CreateTrafficLight(Transform parent, Vector3 position, float yaw)
        {
            var root = new GameObject("TrafficLight");
            root.transform.SetParent(parent, false);
            root.transform.position = position;
            root.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            root.isStatic = true;

            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Pole", root.transform,
                new Vector3(0f, 1.9f, 0f), new Vector3(0.14f, 1.9f, 0.14f), Metal);

            SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Head", root.transform,
                new Vector3(0f, 4.05f, 0.1f), new Vector3(0.42f, 1.15f, 0.36f), DarkMetal);

            SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "Red", root.transform,
                new Vector3(0f, 4.42f, 0.27f), Vector3.one * 0.22f, LightRed);
            SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "Amber", root.transform,
                new Vector3(0f, 4.05f, 0.27f), Vector3.one * 0.22f, LightAmber);
            SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "Green", root.transform,
                new Vector3(0f, 3.68f, 0.27f), Vector3.one * 0.22f, LightGreen);

            AddPoleCollider(root, 4.4f, 0.16f);
            return root;
        }

        public static GameObject CreateStreetSign(Transform parent, Vector3 position, float yaw)
        {
            var root = new GameObject("StreetSign");
            root.transform.SetParent(parent, false);
            root.transform.position = position;
            root.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            root.isStatic = true;

            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Pole", root.transform,
                new Vector3(0f, 1.2f, 0f), new Vector3(0.08f, 1.2f, 0.08f), Metal);

            SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Plate", root.transform,
                new Vector3(0f, 2.45f, 0f), new Vector3(1.5f, 0.34f, 0.06f), SignBlue);

            SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Text", root.transform,
                new Vector3(0f, 2.45f, 0.04f), new Vector3(1.2f, 0.1f, 0.03f), SignWhite);

            AddPoleCollider(root, 2.6f, 0.1f);
            return root;
        }

        public static GameObject CreateHydrant(Transform parent, Vector3 position)
        {
            var root = new GameObject("Hydrant");
            root.transform.SetParent(parent, false);
            root.transform.position = position;
            root.isStatic = true;

            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Body", root.transform,
                new Vector3(0f, 0.38f, 0f), new Vector3(0.28f, 0.38f, 0.28f), HydrantRed);
            SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "Cap", root.transform,
                new Vector3(0f, 0.82f, 0f), new Vector3(0.3f, 0.22f, 0.3f), HydrantRed);
            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "NozzleL", root.transform,
                new Vector3(-0.2f, 0.52f, 0f), new Vector3(0.1f, 0.1f, 0.1f), HydrantRed,
                new Vector3(0f, 0f, 90f));
            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "NozzleR", root.transform,
                new Vector3(0.2f, 0.52f, 0f), new Vector3(0.1f, 0.1f, 0.1f), HydrantRed,
                new Vector3(0f, 0f, 90f));

            return root;
        }

        public static GameObject CreateStreetLamp(Transform parent, Vector3 position, float yaw)
        {
            var root = new GameObject("StreetLamp");
            root.transform.SetParent(parent, false);
            root.transform.position = position;
            root.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            root.isStatic = true;

            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Pole", root.transform,
                new Vector3(0f, 2.6f, 0f), new Vector3(0.13f, 2.6f, 0.13f), Metal);
            SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Arm", root.transform,
                new Vector3(0f, 5.15f, 0.6f), new Vector3(0.11f, 0.11f, 1.3f), Metal);
            SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Lamp", root.transform,
                new Vector3(0f, 5.0f, 1.18f), new Vector3(0.45f, 0.16f, 0.7f), LampGlass);

            AddPoleCollider(root, 5.2f, 0.15f);
            return root;
        }

        public static GameObject CreateTree(Transform parent, Vector3 position, float scale)
        {
            var root = new GameObject("Tree");
            root.transform.SetParent(parent, false);
            root.transform.position = position;
            root.transform.localScale = Vector3.one * scale;
            root.isStatic = true;

            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Trunk", root.transform,
                new Vector3(0f, 1.4f, 0f), new Vector3(0.33f, 1.4f, 0.33f), Trunk);

            // Mehrere versetzte Kugeln wirken deutlich organischer als eine einzelne.
            SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "CrownA", root.transform,
                new Vector3(0f, 3.5f, 0f), Vector3.one * 2.5f, LeavesA);
            SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "CrownB", root.transform,
                new Vector3(0.7f, 3.0f, 0.35f), Vector3.one * 1.8f, LeavesB);
            SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "CrownC", root.transform,
                new Vector3(-0.6f, 3.15f, -0.4f), Vector3.one * 1.7f, LeavesB);

            var collider = root.AddComponent<CapsuleCollider>();
            collider.height = 3f;
            collider.radius = 0.4f;
            collider.center = new Vector3(0f, 1.5f, 0f);

            return root;
        }

        /// <summary>Geländer und Pfeiler einer Brücke entlang eines Abschnitts.</summary>
        public static void CreateBridgeStructure(Transform parent, RoadSegment segment)
        {
            var root = new GameObject("BridgeStructure");
            root.transform.SetParent(parent, false);
            root.isStatic = true;

            Vector2 delta = segment.B - segment.A;
            float length = delta.magnitude;
            Vector2 dir = delta / length;
            var perp = new Vector2(-dir.y, dir.x);

            int steps = Mathf.Max(2, Mathf.CeilToInt(length / 4f));

            for (int i = 0; i < steps; i++)
            {
                float t = (i + 0.5f) / steps;
                Vector2 center = segment.A + delta * t;
                float h = CityTerrain.SampleRoadHeight(segment, t, center.x, center.y);

                // Tragende Fahrbahnplatte mit Collider. Ohne sie faende der Wagen auf
                // der Bruecke keinen Boden und fiele in den Fluss - das Strassen-Mesh
                // allein ist unendlich duenn.
                var deck = SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Deck", root.transform,
                    new Vector3(center.x, h - 0.45f, center.y),
                    new Vector3(segment.Width + 1.4f, 0.9f, length / steps + 0.6f),
                    SceneBuildUtility.GetOrCreateMaterial("M_Concrete", new Color(0.55f, 0.54f, 0.52f)));
                deck.transform.rotation = Quaternion.LookRotation(new Vector3(dir.x, 0f, dir.y));

                // Nur dort Gelaender, wo die Bruecke tatsaechlich ueber dem Wasser schwebt.
                if (h - CityTerrain.SampleHeight(center.x, center.y) < 0.4f) continue;

                for (int side = -1; side <= 1; side += 2)
                {
                    Vector2 p = center + perp * (segment.HalfWidth + 0.3f) * side;

                    var post = SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Rail", root.transform,
                        new Vector3(p.x, h + 0.65f, p.y), new Vector3(0.18f, 1.3f, 4.2f), Metal);
                    post.transform.rotation = Quaternion.LookRotation(new Vector3(dir.x, 0f, dir.y));
                }

                // Pfeiler alle paar Abschnitte bis hinunter ins Flussbett.
                if (i % 4 == 0)
                {
                    float bed = CityTerrain.SampleHeight(center.x, center.y);
                    float pillarHeight = Mathf.Max(0.5f, h - bed);

                    SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Pillar", root.transform,
                        new Vector3(center.x, bed + pillarHeight * 0.5f, center.y),
                        new Vector3(2.4f, pillarHeight, 2.4f),
                        SceneBuildUtility.GetOrCreateMaterial("M_Concrete", new Color(0.55f, 0.54f, 0.52f)));
                }
            }
        }
    }
}

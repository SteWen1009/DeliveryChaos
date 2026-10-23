using System.Collections.Generic;
using DeliveryChaos.Cart;
using UnityEditor;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut einen Einkaufswagen prozedural: Gitterkorb, Ablageboden, Rahmen, Griff und
    /// vier Räder. Alle Drahtteile werden zu EINEM Mesh zusammengefasst – ein Wagen mit
    /// rund hundert einzelnen Rohr-Objekten wäre sonst unnötig teuer.
    ///
    /// Koordinaten: +Z vorne, +X rechts, +Y oben, Ursprung in der Wagenmitte. Der
    /// Boden liegt bei <see cref="GroundY"/>, passend zur Federung im CartController.
    /// </summary>
    public static class ShoppingCartModel
    {
        public const float GroundY = -0.45f;
        public const float WheelRadius = 0.075f;

        private const float WireRadius = 0.0075f;
        private const float RimRadius = 0.0135f;
        private const float FrameRadius = 0.013f;

        // Korb: unten schmaler als oben, wie bei echten Wagen.
        private const float BasketBottomY = -0.08f;
        private const float BasketTopY = 0.40f;
        private const float BottomHalfWidth = 0.25f;
        private const float TopHalfWidth = 0.36f;
        private const float BottomBack = -0.40f, BottomFront = 0.42f;
        private const float TopBack = -0.50f, TopFront = 0.55f;

        // Griff ragt nach hinten und oben.
        private const float HandleY = 0.52f;
        private const float HandleZ = -0.74f;
        private const float HandleHalfWidth = 0.335f;

        private const float ShelfY = -0.27f;

        public static readonly Vector3[] WheelCenters =
        {
            new Vector3(-0.29f, GroundY + WheelRadius, 0.43f),   // vorne links
            new Vector3(0.29f, GroundY + WheelRadius, 0.43f),    // vorne rechts
            new Vector3(-0.29f, GroundY + WheelRadius, -0.43f),  // hinten links
            new Vector3(0.29f, GroundY + WheelRadius, -0.43f)    // hinten rechts
        };

        public static void Build(Transform cartRoot)
        {
            // Farbe bei jedem Bauen auffrischen, aber das Material NICHT loeschen: Die Lagerhalle baut
            // vier Wagen hintereinander, und ein geloeschtes Material liesse die ersten drei pink aussehen.
            var metal = SceneBuildUtility.GetOrCreateMaterial("M_CartMetal", new Color(0.66f, 0.73f, 0.82f), 0.5f);
            metal.SetColor("_BaseColor", new Color(0.66f, 0.73f, 0.82f));
            metal.SetFloat("_Smoothness", 0.5f);
            EditorUtility.SetDirty(metal);
            var grip = SceneBuildUtility.GetOrCreateMaterial("M_CartGrip", new Color(0.88f, 0.24f, 0.20f), 0.35f);
            var tire = SceneBuildUtility.GetOrCreateMaterial("M_CartTire", new Color(0.10f, 0.10f, 0.12f), 0.2f);
            var hub = SceneBuildUtility.GetOrCreateMaterial("M_CartHub", new Color(0.72f, 0.74f, 0.78f), 0.5f);

            var visuals = new GameObject("Visuals").transform;
            visuals.SetParent(cartRoot, false);

            // --- Metallgestell + Griff als ein Mesh mit zwei Teilmaterialien ---
            var wire = new List<Mesh>();
            var gripParts = new List<Mesh>();

            BuildBasket(wire);
            BuildFrame(wire);
            BuildShelf(wire);
            BuildHandle(wire, gripParts);

            Mesh metalMesh = Combine(wire, "ShoppingCartMetal");
            Mesh gripMesh = Combine(gripParts, "ShoppingCartGrip");

            var body = new GameObject("CartBody");
            body.transform.SetParent(visuals, false);
            body.AddComponent<MeshFilter>().sharedMesh = SaveMesh(metalMesh);
            body.AddComponent<MeshRenderer>().sharedMaterial = metal;

            var gripObject = new GameObject("HandleGrip");
            gripObject.transform.SetParent(visuals, false);
            gripObject.AddComponent<MeshFilter>().sharedMesh = SaveMesh(gripMesh);
            gripObject.AddComponent<MeshRenderer>().sharedMaterial = grip;

            // --- Räder: eigene Objekte, damit sie sich drehen und lenken können ---
            var wheelRoots = new Transform[4];
            var spinners = new Transform[4];
            string[] names = { "WheelFL", "WheelFR", "WheelRL", "WheelRR" };

            for (int i = 0; i < 4; i++)
            {
                CreateWheel(visuals, names[i], WheelCenters[i], tire, hub, out wheelRoots[i], out spinners[i]);
            }

            var animator = cartRoot.gameObject.AddComponent<CartVisuals>();
            SceneBuildUtility.SetPrivateReference(animator, "_cart", cartRoot.GetComponent<CartController>());

            var so = new SerializedObject(animator);
            SetTransformArray(so, "_wheelPivots", wheelRoots);
            SetTransformArray(so, "_wheelSpinners", spinners);
            so.FindProperty("_wheelRadius").floatValue = WheelRadius;
            so.ApplyModifiedPropertiesWithoutUndo();
        }

        private static void SetTransformArray(SerializedObject so, string field, Transform[] values)
        {
            var prop = so.FindProperty(field);
            prop.arraySize = values.Length;
            for (int i = 0; i < values.Length; i++)
                prop.GetArrayElementAtIndex(i).objectReferenceValue = values[i];
        }

        // --- Korb ---

        private static void BuildBasket(List<Mesh> parts)
        {
            // Die vier Ecken unten und oben. Index: 0 = hinten links, 1 = hinten rechts,
            // 2 = vorne rechts, 3 = vorne links (im Kreis, damit die Waende Paare bilden).
            Vector3[] bottom =
            {
                new Vector3(-BottomHalfWidth, BasketBottomY, BottomBack),
                new Vector3(BottomHalfWidth, BasketBottomY, BottomBack),
                new Vector3(BottomHalfWidth, BasketBottomY, BottomFront),
                new Vector3(-BottomHalfWidth, BasketBottomY, BottomFront)
            };

            Vector3[] top =
            {
                new Vector3(-TopHalfWidth, BasketTopY, TopBack),
                new Vector3(TopHalfWidth, BasketTopY, TopBack),
                new Vector3(TopHalfWidth, BasketTopY, TopFront),
                new Vector3(-TopHalfWidth, BasketTopY, TopFront)
            };

            // Oberer Rand und unterer Rahmen als dickere Rohre.
            for (int i = 0; i < 4; i++)
            {
                int next = (i + 1) % 4;
                parts.Add(Tube(top[i], top[next], RimRadius, 8));
                parts.Add(Tube(bottom[i], bottom[next], FrameRadius * 0.8f, 6));
                // Eckstreben von unten nach oben.
                parts.Add(Tube(bottom[i], top[i], FrameRadius * 0.8f, 6));
            }

            // Gitter auf jeder Wand: senkrechte Staebe plus waagrechte Ringe, die der
            // Konizitaet des Korbs folgen.
            for (int wall = 0; wall < 4; wall++)
            {
                int next = (wall + 1) % 4;

                Vector3 b0 = bottom[wall], b1 = bottom[next];
                Vector3 t0 = top[wall], t1 = top[next];

                float length = Vector3.Distance(t0, t1);
                int bars = Mathf.Max(3, Mathf.RoundToInt(length / 0.095f));

                for (int i = 1; i < bars; i++)
                {
                    float f = (float)i / bars;
                    parts.Add(Tube(Vector3.Lerp(b0, b1, f), Vector3.Lerp(t0, t1, f), WireRadius, 4));
                }

                const int rings = 4;
                for (int r = 1; r <= rings; r++)
                {
                    float h = (float)r / (rings + 1);
                    parts.Add(Tube(Vector3.Lerp(b0, t0, h), Vector3.Lerp(b1, t1, h), WireRadius, 4));
                }
            }

            // Bodengitter: Laengs- und Querdraehte.
            const int longitudinal = 6;
            for (int i = 0; i <= longitudinal; i++)
            {
                float x = Mathf.Lerp(-BottomHalfWidth, BottomHalfWidth, (float)i / longitudinal);
                parts.Add(Tube(new Vector3(x, BasketBottomY, BottomBack),
                               new Vector3(x, BasketBottomY, BottomFront), WireRadius, 4));
            }

            const int cross = 8;
            for (int i = 1; i < cross; i++)
            {
                float z = Mathf.Lerp(BottomBack, BottomFront, (float)i / cross);
                parts.Add(Tube(new Vector3(-BottomHalfWidth, BasketBottomY, z),
                               new Vector3(BottomHalfWidth, BasketBottomY, z), WireRadius, 4));
            }
        }

        // --- Unterbau ---

        private static void BuildFrame(List<Mesh> parts)
        {
            // Zwei Laengsholme, auf denen die Raeder sitzen.
            for (int side = -1; side <= 1; side += 2)
            {
                float x = 0.25f * side;
                parts.Add(Tube(new Vector3(x, ShelfY, -0.46f), new Vector3(x, ShelfY, 0.50f), FrameRadius, 6));

                // Von den Holmen hoch zum Korbboden.
                parts.Add(Tube(new Vector3(x, ShelfY, -0.38f), new Vector3(x * 0.98f, BasketBottomY, BottomBack), FrameRadius, 6));
                parts.Add(Tube(new Vector3(x, ShelfY, 0.40f), new Vector3(x * 0.98f, BasketBottomY, BottomFront), FrameRadius, 6));
            }

            // Querstreben vorne und hinten.
            parts.Add(Tube(new Vector3(-0.25f, ShelfY, -0.44f), new Vector3(0.25f, ShelfY, -0.44f), FrameRadius, 6));
            parts.Add(Tube(new Vector3(-0.25f, ShelfY, 0.46f), new Vector3(0.25f, ShelfY, 0.46f), FrameRadius, 6));

            // Radgabeln: kurze Rohre von den Holmen zu den Radachsen.
            foreach (var wheel in WheelCenters)
            {
                float x = Mathf.Sign(wheel.x) * 0.25f;
                parts.Add(Tube(new Vector3(x, ShelfY, wheel.z), new Vector3(wheel.x, wheel.y + 0.045f, wheel.z), FrameRadius, 6));
            }
        }

        private static void BuildShelf(List<Mesh> parts)
        {
            const int along = 5;
            for (int i = 0; i <= along; i++)
            {
                float x = Mathf.Lerp(-0.25f, 0.25f, (float)i / along);
                parts.Add(Tube(new Vector3(x, ShelfY + 0.006f, -0.44f), new Vector3(x, ShelfY + 0.006f, 0.46f), WireRadius, 4));
            }

            const int across = 8;
            for (int i = 1; i < across; i++)
            {
                float z = Mathf.Lerp(-0.44f, 0.46f, (float)i / across);
                parts.Add(Tube(new Vector3(-0.25f, ShelfY + 0.006f, z), new Vector3(0.25f, ShelfY + 0.006f, z), WireRadius, 4));
            }
        }

        // --- Griff ---

        private static void BuildHandle(List<Mesh> metalParts, List<Mesh> gripParts)
        {
            for (int side = -1; side <= 1; side += 2)
            {
                var from = new Vector3(TopHalfWidth * side, BasketTopY, TopBack);
                var to = new Vector3(HandleHalfWidth * side, HandleY, HandleZ);
                metalParts.Add(Tube(from, to, FrameRadius * 1.15f, 8));
            }

            // Der Griff selbst ist ein roter Kunststoffbuegel, etwas dicker als das Gestell.
            gripParts.Add(Tube(new Vector3(-HandleHalfWidth, HandleY, HandleZ),
                               new Vector3(HandleHalfWidth, HandleY, HandleZ), 0.0215f, 10));
        }

        // --- Raeder ---

        private static void CreateWheel(Transform parent, string name, Vector3 center,
            Material tire, Material hub, out Transform pivot, out Transform spinner)
        {
            pivot = new GameObject(name).transform;
            pivot.SetParent(parent, false);
            pivot.localPosition = center;

            spinner = new GameObject("Spin").transform;
            spinner.SetParent(pivot, false);

            // Zylinder-Primitive stehen aufrecht und sind 2 Einheiten hoch. Auf die Seite
            // gelegt (90 Grad um Z) zeigt ihre Achse entlang X – genau die Radachse.
            float diameter = WheelRadius * 2f;
            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Tire", spinner,
                Vector3.zero, new Vector3(diameter, 0.022f, diameter), tire, new Vector3(0f, 0f, 90f));
            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Hub", spinner,
                Vector3.zero, new Vector3(diameter * 0.52f, 0.026f, diameter * 0.52f), hub, new Vector3(0f, 0f, 90f));
        }

        // --- Mesh-Werkzeuge ---

        /// <summary>
        /// Ein Rohr zwischen zwei Punkten als Prisma mit n Seiten. Bewusst ohne
        /// Endkappen: die Enden verschwinden in anderen Rohren, und bei einer
        /// Drahtstaerke von 1,5 cm waeren sie ohnehin nicht zu sehen.
        /// </summary>
        private static Mesh Tube(Vector3 a, Vector3 b, float radius, int sides)
        {
            Vector3 axis = b - a;
            float length = axis.magnitude;
            Vector3 dir = length < 0.0001f ? Vector3.up : axis / length;

            // Beliebigen Vektor waehlen, der nicht parallel zur Achse liegt, und daraus
            // zwei Querachsen bilden.
            Vector3 helper = Mathf.Abs(Vector3.Dot(dir, Vector3.up)) > 0.95f ? Vector3.right : Vector3.up;
            Vector3 u = Vector3.Cross(dir, helper).normalized;
            Vector3 v = Vector3.Cross(dir, u).normalized;

            var vertices = new Vector3[sides * 2];
            var normals = new Vector3[sides * 2];
            var triangles = new int[sides * 6];

            for (int i = 0; i < sides; i++)
            {
                float angle = i * Mathf.PI * 2f / sides;
                Vector3 radial = u * Mathf.Cos(angle) + v * Mathf.Sin(angle);

                vertices[i] = a + radial * radius;
                vertices[i + sides] = b + radial * radius;
                normals[i] = radial;
                normals[i + sides] = radial;

                int next = (i + 1) % sides;
                int t = i * 6;
                triangles[t] = i; triangles[t + 1] = i + sides; triangles[t + 2] = next;
                triangles[t + 3] = next; triangles[t + 4] = i + sides; triangles[t + 5] = next + sides;
            }

            var mesh = new Mesh();
            mesh.vertices = vertices;
            mesh.normals = normals;
            mesh.triangles = triangles;
            return mesh;
        }

        private static Mesh Combine(List<Mesh> parts, string name)
        {
            var combine = new CombineInstance[parts.Count];
            for (int i = 0; i < parts.Count; i++)
            {
                combine[i].mesh = parts[i];
                combine[i].transform = Matrix4x4.identity;
            }

            var result = new Mesh { name = name };
            result.indexFormat = UnityEngine.Rendering.IndexFormat.UInt32;
            result.CombineMeshes(combine, true, true);
            result.RecalculateBounds();

            // Die Einzelteile sind nur Zwischenprodukte.
            foreach (var part in parts) Object.DestroyImmediate(part);

            return result;
        }

        private static Mesh SaveMesh(Mesh mesh)
        {
            SceneBuildUtility.EnsureFolder(CityMeshes.MeshFolder);
            string path = CityMeshes.MeshFolder + "/" + mesh.name + ".asset";

            var existing = AssetDatabase.LoadAssetAtPath<Mesh>(path);
            if (existing != null)
            {
                existing.Clear();
                existing.indexFormat = mesh.indexFormat;
                existing.vertices = mesh.vertices;
                existing.normals = mesh.normals;
                existing.triangles = mesh.triangles;
                existing.RecalculateBounds();
                EditorUtility.SetDirty(existing);
                return existing;
            }

            AssetDatabase.CreateAsset(mesh, path);
            return mesh;
        }
    }
}

using System.Collections.Generic;
using DeliveryChaos.Core;
using UnityEditor;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Erzeugt die prozeduralen Meshes der Stadt: Gelände, Fahrbahnen, Gehsteige,
    /// Mittellinien und die Wasserfläche des Flusses. Alles schmiegt sich an dieselbe
    /// Höhenfunktion an, Brücken heben sich über das Wasser.
    /// </summary>
    public static class CityMeshes
    {
        public const string MeshFolder = SceneBuildUtility.ProjectRoot + "/Meshes";

        private const float SegmentLength = 4f;

        public static Mesh BuildTerrain(int resolution)
        {
            float half = CityTerrain.HalfSize;
            float step = half * 2f / resolution;
            int side = resolution + 1;

            var vertices = new Vector3[side * side];
            var uvs = new Vector2[side * side];

            for (int z = 0; z < side; z++)
            {
                for (int x = 0; x < side; x++)
                {
                    float wx = -half + x * step;
                    float wz = -half + z * step;

                    int i = z * side + x;
                    vertices[i] = new Vector3(wx, CityTerrain.SampleHeight(wx, wz), wz);
                    uvs[i] = new Vector2(wx * 0.05f, wz * 0.05f);
                }
            }

            var triangles = new int[resolution * resolution * 6];
            int t = 0;
            for (int z = 0; z < resolution; z++)
            {
                for (int x = 0; x < resolution; x++)
                {
                    int bl = z * side + x;
                    int br = bl + 1;
                    int tl = bl + side;
                    int tr = tl + 1;

                    triangles[t++] = bl; triangles[t++] = tl; triangles[t++] = br;
                    triangles[t++] = br; triangles[t++] = tl; triangles[t++] = tr;
                }
            }

            var mesh = NewMesh("CityTerrain");
            mesh.vertices = vertices;
            mesh.uv = uvs;
            mesh.triangles = triangles;
            mesh.RecalculateNormals();
            mesh.RecalculateBounds();

            return SaveMesh(mesh, "CityTerrain");
        }

        /// <summary>Fahrbahnen aller Abschnitte als ein Mesh.</summary>
        public static Mesh BuildRoads(float yOffset)
        {
            var b = new StripBuilder();
            foreach (var road in CityTerrain.Roads)
                b.AppendBand(road, -road.HalfWidth, road.HalfWidth, yOffset);

            return SaveMesh(b.ToMesh("CityRoads"), "CityRoads");
        }

        /// <summary>Gehsteige als erhöhte Bänder links und rechts der Fahrbahn.</summary>
        public static Mesh BuildSidewalks(float yOffset)
        {
            var b = new StripBuilder();
            float w = CityTerrain.SidewalkWidth;

            foreach (var road in CityTerrain.Roads)
            {
                // Auf Brücken gibt es stattdessen Geländer – dort keine Gehsteige.
                if (road.IsBridge) continue;

                b.AppendBand(road, -road.HalfWidth - w, -road.HalfWidth, yOffset);
                b.AppendBand(road, road.HalfWidth, road.HalfWidth + w, yOffset);
            }

            return SaveMesh(b.ToMesh("CitySidewalks"), "CitySidewalks");
        }

        /// <summary>Unterbrochene Mittellinie – nur auf den breiten Achsen.</summary>
        public static Mesh BuildRoadMarkings(float yOffset)
        {
            var b = new StripBuilder();

            foreach (var road in CityTerrain.Roads)
            {
                if (road.Width < CityTerrain.AvenueWidth - 0.1f) continue;
                b.AppendBand(road, -0.28f, 0.28f, yOffset, dashed: true);
            }

            return SaveMesh(b.ToMesh("CityMarkings"), "CityMarkings");
        }

        /// <summary>Wasserfläche: ein flaches Band, das dem Flusslauf folgt.</summary>
        public static Mesh BuildRiver()
        {
            var vertices = new List<Vector3>();
            var triangles = new List<int>();
            var uvs = new List<Vector2>();

            float half = CityTerrain.HalfSize;
            float bank = CityTerrain.RiverHalfWidth + 3f;
            const int steps = 60;

            for (int i = 0; i <= steps; i++)
            {
                float x = Mathf.Lerp(-half, half, (float)i / steps);
                float cz = CityTerrain.RiverCenterZ(x);

                vertices.Add(new Vector3(x, CityTerrain.WaterLevel, cz - bank));
                vertices.Add(new Vector3(x, CityTerrain.WaterLevel, cz + bank));

                float v = (float)i / steps * 12f;
                uvs.Add(new Vector2(0f, v));
                uvs.Add(new Vector2(1f, v));
            }

            for (int i = 0; i < steps; i++)
            {
                int a = i * 2, c = a + 1, d = a + 2, e = a + 3;
                triangles.Add(a); triangles.Add(d); triangles.Add(c);
                triangles.Add(c); triangles.Add(d); triangles.Add(e);
            }

            var mesh = NewMesh("CityRiver");
            mesh.SetVertices(vertices);
            mesh.SetTriangles(triangles, 0);
            mesh.SetUVs(0, uvs);
            mesh.RecalculateNormals();
            mesh.RecalculateBounds();

            return SaveMesh(mesh, "CityRiver");
        }

        /// <summary>Sammelt Dreiecksbänder und baut daraus am Ende ein Mesh.</summary>
        private class StripBuilder
        {
            private readonly List<Vector3> _vertices = new List<Vector3>();
            private readonly List<int> _triangles = new List<int>();
            private readonly List<Vector2> _uvs = new List<Vector2>();

            /// <summary>
            /// Legt ein Band entlang eines Abschnitts an. offsetA/offsetB sind die
            /// seitlichen Abstände zur Mittellinie – damit lassen sich Fahrbahn,
            /// Gehsteig und Markierung aus derselben Routine bauen.
            /// </summary>
            public void AppendBand(RoadSegment segment, float offsetA, float offsetB, float yOffset, bool dashed = false)
            {
                Vector2 delta = segment.B - segment.A;
                float length = delta.magnitude;
                if (length < 0.01f) return;

                Vector2 dir = delta / length;
                var perp = new Vector2(-dir.y, dir.x);

                int steps = Mathf.Max(1, Mathf.CeilToInt(length / SegmentLength));

                for (int i = 0; i < steps; i++)
                {
                    // Gestrichelt: jedes zweite Teilstück auslassen.
                    if (dashed && i % 2 == 1) continue;

                    float t0 = (float)i / steps;
                    float t1 = (float)(i + 1) / steps;

                    int baseIndex = _vertices.Count;

                    AddPair(segment, t0, delta, perp, offsetA, offsetB, yOffset, 0f);
                    AddPair(segment, t1, delta, perp, offsetA, offsetB, yOffset, 1f);

                    _triangles.Add(baseIndex); _triangles.Add(baseIndex + 2); _triangles.Add(baseIndex + 1);
                    _triangles.Add(baseIndex + 1); _triangles.Add(baseIndex + 2); _triangles.Add(baseIndex + 3);
                }
            }

            private void AddPair(RoadSegment segment, float t, Vector2 delta, Vector2 perp,
                float offsetA, float offsetB, float yOffset, float v)
            {
                Vector2 center = segment.A + delta * t;

                Vector2 pa = center + perp * offsetA;
                Vector2 pb = center + perp * offsetB;

                float h = CityTerrain.SampleRoadHeight(segment, t, center.x, center.y) + yOffset;

                _vertices.Add(new Vector3(pa.x, h, pa.y));
                _vertices.Add(new Vector3(pb.x, h, pb.y));
                _uvs.Add(new Vector2(0f, v));
                _uvs.Add(new Vector2(1f, v));
            }

            public Mesh ToMesh(string name)
            {
                var mesh = NewMesh(name);
                mesh.SetVertices(_vertices);
                mesh.SetTriangles(_triangles, 0);
                mesh.SetUVs(0, _uvs);
                mesh.RecalculateNormals();
                mesh.RecalculateBounds();
                return mesh;
            }
        }

        private static Mesh NewMesh(string name)
        {
            var mesh = new Mesh { name = name };
            // 32-Bit-Indices: das feine Gelände sprengt sonst das 65535-Vertex-Limit.
            mesh.indexFormat = UnityEngine.Rendering.IndexFormat.UInt32;
            return mesh;
        }

        /// <summary>
        /// Mesh als Asset ablegen. Ohne das würde es in die Szenendatei serialisiert
        /// und die auf viele Megabyte aufblähen.
        /// </summary>
        private static Mesh SaveMesh(Mesh mesh, string name)
        {
            SceneBuildUtility.EnsureFolder(MeshFolder);
            string path = MeshFolder + "/" + name + ".asset";

            var existing = AssetDatabase.LoadAssetAtPath<Mesh>(path);
            if (existing != null)
            {
                // Vorhandenes Asset überschreiben, damit Referenzen gültig bleiben.
                existing.Clear();
                existing.indexFormat = mesh.indexFormat;
                existing.vertices = mesh.vertices;
                existing.uv = mesh.uv;
                existing.triangles = mesh.triangles;
                existing.RecalculateNormals();
                existing.RecalculateBounds();

                EditorUtility.SetDirty(existing);
                return existing;
            }

            AssetDatabase.CreateAsset(mesh, path);
            return mesh;
        }
    }
}

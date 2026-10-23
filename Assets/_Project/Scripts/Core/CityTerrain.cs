using System.Collections.Generic;
using UnityEngine;

namespace DeliveryChaos.Core
{
    /// <summary>Ein Straßenabschnitt zwischen zwei Punkten in der Draufsicht.</summary>
    public struct RoadSegment
    {
        public Vector2 A;
        public Vector2 B;
        public float Width;
        public bool IsBridge;

        public RoadSegment(Vector2 a, Vector2 b, float width, bool isBridge = false)
        {
            A = a; B = b; Width = width; IsBridge = isBridge;
        }

        public float HalfWidth => Width * 0.5f;
    }

    /// <summary>
    /// Form und Straßennetz der Stadt an einer zentralen Stelle. Gelände, Straßen,
    /// Gehwege, Häuser, Props und der Wagen-Spawn fragen alle dieselben Funktionen ab –
    /// dadurch passt garantiert alles zusammen.
    ///
    /// Vorbild ist eine Donaustadt: ein Fluss zieht sich durch den Norden, die Altstadt
    /// liegt südlich davon, Brücken verbinden beide Ufer.
    /// </summary>
    public static class CityTerrain
    {
        public const float HalfSize = 160f;

        // --- Fluss ---
        public const float RiverHalfWidth = 26f;
        public const float RiverDepth = 4.2f;
        public const float BankLevel = 0.6f;
        public const float WaterLevel = -0.4f;

        /// <summary>Mittellinie des Flusses – leicht geschwungen statt schnurgerade.</summary>
        public static float RiverCenterZ(float x)
        {
            return 62f + Mathf.Sin(x * 0.0105f) * 16f;
        }

        /// <summary>
        /// Gelände: sanfte Hügel, die zum Fluss hin in eine flache Talsohle übergehen.
        /// Bewusst flacher gehalten als eine echte Landschaft – zu steil und der
        /// Einkaufswagen rutscht unkontrolliert ab.
        /// </summary>
        public static float SampleHeight(float x, float z)
        {
            float hills = Mathf.Sin(x * 0.013f) * 1.5f
                        + Mathf.Cos(z * 0.016f) * 1.3f
                        + Mathf.Sin((x + z) * 0.007f) * 1.8f;

            float d = Mathf.Abs(z - RiverCenterZ(x));

            // Nahe am Fluss zum Uferniveau abflachen, weiter weg die Hügel zulassen.
            float valley = Mathf.SmoothStep(0f, 1f,
                Mathf.InverseLerp(RiverHalfWidth + 8f, RiverHalfWidth + 60f, d));
            float h = Mathf.Lerp(BankLevel, BankLevel + hills, valley);

            // Flussbett ausheben.
            if (d < RiverHalfWidth)
            {
                float t = d / RiverHalfWidth;
                h -= Mathf.SmoothStep(1f, 0f, t) * RiverDepth;
            }

            return h;
        }

        public static Vector3 SamplePoint(float x, float z)
        {
            return new Vector3(x, SampleHeight(x, z), z);
        }

        public static bool IsInRiver(float x, float z, float margin = 0f)
        {
            return Mathf.Abs(z - RiverCenterZ(x)) < RiverHalfWidth + margin;
        }

        // --- Straßennetz ---

        private static List<RoadSegment> _roads;
        public static IReadOnlyList<RoadSegment> Roads => _roads ??= BuildRoads();

        public const float AvenueWidth = 16f;
        public const float StreetWidth = 11f;
        public const float SidewalkWidth = 2.6f;

        /// <summary>X-Positionen der Brücken über den Fluss.</summary>
        public static readonly float[] BridgeX = { -92f, 4f, 104f };

        private static List<RoadSegment> BuildRoads()
        {
            var roads = new List<RoadSegment>();

            // Hauptachse vom Süden bis zum Hauptplatz am Fluss.
            roads.Add(new RoadSegment(new Vector2(4f, -150f), new Vector2(4f, 24f), AvenueWidth));

            // Uferstraßen (Quais) entlang beider Flussseiten, dem Schwung folgend.
            AddRiverQuay(roads, -1f);
            AddRiverQuay(roads, 1f);

            // Brücken samt Auffahrten auf beiden Seiten.
            foreach (float bx in BridgeX)
            {
                float southZ = RiverCenterZ(bx) - RiverHalfWidth - 26f;
                float northZ = RiverCenterZ(bx) + RiverHalfWidth + 26f;
                roads.Add(new RoadSegment(new Vector2(bx, southZ), new Vector2(bx, northZ), AvenueWidth, true));
            }

            // Sued-Nord-Strassen. Abstaende von rund 45-55 m: enger wuerde zwischen
            // zwei Strassen kein Platz mehr fuer beidseitige Bebauung bleiben.
            AddStreet(roads, -140f, -150f, 40f);
            AddStreet(roads, -92f, -150f, 30f);
            AddStreet(roads, -48f, -120f, 40f);
            AddStreet(roads, 52f, -150f, 36f);
            AddStreet(roads, 104f, -110f, 40f);
            AddStreet(roads, 148f, -150f, 44f);

            // West-Ost-Strassen, gestaffelt statt durchgehend.
            AddAvenue(roads, -140f, -150f, 150f);
            AddAvenue(roads, -96f, -150f, 120f);
            AddAvenue(roads, -52f, -120f, 150f);
            AddAvenue(roads, -12f, -150f, 100f);
            AddAvenue(roads, 26f, -60f, 150f);

            // Noerdlich des Flusses ein lockereres Netz.
            AddAvenue(roads, 104f, -120f, 150f);
            AddAvenue(roads, 140f, -150f, 150f);
            AddStreet(roads, -60f, 96f, 150f);
            AddStreet(roads, 30f, 92f, 150f);
            AddStreet(roads, 110f, 100f, 150f);

            // Diagonalen brechen die Rasteroptik auf.
            roads.Add(new RoadSegment(new Vector2(-140f, -96f), new Vector2(-92f, -52f), StreetWidth));
            roads.Add(new RoadSegment(new Vector2(-48f, -52f), new Vector2(4f, -12f), StreetWidth));
            roads.Add(new RoadSegment(new Vector2(52f, -96f), new Vector2(104f, -52f), StreetWidth));
            roads.Add(new RoadSegment(new Vector2(104f, -12f), new Vector2(148f, 20f), StreetWidth));
            roads.Add(new RoadSegment(new Vector2(-92f, 26f), new Vector2(-48f, 6f), StreetWidth));

            return roads;
        }

        private static void AddStreet(List<RoadSegment> roads, float x, float fromZ, float toZ)
        {
            roads.Add(new RoadSegment(new Vector2(x, fromZ), new Vector2(x, toZ), StreetWidth));
        }

        private static void AddAvenue(List<RoadSegment> roads, float z, float fromX, float toX)
        {
            roads.Add(new RoadSegment(new Vector2(fromX, z), new Vector2(toX, z), StreetWidth));
        }

        /// <summary>Uferstraße, die dem Flussschwung in kurzen Abschnitten folgt.</summary>
        private static void AddRiverQuay(List<RoadSegment> roads, float side)
        {
            float offset = (RiverHalfWidth + 12f) * side;
            const int steps = 14;

            for (int i = 0; i < steps; i++)
            {
                float x0 = Mathf.Lerp(-150f, 150f, (float)i / steps);
                float x1 = Mathf.Lerp(-150f, 150f, (float)(i + 1) / steps);

                var a = new Vector2(x0, RiverCenterZ(x0) + offset);
                var b = new Vector2(x1, RiverCenterZ(x1) + offset);
                roads.Add(new RoadSegment(a, b, StreetWidth));
            }
        }

        /// <summary>
        /// Höhe der Fahrbahn an einem Punkt eines Abschnitts. Brücken heben sich in der
        /// Mitte über das Wasser und laufen an den Enden sanft ins Gelände aus.
        /// </summary>
        public static float SampleRoadHeight(RoadSegment segment, float t, float x, float z)
        {
            float terrain = SampleHeight(x, z);
            if (!segment.IsBridge) return terrain;

            float deck = WaterLevel + 3.4f;
            float blend = Mathf.SmoothStep(0f, 1f, Mathf.Sin(t * Mathf.PI));
            return Mathf.Lerp(terrain, deck, blend);
        }

        /// <summary>Kürzester Abstand in der Draufsicht zur nächsten Fahrbahnkante.</summary>
        public static float DistanceToNearestRoadEdge(float x, float z)
        {
            var p = new Vector2(x, z);
            float best = float.MaxValue;

            foreach (var road in Roads)
            {
                float d = DistancePointToSegment(p, road.A, road.B) - road.HalfWidth;
                if (d < best) best = d;
            }

            return best;
        }

        public static float DistancePointToSegment(Vector2 p, Vector2 a, Vector2 b)
        {
            Vector2 ab = b - a;
            float lengthSq = ab.sqrMagnitude;
            if (lengthSq < 0.0001f) return Vector2.Distance(p, a);

            float t = Mathf.Clamp01(Vector2.Dot(p - a, ab) / lengthSq);
            return Vector2.Distance(p, a + ab * t);
        }
    }
}

using System.Collections.Generic;
using DeliveryChaos.Cart;
using DeliveryChaos.Core;
using DeliveryChaos.Delivery;
using DeliveryChaos.Items;
using DeliveryChaos.UI;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut die komplette Spielszene: Gelände mit Flusstal, unregelmäßiges Straßennetz
    /// mit Gehsteigen und Brücken, straßenbegleitende Bebauung, Stadtmöblierung,
    /// Lieferzonen, Wagen mit Bombe, Explosion, Minimap und HUD.
    /// </summary>
    public static class CityBuilder
    {
        private const string ScenePath = SceneBuildUtility.SceneFolder + "/City.unity";
        private const int TerrainResolution = 190;

        /// <summary>Grundriss als gedrehtes Rechteck – Kreise packen zu locker.</summary>
        private struct Footprint
        {
            public Vector2 Center;
            public Vector2 AxisAlong;
            public Vector2 AxisAcross;
            public float HalfAlong;
            public float HalfAcross;
        }

        private static List<Footprint> _footprints;
        private static int _tryCount, _rejRiver, _rejBounds, _rejRoad, _rejOverlap;

        [MenuItem("Tools/Delivery Chaos/2 - Stadt bauen (komplettes Spiel)")]
        public static void Build()
        {
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo()) return;

            // Fester Seed: die Stadt sieht bei jedem Bauen gleich aus, sonst wäre
            // Level-Design unmöglich.
            Random.InitState(20260927);
            _footprints = new List<Footprint>();
            _tryCount = _rejRiver = _rejBounds = _rejRoad = _rejOverlap = 0;

            var scene = EditorSceneManager.NewScene(NewSceneSetup.DefaultGameObjects, NewSceneMode.Single);

            var defaultCamera = GameObject.Find("Main Camera");
            if (defaultCamera != null) Object.DestroyImmediate(defaultCamera);

            ConfigureLighting();
            BuildGround();
            BuildBridges();
            BuildBuildings();
            BuildStreetFurniture();
            BuildDeliveryPoints();
            BuildBoundary();

            Vector3 spawn = CityTerrain.SamplePoint(4f, -60f) + Vector3.up * 0.9f;
            GameObject cart = CartFactory.CreateCart(spawn);

            // Die Debug-Anzeige aus der Testszene wuerde das richtige HUD ueberlagern.
            var debugHud = cart.GetComponent<CartDebugHud>();
            if (debugHud != null) debugHud.enabled = false;

            Bomb bomb = BuildBomb(cart.transform);
            ExplosionEffect explosion = BuildExplosion();
            Minimap minimap = BuildMinimap(cart.transform);

            BuildManagers(cart, bomb, explosion, minimap);

            SceneBuildUtility.EnsureFolder(SceneBuildUtility.SceneFolder);
            EditorSceneManager.SaveScene(scene, ScenePath);
            AssetDatabase.SaveAssets();

            Debug.Log("Stadt gebaut: " + _footprints.Count + " Gebaeude von " + _tryCount + " Versuchen."
                + " Abgelehnt: Fluss " + _rejRiver + ", Rand " + _rejBounds
                + ", Strasse " + _rejRoad + ", Ueberlappung " + _rejOverlap
                + ". Gespeichert unter " + ScenePath);
        }

        private static void ConfigureLighting()
        {
            var lightObject = GameObject.Find("Directional Light");
            if (lightObject != null)
            {
                lightObject.transform.rotation = Quaternion.Euler(46f, 28f, 0f);
                var light = lightObject.GetComponent<Light>();
                light.intensity = 1.2f;
                light.color = new Color(1f, 0.96f, 0.89f);
                light.shadows = LightShadows.Soft;
            }

            RenderSettings.ambientMode = UnityEngine.Rendering.AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(0.56f, 0.66f, 0.80f);
            RenderSettings.ambientEquatorColor = new Color(0.44f, 0.46f, 0.48f);
            RenderSettings.ambientGroundColor = new Color(0.24f, 0.23f, 0.21f);
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.Linear;
            RenderSettings.fogColor = new Color(0.70f, 0.78f, 0.87f);
            RenderSettings.fogStartDistance = 170f;
            RenderSettings.fogEndDistance = 420f;
        }

        private static void BuildGround()
        {
            var root = new GameObject("Ground").transform;

            var grass = SceneBuildUtility.GetOrCreateMaterial("M_Grass", new Color(0.38f, 0.49f, 0.31f));
            var asphalt = SceneBuildUtility.GetOrCreateMaterial("M_Road", new Color(0.21f, 0.21f, 0.23f), 0.18f);
            var pavement = SceneBuildUtility.GetOrCreateMaterial("M_Pavement", new Color(0.62f, 0.61f, 0.59f));
            var markings = SceneBuildUtility.GetOrCreateMaterial("M_Markings", new Color(0.88f, 0.87f, 0.80f));
            var water = CityMaterials.GetOrCreateTransparent("M_Water", new Color(0.16f, 0.36f, 0.48f, 0.80f));

            // Nur Terrain und Gehsteig bekommen Collider. Die Fahrbahn liegt nur 7 cm
            // ueber dem Terrain - ein zusaetzlicher Collider dort erzeugt zwei fast
            // deckungsgleiche Flaechen, zwischen denen die Kollisionsaufloesung den
            // Wagen hin- und herdrueckt (Zittern, Haengenbleiben, Durchfallen).
            // Bruecken tragen ihre eigenen massiven Deckplatten.
            CreateMeshObject("Terrain", root, CityMeshes.BuildTerrain(TerrainResolution), grass, true);
            CreateMeshObject("Sidewalks", root, CityMeshes.BuildSidewalks(0.18f), pavement, true);
            CreateMeshObject("Roads", root, CityMeshes.BuildRoads(0.07f), asphalt, false);
            CreateMeshObject("Markings", root, CityMeshes.BuildRoadMarkings(0.10f), markings, false);
            CreateMeshObject("River", root, CityMeshes.BuildRiver(), water, false);
        }

        private static GameObject CreateMeshObject(string name, Transform parent, Mesh mesh, Material material, bool withCollider)
        {
            var go = new GameObject(name);
            go.transform.SetParent(parent, false);
            go.isStatic = true;

            go.AddComponent<MeshFilter>().sharedMesh = mesh;
            go.AddComponent<MeshRenderer>().sharedMaterial = material;

            if (withCollider)
                go.AddComponent<MeshCollider>().sharedMesh = mesh;

            return go;
        }

        private static void BuildBridges()
        {
            var root = new GameObject("Bridges").transform;

            foreach (var road in CityTerrain.Roads)
            {
                if (!road.IsBridge) continue;
                CityProps.CreateBridgeStructure(root, road);
            }
        }

        // --- Bebauung ---

        private static void BuildBuildings()
        {
            var root = new GameObject("Buildings").transform;

            var roof = SceneBuildUtility.GetOrCreateMaterial("M_Roof", CityMaterials.RoofColor);
            var window = SceneBuildUtility.GetOrCreateMaterial("M_Window", CityMaterials.WindowColor, 0.45f);
            var shop = SceneBuildUtility.GetOrCreateMaterial("M_Shopfront", new Color(0.24f, 0.26f, 0.30f), 0.5f);

            var facades = new Material[CityMaterials.Facades.Length];
            for (int i = 0; i < facades.Length; i++)
                facades[i] = SceneBuildUtility.GetOrCreateMaterial("M_Facade_" + i, CityMaterials.Facades[i]);

            foreach (var road in CityTerrain.Roads)
            {
                if (road.IsBridge) continue;
                LineStreetWithHouses(root, road, facades, roof, window, shop);
            }
        }

        /// <summary>
        /// Setzt Häuser links und rechts entlang einer Straße. Dadurch entstehen
        /// geschlossene Straßenzüge statt frei stehender Klötze im Raster.
        /// </summary>
        private static void LineStreetWithHouses(Transform root, RoadSegment road,
            Material[] facades, Material roof, Material window, Material shop)
        {
            Vector2 delta = road.B - road.A;
            float length = delta.magnitude;
            if (length < 18f) return;

            Vector2 dir = delta / length;
            var perp = new Vector2(-dir.y, dir.x);
            float yaw = Mathf.Atan2(dir.x, dir.y) * Mathf.Rad2Deg;

            // cursor ist die Mitte des aktuellen Hauses. Der Vorschub rechnet mit dem
            // Mittel aus aktueller und naechster Breite - sonst ueberlappen sich zwei
            // aufeinanderfolgende Haeuser, sobald das naechste breiter ist als das davor.
            float cursor = 10f;
            float previousWidth = 0f;

            while (cursor < length - 10f)
            {
                float width = Random.Range(7f, 15f);

                cursor += previousWidth > 0f
                    ? (previousWidth + width) * 0.5f + Random.Range(0.8f, 2.2f)
                    : width * 0.5f;

                if (cursor > length - 10f) break;
                previousWidth = width;

                for (int side = -1; side <= 1; side += 2)
                {
                    float depth = Random.Range(8f, 14f);
                    float offset = road.HalfWidth + CityTerrain.SidewalkWidth + 0.6f + depth * 0.5f;

                    Vector2 center = road.A + delta * (cursor / length) + perp * offset * side;

                    if (!CanPlace(center, dir, perp, width, depth)) continue;

                    BuildHouse(root, center, yaw, width, depth, facades, roof, window, shop);
                }
            }
        }

        private static bool CanPlace(Vector2 center, Vector2 along, Vector2 across, float width, float depth)
        {
            _tryCount++;
            if (CityTerrain.IsInRiver(center.x, center.y, 8f)) { _rejRiver++; return false; }
            if (Mathf.Abs(center.x) > CityTerrain.HalfSize - 12f) { _rejBounds++; return false; }
            if (Mathf.Abs(center.y) > CityTerrain.HalfSize - 12f) { _rejBounds++; return false; }

            // Kein Haus darf in eine Fahrbahn ragen. Geprueft werden die vier Ecken:
            // Ein Vergleich der Hausmitte gegen die naechste Strasse verwirft sonst
            // Haeuser, die nur zufaellig neben einer Querstrasse stehen, ohne sie zu beruehren.
            Vector2 halfAlong = along * (width * 0.5f);
            Vector2 halfAcross = across * (depth * 0.5f);

            for (int sx = -1; sx <= 1; sx += 2)
            {
                for (int sz = -1; sz <= 1; sz += 2)
                {
                    Vector2 corner = center + halfAlong * sx + halfAcross * sz;
                    if (CityTerrain.DistanceToNearestRoadEdge(corner.x, corner.y) < 0.3f) { _rejRoad++; return false; }
                }
            }

            var candidate = new Footprint
            {
                Center = center,
                AxisAlong = along,
                AxisAcross = across,
                // Halber Meter Luft ringsum, damit die Fassaden nicht verschmelzen.
                HalfAlong = width * 0.5f + 0.15f,
                HalfAcross = depth * 0.5f + 0.15f
            };

            foreach (var other in _footprints)
            {
                if (Overlaps(candidate, other)) { _rejOverlap++; return false; }
            }

            _footprints.Add(candidate);
            return true;
        }

        /// <summary>
        /// Separating-Axis-Test für zwei gedrehte Rechtecke: Sie überlappen genau dann
        /// nicht, wenn es eine der vier Kantenrichtungen gibt, auf der ihre Projektionen
        /// auseinanderliegen.
        /// </summary>
        private static bool Overlaps(Footprint a, Footprint b)
        {
            return !(SeparatedAlong(a.AxisAlong, a, b)
                  || SeparatedAlong(a.AxisAcross, a, b)
                  || SeparatedAlong(b.AxisAlong, a, b)
                  || SeparatedAlong(b.AxisAcross, a, b));
        }

        private static bool SeparatedAlong(Vector2 axis, Footprint a, Footprint b)
        {
            float distance = Mathf.Abs(Vector2.Dot(b.Center - a.Center, axis));

            float reachA = a.HalfAlong * Mathf.Abs(Vector2.Dot(a.AxisAlong, axis))
                         + a.HalfAcross * Mathf.Abs(Vector2.Dot(a.AxisAcross, axis));
            float reachB = b.HalfAlong * Mathf.Abs(Vector2.Dot(b.AxisAlong, axis))
                         + b.HalfAcross * Mathf.Abs(Vector2.Dot(b.AxisAcross, axis));

            return distance > reachA + reachB;
        }

        private static void BuildHouse(Transform root, Vector2 position, float yaw, float width, float depth,
            Material[] facades, Material roof, Material window, Material shop)
        {
            float groundY = CityTerrain.SampleHeight(position.x, position.y);

            var house = new GameObject("House").transform;
            house.SetParent(root, false);
            house.position = new Vector3(position.x, groundY, position.y);
            house.rotation = Quaternion.Euler(0f, yaw, 0f);

            var facade = facades[Random.Range(0, facades.Length)];
            int style = Random.Range(0, 5);
            float height = style == 3 ? Random.Range(26f, 44f) : Random.Range(9f, 24f);

            AddBlock(house, Vector3.zero, width, height, depth, facade, roof, window, shop);

            switch (style)
            {
                case 1: // zurückgesetzter Aufbau
                    AddBlock(house, new Vector3(0f, height - 1.5f, 0f),
                        width * 0.62f, Random.Range(5f, 11f), depth * 0.62f, facade, roof, window, null);
                    break;

                case 2: // L-Form durch einen seitlichen Flügel
                    AddBlock(house, new Vector3(width * 0.5f + 3f, 0f, depth * 0.2f),
                        6.5f, height * Random.Range(0.55f, 0.85f), depth * 0.7f,
                        facades[Random.Range(0, facades.Length)], roof, window, shop);
                    break;

                case 4: // niedriger Anbau vorne
                    AddBlock(house, new Vector3(0f, 0f, -depth * 0.5f - 2f),
                        width * 0.8f, Random.Range(4f, 7f), 4.5f, facade, roof, window, shop);
                    break;
            }
        }

        private static void AddBlock(Transform house, Vector3 localBase, float width, float height, float depth,
            Material facade, Material roof, Material window, Material shop)
        {
            // 1,5 m ins Gelände versenkt, damit am Hang keine Lücke unter dem Haus klafft.
            float baseY = localBase.y - 1.5f;

            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Body", house,
                new Vector3(localBase.x, baseY + height * 0.5f, localBase.z),
                new Vector3(width, height, depth), facade);

            SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Roof", house,
                new Vector3(localBase.x, baseY + height + 0.3f, localBase.z),
                new Vector3(width + 0.7f, 0.6f, depth + 0.7f), roof);

            if (shop != null)
            {
                SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Shopfront", house,
                    new Vector3(localBase.x, baseY + 1.6f, localBase.z),
                    new Vector3(width + 0.12f, 2.6f, depth + 0.12f), shop);
            }

            // Umlaufende Fensterbänder geben dem Quader Struktur, ganz ohne Texturen.
            int floors = Mathf.Clamp(Mathf.FloorToInt(height / 3.4f), 1, 12);
            for (int f = 1; f <= floors; f++)
            {
                float y = baseY + 1.5f + f * 3.4f;
                if (y > baseY + height - 2.2f) break;

                // Bewusst ohne Collider: die Baender ragen aus der Fassade und waeren
                // sonst Kanten, an denen der Wagen haengen bleibt.
                SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Windows_" + f, house,
                    new Vector3(localBase.x, y, localBase.z),
                    new Vector3(width + 0.14f, 1.2f, depth + 0.14f), window);
            }
        }

        // --- Stadtmöblierung ---

        private static void BuildStreetFurniture()
        {
            var root = new GameObject("StreetFurniture").transform;

            BuildTrafficLights(root);
            BuildLampsAndTrees(root);
        }

        private static void BuildTrafficLights(Transform root)
        {
            var intersections = FindIntersections();
            int index = 0;

            foreach (var point in intersections)
            {
                index++;
                if (CityTerrain.IsInRiver(point.x, point.y, 6f)) continue;

                float y = CityTerrain.SampleHeight(point.x, point.y);

                // An größeren Kreuzungen Ampeln, an kleineren nur Schilder.
                if (index % 2 == 0)
                {
                    CityProps.CreateTrafficLight(root, new Vector3(point.x + 12f, y, point.y + 12f), 215f);
                    CityProps.CreateTrafficLight(root, new Vector3(point.x - 12f, y, point.y - 12f), 35f);
                }
                else
                {
                    CityProps.CreateStreetSign(root, new Vector3(point.x + 11.5f, y, point.y - 11.5f), 135f);
                }
            }
        }

        /// <summary>Schnittpunkte je zweier Straßenabschnitte – dort liegen die Kreuzungen.</summary>
        private static List<Vector2> FindIntersections()
        {
            var result = new List<Vector2>();
            var roads = CityTerrain.Roads;

            for (int i = 0; i < roads.Count; i++)
            {
                for (int j = i + 1; j < roads.Count; j++)
                {
                    if (!SegmentsIntersect(roads[i], roads[j], out Vector2 hit)) continue;

                    bool duplicate = false;
                    foreach (var existing in result)
                    {
                        if (Vector2.Distance(existing, hit) < 26f) { duplicate = true; break; }
                    }

                    if (!duplicate) result.Add(hit);
                }
            }

            return result;
        }

        private static bool SegmentsIntersect(RoadSegment s1, RoadSegment s2, out Vector2 hit)
        {
            hit = Vector2.zero;

            Vector2 r = s1.B - s1.A;
            Vector2 s = s2.B - s2.A;

            float denominator = r.x * s.y - r.y * s.x;
            if (Mathf.Abs(denominator) < 0.0001f) return false; // parallel

            Vector2 diff = s2.A - s1.A;
            float t = (diff.x * s.y - diff.y * s.x) / denominator;
            float u = (diff.x * r.y - diff.y * r.x) / denominator;

            if (t < 0f || t > 1f || u < 0f || u > 1f) return false;

            hit = s1.A + r * t;
            return true;
        }

        private static void BuildLampsAndTrees(Transform root)
        {
            foreach (var road in CityTerrain.Roads)
            {
                if (road.IsBridge) continue;

                Vector2 delta = road.B - road.A;
                float length = delta.magnitude;
                if (length < 20f) continue;

                Vector2 dir = delta / length;
                var perp = new Vector2(-dir.y, dir.x);
                float yaw = Mathf.Atan2(perp.x, perp.y) * Mathf.Rad2Deg;

                // Hinter den Gehsteig, damit nichts in die Fahrbahn ragt.
                float offset = road.HalfWidth + CityTerrain.SidewalkWidth + 1.2f;
                int slots = Mathf.FloorToInt(length / 24f);

                for (int i = 1; i < slots; i++)
                {
                    float t = (float)i / slots;
                    int side = i % 2 == 0 ? 1 : -1;

                    Vector2 p = road.A + delta * t + perp * offset * side;
                    if (CityTerrain.IsInRiver(p.x, p.y, 4f)) continue;

                    float y = CityTerrain.SampleHeight(p.x, p.y) + 0.2f;

                    if (i % 3 == 0)
                        CityProps.CreateTree(root, new Vector3(p.x, y, p.y), Random.Range(0.8f, 1.25f));
                    else if (i % 3 == 1)
                        CityProps.CreateStreetLamp(root, new Vector3(p.x, y, p.y), yaw + (side > 0 ? 180f : 0f));
                    else
                        CityProps.CreateHydrant(root, new Vector3(p.x, y, p.y));
                }
            }
        }

        // --- Lieferzonen ---

        private static void BuildDeliveryPoints()
        {
            var root = new GameObject("DeliveryPoints").transform;

            var zone = CityMaterials.GetOrCreateTransparent("M_DeliveryZone", CityMaterials.ZoneColor, 1.6f);
            var ring = CityMaterials.GetOrCreateTransparent("M_DeliveryRing", CityMaterials.ZoneRingColor, 2.4f);

            var chosen = new List<Vector3>();
            var roads = CityTerrain.Roads;

            for (int i = 0; i < roads.Count && chosen.Count < 14; i++)
            {
                var road = roads[i];
                if (road.IsBridge) continue;

                Vector2 delta = road.B - road.A;
                if (delta.magnitude < 40f) continue;

                Vector2 mid = road.A + delta * 0.5f;
                if (CityTerrain.IsInRiver(mid.x, mid.y, 10f)) continue;

                bool tooClose = false;
                foreach (var existing in chosen)
                {
                    if (Vector2.Distance(new Vector2(existing.x, existing.z), mid) < 62f) { tooClose = true; break; }
                }
                if (tooClose) continue;

                float y = CityTerrain.SampleRoadHeight(road, 0.5f, mid.x, mid.y);
                chosen.Add(new Vector3(mid.x, y, mid.y));
            }

            foreach (var position in chosen)
                CreateDeliveryPoint(root, position, zone, ring);
        }

        public static void CreateDeliveryPoint(Transform root, Vector3 position, Material zone, Material ring)
        {
            var point = new GameObject("DeliveryPoint");
            point.transform.SetParent(root, false);
            point.transform.position = position;

            var trigger = point.AddComponent<SphereCollider>();
            trigger.isTrigger = true;
            trigger.radius = 5f;
            trigger.center = new Vector3(0f, 1.5f, 0f);

            var visual = new GameObject("Visual").transform;
            visual.SetParent(point.transform, false);

            // Zylinder-Primitive sind 2 Einheiten hoch – Scale 5 ergibt 10 m Säule.
            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Beam", visual,
                new Vector3(0f, 5f, 0f), new Vector3(9f, 5f, 9f), zone);

            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Ring", visual,
                new Vector3(0f, 0.12f, 0f), new Vector3(11f, 0.02f, 11f), ring);

            var script = point.AddComponent<DeliveryPoint>();
            SceneBuildUtility.SetPrivateReference(script, "_beam", visual);
        }

        private static void BuildBoundary()
        {
            var root = new GameObject("Boundary").transform;
            var material = SceneBuildUtility.GetOrCreateMaterial("M_Boundary", new Color(0.32f, 0.35f, 0.39f));

            float half = CityTerrain.HalfSize;
            const float height = 44f;
            const float thickness = 4f;
            float span = half * 2f + thickness * 2f;

            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "North", root,
                new Vector3(0f, 0f, half + thickness * 0.5f), new Vector3(span, height, thickness), material);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "South", root,
                new Vector3(0f, 0f, -half - thickness * 0.5f), new Vector3(span, height, thickness), material);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "East", root,
                new Vector3(half + thickness * 0.5f, 0f, 0f), new Vector3(thickness, height, span), material);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "West", root,
                new Vector3(-half - thickness * 0.5f, 0f, 0f), new Vector3(thickness, height, span), material);
        }

        // --- Spielobjekte ---

        public static Bomb BuildBomb(Transform cart)
        {
            // Modell und Funken-Effekt liegen in BombModel.
            return BombModel.Build(cart);
        }

        public static ExplosionEffect BuildExplosion()
        {
            var fireMaterial = CityMaterials.GetOrCreateTransparent("M_Fireball", new Color(1f, 0.55f, 0.12f, 1f), 6f);
            var waveMaterial = CityMaterials.GetOrCreateTransparent("M_Shockwave", new Color(1f, 0.92f, 0.75f, 0.7f), 3f);

            var root = new GameObject("ExplosionEffect");

            var fireball = SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "Fireball", root.transform,
                Vector3.zero, Vector3.one, fireMaterial);

            var shockwave = SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Shockwave", root.transform,
                new Vector3(0f, 0.6f, 0f), new Vector3(1f, 0.05f, 1f), waveMaterial);

            var lightObject = new GameObject("Flash");
            lightObject.transform.SetParent(root.transform, false);
            var light = lightObject.AddComponent<Light>();
            light.type = LightType.Point;
            light.color = new Color(1f, 0.78f, 0.45f);
            light.range = 80f;
            light.intensity = 0f;

            var effect = root.AddComponent<ExplosionEffect>();
            SceneBuildUtility.SetPrivateReference(effect, "_fireball", fireball.transform);
            SceneBuildUtility.SetPrivateReference(effect, "_shockwave", shockwave.transform);
            SceneBuildUtility.SetPrivateReference(effect, "_flash", light);

            return effect;
        }

        public static Minimap BuildMinimap(Transform cart)
        {
            var root = new GameObject("Minimap");

            var cameraObject = new GameObject("MinimapCamera");
            cameraObject.transform.SetParent(root.transform, false);

            var camera = cameraObject.AddComponent<Camera>();
            camera.orthographic = true;
            camera.orthographicSize = 85f;
            camera.clearFlags = CameraClearFlags.SolidColor;
            camera.backgroundColor = new Color(0.10f, 0.13f, 0.16f);
            camera.farClipPlane = 420f;
            camera.depth = -10f;

            var minimap = root.AddComponent<Minimap>();
            SceneBuildUtility.SetPrivateReference(minimap, "_camera", camera);
            SceneBuildUtility.SetPrivateReference(minimap, "_target", cart);

            return minimap;
        }

        public static void BuildManagers(GameObject cart, Bomb bomb, ExplosionEffect explosion, Minimap minimap)
        {
            var root = new GameObject("GameManager");

            var manager = root.AddComponent<GameManager>();
            SceneBuildUtility.SetPrivateReference(manager, "_bomb", bomb);
            SceneBuildUtility.SetPrivateReference(manager, "_explosion", explosion);
            SceneBuildUtility.SetPrivateReference(manager, "_cart", cart.GetComponent<Rigidbody>());
            SceneBuildUtility.SetPrivateReference(manager, "_cartController", cart.GetComponent<CartController>());

            var hud = root.AddComponent<GameHud>();
            SceneBuildUtility.SetPrivateReference(hud, "_game", manager);
            SceneBuildUtility.SetPrivateReference(hud, "_minimap", minimap);
            SceneBuildUtility.SetPrivateReference(hud, "_playerCamera", cart.GetComponentInChildren<Camera>());
            SceneBuildUtility.SetPrivateReference(hud, "_cart", cart.GetComponent<CartController>());
        }
    }
}

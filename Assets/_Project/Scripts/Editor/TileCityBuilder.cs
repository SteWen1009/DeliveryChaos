using System.Collections.Generic;
using DeliveryChaos.Cart;
using DeliveryChaos.Core;
using DeliveryChaos.Items;
using DeliveryChaos.UI;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut die Stadt aus den Kenney-Kachelmodellen (CC0, www.kenney.nl).
    ///
    /// Die Welt ist flach und rastergebunden, weil die Straßenmodelle quadratische
    /// Kacheln sind. Das bringt einen großen Nebeneffekt: Der Boden besteht aus zwei
    /// großen Quadern mit je einem Collider statt aus Mesh-Collidern. Damit gibt es
    /// keine Nähte, Kanten oder überlappenden Flächen mehr, an denen der Wagen
    /// hängen bleiben oder durchfallen könnte.
    /// </summary>
    public static class TileCityBuilder
    {
        private const string ScenePath = SceneBuildUtility.SceneFolder + "/CityTiles.unity";

        private const int Size = 40;
        private const float Tile = KenneyLibrary.TileSize;

        /// <summary>
        /// Hoehe der Rasenoberflaeche. Bei den Kachelmodellen liegt der Asphalt bei
        /// 0.08 und die Bordsteine bei 0.16 ueber dem Kachelursprung. Der Rasen liegt
        /// 5 mm unter dem Asphalt: so ragt die Fahrbahn sichtbar heraus, ohne dass
        /// beide Flaechen um dieselben Pixel streiten (Z-Fighting).
        /// </summary>
        private const float GroundTop = 0.075f;

        /// <summary>Oberkante des Flussbetts. Die Pfeiler sind 4 m hoch und enden knapp unter der Fahrbahn.</summary>
        private const float RiverBedTop = -3.95f;

        private static readonly int[] StreetColumns = { 3, 9, 16, 22, 29, 36 };
        private static readonly int[] StreetRows = { 4, 11, 18, 25, 36 };
        private const int RiverFirstRow = 30;
        private const int RiverLastRow = 31;

        // --- Ausrichtung der Kacheln, ermittelt mit "9 - Kenney-Kacheln pruefen" ---
        // Richtungen: 0 = Nord (+Z), 1 = Ost (+X), 2 = Sued (-Z), 3 = West (-X).
        // Eine Drehung um +90 Grad bildet Nord auf Ost ab, also d -> (d + k) % 4.
        private const int StraightBaseAxisIsEastWest = 1;   // road-straight verbindet W und O
        private const int BendBaseA = 3, BendBaseB = 2;     // road-bend verbindet W und Sued
        private const int IntersectionBaseMissing = 0;      // road-intersection ist nach Nord zu
        private const int EndBaseDir = 3;                   // road-end kommt von West
        /// <summary>Blickrichtung eines unrotierten Gebaeudes (2 = Sued).</summary>
        private const int BuildingFrontBase = 2;

        /// <summary>Breiteste erlaubte Gebaeude-Grundflaeche in Metern (Kachel ist 8 m).</summary>
        private const float MaxBuildingFootprint = 7.4f;

        private enum Cell { Lot, Road, Bridge, Water }

        private static Cell[,] _grid;
        private static int _buildings, _props, _trees;

        [MenuItem("Tools/Delivery Chaos/3 - Stadt bauen (Kenney-Modelle)")]
        public static void Build()
        {
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo()) return;
            BuildScene();
        }

        /// <summary>Baut und speichert die Szene ohne Rueckfrage - fuer die Kommandozeile.</summary>
        public static void BuildScene()
        {

            Random.InitState(20261002);
            _buildings = _props = _trees = _fitted = 0;

            var scene = EditorSceneManager.NewScene(NewSceneSetup.DefaultGameObjects, NewSceneMode.Single);

            var defaultCamera = GameObject.Find("Main Camera");
            if (defaultCamera != null) Object.DestroyImmediate(defaultCamera);

            BuildGrid();
            ConfigureLighting();
            BuildGround();
            BuildRoads();
            BuildBuildings();
            BuildPropsAndTrees();

            var deliveryRoot = new GameObject("DeliveryPoints").transform;
            BuildDeliveryPoints(deliveryRoot);

            Vector3 spawn = CellCenter(StreetColumns[2], StreetRows[1]) + Vector3.up * 0.9f;
            GameObject cart = CartFactory.CreateCart(spawn);

            var debugHud = cart.GetComponent<CartDebugHud>();
            if (debugHud != null) debugHud.enabled = false;

            Bomb bomb = CityBuilder.BuildBomb(cart.transform);
            ExplosionEffect explosion = CityBuilder.BuildExplosion();
            Minimap minimap = CityBuilder.BuildMinimap(cart.transform);
            CityBuilder.BuildManagers(cart, bomb, explosion, minimap);

            // Wasserspiegel liegt bei -1.2 m. Wer weiter als 4 m absinkt, ist im Fluss
            // gelandet und wird zurueckgesetzt (Bombe und Punkte bleiben erhalten).
            var managerObject = GameObject.Find("GameManager");
            if (managerObject != null)
                SceneBuildUtility.SetPrivateFloat(managerObject.GetComponent<GameManager>(), "_fallLimitY", -1.8f);

            SceneBuildUtility.EnsureFolder(SceneBuildUtility.SceneFolder);
            EditorSceneManager.SaveScene(scene, ScenePath);
            AssetDatabase.SaveAssets();

            Debug.Log("Kachel-Stadt gebaut: " + _buildings + " Gebaeude (" + _fitted + " eingepasst), " + _props
                      + " Props, " + _trees + " Baeume. Gespeichert unter " + ScenePath);
        }

        // --- Raster ---

        private static void BuildGrid()
        {
            _grid = new Cell[Size, Size];

            for (int x = 0; x < Size; x++)
            {
                for (int z = 0; z < Size; z++)
                {
                    bool street = Contains(StreetColumns, x) || Contains(StreetRows, z);
                    bool river = z >= RiverFirstRow && z <= RiverLastRow;

                    if (river)
                        _grid[x, z] = Contains(StreetColumns, x) ? Cell.Bridge : Cell.Water;
                    else
                        _grid[x, z] = street ? Cell.Road : Cell.Lot;
                }
            }
        }

        private static bool Contains(int[] values, int value)
        {
            foreach (int v in values) if (v == value) return true;
            return false;
        }

        private static bool InBounds(int x, int z) => x >= 0 && z >= 0 && x < Size && z < Size;

        private static bool IsDrivable(int x, int z)
        {
            return InBounds(x, z) && (_grid[x, z] == Cell.Road || _grid[x, z] == Cell.Bridge);
        }

        /// <summary>Weltmittelpunkt einer Rasterzelle.</summary>
        private static Vector3 CellCenter(int x, int z)
        {
            return new Vector3(
                (x + 0.5f - Size * 0.5f) * Tile,
                0f,
                (z + 0.5f - Size * 0.5f) * Tile);
        }

        /// <summary>Nachbarzelle in Richtung d (0 = Nord, 1 = Ost, 2 = Sued, 3 = West).</summary>
        private static Vector2Int Step(int x, int z, int d)
        {
            switch (d)
            {
                case 0: return new Vector2Int(x, z + 1);
                case 1: return new Vector2Int(x + 1, z);
                case 2: return new Vector2Int(x, z - 1);
                default: return new Vector2Int(x - 1, z);
            }
        }

        // --- Welt ---

        private static void ConfigureLighting()
        {
            var lightObject = GameObject.Find("Directional Light");
            if (lightObject != null)
            {
                lightObject.transform.rotation = Quaternion.Euler(48f, 34f, 0f);
                var light = lightObject.GetComponent<Light>();
                light.intensity = 1.15f;
                light.color = new Color(1f, 0.97f, 0.91f);
                light.shadows = LightShadows.Soft;
            }

            RenderSettings.ambientMode = UnityEngine.Rendering.AmbientMode.Trilight;
            RenderSettings.ambientSkyColor = new Color(0.58f, 0.68f, 0.82f);
            RenderSettings.ambientEquatorColor = new Color(0.46f, 0.48f, 0.50f);
            RenderSettings.ambientGroundColor = new Color(0.26f, 0.25f, 0.23f);
            RenderSettings.fog = true;
            RenderSettings.fogMode = FogMode.Linear;
            RenderSettings.fogColor = new Color(0.72f, 0.80f, 0.88f);
            RenderSettings.fogStartDistance = 190f;
            RenderSettings.fogEndDistance = 460f;
        }

        private static void BuildGround()
        {
            var root = new GameObject("Ground").transform;

            var grass = SceneBuildUtility.GetOrCreateMaterial("M_TileGrass", new Color(0.40f, 0.52f, 0.33f));
            var water = CityMaterials.GetOrCreateTransparent("M_TileWater", new Color(0.16f, 0.38f, 0.52f, 0.82f));

            float half = Size * Tile * 0.5f;
            float riverMinZ = -half + RiverFirstRow * Tile;
            float riverMaxZ = -half + (RiverLastRow + 1) * Tile;

            // Zwei Boeden statt einem: dazwischen bleibt der Flusslauf offen.
            // Oberkante genau auf y = 0, Dicke nach unten.
            CreateGroundSlab(root, "GroundSouth", -half, riverMinZ, grass);
            CreateGroundSlab(root, "GroundNorth", riverMaxZ, half, grass);

            var surface = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Water", root,
                new Vector3(0f, -1.2f, (riverMinZ + riverMaxZ) * 0.5f),
                new Vector3(Size * Tile, 0.2f, riverMaxZ - riverMinZ), water);
            surface.isStatic = true;

            // Flussbett: Ohne Boden unter dem Wasser schweben die Bruecken-Pfeiler im Nichts.
            // Nur Optik, ohne Collider - wer hineinfaellt, wird vom Sicherheitsnetz im
            // GameManager zurueckgesetzt.
            var bed = SceneBuildUtility.GetOrCreateMaterial("M_RiverBed", new Color(0.20f, 0.23f, 0.27f));
            var bedObject = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "RiverBed", root,
                new Vector3(0f, RiverBedTop - 0.5f, (riverMinZ + riverMaxZ) * 0.5f),
                new Vector3(Size * Tile, 1f, riverMaxZ - riverMinZ), bed);
            bedObject.isStatic = true;
        }

        private static void CreateGroundSlab(Transform root, string name, float minZ, float maxZ, Material material)
        {
            const float thickness = 6f;
            float depth = maxZ - minZ;
            if (depth <= 0.01f) return;

            var slab = SceneBuildUtility.CreateSolid(PrimitiveType.Cube, name, root,
                new Vector3(0f, GroundTop - thickness * 0.5f, (minZ + maxZ) * 0.5f),
                new Vector3(Size * Tile, thickness, depth), material);

            slab.isStatic = true;
        }

        // --- Strassen ---

        private static void BuildRoads()
        {
            var root = new GameObject("Roads").transform;

            for (int x = 0; x < Size; x++)
            {
                for (int z = 0; z < Size; z++)
                {
                    if (_grid[x, z] == Cell.Bridge)
                    {
                        // Bruecken stehen auf den Nord-Sued-Achsen, das passt zur
                        // Grundausrichtung des Modells.
                        // Das Kenney-Modell "road-bridge" ist eine ERHOEHTE Bruecke (Fahrbahn 4 m
                        // ueber dem Boden, darunter Pfeiler). Auf Bodenhoehe gesetzt, fuhr man
                        // unter der kopfueber haengenden Fahrbahn durch. Stattdessen: normale
                        // Strasse (Nord-Sued), Gelaender, Pfeiler im Fluss.
                        BuildBridgeCell(root, x, z);
                        continue;
                    }

                    if (_grid[x, z] != Cell.Road) continue;

                    bool n = IsDrivable(x, z + 1);
                    bool e = IsDrivable(x + 1, z);
                    bool s = IsDrivable(x, z - 1);
                    bool w = IsDrivable(x - 1, z);
                    int count = (n ? 1 : 0) + (e ? 1 : 0) + (s ? 1 : 0) + (w ? 1 : 0);

                    switch (count)
                    {
                        case 4:
                            PlaceRoad("road-crossroad", x, z, 0f, root);
                            break;

                        case 3:
                        {
                            int missing = !n ? 0 : !e ? 1 : !s ? 2 : 3;
                            // Basis ist nach Nord zu; die Drehung schiebt die zue Seite weiter.
                            int k = (missing - IntersectionBaseMissing + 4) % 4;
                            PlaceRoad("road-intersection", x, z, k * 90f, root);
                            break;
                        }

                        case 2 when n && s:
                            PlaceRoad("road-straight", x, z, 90f, root);
                            break;

                        case 2 when e && w:
                            PlaceRoad("road-straight", x, z, 0f, root);
                            break;

                        case 2:
                        {
                            // Kurve: passende Drehung suchen, bis beide Anschluesse stimmen.
                            int first = n ? 0 : e ? 1 : 2;
                            int second = s ? 2 : w ? 3 : 1;
                            PlaceRoad("road-bend", x, z, FindBendYaw(first, second), root);
                            break;
                        }

                        case 1:
                        {
                            int dir = n ? 0 : e ? 1 : s ? 2 : 3;
                            int k = (dir - EndBaseDir + 4) % 4;
                            PlaceRoad("road-end", x, z, k * 90f, root);
                            break;
                        }

                        default:
                            PlaceRoad("road-square", x, z, 0f, root);
                            break;
                    }
                }
            }
        }

        /// <summary>
        /// Unsichtbare Fahrbahn unter einer Bruecke. Die Kenney-Modelle haben keine
        /// Collider, und unter den Brueckenzellen ist der Boden bewusst offen (dort
        /// fliesst der Fluss) - ohne diese Platte fiele der Wagen ins Wasser.
        /// Die Oberkante liegt exakt auf Bodenhoehe, damit der Uebergang vom Ufer
        /// auf die Bruecke ohne Stufe ist.
        /// </summary>
        private static void AddBridgeDeck(Transform root, int x, int z)
        {
            var deck = new GameObject("BridgeDeck_" + x + "_" + z);
            deck.transform.SetParent(root, false);
            deck.transform.position = CellCenter(x, z) + Vector3.up * (GroundTop - 0.5f);
            deck.isStatic = true;

            var box = deck.AddComponent<BoxCollider>();
            box.size = new Vector3(Tile, 1f, Tile);
        }

        /// <summary>
        /// Eine Zelle der flachen Bruecke: Strasse und Gelaender-Modell in Nord-Sued-Richtung,
        /// unsichtbare Fahrbahnplatte und Gelaender-Collider, zwei Pfeiler bis zum Flussbett.
        /// </summary>
        private static void BuildBridgeCell(Transform root, int x, int z)
        {
            // Unrotiert verlaufen die Strassenkacheln West-Ost, Nord-Sued braucht 90 Grad.
            PlaceRoad("road-straight", x, z, 90f, root);

            Vector3 c = CellCenter(x, z);
            var rails = KenneyLibrary.Place(KenneyLibrary.Roads, "road-straight-barrier", root, c, 0f);
            if (rails != null) MarkStatic(rails);

            AddBridgeDeck(root, x, z);
            AddBridgeRailColliders(root, x, z);

            foreach (float side in new[] { -2.6f, 2.6f })
            {
                var pillar = KenneyLibrary.Place(KenneyLibrary.Roads, "bridge-pillar-wide", root,
                    new Vector3(c.x + side, RiverBedTop, c.z));
                if (pillar != null) MarkStatic(pillar);
            }
        }

        /// <summary>
        /// Zwei Wandkollider entlang der Bruecke. Das Gelaender-Modell ist nur 0,64 m hoch
        /// und hat keinen Collider - ohne die Waende koennte der wilde Wagen seitlich in
        /// den Fluss fahren.
        /// </summary>
        private static void AddBridgeRailColliders(Transform root, int x, int z)
        {
            var go = new GameObject("BridgeRails_" + x + "_" + z);
            go.transform.SetParent(root, false);
            go.transform.position = CellCenter(x, z);
            go.isStatic = true;

            foreach (float side in new[] { -1f, 1f })
            {
                var box = go.AddComponent<BoxCollider>();
                box.center = new Vector3(side * (Tile * 0.5f - 0.3f), GroundTop + 0.55f, 0f);
                box.size = new Vector3(0.6f, 1.1f, Tile);
            }
        }

        private static float FindBendYaw(int dirA, int dirB)
        {
            for (int k = 0; k < 4; k++)
            {
                int a = (BendBaseA + k) % 4;
                int b = (BendBaseB + k) % 4;

                if ((a == dirA && b == dirB) || (a == dirB && b == dirA))
                    return k * 90f;
            }
            return 0f;
        }

        private static void PlaceRoad(string model, int x, int z, float yaw, Transform root)
        {
            Vector3 p = CellCenter(x, z);
            var go = KenneyLibrary.Place(KenneyLibrary.Roads, model, root, p, yaw);
            if (go != null) MarkStatic(go);
        }

        // --- Gebaeude ---

        private static readonly string[] CommercialModels =
        {
            "building-a","building-b","building-c","building-d","building-e","building-f",
            "building-g","building-h","building-i","building-j","building-k","building-l",
            "building-m","building-n","building-skyscraper-a","building-skyscraper-b",
            "building-skyscraper-c","building-skyscraper-d","building-skyscraper-e"
        };

        private static readonly string[] SuburbanModels =
        {
            "building-type-a","building-type-b","building-type-c","building-type-d",
            "building-type-e","building-type-f","building-type-g","building-type-h",
            "building-type-i","building-type-j","building-type-k","building-type-l",
            "building-type-m","building-type-n","building-type-o","building-type-p",
            "building-type-q","building-type-r","building-type-s","building-type-t","building-type-u"
        };

        private static readonly string[] IndustrialModels =
        {
            "building-a","building-b","building-c","building-d","building-e","building-f",
            "building-g","building-h","building-i","building-j","building-k","building-l",
            "building-m","building-n","building-o","building-p","building-q","building-r"
        };

        private static void BuildBuildings()
        {
            var root = new GameObject("Buildings").transform;

            for (int x = 0; x < Size; x++)
            {
                for (int z = 0; z < Size; z++)
                {
                    if (_grid[x, z] != Cell.Lot) continue;

                    // Nur Grundstuecke direkt an einer Strasse bebauen – so entstehen
                    // geschlossene Strassenzuege statt verstreuter Haeuser im Feld.
                    int facing = -1;
                    for (int d = 0; d < 4; d++)
                    {
                        var n = Step(x, z, d);
                        if (IsDrivable(n.x, n.y)) { facing = d; break; }
                    }

                    if (facing < 0) continue;
                    if (Random.value > 0.86f) continue;

                    PlaceBuilding(root, x, z, facing);
                }
            }
        }

        /// <summary>
        /// Misst das platzierte Gebaeude in Weltkoordinaten und zwingt es in seine
        /// Kachel: erst verkleinern, bis es hineinpasst, dann auf die Kachelmitte
        /// verschieben. Noetig, weil manche Kenney-Modelle ihren Ursprung nicht in der
        /// Mitte haben - dann ragt ein Teil ueber den Kachelrand auf die Fahrbahn,
        /// egal wie breit das Modell insgesamt ist.
        /// </summary>
        private static bool FitIntoCell(GameObject go, int x, int z)
        {
            if (!KenneyLibrary.TryGetBounds(go, out Bounds b)) return false;

            float limit = Tile - 0.8f;
            float widest = Mathf.Max(b.size.x, b.size.z);
            bool changed = false;

            if (widest > limit)
            {
                go.transform.localScale *= limit / widest;
                changed = true;
            }

            // Nach dem Skalieren neu messen, dann auf die Kachelmitte schieben.
            if (!KenneyLibrary.TryGetBounds(go, out b)) return changed;

            Vector3 target = CellCenter(x, z);
            Vector3 shift = new Vector3(target.x - b.center.x, 0f, target.z - b.center.z);

            if (shift.sqrMagnitude > 0.0004f)
            {
                go.transform.position += shift;
                changed = true;
            }

            return changed;
        }

        private static int _fitted;

        private static void PlaceBuilding(Transform root, int x, int z, int facing)
        {
            string kit;
            string[] models;

            bool industrial = x <= 8 && z <= 9;
            bool commercial = Mathf.Abs(x - 20) <= 7 && Mathf.Abs(z - 18) <= 7;

            if (industrial) { kit = KenneyLibrary.Industrial; models = IndustrialModels; }
            else if (commercial) { kit = KenneyLibrary.Commercial; models = CommercialModels; }
            else { kit = KenneyLibrary.Suburban; models = SuburbanModels; }

            string model = models[Random.Range(0, models.Length)];
            float yaw = ((facing - BuildingFrontBase + 4) % 4) * 90f;

            // Manche Modelle sind breiter als eine Kachel (ein Hochhaus misst 1.36
            // Einheiten = 10.9 m bei Maszstab 8). Ungebremst ragen sie auf die
            // Fahrbahn und blockieren den Wagen. Deshalb auf Kachelbreite einpassen.
            float footprint = KenneyLibrary.GetFootprint(kit, model);
            float scale = Mathf.Min(KenneyLibrary.TileSize, MaxBuildingFootprint / Mathf.Max(0.01f, footprint));

            var go = KenneyLibrary.Place(kit, model, root,
                CellCenter(x, z) + Vector3.up * GroundTop, yaw, scale);
            if (go == null) return;

            go.name = model + "_" + x + "_" + z;
            if (FitIntoCell(go, x, z)) _fitted++;
            AddBoxCollider(go);
            MarkStatic(go);
            _buildings++;
        }

        /// <summary>
        /// Legt einen BoxCollider um das ganze Modell. Die Maße stammen aus den
        /// lokalen Mesh-Grenzen, damit die Drehung des Objekts das Ergebnis nicht
        /// verfälscht – eine Welt-AABB waere bei gedrehten Haeusern zu gross.
        /// </summary>
        private static void AddBoxCollider(GameObject go)
        {
            var filters = go.GetComponentsInChildren<MeshFilter>();
            if (filters.Length == 0) return;

            bool first = true;
            var local = new Bounds();

            foreach (var filter in filters)
            {
                if (filter.sharedMesh == null) continue;

                Bounds mb = filter.sharedMesh.bounds;
                for (int corner = 0; corner < 8; corner++)
                {
                    var point = new Vector3(
                        (corner & 1) == 0 ? mb.min.x : mb.max.x,
                        (corner & 2) == 0 ? mb.min.y : mb.max.y,
                        (corner & 4) == 0 ? mb.min.z : mb.max.z);

                    Vector3 inRoot = go.transform.InverseTransformPoint(filter.transform.TransformPoint(point));

                    if (first) { local = new Bounds(inRoot, Vector3.zero); first = false; }
                    else local.Encapsulate(inRoot);
                }
            }

            if (first) return;

            var box = go.AddComponent<BoxCollider>();
            box.center = local.center;
            box.size = local.size;
        }

        // --- Props ---

        private static void BuildPropsAndTrees()
        {
            var root = new GameObject("StreetFurniture").transform;

            for (int x = 0; x < Size; x++)
            {
                for (int z = 0; z < Size; z++)
                {
                    if (_grid[x, z] != Cell.Lot) continue;

                    int roadDir = -1;
                    for (int d = 0; d < 4; d++)
                    {
                        var n = Step(x, z, d);
                        if (IsDrivable(n.x, n.y)) { roadDir = d; break; }
                    }

                    if (roadDir < 0)
                    {
                        // Innenhof: ab und zu ein Baum, damit die Bloecke nicht leer wirken.
                        if (Random.value < 0.22f) PlaceTree(root, x, z);
                        continue;
                    }

                    // An der Strassenkante abwechselnd Laterne, Schild oder nichts.
                    // Das Strassenschild-Modell ist unbeschriftet und wirkt als
                    // ueberdimensionierte Platte - stattdessen Baeume an den Rand.
                    int pick = (x * 7 + z * 3) % 6;
                    if (pick == 0) PlaceProp(root, "light-square", x, z, roadDir, 3.2f);
                    else if (pick == 3) PlaceStreetTree(root, x, z, roadDir);
                }
            }

            BuildTrafficLights(root);
        }

        /// <summary>Baum direkt an der Bordsteinkante.</summary>
        private static void PlaceStreetTree(Transform root, int x, int z, int roadDir)
        {
            Vector3 p = CellCenter(x, z) + DirectionToVector(roadDir) * 3.1f + Vector3.up * GroundTop;

            var go = KenneyLibrary.Place(KenneyLibrary.Suburban, "tree-small", root, p,
                Random.Range(0f, 360f));

            if (go == null) return;
            MarkStatic(go);
            _trees++;
        }

        private static void PlaceTree(Transform root, int x, int z)
        {
            string model = Random.value < 0.6f ? "tree-large" : "tree-small";

            Vector3 p = CellCenter(x, z) + new Vector3(
                Random.Range(-2.2f, 2.2f), GroundTop, Random.Range(-2.2f, 2.2f));

            var go = KenneyLibrary.Place(KenneyLibrary.Suburban, model, root, p,
                Random.Range(0f, 360f));

            if (go == null) return;
            MarkStatic(go);
            _trees++;
        }

        private static void PlaceProp(Transform root, string model, int x, int z, int roadDir, float offset)
        {
            Vector3 dir = DirectionToVector(roadDir);
            Vector3 p = CellCenter(x, z) + dir * offset + Vector3.up * GroundTop;

            // Props schauen zur Strasse.
            float yaw = roadDir * 90f;

            var go = KenneyLibrary.Place(KenneyLibrary.Roads, model, root, p, yaw);
            if (go == null) return;

            MarkStatic(go);
            _props++;
        }

        private static void BuildTrafficLights(Transform root)
        {
            for (int x = 0; x < Size; x++)
            {
                for (int z = 0; z < Size; z++)
                {
                    if (_grid[x, z] != Cell.Road) continue;

                    if (!IsDrivable(x, z + 1) || !IsDrivable(x, z - 1)) continue;
                    if (!IsDrivable(x + 1, z) || !IsDrivable(x - 1, z)) continue;

                    // Echte Vierfach-Kreuzung: zwei gegenueberliegende Ampeln reichen.
                    Vector3 c = CellCenter(x, z) + Vector3.up * GroundTop;
                    PlaceTrafficLight(root, c + new Vector3(3.3f, 0f, 3.3f), 225f);
                    PlaceTrafficLight(root, c + new Vector3(-3.3f, 0f, -3.3f), 45f);
                }
            }
        }

        private static void PlaceTrafficLight(Transform root, Vector3 position, float yaw)
        {
            var go = KenneyLibrary.Place(KenneyLibrary.Roads, "traffic-light", root, position, yaw);
            if (go == null) return;

            MarkStatic(go);
            _props++;
        }

        private static Vector3 DirectionToVector(int d)
        {
            switch (d)
            {
                case 0: return Vector3.forward;
                case 1: return Vector3.right;
                case 2: return Vector3.back;
                default: return Vector3.left;
            }
        }

        // --- Lieferzonen ---

        private static void BuildDeliveryPoints(Transform root)
        {
            var zone = CityMaterials.GetOrCreateTransparent("M_DeliveryZone", CityMaterials.ZoneColor, 1.6f);
            var ring = CityMaterials.GetOrCreateTransparent("M_DeliveryRing", CityMaterials.ZoneRingColor, 2.4f);

            var chosen = new List<Vector3>();

            for (int attempt = 0; attempt < 400 && chosen.Count < 14; attempt++)
            {
                int x = StreetColumns[Random.Range(0, StreetColumns.Length)];
                int z = Random.Range(0, Size);

                if (Random.value < 0.5f)
                {
                    z = StreetRows[Random.Range(0, StreetRows.Length)];
                    x = Random.Range(0, Size);
                }

                if (!InBounds(x, z) || _grid[x, z] != Cell.Road) continue;

                Vector3 p = CellCenter(x, z) + Vector3.up * GroundTop;

                bool tooClose = false;
                foreach (var other in chosen)
                {
                    if (Vector3.Distance(other, p) < 58f) { tooClose = true; break; }
                }
                if (tooClose) continue;

                chosen.Add(p);
                CityBuilder.CreateDeliveryPoint(root, p, zone, ring);
            }
        }

        private static void MarkStatic(GameObject go)
        {
            // Static erlaubt Unity das Zusammenfassen gleicher Materialien in einen
            // Draw Call. Bei ueber tausend Kacheln macht das den Unterschied, ob die
            // Szene auf einem Laptop fluessig laeuft.
            GameObjectUtility.SetStaticEditorFlags(go, StaticEditorFlags.BatchingStatic
                                                     | StaticEditorFlags.OccluderStatic
                                                     | StaticEditorFlags.OccludeeStatic);

            foreach (Transform child in go.transform)
                MarkStatic(child.gameObject);
        }
    }
}

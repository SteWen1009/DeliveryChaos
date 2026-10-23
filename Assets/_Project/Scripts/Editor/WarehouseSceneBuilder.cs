using System.Collections.Generic;
using System.IO;
using DeliveryChaos.Cart;
using DeliveryChaos.Warehouse;
using Unity.AI.Navigation;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.AI;
using UnityEngine.Rendering;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut die dritte Welt: ein riesiges Lager fuer den Mehrspieler-Modus "Paket-Rush".
    /// Alles aus Primitives plus selbst erzeugten Texturen (Ziffern als Pixelschrift) - keine
    /// Fremd-Assets. Die Spielregeln selbst liegen in WarehouseGame / WarehouseHud.
    ///
    /// Aufbau (Draufsicht, x nach rechts, z nach oben), 200 x 120 m:
    ///   - freie Arena in der Mitte mit zwei Foerderbaendern, Saeulen, Palettenstapeln, Gabelstaplern
    ///   - links und rechts je drei Regalbloecke-Spalten in sechs Reihen, dazwischen Gaenge
    ///   - an Nord- und Suedwand je vier Stationen, dazwischen Andocktore, zwei Anhaenger
    ///   - Boost-Felder auf den Hauptwegen
    /// </summary>
    public static class WarehouseSceneBuilder
    {
        private const string ScenePath = SceneBuildUtility.SceneFolder + "/Warehouse.unity";
        private const string NavMeshAssetPath = SceneBuildUtility.SceneFolder + "/WarehouseNavMesh.asset";
        private const string TextureFolder = SceneBuildUtility.ProjectRoot + "/Textures/Warehouse";
        private const string PrefabFolder = SceneBuildUtility.ProjectRoot + "/Prefabs";
        private const string PackagePrefabPath = PrefabFolder + "/WarehousePackage.prefab";

        private const float HalfX = 100f;
        private const float HalfZ = 60f;
        private const float WallHeight = 16f;

        private const float RackDepth = 2.4f;
        private const float RackHeight = 6f;
        private const float RackBlockLength = 18f;

        private static readonly float[] RackRowsZ = { -40f, -28f, -16f, 16f, 28f, 40f };
        private static readonly float[] RackBlocksX = { -88f, -62f, -36f, 36f, 62f, 88f };

        private static readonly Vector2[] StationPositions =
        {
            new Vector2(-72f, 52f), new Vector2(-24f, 52f), new Vector2(24f, 52f), new Vector2(72f, 52f),     // Station 1-4 (Nordwand)
            new Vector2(-72f, -52f), new Vector2(-24f, -52f), new Vector2(24f, -52f), new Vector2(72f, -52f)  // Station 5-8 (Suedwand)
        };

        // x, z, Blickrichtung in Grad (0 = nach +z, 90 = nach +x)
        private static readonly Vector3[] BoostPads =
        {
            new Vector3(0f, -30f, 0f), new Vector3(0f, 30f, 180f),
            new Vector3(-18f, -10f, 0f), new Vector3(-18f, 10f, 180f), new Vector3(18f, -10f, 0f), new Vector3(18f, 10f, 180f),
            new Vector3(-62f, 22f, 90f), new Vector3(62f, 22f, 270f), new Vector3(-62f, -22f, 90f), new Vector3(62f, -22f, 270f),
            new Vector3(-62f, 34f, 90f), new Vector3(62f, 34f, 270f), new Vector3(-62f, -34f, 90f), new Vector3(62f, -34f, 270f),
        };

        private static Material _floor, _wall, _ceiling, _beamSteel, _lightPanel, _stripe;
        private static Material _rackBlue, _shelfOrange, _pallet, _pole, _flag, _boost;
        private static Material _door, _trailer, _chassis, _conveyor, _rail, _forklift, _black, _cone, _concrete, _expressBeam;
        private static Material[] _cartons;
        private static Material[] _signMaterials, _packageMaterials, _expressMaterials, _beamMaterials;

        private static readonly List<Vector3> _spawnPoints = new List<Vector3>();

        [MenuItem("Tools/Delivery Chaos/4 - Lagerhalle bauen (Mehrspieler)")]
        public static void Build()
        {
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo()) return;
            BuildScene();
        }

        /// <summary>Baut und speichert die Szene ohne Rueckfrage - fuer die Kommandozeile.</summary>
        public static void BuildScene()
        {
            Random.InitState(20261021);
            _spawnPoints.Clear();

            var scene = EditorSceneManager.NewScene(NewSceneSetup.DefaultGameObjects, NewSceneMode.Single);

            var defaultCamera = GameObject.Find("Main Camera");
            if (defaultCamera != null) Object.DestroyImmediate(defaultCamera);

            ConfigureLighting();
            CreateMaterials();

            // Spawn-Positionen zuerst festlegen: Palettenstapel halten Abstand zu ihnen.
            CollectSpawnPositions();

            var hall = new GameObject("Hall").transform;
            BuildHall(hall);
            BuildRacks(hall);
            BuildArena(hall);

            Transform[] spawns = BuildPackageSpawns();

            // Das NavMesh wird gebacken, bevor Trigger-Zonen (Stationen, Boost-Felder) und Wagen in der
            // Szene stehen - sonst wuerden sie als Hindernisse im NavMesh landen.
            BuildNavMesh();

            var stations = new GameObject("Stations").transform;
            BuildStations(stations);
            BuildBoostPads(new GameObject("BoostPads").transform);

            Transform[] starts = BuildStartPoints();
            WarehousePackage packagePrefab = BuildPackagePrefab();
            CartController[] carts = BuildCarts(starts);
            Camera lobbyCamera = BuildLobbyCamera(out Transform focus);

            var gameObject = new GameObject("WarehouseGame");
            var game = gameObject.AddComponent<WarehouseGame>();
            gameObject.AddComponent<WarehouseHud>();

            SetObjectArray(game, "_carts", carts);
            SetObjectArray(game, "_startPoints", starts);
            SetObjectArray(game, "_packageSpawns", spawns);
            SetObjectArray(game, "_packageMaterials", _packageMaterials);
            SetObjectArray(game, "_expressMaterials", _expressMaterials);
            SetObjectArray(game, "_beamMaterials", _beamMaterials);
            SceneBuildUtility.SetPrivateReference(game, "_expressBeamMaterial", _expressBeam);
            SceneBuildUtility.SetPrivateReference(game, "_packagePrefab", packagePrefab);
            SceneBuildUtility.SetPrivateReference(game, "_flagMaterial", _flag);
            SceneBuildUtility.SetPrivateReference(game, "_lobbyCamera", lobbyCamera);
            SceneBuildUtility.SetPrivateReference(game, "_lobbyFocus", focus);

            SceneBuildUtility.EnsureFolder(SceneBuildUtility.SceneFolder);
            EditorSceneManager.SaveScene(scene, ScenePath);
            AssetDatabase.SaveAssets();

            Debug.Log("Lagerhalle gebaut: " + spawns.Length + " Paketplaetze, " + StationPositions.Length
                      + " Stationen, " + BoostPads.Length + " Boost-Felder, " + carts.Length + " Wagen. Gespeichert unter " + ScenePath);
        }

        // --- Licht ---

        private static void ConfigureLighting()
        {
            // Hallenlicht: die Sonne scheint durch die (schattenlose) Decke, dazu helles Umgebungslicht.
            RenderSettings.ambientMode = AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.52f, 0.54f, 0.58f);
            RenderSettings.fog = false;

            foreach (var light in Object.FindObjectsByType<Light>(FindObjectsSortMode.None))
            {
                if (light.type != LightType.Directional) continue;

                light.transform.rotation = Quaternion.Euler(58f, -32f, 0f);
                light.intensity = 1.0f;
                light.color = new Color(1f, 0.97f, 0.92f);
                light.shadows = LightShadows.Soft;
            }
        }

        // --- Materialien und Texturen ---

        private static void CreateMaterials()
        {
            _floor = TexturedMaterial("M_WH_Floor", SaveTexture(CreateFloorTexture(), TextureFolder + "/floor.png"), 0f);
            _floor.SetTextureScale("_BaseMap", new Vector2(40f, 24f));
            EditorUtility.SetDirty(_floor);

            _wall = SceneBuildUtility.GetOrCreateMaterial("M_WH_Wall", new Color(0.70f, 0.72f, 0.76f));
            _ceiling = SceneBuildUtility.GetOrCreateMaterial("M_WH_Ceiling", new Color(0.45f, 0.47f, 0.52f));
            _beamSteel = SceneBuildUtility.GetOrCreateMaterial("M_WH_BeamSteel", new Color(0.22f, 0.24f, 0.28f), 0.4f);
            _lightPanel = EmissiveMaterial("M_WH_LightPanel", new Color(1f, 0.98f, 0.92f), 2.2f);
            _stripe = SceneBuildUtility.GetOrCreateMaterial("M_WH_Stripe", new Color(0.95f, 0.78f, 0.12f));
            _rackBlue = SceneBuildUtility.GetOrCreateMaterial("M_WH_RackBlue", new Color(0.13f, 0.32f, 0.66f), 0.35f);
            _shelfOrange = SceneBuildUtility.GetOrCreateMaterial("M_WH_ShelfOrange", new Color(0.93f, 0.50f, 0.10f), 0.3f);
            _pallet = SceneBuildUtility.GetOrCreateMaterial("M_WH_Pallet", new Color(0.60f, 0.45f, 0.28f));
            _pole = SceneBuildUtility.GetOrCreateMaterial("M_WH_Pole", new Color(0.50f, 0.52f, 0.56f), 0.4f);
            _flag = SceneBuildUtility.GetOrCreateMaterial("M_WH_Flag", Color.white);
            _door = SceneBuildUtility.GetOrCreateMaterial("M_WH_Door", new Color(0.30f, 0.33f, 0.38f), 0.3f);
            _trailer = SceneBuildUtility.GetOrCreateMaterial("M_WH_Trailer", new Color(0.88f, 0.89f, 0.91f), 0.3f);
            _chassis = SceneBuildUtility.GetOrCreateMaterial("M_WH_Chassis", new Color(0.12f, 0.13f, 0.15f));
            _conveyor = SceneBuildUtility.GetOrCreateMaterial("M_WH_Conveyor", new Color(0.16f, 0.17f, 0.19f), 0.5f);
            _rail = SceneBuildUtility.GetOrCreateMaterial("M_WH_Rail", new Color(0.95f, 0.78f, 0.12f), 0.35f);
            _forklift = SceneBuildUtility.GetOrCreateMaterial("M_WH_Forklift", new Color(0.97f, 0.72f, 0.08f), 0.35f);
            _black = SceneBuildUtility.GetOrCreateMaterial("M_WH_Black", new Color(0.07f, 0.07f, 0.08f));
            _cone = SceneBuildUtility.GetOrCreateMaterial("M_WH_Cone", new Color(0.98f, 0.42f, 0.10f));
            _concrete = SceneBuildUtility.GetOrCreateMaterial("M_WH_Concrete", new Color(0.62f, 0.63f, 0.66f));
            _boost = TexturedMaterial("M_WH_Boost", SaveTexture(PixelDigits.CreateBoostTexture(), TextureFolder + "/boost.png"), 0.55f);

            _cartons = new[]
            {
                SceneBuildUtility.GetOrCreateMaterial("M_WH_Carton1", new Color(0.72f, 0.55f, 0.35f)),
                SceneBuildUtility.GetOrCreateMaterial("M_WH_Carton2", new Color(0.64f, 0.48f, 0.30f)),
                SceneBuildUtility.GetOrCreateMaterial("M_WH_Carton3", new Color(0.80f, 0.64f, 0.42f)),
            };

            int count = WarehouseColors.StationCount;
            _signMaterials = new Material[count];
            _packageMaterials = new Material[count];
            _expressMaterials = new Material[count];
            _beamMaterials = new Material[count];

            for (int i = 0; i < count; i++)
            {
                int number = i + 1;
                Color color = WarehouseColors.ForNumber(number);

                var sign = SaveTexture(PixelDigits.CreateSignTexture(number, color), TextureFolder + "/sign_" + number + ".png");
                var package = SaveTexture(PixelDigits.CreatePackageTexture(number, color), TextureFolder + "/package_" + number + ".png");
                var express = SaveTexture(PixelDigits.CreatePackageTexture(number, WarehouseColors.Gold), TextureFolder + "/express_" + number + ".png");

                _signMaterials[i] = TexturedMaterial("M_WH_Sign" + number, sign, 0.45f);
                _packageMaterials[i] = TexturedMaterial("M_WH_Package" + number, package, 0f);
                _expressMaterials[i] = TexturedMaterial("M_WH_Express" + number, express, 0.25f);

                // Leuchtstrahl ueber jedem Paket, in der Farbe seiner Zahl.
                var beam = CityMaterials.GetOrCreateTransparent("M_WH_Beam" + number, new Color(color.r, color.g, color.b, 0.32f));
                beam.EnableKeyword("_EMISSION");
                beam.SetColor("_EmissionColor", color * 1.4f);
                EditorUtility.SetDirty(beam);
                _beamMaterials[i] = beam;
            }

            Color gold = WarehouseColors.Gold;
            _expressBeam = CityMaterials.GetOrCreateTransparent("M_WH_BeamExpress", new Color(gold.r, gold.g, gold.b, 0.40f));
            _expressBeam.EnableKeyword("_EMISSION");
            _expressBeam.SetColor("_EmissionColor", gold * 2.2f);
            EditorUtility.SetDirty(_expressBeam);
        }

        private static Material TexturedMaterial(string name, Texture2D texture, float emission)
        {
            var material = SceneBuildUtility.GetOrCreateMaterial(name, Color.white, 0.15f);
            material.SetColor("_BaseColor", Color.white);
            material.SetTexture("_BaseMap", texture);

            if (emission > 0f)
            {
                material.EnableKeyword("_EMISSION");
                material.SetTexture("_EmissionMap", texture);
                material.SetColor("_EmissionColor", Color.white * emission);
            }

            EditorUtility.SetDirty(material);
            return material;
        }

        private static Material EmissiveMaterial(string name, Color color, float intensity)
        {
            var material = SceneBuildUtility.GetOrCreateMaterial(name, color, 0.2f);
            material.EnableKeyword("_EMISSION");
            material.SetColor("_EmissionColor", color * intensity);
            EditorUtility.SetDirty(material);
            return material;
        }

        private static Texture2D SaveTexture(Texture2D texture, string assetPath)
        {
            string full = Path.Combine(Directory.GetCurrentDirectory(), assetPath);
            Directory.CreateDirectory(Path.GetDirectoryName(full));
            File.WriteAllBytes(full, texture.EncodeToPNG());
            Object.DestroyImmediate(texture);

            AssetDatabase.ImportAsset(assetPath, ImportAssetOptions.ForceUpdate);
            return AssetDatabase.LoadAssetAtPath<Texture2D>(assetPath);
        }

        /// <summary>Beton mit feinem Rauschen und dunklen Fugen im Raster.</summary>
        private static Texture2D CreateFloorTexture()
        {
            const int size = 128;
            var pixels = new Color[size * size];
            var rng = new System.Random(5);

            for (int y = 0; y < size; y++)
            {
                for (int x = 0; x < size; x++)
                {
                    float noise = (float)rng.NextDouble() * 0.05f;
                    float v = 0.50f + noise;
                    bool joint = x < 2 || y < 2;
                    if (joint) v -= 0.12f;
                    pixels[y * size + x] = new Color(v, v * 1.01f, v * 1.03f, 1f);
                }
            }

            var tex = new Texture2D(size, size, TextureFormat.RGBA32, true) { wrapMode = TextureWrapMode.Repeat };
            tex.SetPixels(pixels);
            tex.Apply();
            return tex;
        }

        // --- Bau-Helfer ---

        private static GameObject Solid(Transform parent, string name, Vector3 center, Vector3 size, Material material)
        {
            return SceneBuildUtility.CreateSolid(PrimitiveType.Cube, name, parent, center, size, material);
        }

        private static GameObject Visual(Transform parent, string name, Vector3 center, Vector3 size, Material material,
            PrimitiveType type = PrimitiveType.Cube, Vector3 euler = default)
        {
            var go = SceneBuildUtility.CreateVisual(type, name, parent, center, size, material, euler);
            go.isStatic = true;
            return go;
        }

        private static void NoShadows(GameObject go)
        {
            go.isStatic = true;
            go.GetComponent<MeshRenderer>().shadowCastingMode = ShadowCastingMode.Off;
        }

        // --- Halle ---

        private static void BuildHall(Transform root)
        {
            const float thickness = 1.5f;
            float spanX = HalfX * 2f + 4f;
            float spanZ = HalfZ * 2f + 4f;

            Solid(root, "Floor", new Vector3(0f, -2f, 0f), new Vector3(spanX, 4f, spanZ), _floor);

            Solid(root, "WallNorth", new Vector3(0f, WallHeight * 0.5f, HalfZ + thickness * 0.5f), new Vector3(spanX, WallHeight, thickness), _wall);
            Solid(root, "WallSouth", new Vector3(0f, WallHeight * 0.5f, -HalfZ - thickness * 0.5f), new Vector3(spanX, WallHeight, thickness), _wall);
            Solid(root, "WallEast", new Vector3(HalfX + thickness * 0.5f, WallHeight * 0.5f, 0f), new Vector3(thickness, WallHeight, HalfZ * 2f), _wall);
            Solid(root, "WallWest", new Vector3(-HalfX - thickness * 0.5f, WallHeight * 0.5f, 0f), new Vector3(thickness, WallHeight, HalfZ * 2f), _wall);

            // Decke: nur Optik und ohne Schattenwurf - sonst bliebe es drinnen dunkel.
            var ceiling = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Ceiling", root,
                new Vector3(0f, WallHeight + 0.5f, 0f), new Vector3(spanX, 1f, spanZ), _ceiling);
            NoShadows(ceiling);

            // Dachbinder quer ueber die Halle.
            for (float x = -96f; x <= 96f; x += 16f)
            {
                var truss = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Truss", root,
                    new Vector3(x, WallHeight - 0.5f, 0f), new Vector3(0.7f, 1f, HalfZ * 2f), _beamSteel);
                NoShadows(truss);
            }

            // Leuchtbaender zwischen den Bindern.
            for (float z = -48f; z <= 48f; z += 16f)
            {
                var strip = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "LightStrip", root,
                    new Vector3(0f, WallHeight - 0.08f, z), new Vector3(HalfX * 2f - 6f, 0.12f, 1.4f), _lightPanel);
                NoShadows(strip);
            }

            // Gestrichelte Mittellinien in den Regalgaengen.
            foreach (float z in new[] { -34f, -22f, 22f, 34f })
            {
                for (float x = -96f; x <= 96f; x += 6f)
                {
                    if (Mathf.Abs(x) < 24f) continue;
                    Visual(root, "LaneDash", new Vector3(x, 0.012f, z), new Vector3(3f, 0.02f, 0.2f), _stripe);
                }
            }

            // Gelbe Sicherheitsstreifen entlang der Waende.
            Visual(root, "Stripe", new Vector3(0f, 0.012f, HalfZ - 0.6f), new Vector3(HalfX * 2f, 0.02f, 0.3f), _stripe);
            Visual(root, "Stripe", new Vector3(0f, 0.012f, -HalfZ + 0.6f), new Vector3(HalfX * 2f, 0.02f, 0.3f), _stripe);
            Visual(root, "Stripe", new Vector3(HalfX - 0.6f, 0.012f, 0f), new Vector3(0.3f, 0.02f, HalfZ * 2f), _stripe);
            Visual(root, "Stripe", new Vector3(-HalfX + 0.6f, 0.012f, 0f), new Vector3(0.3f, 0.02f, HalfZ * 2f), _stripe);

            // Mittelstreifen der Arena
            for (float z = -56f; z <= 56f; z += 6f)
                Visual(root, "ArenaDash", new Vector3(0f, 0.012f, z), new Vector3(0.25f, 0.02f, 3f), _stripe);

            BuildDockDoors(root);
        }

        /// <summary>Andocktore an Nord- und Suedwand (nur Optik) mit gelbem Rahmen.</summary>
        private static void BuildDockDoors(Transform root)
        {
            foreach (float side in new[] { -1f, 1f })
            {
                float z = side * (HalfZ - 0.12f);

                foreach (float x in new[] { -96f, -48f, 0f, 48f, 96f })
                {
                    Visual(root, "DockDoor", new Vector3(x, 2.6f, z), new Vector3(6f, 5.2f, 0.2f), _door);
                    Visual(root, "DockFrame", new Vector3(x - 3.2f, 2.8f, z - side * 0.05f), new Vector3(0.35f, 5.6f, 0.3f), _rail);
                    Visual(root, "DockFrame", new Vector3(x + 3.2f, 2.8f, z - side * 0.05f), new Vector3(0.35f, 5.6f, 0.3f), _rail);
                    Visual(root, "DockFrame", new Vector3(x, 5.45f, z - side * 0.05f), new Vector3(6.75f, 0.4f, 0.3f), _rail);
                    Visual(root, "DockBumper", new Vector3(x - 2.6f, 1.2f, z - side * 0.25f), new Vector3(0.5f, 0.9f, 0.4f), _black);
                    Visual(root, "DockBumper", new Vector3(x + 2.6f, 1.2f, z - side * 0.25f), new Vector3(0.5f, 0.9f, 0.4f), _black);

                    // Tor-Lamellen
                    for (int i = 1; i < 5; i++)
                        Visual(root, "DoorSlat", new Vector3(x, i * 1.04f, z - side * 0.12f), new Vector3(5.9f, 0.05f, 0.05f), _beamSteel);
                }
            }
        }

        // --- Regale ---

        private static void BuildRacks(Transform root)
        {
            var racks = new GameObject("Racks").transform;
            racks.SetParent(root, false);

            foreach (float z in RackRowsZ)
                foreach (float x in RackBlocksX)
                    BuildRackBlock(racks, x, z);
        }

        private static void BuildRackBlock(Transform parent, float centerX, float centerZ)
        {
            var block = new GameObject("RackBlock").transform;
            block.SetParent(parent, false);
            block.position = new Vector3(centerX, 0f, centerZ);

            // Ein unsichtbarer Quader sorgt fuer die Kollision.
            var colliderObject = new GameObject("RackCollider");
            colliderObject.transform.SetParent(block, false);
            colliderObject.transform.localPosition = new Vector3(0f, RackHeight * 0.5f, 0f);
            colliderObject.isStatic = true;
            colliderObject.AddComponent<BoxCollider>().size = new Vector3(RackBlockLength, RackHeight, RackDepth);

            int bays = Mathf.RoundToInt(RackBlockLength / 4.5f);
            float bayLength = RackBlockLength / bays;
            float[] levels = { 0.15f, 2.1f, 4.05f };

            // Pfosten
            for (int i = 0; i <= bays; i++)
            {
                float x = -RackBlockLength * 0.5f + i * bayLength;
                foreach (float side in new[] { -1f, 1f })
                {
                    Visual(block, "Post", new Vector3(x, RackHeight * 0.5f, side * (RackDepth * 0.5f - 0.07f)),
                        new Vector3(0.14f, RackHeight, 0.14f), _rackBlue);
                }
            }

            // Boeden und Kartons
            foreach (float level in levels)
            {
                Visual(block, "Shelf", new Vector3(0f, level, 0f), new Vector3(RackBlockLength, 0.12f, RackDepth), _shelfOrange);

                for (int bay = 0; bay < bays; bay++)
                {
                    float bayCenter = -RackBlockLength * 0.5f + (bay + 0.5f) * bayLength;

                    foreach (float row in new[] { -0.6f, 0.6f })
                    {
                        if (Random.value < 0.3f) continue;

                        float width = Random.Range(1.0f, 1.9f);
                        float height = Random.Range(0.7f, 1.4f);
                        float x = bayCenter + Random.Range(-0.6f, 0.6f);

                        Visual(block, "Carton", new Vector3(x, level + 0.06f + height * 0.5f, row),
                            new Vector3(width, height, 1.0f), _cartons[Random.Range(0, _cartons.Length)]);
                    }
                }
            }
        }

        // --- Arena ---

        private static void BuildArena(Transform root)
        {
            var arena = new GameObject("Arena").transform;
            arena.SetParent(root, false);

            // Zwei Foerderbaender als Hindernisse: so entstehen in der Mitte drei Bahnen.
            foreach (float x in new[] { -9f, 9f })
                BuildConveyor(arena, x, 0f, 40f);

            // Saeulen
            foreach (float x in new[] { -21f, 21f })
            {
                for (float z = -48f; z <= 48f; z += 16f)
                {
                    Solid(arena, "Column", new Vector3(x, WallHeight * 0.5f, z), new Vector3(1f, WallHeight, 1f), _concrete);
                    Visual(arena, "ColumnBase", new Vector3(x, 0.6f, z), new Vector3(1.3f, 1.2f, 1.3f), _rail);
                }
            }

            BuildTrailer(arena, 0f, HalfZ - 7f, 1f);
            BuildTrailer(arena, 0f, -HalfZ + 7f, -1f);

            // Palettenstapel
            int placed = 0;
            for (int attempt = 0; attempt < 200 && placed < 24; attempt++)
            {
                float x = Random.Range(-26f, 26f);
                float z = Random.Range(-42f, 42f);

                if (Mathf.Abs(x) < 12f && Mathf.Abs(z) < 23f) continue;                         // Foerderbaender
                if (Mathf.Abs(Mathf.Abs(x) - 21f) < 2.5f) continue;                             // Saeulenreihe
                if (z < -34f && Mathf.Abs(x) < 24f) continue;                                   // Startbereich
                if (Mathf.Abs(x) < 2f) continue;                                                // Mittelstreifen frei
                if (TooCloseToSpawn(new Vector3(x, 0f, z), 4f)) continue;

                BuildStack(arena, x, z);
                placed++;
            }

            // Gabelstapler
            BuildForklift(arena, new Vector3(-17f, 0f, -10f), 20f);
            BuildForklift(arena, new Vector3(17f, 0f, 8f), -30f);
            BuildForklift(arena, new Vector3(-17f, 0f, 30f), 100f);
            BuildForklift(arena, new Vector3(17f, 0f, -28f), 45f);
            BuildForklift(arena, new Vector3(-14f, 0f, 41f), -70f);
            BuildForklift(arena, new Vector3(15f, 0f, 40f), 160f);

            // Leitkegel (nur Optik)
            for (int i = 0; i < 70; i++)
            {
                float x = Random.Range(-96f, 96f);
                float z = Random.Range(-56f, 56f);

                // nicht in Regalen
                bool inRack = false;
                foreach (float rz in RackRowsZ)
                    if (Mathf.Abs(z - rz) < 1.5f && Mathf.Abs(x) > 26f) inRack = true;
                if (inRack || TooCloseToSpawn(new Vector3(x, 0f, z), 1.5f)) continue;

                Visual(arena, "Cone", new Vector3(x, 0.3f, z), new Vector3(0.4f, 0.3f, 0.4f), _cone, PrimitiveType.Cylinder);
            }
        }

        private static void BuildConveyor(Transform parent, float x, float z, float length)
        {
            Solid(parent, "Conveyor", new Vector3(x, 0.5f, z), new Vector3(1.6f, 1.0f, length), _conveyor);
            Visual(parent, "ConveyorBelt", new Vector3(x, 1.03f, z), new Vector3(1.2f, 0.06f, length), _beamSteel);
            Visual(parent, "ConveyorRail", new Vector3(x - 0.72f, 1.15f, z), new Vector3(0.1f, 0.3f, length), _rail);
            Visual(parent, "ConveyorRail", new Vector3(x + 0.72f, 1.15f, z), new Vector3(0.1f, 0.3f, length), _rail);

            // Kartons auf dem Band
            for (int i = 0; i < 12; i++)
            {
                float cz = z - length * 0.5f + 2f + i * (length - 4f) / 11f + Random.Range(-0.6f, 0.6f);
                float s = Random.Range(0.5f, 0.9f);
                Visual(parent, "BeltCarton", new Vector3(x + Random.Range(-0.2f, 0.2f), 1.06f + s * 0.5f, cz),
                    new Vector3(s, s, Random.Range(0.6f, 1.0f)), _cartons[Random.Range(0, _cartons.Length)]);
            }
        }

        private static void BuildTrailer(Transform parent, float x, float z, float towardWall)
        {
            // Hinten an der Wand, vor einem Andocktor: weisser Kasten auf dunklem Fahrgestell.
            Solid(parent, "Trailer", new Vector3(x, 1.95f, z), new Vector3(2.7f, 3.0f, 12f), _trailer);
            Visual(parent, "TrailerChassis", new Vector3(x, 0.35f, z), new Vector3(2.4f, 0.5f, 10.5f), _chassis);

            foreach (float dz in new[] { -3.6f, -2.4f, -1.2f })
            {
                foreach (float side in new[] { -1.25f, 1.25f })
                    Visual(parent, "TrailerWheel", new Vector3(x + side, 0.5f, z + dz * -towardWall - 1.0f * towardWall),
                        new Vector3(1.0f, 0.18f, 1.0f), _black, PrimitiveType.Cylinder, new Vector3(0f, 0f, 90f));
            }
        }

        private static void BuildStack(Transform parent, float x, float z)
        {
            float w = Random.Range(1.2f, 2.0f);
            float d = Random.Range(1.2f, 2.0f);
            float h = Random.Range(1.2f, 2.4f);
            float yaw = Random.Range(0f, 90f);

            var stack = Solid(parent, "Stack", new Vector3(x, h * 0.5f + 0.14f, z), new Vector3(w, h, d), _cartons[Random.Range(0, _cartons.Length)]);
            stack.transform.rotation = Quaternion.Euler(0f, yaw, 0f);

            var pallet = Visual(parent, "StackPallet", new Vector3(x, 0.07f, z), new Vector3(w + 0.1f, 0.14f, d + 0.1f), _pallet);
            pallet.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
        }

        private static void BuildForklift(Transform parent, Vector3 position, float yaw)
        {
            var root = new GameObject("Forklift");
            root.transform.SetParent(parent, false);
            root.transform.position = position;
            root.transform.rotation = Quaternion.Euler(0f, yaw, 0f);
            root.isStatic = true;

            var box = root.AddComponent<BoxCollider>();
            box.center = new Vector3(0f, 0.9f, 0.4f);
            box.size = new Vector3(1.2f, 1.8f, 2.6f);

            Transform t = root.transform;
            Visual(t, "Body", new Vector3(0f, 0.65f, -0.2f), new Vector3(1.1f, 0.75f, 1.7f), _forklift);
            Visual(t, "Counterweight", new Vector3(0f, 0.6f, -1.15f), new Vector3(1.1f, 0.6f, 0.4f), _black);
            Visual(t, "Roof", new Vector3(0f, 2.0f, -0.3f), new Vector3(1.1f, 0.07f, 1.1f), _black);

            foreach (float sx in new[] { -0.5f, 0.5f })
            {
                Visual(t, "Post", new Vector3(sx, 1.45f, 0.2f), new Vector3(0.07f, 1.1f, 0.07f), _black);
                Visual(t, "Post", new Vector3(sx, 1.45f, -0.8f), new Vector3(0.07f, 1.1f, 0.07f), _black);
                Visual(t, "Fork", new Vector3(sx * 0.7f, 0.1f, 1.45f), new Vector3(0.12f, 0.06f, 1.1f), _black);
                Visual(t, "Wheel", new Vector3(sx * 1.1f, 0.3f, 0.3f), new Vector3(0.6f, 0.12f, 0.6f), _black,
                    PrimitiveType.Cylinder, new Vector3(0f, 0f, 90f));
                Visual(t, "Wheel", new Vector3(sx * 1.1f, 0.3f, -0.9f), new Vector3(0.6f, 0.12f, 0.6f), _black,
                    PrimitiveType.Cylinder, new Vector3(0f, 0f, 90f));
            }

            Visual(t, "Mast", new Vector3(0f, 1.0f, 0.95f), new Vector3(0.9f, 2.0f, 0.12f), _black);
        }

        // --- Stationen ---

        private static void BuildStations(Transform root)
        {
            for (int i = 0; i < StationPositions.Length; i++)
            {
                int number = i + 1;
                Vector2 p = StationPositions[i];
                float towardWall = Mathf.Sign(p.y);

                var station = new GameObject("Station_" + number);
                station.transform.SetParent(root, false);
                station.transform.position = new Vector3(p.x, 0f, p.y);

                var trigger = station.AddComponent<BoxCollider>();
                trigger.isTrigger = true;
                trigger.center = new Vector3(0f, 1.5f, 0f);
                trigger.size = new Vector3(7f, 3f, 7f);

                // Bodenflaeche mit der Zahl (von oben gut zu erkennen).
                Visual(station.transform, "Pad", new Vector3(0f, 0.03f, 0f), new Vector3(7f, 7f, 1f),
                    _signMaterials[i], PrimitiveType.Quad, new Vector3(90f, 0f, 0f));

                // Hohes Schild, schon von weitem lesbar.
                Visual(station.transform, "Pole", new Vector3(0f, 4f, towardWall * 3.2f), new Vector3(0.3f, 8f, 0.3f), _pole);

                var board = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Sign", station.transform,
                    new Vector3(0f, 10f, towardWall * 3.2f), new Vector3(4.8f, 4.8f, 0.35f), _signMaterials[i]);
                // Das Schild wird nicht als Static markiert, damit es beim Abliefern kurz "pulsieren" kann.

                var component = station.AddComponent<DeliveryStation>();
                var so = new SerializedObject(component);
                so.FindProperty("_number").intValue = number;
                so.FindProperty("_pulseTarget").objectReferenceValue = board.transform;
                so.ApplyModifiedPropertiesWithoutUndo();
            }
        }

        private static void BuildBoostPads(Transform root)
        {
            foreach (var pad in BoostPads)
            {
                var go = new GameObject("BoostPad");
                go.transform.SetParent(root, false);
                go.transform.position = new Vector3(pad.x, 0f, pad.y);
                go.transform.rotation = Quaternion.Euler(0f, pad.z, 0f);

                var trigger = go.AddComponent<BoxCollider>();
                trigger.isTrigger = true;
                trigger.center = new Vector3(0f, 0.8f, 0f);
                trigger.size = new Vector3(3f, 1.6f, 5f);

                // Pfeile zeigen nach oben im Bild = Vorwaertsrichtung (+z) des Objekts.
                Visual(go.transform, "Pad", new Vector3(0f, 0.035f, 0f), new Vector3(3f, 5f, 1f),
                    _boost, PrimitiveType.Quad, new Vector3(90f, 0f, 0f));

                go.AddComponent<BoostPad>();
            }
        }

        // --- Paketplaetze, Startpunkte, Prefab ---

        private static void CollectSpawnPositions()
        {
            _spawnPoints.Clear();

            // In den Regalgaengen
            foreach (float z in new[] { -34f, -22f, 22f, 34f })
            {
                for (float x = -92f; x <= 92f; x += 10f)
                {
                    if (Mathf.Abs(x) < 30f) continue;
                    _spawnPoints.Add(new Vector3(x, 0f, z));
                }
            }

            // In der Arena
            foreach (float x in new[] { -18f, 0f, 18f })
            {
                for (float z = -48f; z <= 48f; z += 12f)
                {
                    // Foerderbaender stehen bei x = +-9; auf x = 0 und +-18 ist frei.
                    _spawnPoints.Add(new Vector3(x, 0f, z));
                }
            }

            // Vor den Stationswaenden
            foreach (float z in new[] { -46f, 46f })
            {
                foreach (float x in new[] { -88f, -60f, -48f, -36f, 0f, 36f, 48f, 60f, 88f })
                    _spawnPoints.Add(new Vector3(x, 0f, z));
            }
        }

        private static bool TooCloseToSpawn(Vector3 position, float distance)
        {
            foreach (var spawn in _spawnPoints)
            {
                Vector3 d = spawn - position;
                d.y = 0f;
                if (d.sqrMagnitude < distance * distance) return true;
            }
            return false;
        }

        private static Transform[] BuildPackageSpawns()
        {
            var root = new GameObject("PackageSpawns").transform;
            var result = new List<Transform>();

            foreach (var position in _spawnPoints)
            {
                var spawn = new GameObject("Spawn");
                spawn.transform.SetParent(root, false);
                // Das Paket steht auf der Palette: Oberkante bei 0,14 m.
                spawn.transform.position = new Vector3(position.x, 0.14f, position.z);
                result.Add(spawn.transform);

                Visual(root, "Pallet", new Vector3(position.x, 0.07f, position.z), new Vector3(1.2f, 0.14f, 1.2f), _pallet);
            }

            return result.ToArray();
        }

        private static Transform[] BuildStartPoints()
        {
            var root = new GameObject("StartPoints").transform;
            var result = new Transform[4];

            for (int i = 0; i < 4; i++)
            {
                var point = new GameObject("Start_" + (i + 1)).transform;
                point.SetParent(root, false);
                point.position = new Vector3(-15f + i * 10f, 0.7f, -44f);
                point.rotation = Quaternion.identity;
                result[i] = point;
            }

            return result;
        }

        private static WarehousePackage BuildPackagePrefab()
        {
            var root = new GameObject("WarehousePackage");

            // Ursprung am Boden (auf der Palette); alles Sichtbare haengt unter "Visual", damit es
            // beim Erscheinen gemeinsam wachsen kann.
            var visual = new GameObject("Visual").transform;
            visual.SetParent(root.transform, false);

            var box = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Box", visual,
                new Vector3(0f, 0.17f, 0f), new Vector3(0.34f, 0.34f, 0.34f), _packageMaterials[0]);

            var beam = SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Beam", visual,
                new Vector3(0f, 3.6f, 0f), new Vector3(0.35f, 3.5f, 0.35f), _beamMaterials[0]);
            var beamRenderer = beam.GetComponent<MeshRenderer>();
            beamRenderer.shadowCastingMode = ShadowCastingMode.Off;
            beamRenderer.receiveShadows = false;

            // Aufhebe-Bereich: etwa einen Meter um das Paket.
            var trigger = root.AddComponent<BoxCollider>();
            trigger.isTrigger = true;
            trigger.center = new Vector3(0f, 0.5f, 0f);
            trigger.size = new Vector3(1.4f, 1.0f, 1.4f);

            var package = root.AddComponent<WarehousePackage>();
            var so = new SerializedObject(package);
            so.FindProperty("_box").objectReferenceValue = box.GetComponent<MeshRenderer>();
            so.FindProperty("_beam").objectReferenceValue = beamRenderer;
            so.FindProperty("_trigger").objectReferenceValue = trigger;
            so.FindProperty("_visual").objectReferenceValue = visual;
            so.ApplyModifiedPropertiesWithoutUndo();

            SceneBuildUtility.EnsureFolder(PrefabFolder);
            GameObject saved = PrefabUtility.SaveAsPrefabAsset(root, PackagePrefabPath);
            Object.DestroyImmediate(root);

            return saved.GetComponent<WarehousePackage>();
        }

        // --- Wagen und Kamera ---

        private static CartController[] BuildCarts(Transform[] starts)
        {
            var carts = new CartController[starts.Length];

            for (int i = 0; i < starts.Length; i++)
            {
                GameObject cart = CartFactory.CreateCart(starts[i].position);
                cart.name = "Cart_P" + (i + 1);

                var debugHud = cart.GetComponent<CartDebugHud>();
                if (debugHud != null) debugHud.enabled = false;

                // Im geteilten Bildschirm ist Third Person uebersichtlicher: Standardansicht umstellen.
                var rig = cart.GetComponentInChildren<CartCameraRig>();
                var so = new SerializedObject(rig);
                var view = so.FindProperty("_startView");
                if (view != null) view.enumValueIndex = (int)CameraView.ThirdPerson;

                // Etwas naeher am Wagen als im Einzelspiel: die Bilder sind nur ein Viertel gross.
                SetFloat(so, "_thirdPersonDistance", 3.9f);
                SetFloat(so, "_thirdPersonHeight", 3.0f);
                SetFloat(so, "_thirdPersonLookAhead", 1.6f);
                so.ApplyModifiedPropertiesWithoutUndo();

                var camera = cart.GetComponentInChildren<Camera>();
                if (camera != null) camera.farClipPlane = 260f;

                carts[i] = cart.GetComponent<CartController>();

                // Aktiviert werden nur die Wagen der Mitspieler (WarehouseGame).
                cart.SetActive(false);
            }

            return carts;
        }

        private static Camera BuildLobbyCamera(out Transform focus)
        {
            var focusObject = new GameObject("LobbyFocus");
            focusObject.transform.position = Vector3.zero;
            focus = focusObject.transform;

            var cameraObject = new GameObject("LobbyCamera");
            cameraObject.tag = "MainCamera";
            cameraObject.transform.position = new Vector3(75f, 10f, 0f);

            var camera = cameraObject.AddComponent<Camera>();
            camera.fieldOfView = 62f;
            camera.nearClipPlane = 0.3f;
            camera.farClipPlane = 400f;
            cameraObject.AddComponent<AudioListener>();

            return camera;
        }

        // --- NavMesh fuer die Computergegner ---

        private static void BuildNavMesh()
        {
            var go = new GameObject("NavMesh");
            var surface = go.AddComponent<NavMeshSurface>();

            // Nur Collider zaehlen: Boden begehbar, Regale, Waende, Saeulen usw. sind Hindernisse.
            surface.collectObjects = CollectObjects.All;
            surface.useGeometry = NavMeshCollectGeometry.PhysicsColliders;
            surface.layerMask = ~0;

            surface.BuildNavMesh();

            var data = surface.navMeshData;
            if (data == null)
            {
                Debug.LogError("NavMesh konnte nicht gebaut werden - die Bots koennen nicht fahren.");
                return;
            }

            // Als Asset speichern, damit es mit der Szene in den Build wandert.
            AssetDatabase.DeleteAsset(NavMeshAssetPath);
            AssetDatabase.CreateAsset(data, NavMeshAssetPath);
            surface.navMeshData = AssetDatabase.LoadAssetAtPath<NavMeshData>(NavMeshAssetPath);
            EditorUtility.SetDirty(surface);
        }

        // --- Helfer ---

        private static void SetFloat(SerializedObject so, string field, float value)
        {
            var property = so.FindProperty(field);
            if (property != null) property.floatValue = value;
        }

        private static void SetObjectArray(Object target, string field, Object[] values)
        {
            var so = new SerializedObject(target);
            var property = so.FindProperty(field);
            property.arraySize = values.Length;

            for (int i = 0; i < values.Length; i++)
                property.GetArrayElementAtIndex(i).objectReferenceValue = values[i];

            so.ApplyModifiedPropertiesWithoutUndo();
        }
    }
}

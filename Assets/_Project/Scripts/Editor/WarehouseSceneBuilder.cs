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
using UnityEngine.Rendering.Universal;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut die dritte Welt: ein enges Hochregal-Lager fuer den Mehrspieler-Modus "Paket-Rush".
    /// Alles aus Primitives plus selbst erzeugten Texturen (Ziffern als Pixelschrift) - keine
    /// Fremd-Assets. Die Spielregeln selbst liegen in WarehouseGame / WarehouseHud.
    ///
    /// Aufbau (Draufsicht, x nach rechts, z nach oben), 132 x 76 m:
    ///   - in der Mitte eine Arena mit den acht Stationen, einem Foerderband und den Startplaetzen
    ///   - links und rechts je zwei Bloecke Hochregale (10 m hoch) in acht Reihen - dazwischen schmale Gaenge
    ///     (6,4 m), in denen die Pakete liegen
    ///   - Boost-Felder in den Gaengen, Andocktore an Nord- und Suedwand
    ///   - hinter der Nordwand eine Siegerbuehne mit Podest, Scheinwerfern und eigener Kamera
    /// </summary>
    public static class WarehouseSceneBuilder
    {
        private const string ScenePath = SceneBuildUtility.SceneFolder + "/Warehouse.unity";
        private const string NavMeshAssetPath = SceneBuildUtility.SceneFolder + "/WarehouseNavMesh.asset";
        private const string VolumeAssetPath = SceneBuildUtility.SceneFolder + "/WarehouseVolume.asset";
        private const string TextureFolder = SceneBuildUtility.ProjectRoot + "/Textures/Warehouse";
        private const string PrefabFolder = SceneBuildUtility.ProjectRoot + "/Prefabs";
        private const string PackagePrefabPath = PrefabFolder + "/WarehousePackage.prefab";
        private const string ArrowPrefabPath = PrefabFolder + "/GroundArrow.prefab";

        private const float HalfX = 66f;
        private const float HalfZ = 38f;
        private const float WallHeight = 19f;

        private const float RackDepth = 2.6f;
        private const float RackHeight = 10f;
        private const float RackBlockLength = 17f;

        private const int CartCount = 5;

        // Reihen: je 9 m Abstand, dazwischen 6,4 m breite Gaenge.
        private static readonly float[] RackRowsZ = { -31.5f, -22.5f, -13.5f, -4.5f, 4.5f, 13.5f, 22.5f, 31.5f };
        // Innen (x 20..37) und aussen (x 42..59), dazwischen ein Quergang.
        private static readonly float[] RackBlocksX = { -50.5f, -28.5f, 28.5f, 50.5f };
        private static readonly float[] AisleZ = { -27f, -18f, -9f, 0f, 9f, 18f, 27f };
        private const float EdgeAisleZ = 35.4f;

        private static readonly Vector2[] StationPositions =
        {
            new Vector2(-10f, -24f), new Vector2(-10f, -8f), new Vector2(-10f, 8f), new Vector2(-10f, 24f),    // Station 1-4
            new Vector2(10f, -24f), new Vector2(10f, -8f), new Vector2(10f, 8f), new Vector2(10f, 24f)         // Station 5-8
        };

        // x, z, Blickrichtung in Grad (0 = nach +z, 90 = nach +x)
        private static readonly Vector3[] BoostPads =
        {
            // zur Arena hin
            new Vector3(-28f, 9f, 90f), new Vector3(-28f, -9f, 90f), new Vector3(28f, 9f, 270f), new Vector3(28f, -9f, 270f),
            new Vector3(-46f, 27f, 90f), new Vector3(-46f, -27f, 90f), new Vector3(46f, 27f, 270f), new Vector3(46f, -27f, 270f),
            // von der Arena weg
            new Vector3(-24f, 0f, 270f), new Vector3(24f, 0f, 90f), new Vector3(-24f, 18f, 270f), new Vector3(-24f, -18f, 270f),
            new Vector3(24f, 18f, 90f), new Vector3(24f, -18f, 90f), new Vector3(-48f, 0f, 270f), new Vector3(48f, 0f, 90f),
            // in der Arena
            new Vector3(0f, -26f, 0f), new Vector3(0f, 26f, 180f),
        };

        // Platz 1-5 auf dem Podest: x, Hoehe der Stufe, Blickrichtung (Grad).
        private static readonly Vector3[] PodiumSlots =
        {
            new Vector3(0f, 1.6f, 180f), new Vector3(-3.7f, 1.1f, 165f), new Vector3(3.7f, 0.7f, 195f),
            new Vector3(-7.4f, 0.35f, 155f), new Vector3(7.4f, 0.35f, 205f)
        };

        private const float StageZ = 74f;

        private static Material _floor, _arenaFloor, _wall, _wallBand, _ceiling, _beamSteel, _lightPanel, _stripe;
        private static Material _rackBlue, _rackTeal, _shelfOrange, _pallet, _pole, _flag, _boost, _grip;
        private static Material _door, _trailer, _chassis, _conveyor, _rail, _forklift, _black, _cone, _concrete, _expressBeam;
        private static Material _stageFloor, _stageWall, _stageStep, _stageGold, _stageSilver, _stageBronze, _stageDark, _stagePool;
        private static Material[] _cartons;
        private static Material[] _signMaterials, _packageMaterials, _expressMaterials, _stationBeams;
        private static Material[] _ownerBeams, _plates, _glows, _skins;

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
            _skins = PlayerSkins.Build();

            // Spawn-Positionen zuerst festlegen: Palettenstapel halten Abstand zu ihnen.
            CollectSpawnPositions();

            var hall = new GameObject("Hall").transform;
            BuildHall(hall);
            BuildRacks(hall);
            BuildArena(hall);

            Transform[] spawns = BuildPackageSpawns();

            // Das NavMesh wird gebacken, bevor Trigger-Zonen (Stationen, Boost-Felder), Buehne und Wagen in der
            // Szene stehen - sonst wuerden sie als Hindernisse oder Inseln im NavMesh landen.
            BuildNavMesh();

            var stations = new GameObject("Stations").transform;
            BuildStations(stations);
            BuildBoostPads(new GameObject("BoostPads").transform);

            Transform[] starts = BuildStartPoints();
            WarehousePackage packagePrefab = BuildPackagePrefab();
            GroundArrow arrowPrefab = BuildGroundArrowPrefab();
            CartController[] carts = BuildCarts(starts);
            Camera lobbyCamera = BuildLobbyCamera(out Transform focus);
            Camera podiumCamera = BuildPodiumStage(out Transform podiumFocus, out Transform[] podiumSlots);
            BuildPostProcessing();

            var gameObject = new GameObject("WarehouseGame");
            var game = gameObject.AddComponent<WarehouseGame>();
            gameObject.AddComponent<WarehouseHud>();

            SetObjectArray(game, "_carts", carts);
            SetObjectArray(game, "_startPoints", starts);
            SetObjectArray(game, "_packageSpawns", spawns);
            SetObjectArray(game, "_packageMaterials", _packageMaterials);
            SetObjectArray(game, "_expressMaterials", _expressMaterials);
            SetObjectArray(game, "_ownerBeamMaterials", _ownerBeams);
            SetObjectArray(game, "_plateMaterials", _plates);
            SetObjectArray(game, "_playerSkins", _skins);
            SetObjectArray(game, "_podiumSlots", podiumSlots);
            SceneBuildUtility.SetPrivateReference(game, "_expressBeamMaterial", _expressBeam);
            SceneBuildUtility.SetPrivateReference(game, "_packagePrefab", packagePrefab);
            SceneBuildUtility.SetPrivateReference(game, "_groundArrowPrefab", arrowPrefab);
            SceneBuildUtility.SetPrivateReference(game, "_flagMaterial", _flag);
            SceneBuildUtility.SetPrivateReference(game, "_gripMaterial", _grip);
            SceneBuildUtility.SetPrivateReference(game, "_lobbyCamera", lobbyCamera);
            SceneBuildUtility.SetPrivateReference(game, "_lobbyFocus", focus);
            SceneBuildUtility.SetPrivateReference(game, "_podiumCamera", podiumCamera);
            SceneBuildUtility.SetPrivateReference(game, "_podiumFocus", podiumFocus);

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
            // Steil von oben, damit die hohen Regale die schmalen Gaenge nicht dunkel werfen.
            RenderSettings.ambientMode = AmbientMode.Flat;
            RenderSettings.ambientLight = new Color(0.56f, 0.58f, 0.63f);
            RenderSettings.fog = false;

            foreach (var light in Object.FindObjectsByType<Light>(FindObjectsSortMode.None))
            {
                if (light.type != LightType.Directional) continue;

                light.transform.rotation = Quaternion.Euler(72f, -25f, 0f);
                light.intensity = 0.95f;
                light.color = new Color(1f, 0.97f, 0.92f);
                light.shadows = LightShadows.Soft;
                light.shadowStrength = 0.7f;
            }
        }

        // --- Materialien und Texturen ---

        /// <summary>Holt das Material und setzt Farbe und Glanz jedes Mal neu - so wirken Aenderungen im Generator.</summary>
        private static Material Mat(string name, Color color, float smoothness = 0.15f)
        {
            var material = SceneBuildUtility.GetOrCreateMaterial(name, color, smoothness);
            material.SetColor("_BaseColor", color);
            material.SetFloat("_Smoothness", smoothness);
            EditorUtility.SetDirty(material);
            return material;
        }

        private static void CreateMaterials()
        {
            _floor = TexturedMaterial("M_WH_Floor", SaveTexture(CreateFloorTexture(), TextureFolder + "/floor.png"), 0f);
            _floor.SetTextureScale("_BaseMap", new Vector2(28f, 16f));
            _floor.SetFloat("_Smoothness", 0.32f);
            EditorUtility.SetDirty(_floor);

            _arenaFloor = Mat("M_WH_ArenaFloor", new Color(0.30f, 0.38f, 0.50f), 0.45f);
            _wall = Mat("M_WH_Wall", new Color(0.76f, 0.79f, 0.84f));
            _wallBand = Mat("M_WH_WallBand", new Color(0.13f, 0.27f, 0.50f), 0.3f);
            _ceiling = Mat("M_WH_Ceiling", new Color(0.40f, 0.43f, 0.50f));
            _beamSteel = Mat("M_WH_BeamSteel", new Color(0.22f, 0.24f, 0.28f), 0.4f);
            _lightPanel = EmissiveMaterial("M_WH_LightPanel", new Color(1f, 0.98f, 0.92f), 2.4f);
            _stripe = Mat("M_WH_Stripe", new Color(0.97f, 0.80f, 0.12f));
            _rackBlue = Mat("M_WH_RackBlue", new Color(0.12f, 0.33f, 0.72f), 0.4f);
            _rackTeal = Mat("M_WH_RackTeal", new Color(0.07f, 0.52f, 0.52f), 0.4f);
            _shelfOrange = Mat("M_WH_ShelfOrange", new Color(0.96f, 0.50f, 0.08f), 0.35f);
            _pallet = Mat("M_WH_Pallet", new Color(0.62f, 0.46f, 0.28f));
            _pole = Mat("M_WH_Pole", new Color(0.50f, 0.52f, 0.56f), 0.4f);
            _flag = Mat("M_WH_Flag", Color.white);
            _grip = Mat("M_CartGrip", new Color(0.88f, 0.24f, 0.20f), 0.35f);
            _door = Mat("M_WH_Door", new Color(0.30f, 0.33f, 0.38f), 0.3f);
            _trailer = Mat("M_WH_Trailer", new Color(0.88f, 0.89f, 0.91f), 0.3f);
            _chassis = Mat("M_WH_Chassis", new Color(0.12f, 0.13f, 0.15f));
            _conveyor = Mat("M_WH_Conveyor", new Color(0.16f, 0.17f, 0.19f), 0.5f);
            _rail = Mat("M_WH_Rail", new Color(0.97f, 0.80f, 0.12f), 0.35f);
            _forklift = Mat("M_WH_Forklift", new Color(0.98f, 0.72f, 0.08f), 0.35f);
            _black = Mat("M_WH_Black", new Color(0.07f, 0.07f, 0.08f));
            _cone = Mat("M_WH_Cone", new Color(0.98f, 0.42f, 0.10f));
            _concrete = Mat("M_WH_Concrete", new Color(0.62f, 0.63f, 0.66f));
            _boost = TexturedMaterial("M_WH_Boost", SaveTexture(PixelDigits.CreateBoostTexture(), TextureFolder + "/boost.png"), 0.55f);

            // Kartons: drei Pappfarben und fuenf bunte Kunststoffkisten.
            _cartons = new[]
            {
                Mat("M_WH_Carton1", new Color(0.74f, 0.57f, 0.36f)),
                Mat("M_WH_Carton2", new Color(0.66f, 0.50f, 0.32f)),
                Mat("M_WH_Carton3", new Color(0.82f, 0.66f, 0.44f)),
                Mat("M_WH_BinBlue", new Color(0.18f, 0.40f, 0.82f), 0.45f),
                Mat("M_WH_BinGreen", new Color(0.20f, 0.64f, 0.34f), 0.45f),
                Mat("M_WH_BinRed", new Color(0.82f, 0.22f, 0.20f), 0.45f),
                Mat("M_WH_BinYellow", new Color(0.95f, 0.76f, 0.14f), 0.45f),
                Mat("M_WH_BinWhite", new Color(0.88f, 0.89f, 0.92f), 0.45f),
            };

            int count = WarehouseColors.StationCount;
            _signMaterials = new Material[count];
            _packageMaterials = new Material[count];
            _expressMaterials = new Material[count];
            _stationBeams = new Material[count];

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

                // Leuchtsaeule ueber jeder Station, in der Farbe ihrer Zahl.
                var beam = CityMaterials.GetOrCreateTransparent("M_WH_StationBeam" + number, new Color(color.r, color.g, color.b, 0.20f));
                beam.EnableKeyword("_EMISSION");
                beam.SetColor("_EmissionColor", color * 1.2f);
                EditorUtility.SetDirty(beam);
                _stationBeams[i] = beam;
            }

            // Pro Spielerfarbe: Leuchtstrahl und Farbplatte der eigenen Pakete, Leuchtmaterial fuer die Buehne.
            int players = WarehouseColors.PlayerColorCount;
            _ownerBeams = new Material[players];
            _plates = new Material[players];
            _glows = new Material[players];

            for (int i = 0; i < players; i++)
            {
                Color c = WarehouseColors.PlayerColors[i];

                var beam = CityMaterials.GetOrCreateTransparent("M_WH_OwnerBeam" + i, new Color(c.r, c.g, c.b, 0.36f));
                beam.EnableKeyword("_EMISSION");
                beam.SetColor("_EmissionColor", c * 1.8f);
                EditorUtility.SetDirty(beam);
                _ownerBeams[i] = beam;

                var plate = Mat("M_WH_Plate" + i, c, 0.3f);
                plate.EnableKeyword("_EMISSION");
                plate.SetColor("_EmissionColor", c * 0.9f);
                _plates[i] = plate;

                _glows[i] = EmissiveMaterial("M_WH_Glow" + i, c, 2.2f);
            }

            Color gold = WarehouseColors.Gold;
            _expressBeam = CityMaterials.GetOrCreateTransparent("M_WH_BeamExpress", new Color(gold.r, gold.g, gold.b, 0.40f));
            _expressBeam.EnableKeyword("_EMISSION");
            _expressBeam.SetColor("_EmissionColor", gold * 2.2f);
            EditorUtility.SetDirty(_expressBeam);

            // Buehne
            _stageFloor = Mat("M_WH_StageFloor", new Color(0.07f, 0.08f, 0.12f), 0.7f);
            _stageWall = Mat("M_WH_StageWall", new Color(0.04f, 0.05f, 0.09f), 0.2f);
            _stageStep = Mat("M_WH_StageStep", new Color(0.92f, 0.93f, 0.96f), 0.5f);
            _stageGold = Mat("M_WH_StepGold", new Color(1f, 0.80f, 0.22f), 0.65f);
            _stageSilver = Mat("M_WH_StepSilver", new Color(0.80f, 0.83f, 0.89f), 0.65f);
            _stageBronze = Mat("M_WH_StepBronze", new Color(0.80f, 0.50f, 0.28f), 0.6f);
            _stageDark = Mat("M_WH_StepDark", new Color(0.34f, 0.37f, 0.44f), 0.5f);
            _stagePool = Mat("M_WH_StagePool", new Color(0.13f, 0.18f, 0.32f), 0.85f);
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
            var material = Mat(name, color, 0.2f);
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
                    float v = 0.52f + noise;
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

            // Farbiges Band am Wandfuss.
            Visual(root, "WallBand", new Vector3(0f, 1.4f, HalfZ - 0.1f), new Vector3(spanX - 2f, 2.8f, 0.2f), _wallBand);
            Visual(root, "WallBand", new Vector3(0f, 1.4f, -HalfZ + 0.1f), new Vector3(spanX - 2f, 2.8f, 0.2f), _wallBand);
            Visual(root, "WallBand", new Vector3(HalfX - 0.1f, 1.4f, 0f), new Vector3(0.2f, 2.8f, HalfZ * 2f), _wallBand);
            Visual(root, "WallBand", new Vector3(-HalfX + 0.1f, 1.4f, 0f), new Vector3(0.2f, 2.8f, HalfZ * 2f), _wallBand);

            // Decke: nur Optik und ohne Schattenwurf - sonst bliebe es drinnen dunkel.
            var ceiling = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Ceiling", root,
                new Vector3(0f, WallHeight + 0.5f, 0f), new Vector3(spanX, 1f, spanZ), _ceiling);
            NoShadows(ceiling);

            // Dachbinder quer ueber die Halle.
            for (float x = -60f; x <= 60f; x += 12f)
            {
                var truss = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Truss", root,
                    new Vector3(x, WallHeight - 0.5f, 0f), new Vector3(0.7f, 1f, HalfZ * 2f), _beamSteel);
                NoShadows(truss);
            }

            // Leuchtbaender ueber jedem Gang und ueber der Arena.
            var stripZ = new List<float>(AisleZ) { -EdgeAisleZ, EdgeAisleZ };
            foreach (float z in stripZ)
            {
                var strip = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "LightStrip", root,
                    new Vector3(0f, WallHeight - 0.15f, z), new Vector3(HalfX * 2f - 8f, 0.12f, 0.9f), _lightPanel);
                NoShadows(strip);
            }

            foreach (float x in new[] { -10f, 0f, 10f })
            {
                var strip = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "LightStrip", root,
                    new Vector3(x, WallHeight - 0.15f, 0f), new Vector3(0.9f, 0.12f, HalfZ * 2f - 6f), _lightPanel);
                NoShadows(strip);
            }

            // Die Arena hat einen leicht bläulichen Boden - so erkennt man die Mitte schon von weitem.
            Visual(root, "ArenaFloor", new Vector3(0f, 0.008f, 0f), new Vector3(38.4f, 0.016f, HalfZ * 2f - 1f), _arenaFloor);

            // Gelbe Randlinien an den Gaengen.
            foreach (float z in stripZ)
            {
                foreach (float edge in new[] { -3.0f, 3.0f })
                {
                    if (Mathf.Abs(z) > 30f && edge * Mathf.Sign(z) > 0f) continue;   // Randgang: nur die Regalseite

                    foreach (float side in new[] { -1f, 1f })
                        Visual(root, "AisleEdge", new Vector3(side * 41f, 0.014f, z + edge), new Vector3(44f, 0.02f, 0.14f), _stripe);
                }
            }

            // Gelbe Sicherheitsstreifen entlang der Waende.
            Visual(root, "Stripe", new Vector3(0f, 0.014f, HalfZ - 0.6f), new Vector3(HalfX * 2f, 0.02f, 0.3f), _stripe);
            Visual(root, "Stripe", new Vector3(0f, 0.014f, -HalfZ + 0.6f), new Vector3(HalfX * 2f, 0.02f, 0.3f), _stripe);
            Visual(root, "Stripe", new Vector3(HalfX - 0.6f, 0.014f, 0f), new Vector3(0.3f, 0.02f, HalfZ * 2f), _stripe);
            Visual(root, "Stripe", new Vector3(-HalfX + 0.6f, 0.014f, 0f), new Vector3(0.3f, 0.02f, HalfZ * 2f), _stripe);

            // Startlinie
            Visual(root, "StartLine", new Vector3(0f, 0.02f, -29.5f), new Vector3(30f, 0.02f, 0.4f), _stripe);

            BuildDockDoors(root);
        }

        /// <summary>Andocktore an Nord- und Suedwand (nur Optik) mit gelbem Rahmen.</summary>
        private static void BuildDockDoors(Transform root)
        {
            foreach (float side in new[] { -1f, 1f })
            {
                float z = side * (HalfZ - 0.2f);

                foreach (float x in new[] { -60f, -36f, -12f, 12f, 36f, 60f })
                {
                    Visual(root, "DockDoor", new Vector3(x, 2.8f, z), new Vector3(6f, 5.6f, 0.2f), _door);
                    Visual(root, "DockFrame", new Vector3(x - 3.2f, 3.0f, z - side * 0.05f), new Vector3(0.35f, 6.0f, 0.3f), _rail);
                    Visual(root, "DockFrame", new Vector3(x + 3.2f, 3.0f, z - side * 0.05f), new Vector3(0.35f, 6.0f, 0.3f), _rail);
                    Visual(root, "DockFrame", new Vector3(x, 5.85f, z - side * 0.05f), new Vector3(6.75f, 0.4f, 0.3f), _rail);
                    Visual(root, "DockBumper", new Vector3(x - 2.6f, 1.2f, z - side * 0.25f), new Vector3(0.5f, 0.9f, 0.4f), _black);
                    Visual(root, "DockBumper", new Vector3(x + 2.6f, 1.2f, z - side * 0.25f), new Vector3(0.5f, 0.9f, 0.4f), _black);

                    // Tor-Lamellen
                    for (int i = 1; i < 5; i++)
                        Visual(root, "DoorSlat", new Vector3(x, i * 1.1f, z - side * 0.12f), new Vector3(5.9f, 0.05f, 0.05f), _beamSteel);
                }
            }
        }

        // --- Hochregale ---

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

            // Innen blau, aussen petrol - so findet man sich in den Gaengen besser zurecht.
            Material posts = Mathf.Abs(centerX) < 40f ? _rackBlue : _rackTeal;

            int bays = Mathf.RoundToInt(RackBlockLength / 4.25f);
            float bayLength = RackBlockLength / bays;
            float[] levels = { 0.15f, 2.4f, 4.65f, 6.9f, 9.15f };

            // Pfosten
            for (int i = 0; i <= bays; i++)
            {
                float x = -RackBlockLength * 0.5f + i * bayLength;
                foreach (float side in new[] { -1f, 1f })
                {
                    Visual(block, "Post", new Vector3(x, RackHeight * 0.5f, side * (RackDepth * 0.5f - 0.08f)),
                        new Vector3(0.16f, RackHeight, 0.16f), posts);
                }
            }

            // Boeden und Kartons
            for (int l = 0; l < levels.Length; l++)
            {
                float level = levels[l];
                Visual(block, "Shelf", new Vector3(0f, level, 0f), new Vector3(RackBlockLength, 0.14f, RackDepth), _shelfOrange);

                if (l == levels.Length - 1) continue;   // obenauf liegt nichts

                for (int bay = 0; bay < bays; bay++)
                {
                    float bayCenter = -RackBlockLength * 0.5f + (bay + 0.5f) * bayLength;

                    foreach (float row in new[] { -0.6f, 0.6f })
                    {
                        if (Random.value < 0.22f) continue;

                        float width = Random.Range(1.2f, 2.0f);
                        float height = Random.Range(0.8f, 1.7f);
                        float x = bayCenter + Random.Range(-0.5f, 0.5f);

                        // Meist Pappe, ab und zu eine bunte Kiste.
                        int index = Random.value < 0.7f ? Random.Range(0, 3) : Random.Range(3, _cartons.Length);

                        var carton = Visual(block, "Carton", new Vector3(x, level + 0.07f + height * 0.5f, row),
                            new Vector3(width, height, 1.0f), _cartons[index]);
                        carton.GetComponent<MeshRenderer>().shadowCastingMode = ShadowCastingMode.Off;
                    }
                }
            }
        }

        // --- Arena ---

        private static void BuildArena(Transform root)
        {
            var arena = new GameObject("Arena").transform;
            arena.SetParent(root, false);

            // Foerderband in der Mitte, zwei Scanner-Torbogen davor.
            BuildConveyor(arena, 0f, 0f, 40f);
            foreach (float z in new[] { -10f, 10f })
            {
                Visual(arena, "GatePost", new Vector3(-1.25f, 2.0f, z), new Vector3(0.3f, 4.0f, 0.3f), _rail);
                Visual(arena, "GatePost", new Vector3(1.25f, 2.0f, z), new Vector3(0.3f, 4.0f, 0.3f), _rail);
                Visual(arena, "GateBeam", new Vector3(0f, 4.0f, z), new Vector3(2.8f, 0.3f, 0.3f), _rail);
                Visual(arena, "GateLight", new Vector3(0f, 3.8f, z), new Vector3(2.2f, 0.08f, 0.12f), _glows[3]);
            }

            // Saeulen auf der Hoehe der Regalreihen (die Gangeingaenge bleiben frei).
            foreach (float x in new[] { -16.5f, 16.5f })
            {
                foreach (float z in RackRowsZ)
                {
                    Solid(arena, "Column", new Vector3(x, WallHeight * 0.5f, z), new Vector3(1f, WallHeight, 1f), _concrete);
                    Visual(arena, "ColumnBase", new Vector3(x, 0.6f, z), new Vector3(1.3f, 1.2f, 1.3f), _rail);
                }
            }

            BuildContainers(arena);

            // Palettenstapel in der Arena
            int placed = 0;
            for (int attempt = 0; attempt < 300 && placed < 14; attempt++)
            {
                float x = Random.Range(-14f, 14f);
                float z = Random.Range(-26f, 34f);

                if (!ArenaPlaceFree(x, z, 3.5f)) continue;
                BuildStack(arena, x, z);
                placed++;
            }

            // Gabelstapler
            // zwischen den Startbahnen (x = -12, -6, 0, 6, 12) und den Stationen
            BuildForklift(arena, new Vector3(-9f, 0f, 15.5f), 20f);
            BuildForklift(arena, new Vector3(9f, 0f, -15.5f), -30f);
            BuildForklift(arena, new Vector3(-9f, 0f, -15.5f), 160f);
            BuildForklift(arena, new Vector3(9f, 0f, 15.5f), 200f);

            // Leitkegel (nur Optik)
            for (int i = 0; i < 90; i++)
            {
                float x = Random.Range(-64f, 64f);
                float z = Random.Range(-36f, 36f);

                if (InsideRack(x, z, 1.5f) || TooCloseToSpawn(new Vector3(x, 0f, z), 1.5f)) continue;
                if (Mathf.Abs(x) < 17f && !ArenaPlaceFree(x, z, 1.5f)) continue;

                Visual(arena, "Cone", new Vector3(x, 0.3f, z), new Vector3(0.4f, 0.3f, 0.4f), _cone, PrimitiveType.Cylinder);
            }
        }

        /// <summary>Ist die Stelle in einem Regalblock (plus Rand)?</summary>
        private static bool InsideRack(float x, float z, float margin)
        {
            float ax = Mathf.Abs(x);
            bool inner = ax > 20f - margin && ax < 37f + margin;
            bool outer = ax > 42f - margin && ax < 59f + margin;
            if (!inner && !outer) return false;

            foreach (float rz in RackRowsZ)
                if (Mathf.Abs(z - rz) < RackDepth * 0.5f + margin) return true;

            return false;
        }

        /// <summary>Frei in der Arena: nicht auf Stationen, Foerderband, Startbereich und Paketplaetzen.</summary>
        private static bool ArenaPlaceFree(float x, float z, float margin)
        {
            if (Mathf.Abs(x) < 2.8f + margin * 0.3f && Mathf.Abs(z) < 22f) return false;   // Foerderband
            if (z < -12f) return false;                                                      // Startbereich: die Startbahnen bleiben frei
            if (Mathf.Abs(x) > 15f) return false;

            foreach (var p in StationPositions)
                if (Mathf.Abs(x - p.x) < 3.5f + margin && Mathf.Abs(z - p.y) < 3.5f + margin) return false;

            return !TooCloseToSpawn(new Vector3(x, 0f, z), margin);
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

        /// <summary>Bunte Container an den beiden Enden der Arena, quer vor Nord- und Suedwand.</summary>
        private static void BuildContainers(Transform parent)
        {
            // Die bunten Kunststoff-Materialien (Index 3-6: Blau, Gruen, Rot, Gelb) als Containerfarben.
            int color = 3;

            foreach (float side in new[] { -1f, 1f })
            {
                foreach (float x in new[] { -12f, 0f, 12f })
                {
                    Material material = _cartons[color];
                    color = color == 6 ? 3 : color + 1;

                    float z = side * (HalfZ - 1.5f);
                    Solid(parent, "Container", new Vector3(x, 1.3f, z), new Vector3(6f, 2.6f, 2.4f), material);

                    // Wellblech-Rippen und dunkler Sockel
                    for (int i = -2; i <= 2; i++)
                        Visual(parent, "ContainerRib", new Vector3(x + i * 1.1f, 1.3f, z - side * 1.23f), new Vector3(0.12f, 2.3f, 0.08f), _beamSteel);
                    Visual(parent, "ContainerBase", new Vector3(x, 0.08f, z), new Vector3(6.1f, 0.16f, 2.5f), _black);
                }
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
                float side = Mathf.Sign(p.y);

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

                // Leuchtsaeule, ueber die Regale hinweg zu sehen.
                var column = Visual(station.transform, "Beam", new Vector3(0f, 9.5f, 0f), new Vector3(1.0f, 9.5f, 1.0f),
                    _stationBeams[i], PrimitiveType.Cylinder);
                var columnRenderer = column.GetComponent<MeshRenderer>();
                columnRenderer.shadowCastingMode = ShadowCastingMode.Off;
                columnRenderer.receiveShadows = false;

                // Hohes Schild, schon von weitem lesbar - hoeher als die Regale.
                Visual(station.transform, "Pole", new Vector3(0f, 6f, side * 3.2f), new Vector3(0.3f, 12f, 0.3f), _pole);

                var board = SceneBuildUtility.CreateVisual(PrimitiveType.Cube, "Sign", station.transform,
                    new Vector3(0f, 14.5f, side * 3.2f), new Vector3(5.2f, 5.2f, 0.4f), _signMaterials[i]);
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

        // --- Paketplaetze, Startpunkte, Prefabs ---

        private static void CollectSpawnPositions()
        {
            _spawnPoints.Clear();

            // In den Gaengen zwischen den Regalen (auch im Quergang)
            foreach (float z in AisleZ)
            {
                foreach (float side in new[] { -1f, 1f })
                {
                    foreach (float x in new[] { 24f, 31f, 40f, 47f, 54f, 62f })
                        _spawnPoints.Add(new Vector3(side * x, 0f, z));
                }
            }

            // In den Randgaengen vor Nord- und Suedwand
            foreach (float z in new[] { -EdgeAisleZ, EdgeAisleZ })
            {
                foreach (float x in new[] { -54f, -40f, -26f, 26f, 40f, 54f })
                    _spawnPoints.Add(new Vector3(x, 0f, z));
            }

            // In der Arena: an den Seiten, zwischen Stationen und Regalen
            foreach (float z in AisleZ)
            {
                _spawnPoints.Add(new Vector3(-15f, 0f, z));
                _spawnPoints.Add(new Vector3(15f, 0f, z));
            }

            foreach (float z in new[] { -34f, -26f, 26f, 34f })
                _spawnPoints.Add(new Vector3(0f, 0f, z));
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
            var result = new Transform[CartCount];

            for (int i = 0; i < CartCount; i++)
            {
                var point = new GameObject("Start_" + (i + 1)).transform;
                point.SetParent(root, false);
                point.position = new Vector3(-12f + i * 6f, 0.7f, -33f);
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
                new Vector3(0f, 0.21f, 0f), new Vector3(0.40f, 0.40f, 0.40f), _packageMaterials[0]);

            // Farbplatte unter dem Paket: zeigt allen, wem es gehoert.
            var plate = SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Plate", visual,
                new Vector3(0f, 0.012f, 0f), new Vector3(1.25f, 0.012f, 1.25f), _plates[0]);
            var plateRenderer = plate.GetComponent<MeshRenderer>();
            plateRenderer.shadowCastingMode = ShadowCastingMode.Off;

            // Leuchtstrahl in der Farbe des Besitzers - hoeher als die Regale.
            var beam = SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Beam", visual,
                new Vector3(0f, 6.6f, 0f), new Vector3(0.4f, 6.5f, 0.4f), _ownerBeams[0]);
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
            so.FindProperty("_plate").objectReferenceValue = plateRenderer;
            so.FindProperty("_trigger").objectReferenceValue = trigger;
            so.FindProperty("_visual").objectReferenceValue = visual;
            so.ApplyModifiedPropertiesWithoutUndo();

            SceneBuildUtility.EnsureFolder(PrefabFolder);
            GameObject saved = PrefabUtility.SaveAsPrefabAsset(root, PackagePrefabPath);
            Object.DestroyImmediate(root);

            return saved.GetComponent<WarehousePackage>();
        }

        /// <summary>Flacher Richtungspfeil fuer den Hallenboden (wird pro Spieler erzeugt und eingefaerbt).</summary>
        private static GroundArrow BuildGroundArrowPrefab()
        {
            Texture2D texture = SaveTexture(PixelDigits.CreateArrowTexture(), TextureFolder + "/ground_arrow.png");

            // Ohne Beleuchtung (Unlit): Bei durchsichtigen Lit-Materialien leuchtet die Emission auch ueber den
            // durchsichtigen Stellen - der Pfeil sah dann wie ein heller Kasten aus.
            SceneBuildUtility.EnsureFolder(SceneBuildUtility.MaterialFolder);
            string materialPath = SceneBuildUtility.MaterialFolder + "/M_WH_GroundArrowUnlit.mat";
            var material = AssetDatabase.LoadAssetAtPath<Material>(materialPath);
            if (material == null)
            {
                material = new Material(Shader.Find("Universal Render Pipeline/Unlit")) { name = "M_WH_GroundArrowUnlit" };
                AssetDatabase.CreateAsset(material, materialPath);
            }

            material.SetFloat("_Surface", 1f);
            material.SetFloat("_Blend", 0f);
            material.SetFloat("_SrcBlend", (float)BlendMode.SrcAlpha);
            material.SetFloat("_DstBlend", (float)BlendMode.OneMinusSrcAlpha);
            material.SetFloat("_ZWrite", 0f);
            material.EnableKeyword("_SURFACE_TYPE_TRANSPARENT");
            material.renderQueue = (int)RenderQueue.Transparent;
            material.SetTexture("_BaseMap", texture);
            material.SetColor("_BaseColor", Color.white);
            EditorUtility.SetDirty(material);

            var arrow = GameObject.CreatePrimitive(PrimitiveType.Quad);
            arrow.name = "GroundArrow";
            Object.DestroyImmediate(arrow.GetComponent<Collider>());

            var renderer = arrow.GetComponent<MeshRenderer>();
            renderer.sharedMaterial = material;
            renderer.shadowCastingMode = ShadowCastingMode.Off;
            renderer.receiveShadows = false;

            var component = arrow.AddComponent<GroundArrow>();
            var so = new SerializedObject(component);
            so.FindProperty("_renderer").objectReferenceValue = renderer;
            so.ApplyModifiedPropertiesWithoutUndo();

            SceneBuildUtility.EnsureFolder(PrefabFolder);
            GameObject saved = PrefabUtility.SaveAsPrefabAsset(arrow, ArrowPrefabPath);
            Object.DestroyImmediate(arrow);

            return saved.GetComponent<GroundArrow>();
        }

        // --- Wagen und Kameras ---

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
                if (camera != null)
                {
                    camera.farClipPlane = 260f;
                    camera.GetUniversalAdditionalCameraData().renderPostProcessing = true;
                }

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
            cameraObject.transform.position = new Vector3(0f, 9f, -30f);

            var camera = cameraObject.AddComponent<Camera>();
            camera.fieldOfView = 62f;
            camera.nearClipPlane = 0.3f;
            camera.farClipPlane = 400f;
            camera.GetUniversalAdditionalCameraData().renderPostProcessing = true;
            cameraObject.AddComponent<AudioListener>();

            return camera;
        }

        // --- Siegerbuehne ---

        /// <summary>
        /// Eine Buehne hinter der Nordwand der Halle: Podest mit fuenf Plaetzen, dunkle Rueckwand mit farbigen
        /// Leuchtstreifen, Scheinwerfer. WarehouseGame stellt nach der Runde die Wagen auf ihre Plaetze und
        /// schaltet auf die Buehnenkamera um.
        /// </summary>
        private static Camera BuildPodiumStage(out Transform focus, out Transform[] slots)
        {
            var root = new GameObject("PodiumStage").transform;

            // Boden und Waende (die Buehne ist nach oben offen: die Sonne scheint hinein)
            Solid(root, "StageFloor", new Vector3(0f, -2f, StageZ), new Vector3(50f, 4f, 40f), _stageFloor);
            Solid(root, "StageBack", new Vector3(0f, 9f, StageZ + 20.5f), new Vector3(50f, 18f, 1f), _stageWall);
            Solid(root, "StageLeft", new Vector3(-25.5f, 9f, StageZ), new Vector3(1f, 18f, 40f), _stageWall);
            Solid(root, "StageRight", new Vector3(25.5f, 9f, StageZ), new Vector3(1f, 18f, 40f), _stageWall);
            Solid(root, "StageFront", new Vector3(0f, 9f, StageZ - 20.5f), new Vector3(50f, 18f, 1f), _stageWall);

            // Leuchtstreifen in den Spielerfarben an der Rueckwand
            for (int i = 0; i < 8; i++)
            {
                float x = -17.5f + i * 5f;
                Visual(root, "GlowBar", new Vector3(x, 8.5f, StageZ + 19.8f), new Vector3(2.6f, 16f, 0.25f), _glows[i]);
            }

            // Lichtkreis unter dem Podest
            Visual(root, "SpotPool", new Vector3(0f, 0.03f, StageZ), new Vector3(20f, 0.03f, 20f), _stagePool, PrimitiveType.Cylinder)
                .GetComponent<MeshRenderer>().shadowCastingMode = ShadowCastingMode.Off;

            // Stufen: Gold, Silber, Bronze und zwei einfache Plaetze
            Material[] stepMaterials = { _stageGold, _stageSilver, _stageBronze, _stageDark, _stageDark };
            slots = new Transform[PodiumSlots.Length];

            for (int i = 0; i < PodiumSlots.Length; i++)
            {
                Vector3 slot = PodiumSlots[i];
                float height = slot.y;

                Solid(root, "Step" + (i + 1), new Vector3(slot.x, height * 0.5f, StageZ), new Vector3(3.5f, height, 3.4f), stepMaterials[i]);

                // Zahl vorne an der Stufe (Platz 1-3)
                if (i < 3)
                {
                    float size = Mathf.Min(height * 0.8f, 1.1f);
                    Visual(root, "StepSign" + (i + 1), new Vector3(slot.x, height * 0.5f, StageZ - 1.72f), new Vector3(size, size, 1f),
                        _signMaterials[i], PrimitiveType.Quad);
                }

                var slotObject = new GameObject("Slot_" + (i + 1));
                slotObject.transform.SetParent(root, false);
                slotObject.transform.position = new Vector3(slot.x, height, StageZ);
                slotObject.transform.rotation = Quaternion.Euler(0f, slot.z, 0f);
                slots[i] = slotObject.transform;
            }

            // Scheinwerfer: ein weisser von oben, zwei farbige von den Seiten.
            AddLight(root, "StageSpot", LightType.Spot, new Vector3(0f, 17f, StageZ - 8f), Quaternion.LookRotation(new Vector3(0f, -15f, 8f)),
                new Color(1f, 0.97f, 0.9f), 160f, 40f, 62f);
            AddLight(root, "StageBlue", LightType.Point, new Vector3(-12f, 5f, StageZ - 4f), Quaternion.identity, new Color(0.35f, 0.55f, 1f), 28f, 18f, 0f);
            AddLight(root, "StageOrange", LightType.Point, new Vector3(12f, 5f, StageZ - 4f), Quaternion.identity, new Color(1f, 0.55f, 0.25f), 28f, 18f, 0f);

            var focusObject = new GameObject("PodiumFocus");
            focusObject.transform.SetParent(root, false);
            focusObject.transform.position = new Vector3(0f, 0f, StageZ);
            focus = focusObject.transform;

            var cameraObject = new GameObject("PodiumCamera");
            cameraObject.transform.SetParent(root, false);
            cameraObject.transform.position = new Vector3(0f, 1.6f, StageZ - 12.5f);
            cameraObject.transform.LookAt(new Vector3(0f, 1.8f, StageZ));

            var camera = cameraObject.AddComponent<Camera>();
            camera.fieldOfView = 60f;
            camera.nearClipPlane = 0.3f;
            camera.farClipPlane = 200f;
            camera.GetUniversalAdditionalCameraData().renderPostProcessing = true;
            cameraObject.SetActive(false);

            return camera;
        }

        private static void AddLight(Transform parent, string name, LightType type, Vector3 position, Quaternion rotation,
            Color color, float intensity, float range, float spotAngle)
        {
            var go = new GameObject(name);
            go.transform.SetParent(parent, false);
            go.transform.SetPositionAndRotation(position, rotation);

            var light = go.AddComponent<Light>();
            light.type = type;
            light.color = color;
            light.intensity = intensity;
            light.range = range;
            light.shadows = LightShadows.None;
            if (type == LightType.Spot) light.spotAngle = spotAngle;
        }

        // --- Nachbearbeitung ---

        /// <summary>Weicher Glanz, leichte Randabdunkelung und etwas mehr Farbe: das Bild wirkt weniger flach.</summary>
        private static void BuildPostProcessing()
        {
            var go = new GameObject("PostProcessing");
            var volume = go.AddComponent<Volume>();
            volume.isGlobal = true;
            volume.priority = 5f;

            var profile = ScriptableObject.CreateInstance<VolumeProfile>();

            var bloom = profile.Add<Bloom>(true);
            bloom.threshold.Override(0.8f);
            bloom.intensity.Override(0.45f);
            bloom.scatter.Override(0.65f);

            var vignette = profile.Add<Vignette>(true);
            vignette.intensity.Override(0.20f);
            vignette.smoothness.Override(0.45f);

            var color = profile.Add<ColorAdjustments>(true);
            color.contrast.Override(12f);
            color.saturation.Override(14f);

            AssetDatabase.DeleteAsset(VolumeAssetPath);
            AssetDatabase.CreateAsset(profile, VolumeAssetPath);
            foreach (var component in profile.components)
                AssetDatabase.AddObjectToAsset(component, profile);

            EditorUtility.SetDirty(profile);
            volume.sharedProfile = profile;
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
            if (property == null)
            {
                Debug.LogError("Feld '" + field + "' auf " + target.GetType().Name + " nicht gefunden.");
                return;
            }

            property.arraySize = values.Length;

            for (int i = 0; i < values.Length; i++)
                property.GetArrayElementAtIndex(i).objectReferenceValue = values[i];

            so.ApplyModifiedPropertiesWithoutUndo();
        }
    }
}

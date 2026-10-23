using DeliveryChaos.Cart;
using DeliveryChaos.Items;
using DeliveryChaos.UI;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut eine minimale Testszene zum Abstimmen des Fahrgefühls:
    /// Boden, ein paar Hindernisse und Rampen, der Wagen - dazu das komplette Spiel wie in der
    /// Stadt (Bombe mit Zuendschnur, HUD, Tacho, Minimap, Menue). Es gibt hier nur keine
    /// Lieferpunkte: Die Zeit ist also nicht zu schaffen, die Bombe geht immer hoch.
    /// </summary>
    public static class PlaygroundSceneBuilder
    {
        private const string ScenePath = SceneBuildUtility.SceneFolder + "/Playground.unity";

        [MenuItem("Tools/Delivery Chaos/1 - Testszene bauen (Fahrgefühl)")]
        public static void Build()
        {
            // Fragt beim Nutzer nach, falls die aktuelle Szene ungespeicherte Änderungen hat.
            if (!EditorSceneManager.SaveCurrentModifiedScenesIfUserWantsTo())
                return;

            BuildScene();
        }

        /// <summary>Baut und speichert die Szene ohne Rueckfrage - fuer die Kommandozeile.</summary>
        public static void BuildScene()
        {
            var scene = EditorSceneManager.NewScene(NewSceneSetup.DefaultGameObjects, NewSceneMode.Single);

            // Die Default-Kamera fliegt raus – der Wagen bringt seine eigene mit.
            var defaultCamera = GameObject.Find("Main Camera");
            if (defaultCamera != null) Object.DestroyImmediate(defaultCamera);

            BuildGround();
            BuildObstacles();
            GameObject cart = CartFactory.CreateCart(new Vector3(0f, 0.6f, 0f));

            // Das alte Debug-Overlay des Wagens wird vom richtigen HUD ersetzt (wie in der Stadt).
            var debugHud = cart.GetComponent<CartDebugHud>();
            if (debugHud != null) debugHud.enabled = false;

            Bomb bomb = CityBuilder.BuildBomb(cart.transform);
            ExplosionEffect explosion = CityBuilder.BuildExplosion();
            Minimap minimap = CityBuilder.BuildMinimap(cart.transform);
            CityBuilder.BuildManagers(cart, bomb, explosion, minimap);

            SceneBuildUtility.EnsureFolder(SceneBuildUtility.SceneFolder);
            EditorSceneManager.SaveScene(scene, ScenePath);
            AssetDatabase.SaveAssets();

            Debug.Log($"Testszene gebaut und gespeichert: {ScenePath}\nPlay drücken und mit WASD fahren.");
        }

        private const float GroundHalfSize = 100f;

        private static void BuildGround()
        {
            var groundMaterial = SceneBuildUtility.GetOrCreateMaterial("M_Ground", new Color(0.32f, 0.35f, 0.33f));
            var wallMaterial = SceneBuildUtility.GetOrCreateMaterial("M_Wall", new Color(0.4f, 0.42f, 0.46f));
            var root = new GameObject("Ground").transform;

            // Bewusst ein Quader statt eines Plane-Primitives: Planes haben einen
            // unendlich dünnen Collider, durch den schnelle Rigidbodies nach einem
            // Sprung hindurchtunneln. Der Quader hat echte Dicke.
            const float groundThickness = 4f;
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "GroundBox", root,
                new Vector3(0f, -groundThickness / 2f, 0f),
                new Vector3(GroundHalfSize * 2f, groundThickness, GroundHalfSize * 2f), groundMaterial);

            // Begrenzungsmauern: bei Vollgas war man vorher in ~4 Sekunden über den
            // Rand hinaus und ist ins Leere gefallen.
            const float wallHeight = 4f;
            const float wallThickness = 2f;
            float span = GroundHalfSize * 2f;

            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "WallNorth", root,
                new Vector3(0f, wallHeight / 2f, GroundHalfSize),
                new Vector3(span, wallHeight, wallThickness), wallMaterial);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "WallSouth", root,
                new Vector3(0f, wallHeight / 2f, -GroundHalfSize),
                new Vector3(span, wallHeight, wallThickness), wallMaterial);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "WallEast", root,
                new Vector3(GroundHalfSize, wallHeight / 2f, 0f),
                new Vector3(wallThickness, wallHeight, span), wallMaterial);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "WallWest", root,
                new Vector3(-GroundHalfSize, wallHeight / 2f, 0f),
                new Vector3(wallThickness, wallHeight, span), wallMaterial);
        }

        private static void BuildObstacles()
        {
            var blockMaterial = SceneBuildUtility.GetOrCreateMaterial("M_Building", new Color(0.55f, 0.52f, 0.5f));
            var rampMaterial = SceneBuildUtility.GetOrCreateMaterial("M_Ramp", new Color(0.8f, 0.65f, 0.25f));

            var root = new GameObject("Obstacles").transform;

            // Ein paar Quader zum Umfahren und Anrempeln.
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Block_A", root,
                new Vector3(12f, 2f, 10f), new Vector3(6f, 4f, 6f), blockMaterial);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Block_B", root,
                new Vector3(-14f, 1.5f, 8f), new Vector3(5f, 3f, 8f), blockMaterial);
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Block_C", root,
                new Vector3(4f, 1f, -14f), new Vector3(10f, 2f, 4f), blockMaterial);

            // Kleine Pylonen als Slalom – gut, um Lenkung und Drift zu testen.
            for (int i = 0; i < 6; i++)
            {
                SceneBuildUtility.CreateSolid(PrimitiveType.Cylinder, $"Cone_{i}", root,
                    new Vector3(-8f + i * 3f, 0.4f, -5f), new Vector3(0.5f, 0.4f, 0.5f), rampMaterial);
            }

            // Rampe: zeigt schön, wie der Wagen in der Luft kippt.
            SceneBuildUtility.CreateSolid(PrimitiveType.Cube, "Ramp", root,
                new Vector3(-6f, 0.5f, 18f), new Vector3(6f, 0.3f, 8f), rampMaterial,
                new Vector3(-12f, 0f, 0f));
        }
    }
}

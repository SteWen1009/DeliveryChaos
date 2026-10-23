using DeliveryChaos.Cart;
using UnityEditor;
using UnityEngine;
using UnityEngine.InputSystem;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut den spielbaren Einkaufswagen inklusive Physik, Sicht-Geometrie und First-Person-Kamera.
    /// Ausgelagert, damit sowohl die Test- als auch die Stadt-Szene denselben Wagen verwenden.
    /// </summary>
    public static class CartFactory
    {
        public static GameObject CreateCart(Vector3 position)
        {
            var root = new GameObject("PlayerCart");
            root.transform.position = position;
            root.tag = "Player";

            BuildPhysics(root);

            var controller = root.AddComponent<CartController>();

            // Input-Asset per Pfad laden und in das private [SerializeField] hängen.
            var inputAsset = AssetDatabase.LoadAssetAtPath<InputActionAsset>(SceneBuildUtility.InputAssetPath);
            if (inputAsset == null)
                Debug.LogError($"Input-Asset nicht gefunden unter {SceneBuildUtility.InputAssetPath}");
            else
                SceneBuildUtility.SetPrivateReference(controller, "_inputAsset", inputAsset);

            // Wagen mit Drahtgitter und Raedern. Braucht den Controller bereits, weil
            // die Rad-Animation ihn liest.
            ShoppingCartModel.Build(root.transform);

            var playerObject = CharacterSetup.Create(root.transform, controller);
            var player = playerObject != null ? playerObject.GetComponent<CartPlayer>() : null;

            BuildCamera(root.transform, controller, player);

            var debugHud = root.AddComponent<CartDebugHud>();
            SceneBuildUtility.SetPrivateReference(debugHud, "_cart", controller);

            return root;
        }

        private static void BuildPhysics(GameObject root)
        {
            var rb = root.AddComponent<Rigidbody>();
            // Kaum Daempfung: Bremsen und Halten uebernimmt der Rollwiderstand
            // an den Raedern im CartController, nicht eine globale Daempfung.
            rb.mass = 25f;
            // Unity 6 benennt drag/angularDrag in linearDamping/angularDamping um.
            rb.linearDamping = 0.05f;
            rb.angularDamping = 1.2f;
            // Interpolation glättet die Darstellung zwischen den Physik-Schritten –
            // ohne das ruckelt eine Kamera, die am Rigidbody hängt, sichtbar.
            rb.interpolation = RigidbodyInterpolation.Interpolate;
            // Bei schnellen Objekten verhindert Continuous, dass sie durch dünne Wände tunneln.
            rb.collisionDetectionMode = CollisionDetectionMode.ContinuousDynamic;

            var box = root.AddComponent<BoxCollider>();
            box.center = new Vector3(0f, 0.08f, 0f);
            box.size = new Vector3(0.74f, 0.62f, 1.12f);
            // sharedMaterial statt material: .material würde im Editor eine Kopie
            // erzeugen, die nie aufgeräumt wird.
            box.sharedMaterial = CreateCartPhysicsMaterial();
        }

        /// <summary>
        /// Reibung bewusst auf 0: Eine flache Box auf dem Boden bildet in PhysX
        /// Reibungsanker, die das Drehen um die Hochachse komplett blockieren –
        /// der Wagen würde sich am Boden gar nicht lenken lassen. Der seitliche
        /// Halt kommt stattdessen vollständig aus CartController.ApplyGrip().
        /// Minimum beim frictionCombine sorgt dafür, dass die 0 auch dann gilt,
        /// wenn der Boden ein Material mit hoher Reibung hat.
        /// </summary>
        private static PhysicsMaterial CreateCartPhysicsMaterial()
        {
            return new PhysicsMaterial("PM_Cart")
            {
                dynamicFriction = 0f,
                staticFriction = 0f,
                bounciness = 0.18f,
                frictionCombine = PhysicsMaterialCombine.Minimum,
                bounceCombine = PhysicsMaterialCombine.Maximum
            };
        }

        /// <summary>Augenhoehe der Figur ueber dem Boden in Metern.</summary>
        private const float EyeHeight = 1.43f;

        /// <summary>Neigung der Ego-Kamera nach unten in Grad.</summary>
        private const float EyePitch = 28f;

        private static void BuildCamera(Transform root, CartController controller, CartPlayer player)
        {
            var cameraObject = new GameObject("PlayerCamera");
            cameraObject.transform.SetParent(root, false);

            // Am Kopf der Figur: Augenhoehe ueber dem Boden, leicht vor dem Koerper,
            // damit die Kamera nicht in der Brust der Figur steckt.
            cameraObject.transform.localPosition = new Vector3(
                CharacterSetup.LocalPosition.x,
                ShoppingCartModel.GroundY + EyeHeight,
                CharacterSetup.LocalPosition.z - 0.07f);
            // Leicht nach unten geneigt: so wie man beim Schieben auf den Wagen schaut.
            // Ohne die Neigung liegen die Haende am Griff unterhalb des Bildrands und
            // man sieht keine Arme.
            // Die Neigung steuert CartCameraRig tempoabhaengig - hier bleibt sie 0.
            cameraObject.transform.localRotation = Quaternion.identity;
            cameraObject.tag = "MainCamera";

            var camera = cameraObject.AddComponent<Camera>();
            camera.fieldOfView = 76f;
            camera.nearClipPlane = 0.05f;
            cameraObject.AddComponent<AudioListener>();

            var rig = cameraObject.AddComponent<CartCameraRig>();
            SceneBuildUtility.SetPrivateReference(rig, "_cart", controller);
            if (player != null)
                SceneBuildUtility.SetPrivateReference(rig, "_player", player);
        }
    }
}

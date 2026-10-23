using System.Collections.Generic;
using DeliveryChaos.Cart;
using UnityEditor;
using UnityEditor.Animations;
using UnityEngine;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Setzt die Spielfigur (Kenney Mini Characters, CC0) zusammen: Importer so
    /// einstellen, dass Gehen und Rennen in Schleife laufen, Animator-Controller mit
    /// zwei Ebenen bauen und die Figur hinter den Wagen stellen.
    ///
    /// Die Figur hat keine menschliche Skelett-Struktur, sondern einen eigenen Knochen
    /// pro Gliedmaße (Arme, Beine, Kopf). Deshalb kein Humanoid-Rig, sondern Generic –
    /// und statt IK für die Hände eine zweite Animator-Ebene, die nur die Arme mit der
    /// Pose "holding-both" (beide Hände nach vorn) überschreibt.
    /// </summary>
    public static class CharacterSetup
    {
        public const string ModelName = "character-male-c";

        private const string AnimationFolder = SceneBuildUtility.ProjectRoot + "/Animations";
        private const string ControllerPath = AnimationFolder + "/PlayerController.controller";
        private const string MaskPath = AnimationFolder + "/ArmsMask.mask";

        /// <summary>Koerpergroesse der Figur in Metern nach dem Skalieren.</summary>
        private const float TargetHeight = 1.55f;

        /// <summary>Lokale Position der Figur im Wagen: hinter dem Griff, Fuesse auf dem Boden.</summary>
        public static readonly Vector3 LocalPosition = new Vector3(0f, ShoppingCartModel.GroundY, -0.99f);

        /// <summary>Blickrichtung des Modells relativ zum Wagen, in Grad.</summary>
        public const float Yaw = 0f;

        private static readonly string[] LoopingClips = { "idle", "walk", "sprint", "holding-both" };

        /// <summary>Loescht Animations-Datei und Arm-Maske, damit sie beim naechsten Bauen neu entstehen.</summary>
        [MenuItem("Tools/Delivery Chaos/5 - Figur-Animation zuruecksetzen")]
        public static void ResetAnimationAssets()
        {
            AssetDatabase.DeleteAsset(ControllerPath);
            AssetDatabase.DeleteAsset(MaskPath);
            Debug.Log("Figur-Animation geloescht. Jetzt alle Szenen neu bauen (Menue 1, 3 und 4).");
        }

        public static GameObject Create(Transform cartRoot, CartController cart)
        {
            string fbxPath = KenneyLibrary.Root + "/" + KenneyLibrary.MiniCharacters + "/" + ModelName + ".fbx";
            var prefab = AssetDatabase.LoadAssetAtPath<GameObject>(fbxPath);

            if (prefab == null)
            {
                Debug.LogError("Spielfigur fehlt: " + fbxPath);
                return null;
            }

            ConfigureImporter(fbxPath);
            var clips = LoadClips(fbxPath);

            var instance = (GameObject)PrefabUtility.InstantiatePrefab(prefab, cartRoot);

            // Als normale Objekte in der Szene speichern, NICHT als Prefab-Instanz: Name, Groesse und Position
            // waren sonst nur "Abweichungen" vom Modell, und beim Bauen mehrerer Wagen hintereinander (Lagerhalle)
            // ging sie bei allen ausser einem verloren - die Figur stand dann unskaliert mitten im Korb.
            PrefabUtility.UnpackPrefabInstance(instance, PrefabUnpackMode.Completely, InteractionMode.AutomatedAction);
            instance.name = "Player";

            ScaleToHeight(instance);

            instance.transform.localPosition = LocalPosition;
            instance.transform.localRotation = Quaternion.Euler(0f, Yaw, 0f);

            var animator = instance.GetComponent<Animator>();
            if (animator == null) animator = instance.AddComponent<Animator>();

            animator.runtimeAnimatorController = BuildController(clips, instance.transform);
            animator.applyRootMotion = false;
            // Die Figur soll auch dann animiert werden, wenn der Wagen nicht im Bild ist
            // (etwa weil man sich in der Ego-Ansicht wegdreht).
            animator.cullingMode = AnimatorCullingMode.AlwaysAnimate;

            var player = instance.AddComponent<CartPlayer>();
            SceneBuildUtility.SetPrivateReference(player, "_cart", cart);
            SceneBuildUtility.SetPrivateReference(player, "_animator", animator);

            var so = new SerializedObject(player);
            var heads = new List<Renderer>();
            foreach (var r in instance.GetComponentsInChildren<Renderer>())
            {
                if (r.name.ToLowerInvariant().Contains("head")) heads.Add(r);
            }

            var prop = so.FindProperty("_headRenderers");
            prop.arraySize = heads.Count;
            for (int i = 0; i < heads.Count; i++)
                prop.GetArrayElementAtIndex(i).objectReferenceValue = heads[i];
            so.ApplyModifiedPropertiesWithoutUndo();

            LogHierarchy(instance.transform, 0);
            Debug.Log("Kopf-Renderer: " + heads.Count + " (" + string.Join(", ", heads.ConvertAll(h => h.name)) + ")");

            return instance;
        }

        // --- Importer ---

        /// <summary>
        /// Standardmaessig sind importierte Clips nicht als Schleife markiert – die
        /// Laufanimation wuerde einmal ablaufen und dann stehen bleiben.
        /// </summary>
        private static void ConfigureImporter(string fbxPath)
        {
            var importer = AssetImporter.GetAtPath(fbxPath) as ModelImporter;
            if (importer == null) return;

            var clips = importer.defaultClipAnimations;
            bool changed = importer.animationType != ModelImporterAnimationType.Generic;
            importer.animationType = ModelImporterAnimationType.Generic;
            importer.importAnimation = true;

            foreach (var clip in clips)
            {
                bool shouldLoop = System.Array.IndexOf(LoopingClips, clip.name) >= 0;
                if (clip.loopTime != shouldLoop) changed = true;

                clip.loopTime = shouldLoop;
                clip.loopPose = shouldLoop;
            }

            if (!changed && importer.clipAnimations.Length == clips.Length) return;

            importer.clipAnimations = clips;
            importer.SaveAndReimport();
        }

        private static Dictionary<string, AnimationClip> LoadClips(string fbxPath)
        {
            var result = new Dictionary<string, AnimationClip>();

            foreach (var asset in AssetDatabase.LoadAllAssetsAtPath(fbxPath))
            {
                // "__preview__"-Clips legt Unity nur fuer die Vorschau an.
                if (asset is AnimationClip clip && !clip.name.StartsWith("__preview__"))
                    result[clip.name] = clip;
            }

            return result;
        }

        // --- Animator ---

        private static RuntimeAnimatorController BuildController(Dictionary<string, AnimationClip> clips, Transform characterRoot)
        {
            SceneBuildUtility.EnsureFolder(AnimationFolder);

            // Eine vorhandene Datei bleibt bestehen. Frueher wurde sie bei JEDEM Wagen geloescht und neu
            // angelegt: Die Lagerhalle baut vier Wagen, und die ersten drei zeigten danach auf eine
            // geloeschte Datei - die Figuren hatten keine Animation mehr (Arme abgespreizt, keine Beine).
            // Auch die anderen Szenen (Stadt, Testszene) behalten so ihre Verknuepfung.
            // Neu aufbauen: Menue "5 - Figur-Animation zuruecksetzen", danach alle Szenen neu bauen.
            var existing = AssetDatabase.LoadAssetAtPath<AnimatorController>(ControllerPath);
            if (existing != null) return existing;

            var controller = AnimatorController.CreateAnimatorControllerAtPath(ControllerPath);

            controller.AddParameter("Speed", AnimatorControllerParameterType.Float);
            controller.AddParameter("Die", AnimatorControllerParameterType.Trigger);

            // --- Ebene 0: Beine und Koerper ---
            var baseMachine = controller.layers[0].stateMachine;

            controller.CreateBlendTreeInController("Locomotion", out BlendTree tree, 0);
            tree.blendType = BlendTreeType.Simple1D;
            tree.blendParameter = "Speed";
            tree.useAutomaticThresholds = false;

            AddToTree(tree, clips, "idle", 0f);
            AddToTree(tree, clips, "walk", 1.8f);
            AddToTree(tree, clips, "sprint", 7f);

            if (clips.TryGetValue("die", out AnimationClip dieClip))
            {
                var dieState = baseMachine.AddState("Die");
                dieState.motion = dieClip;

                var transition = baseMachine.AddAnyStateTransition(dieState);
                transition.AddCondition(AnimatorConditionMode.If, 0f, "Die");
                transition.hasExitTime = false;
                transition.duration = 0.08f;
                transition.canTransitionToSelf = false;
            }

            // --- Ebene 1: nur die Arme halten den Griff ---
            controller.AddLayer("Arms");
            var layers = controller.layers;
            layers[1].avatarMask = BuildArmsMask(characterRoot);
            layers[1].blendingMode = AnimatorLayerBlendingMode.Override;
            layers[1].defaultWeight = 1f;
            controller.layers = layers;

            var armMachine = controller.layers[1].stateMachine;
            var holding = armMachine.AddState("HoldingBoth");
            // Speed 0: Die Pose wird eingefroren. Sonst spielt der Clip weiter und die
            // Haende wackeln am Griff, obwohl sie fest am Wagen sitzen sollen.
            holding.speed = 0f;
            if (clips.TryGetValue("holding-both", out AnimationClip holdClip))
                holding.motion = holdClip;
            else
                Debug.LogWarning("Clip 'holding-both' nicht gefunden – die Arme bleiben unten.");

            armMachine.defaultState = holding;

            EditorUtility.SetDirty(controller);
            return controller;
        }

        private static void AddToTree(BlendTree tree, Dictionary<string, AnimationClip> clips, string name, float threshold)
        {
            if (clips.TryGetValue(name, out AnimationClip clip))
                tree.AddChild(clip, threshold);
            else
                Debug.LogWarning("Animation '" + name + "' nicht im Modell gefunden.");
        }

        /// <summary>
        /// Maske, die nur die Arm-Knochen (samt allem darunter) freigibt. Bei Generic-Rigs
        /// wird sie ueber Knochenpfade statt ueber Koerperteile definiert.
        /// </summary>
        private static AvatarMask BuildArmsMask(Transform characterRoot)
        {
            var existingMask = AssetDatabase.LoadAssetAtPath<AvatarMask>(MaskPath);
            if (existingMask != null) return existingMask;

            var mask = new AvatarMask();

            // Humanoid-Koerperteile gibt es hier nicht – alle abschalten, damit nur die
            // Transform-Pfade zaehlen.
            for (int i = 0; i < (int)AvatarMaskBodyPart.LastBodyPart; i++)
                mask.SetHumanoidBodyPartActive((AvatarMaskBodyPart)i, false);

            var paths = new List<string>();
            var active = new List<bool>();
            CollectPaths(characterRoot, "", paths, active);

            mask.transformCount = paths.Count;
            for (int i = 0; i < paths.Count; i++)
            {
                mask.SetTransformPath(i, paths[i]);
                mask.SetTransformActive(i, active[i]);
            }

            AssetDatabase.CreateAsset(mask, MaskPath);
            return mask;
        }

        /// <summary>
        /// Oberkoerper (root, torso, Arme, Kopf) kommt aus der Haltepose, nur die Beine
        /// aus der Laufanimation. Die Arme allein reichten nicht: Beim Laufen wippt und
        /// schwankt der Oberkoerper, und die Arme hängen am Torso - die Haende wanderten
        /// also trotz fester Armpose. Die Beine sind Kinder von "root", deshalb wird die
        /// Maske pro Knochen gesetzt und NICHT an Kinder weitergegeben.
        /// </summary>
        private static bool IsUpperBody(string boneName)
        {
            return boneName == "root" || boneName == "torso" || boneName == "head"
                   || boneName.StartsWith("arm-");
        }

        private static void CollectPaths(Transform node, string path,
            List<string> paths, List<bool> active)
        {
            paths.Add(path);
            active.Add(path.Length > 0 && IsUpperBody(node.name));

            foreach (Transform child in node)
            {
                string childPath = path.Length == 0 ? child.name : path + "/" + child.name;
                CollectPaths(child, childPath, paths, active);
            }
        }

        // --- Hilfen ---

        private static void ScaleToHeight(GameObject instance)
        {
            var renderers = instance.GetComponentsInChildren<Renderer>();
            if (renderers.Length == 0) return;

            var bounds = renderers[0].bounds;
            for (int i = 1; i < renderers.Length; i++)
                bounds.Encapsulate(renderers[i].bounds);

            if (bounds.size.y < 0.001f) return;

            float scale = TargetHeight / bounds.size.y;
            instance.transform.localScale = Vector3.one * scale;

            Debug.Log("Spielfigur: Rohhoehe " + bounds.size.y.ToString("F2") + " m, Skalierung " + scale.ToString("F2"));
        }

        /// <summary>Gibt die Knochen-Hierarchie einmal im Log aus – zum Nachvollziehen der Maske.</summary>
        private static void LogHierarchy(Transform node, int depth)
        {
            var renderer = node.GetComponent<Renderer>();
            Debug.Log("[Figur] " + new string(' ', depth * 2) + node.name
                      + (renderer != null ? "  <" + renderer.GetType().Name + ">" : ""));

            foreach (Transform child in node) LogHierarchy(child, depth + 1);
        }

        private static Transform FindDeep(Transform root, string name)
        {
            if (root.name == name) return root;

            foreach (Transform child in root)
            {
                var found = FindDeep(child, name);
                if (found != null) return found;
            }
            return null;
        }
    }
}

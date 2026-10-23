using DeliveryChaos.Items;
using UnityEditor;
using UnityEngine;
using UnityEngine.Rendering;

namespace DeliveryChaos.EditorTools
{
    /// <summary>
    /// Baut die Bombe im Wagen: dunkle Kugel mit gelbem Gürtel, Metallkappe und einer
    /// gebogenen Zündschnur, an deren Spitze ein Funke glüht, flackert und sprüht.
    /// </summary>
    public static class BombModel
    {
        private const float Radius = 0.20f;

        /// <summary>
        /// Eckpunkte der Zuendschnur relativ zur Bombenmitte: steigt aus der Kappe auf
        /// und rollt sich seitlich nach unten ein. Der Funke startet am letzten Punkt.
        /// </summary>
        private static readonly Vector3[] FuseCurve =
        {
            new Vector3(0.000f, 0.250f, 0.000f),
            new Vector3(0.012f, 0.305f, 0.000f),
            new Vector3(0.060f, 0.345f, 0.000f),
            new Vector3(0.118f, 0.345f, 0.000f),
            new Vector3(0.165f, 0.310f, 0.000f),
            new Vector3(0.185f, 0.255f, 0.000f)
        };

        public static Bomb Build(Transform cart)
        {
            var body = SceneBuildUtility.GetOrCreateMaterial("M_BombBody", new Color(0.16f, 0.18f, 0.22f), 0.85f);
            var band = SceneBuildUtility.GetOrCreateMaterial("M_BombBand", new Color(0.96f, 0.76f, 0.14f), 0.45f);
            var cap = SceneBuildUtility.GetOrCreateMaterial("M_BombCap", new Color(0.52f, 0.54f, 0.58f), 0.8f);
            var rope = SceneBuildUtility.GetOrCreateMaterial("M_BombRope", new Color(0.80f, 0.66f, 0.42f), 0.1f);
            var glow = CityMaterials.GetOrCreateTransparent("M_BombSpark", new Color(1f, 0.62f, 0.18f, 1f), 7f);

            var bombObject = new GameObject("Bomb");
            bombObject.transform.SetParent(cart, false);
            // Sitzt auf dem Korbboden (Unterkante -0.08 m), mittig im Korb.
            bombObject.transform.localPosition = new Vector3(0f, -0.08f + Radius + 0.005f, 0.05f);

            var visual = new GameObject("Visual").transform;
            visual.SetParent(bombObject.transform, false);

            var sphere = SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "Body", visual,
                Vector3.zero, Vector3.one * (Radius * 2f), body);

            // Zylinder-Primitive sind 2 Einheiten hoch: Skalierung y = halbe Hoehe.
            // Der Guertel ist minimal weiter als die Kugel und kippt leicht, das wirkt
            // lebendiger als ein exakt waagrechter Streifen.
            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "Band", visual,
                Vector3.zero, new Vector3(Radius * 2f + 0.012f, 0.032f, Radius * 2f + 0.012f), band,
                new Vector3(0f, 0f, -16f));

            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "CapBase", visual,
                new Vector3(0f, Radius + 0.002f, 0f), new Vector3(0.115f, 0.026f, 0.115f), cap);
            SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "CapTop", visual,
                new Vector3(0f, Radius + 0.040f, 0f), new Vector3(0.078f, 0.020f, 0.078f), cap);

            // --- Zuendschnur ---
            var points = new Transform[FuseCurve.Length];
            for (int i = 0; i < points.Length; i++)
            {
                var p = new GameObject("FusePoint_" + i).transform;
                p.SetParent(visual, false);
                p.localPosition = FuseCurve[i];
                points[i] = p;
            }

            var segments = new Transform[FuseCurve.Length - 1];
            for (int i = 0; i < segments.Length; i++)
            {
                Vector3 a = FuseCurve[i];
                Vector3 b = FuseCurve[i + 1];
                Vector3 mid = (a + b) * 0.5f;
                float length = (b - a).magnitude;

                var segment = SceneBuildUtility.CreateVisual(PrimitiveType.Cylinder, "FuseSegment_" + i, visual,
                    mid, new Vector3(0.016f, length * 0.5f + 0.004f, 0.016f), rope);

                // Aufrechter Zylinder in Richtung des Abschnitts kippen.
                segment.transform.localRotation = Quaternion.FromToRotation(Vector3.up, (b - a).normalized);
                segments[i] = segment.transform;
            }

            // --- Funke ---
            var spark = new GameObject("Spark").transform;
            spark.SetParent(visual, false);
            spark.localPosition = FuseCurve[FuseCurve.Length - 1];

            var glowSphere = SceneBuildUtility.CreateVisual(PrimitiveType.Sphere, "Glow", spark,
                Vector3.zero, Vector3.one * 0.05f, glow);

            var lightObject = new GameObject("SparkLight");
            lightObject.transform.SetParent(spark, false);
            var light = lightObject.AddComponent<Light>();
            light.type = LightType.Point;
            light.color = new Color(1f, 0.58f, 0.2f);
            light.range = 2.8f;
            light.intensity = 2.6f;
            light.shadows = LightShadows.None;

            var particles = BuildSparkParticles(spark);

            var bomb = bombObject.AddComponent<Bomb>();
            SceneBuildUtility.SetPrivateReference(bomb, "_bodyRenderer", sphere.GetComponent<MeshRenderer>());
            SceneBuildUtility.SetPrivateReference(bomb, "_visual", visual);
            SceneBuildUtility.SetPrivateReference(bomb, "_spark", spark);
            SceneBuildUtility.SetPrivateReference(bomb, "_sparkLight", light);
            SceneBuildUtility.SetPrivateReference(bomb, "_sparkParticles", particles);
            SceneBuildUtility.SetPrivateReference(bomb, "_sparkGlow", glowSphere.GetComponent<MeshRenderer>());

            var so = new SerializedObject(bomb);
            SetTransformArray(so, "_fusePoints", points);
            SetTransformArray(so, "_fuseSegments", segments);
            so.ApplyModifiedPropertiesWithoutUndo();

            return bomb;
        }

        private static ParticleSystem BuildSparkParticles(Transform parent)
        {
            var go = new GameObject("SparkParticles");
            go.transform.SetParent(parent, false);

            var ps = go.AddComponent<ParticleSystem>();
            // Beim Anlegen startet das System im Editor sofort zu simulieren – anhalten.
            ps.Stop(true, ParticleSystemStopBehavior.StopEmittingAndClear);

            var main = ps.main;
            main.loop = true;
            main.playOnAwake = true;
            main.startLifetime = new ParticleSystem.MinMaxCurve(0.25f, 0.6f);
            main.startSpeed = new ParticleSystem.MinMaxCurve(0.35f, 1.3f);
            main.startSize = new ParticleSystem.MinMaxCurve(0.012f, 0.028f);
            main.startColor = new ParticleSystem.MinMaxGradient(
                new Color(1f, 0.88f, 0.45f), new Color(1f, 0.45f, 0.12f));
            // Welt-Raum: die Funken bleiben zurueck, wenn der Wagen losfaehrt, und
            // ziehen einen Schweif statt am Wagen zu kleben.
            main.simulationSpace = ParticleSystemSimulationSpace.World;
            main.gravityModifier = 0.3f;
            main.maxParticles = 90;

            var emission = ps.emission;
            emission.rateOverTime = 10f;

            var shape = ps.shape;
            shape.shapeType = ParticleSystemShapeType.Sphere;
            shape.radius = 0.008f;

            // Funken verblassen und schrumpfen im Lauf ihres Lebens.
            var colorOverLifetime = ps.colorOverLifetime;
            colorOverLifetime.enabled = true;
            var gradient = new Gradient();
            gradient.SetKeys(
                new[] { new GradientColorKey(Color.white, 0f), new GradientColorKey(new Color(1f, 0.5f, 0.15f), 1f) },
                new[] { new GradientAlphaKey(1f, 0f), new GradientAlphaKey(0f, 1f) });
            colorOverLifetime.color = gradient;

            var sizeOverLifetime = ps.sizeOverLifetime;
            sizeOverLifetime.enabled = true;
            sizeOverLifetime.size = new ParticleSystem.MinMaxCurve(1f, AnimationCurve.Linear(0f, 1f, 1f, 0.1f));

            var renderer = go.GetComponent<ParticleSystemRenderer>();
            renderer.sharedMaterial = GetOrCreateSparkMaterial();
            renderer.renderMode = ParticleSystemRenderMode.Billboard;

            return ps;
        }

        /// <summary>
        /// Additives Partikelmaterial: helle Funken addieren sich auf dem Hintergrund,
        /// statt ihn abzudecken. Wie bei jedem URP-Transparenzmaterial muessen die
        /// Blend-Werte einzeln gesetzt werden.
        /// </summary>
        private static Material GetOrCreateSparkMaterial()
        {
            SceneBuildUtility.EnsureFolder(SceneBuildUtility.MaterialFolder);
            string path = SceneBuildUtility.MaterialFolder + "/M_BombSparkParticle.mat";

            var existing = AssetDatabase.LoadAssetAtPath<Material>(path);
            if (existing != null) return existing;

            var shader = Shader.Find("Universal Render Pipeline/Particles/Unlit");
            if (shader == null) shader = Shader.Find("Sprites/Default");

            var material = new Material(shader) { name = "M_BombSparkParticle" };
            material.SetColor("_BaseColor", Color.white);
            material.SetFloat("_Surface", 1f);
            material.SetFloat("_Blend", 2f);
            material.SetFloat("_SrcBlend", (float)BlendMode.SrcAlpha);
            material.SetFloat("_DstBlend", (float)BlendMode.One);
            material.SetFloat("_ZWrite", 0f);
            material.EnableKeyword("_SURFACE_TYPE_TRANSPARENT");
            material.renderQueue = (int)RenderQueue.Transparent;

            AssetDatabase.CreateAsset(material, path);
            return material;
        }

        private static void SetTransformArray(SerializedObject so, string field, Transform[] values)
        {
            var prop = so.FindProperty(field);
            prop.arraySize = values.Length;
            for (int i = 0; i < values.Length; i++)
                prop.GetArrayElementAtIndex(i).objectReferenceValue = values[i];
        }
    }
}

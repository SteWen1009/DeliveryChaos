using UnityEngine;

namespace DeliveryChaos.Items
{
    /// <summary>
    /// Die Bombe im Einkaufswagen. Sie hängt bewusst als Kind am Wagen statt als
    /// eigener Rigidbody: so kann sie in keiner Kurve herausfallen und das Spiel
    /// unspielbar machen. Das Wackeln ist stattdessen animiert.
    ///
    /// Die Zündschnur brennt sichtbar ab: Der Funke wandert mit der Zeit zur Bombe,
    /// die abgebrannten Stücke verschwinden. Damit sieht man den Countdown auch,
    /// wenn man gerade nicht auf die Zahl schaut.
    /// </summary>
    public class Bomb : MonoBehaviour
    {
        [Header("Optik")]
        [SerializeField] private Renderer _bodyRenderer;
        [SerializeField] private Transform _visual;

        [Header("Zuendschnur")]
        [Tooltip("Eckpunkte der Schnur von der Bombe (0) bis zur Spitze (n). Der Funke wandert von der Spitze zu Punkt 0.")]
        [SerializeField] private Transform[] _fusePoints;
        [Tooltip("Ein Stueck je Abschnitt zwischen zwei Eckpunkten.")]
        [SerializeField] private Transform[] _fuseSegments;
        [SerializeField] private Transform _spark;
        [SerializeField] private Light _sparkLight;
        [SerializeField] private ParticleSystem _sparkParticles;
        [SerializeField] private Renderer _sparkGlow;

        [Header("Funke")]
        [SerializeField] private float _sparkLightIntensity = 2.6f;
        [Tooltip("Funken pro Sekunde zu Beginn und in den letzten Sekunden.")]
        [SerializeField] private Vector2 _sparkRate = new Vector2(10f, 55f);

        [Header("Blinken")]
        [Tooltip("Blinkfrequenz zu Beginn der Zündschnur.")]
        [SerializeField] private float _blinkStartRate = 1.2f;
        [Tooltip("Blinkfrequenz in den letzten Sekunden.")]
        [SerializeField] private float _blinkEndRate = 14f;
        [SerializeField] private Color _blinkColor = new Color(1f, 0.15f, 0.1f);

        [Header("Wackeln")]
        [SerializeField] private float _wobbleAmount = 0.035f;
        [SerializeField] private float _wobbleSpeed = 9f;

        public float TimeLimit { get; private set; } = 30f;
        public float Remaining { get; private set; } = 30f;
        public bool IsLive { get; private set; }
        /// <summary>0 = erste Bombe. Steigt mit jeder Lieferung und färbt die Bombe um.</summary>
        public int Tier { get; private set; }

        public float Progress => TimeLimit <= 0f ? 1f : 1f - Mathf.Clamp01(Remaining / TimeLimit);

        /// <summary>Haelt den Countdown an. Nur fuer Messungen (Benchmark), sonst nie setzen.</summary>
        public static bool DebugFreeze;

        /// <summary>Feuert, wenn die Zeit abgelaufen ist.</summary>
        public event System.Action<Bomb> Detonated;

        private Material _material;
        private Color _baseColor;
        private Vector3 _visualBasePosition;
        private float _flickerSeed;

        private void Awake()
        {
            if (_visual != null) _visualBasePosition = _visual.localPosition;

            if (_bodyRenderer != null)
            {
                // .material legt zur Laufzeit eine eigene Kopie an, damit das Blinken
                // nur diese Bombe betrifft und nicht das geteilte Asset.
                _material = _bodyRenderer.material;
                _baseColor = _material.GetColor("_BaseColor");
            }

            _flickerSeed = Random.value * 50f;
        }

        /// <summary>Startet eine neue Bombe mit der gegebenen Frist.</summary>
        public void Arm(float seconds, int tier, Color bodyColor)
        {
            TimeLimit = seconds;
            Remaining = seconds;
            Tier = tier;
            IsLive = true;

            _baseColor = bodyColor;
            if (_material != null) _material.SetColor("_BaseColor", bodyColor);

            gameObject.SetActive(true);
            if (_visual != null) _visual.gameObject.SetActive(true);

            UpdateFuse();
        }

        public void Defuse()
        {
            IsLive = false;
            gameObject.SetActive(false);
        }

        private void Update()
        {
            if (!IsLive) return;

            if (!DebugFreeze) Remaining -= Time.deltaTime;
            if (Remaining <= 0f)
            {
                Remaining = 0f;
                IsLive = false;

                // Die Bombe geht in der Explosion auf – sie soll danach nicht
                // unversehrt im herumfliegenden Wagen liegen.
                if (_visual != null) _visual.gameObject.SetActive(false);

                Detonated?.Invoke(this);
                return;
            }

            UpdateBlink();
            UpdateWobble();
            UpdateFuse();
        }

        /// <summary>
        /// Brennt die Schnur ab. remaining ist die noch unverbrannte Laenge in
        /// Abschnitten: beginnt bei n und sinkt auf 0.
        /// </summary>
        private void UpdateFuse()
        {
            if (_fusePoints == null || _fusePoints.Length < 2) return;

            int segments = _fusePoints.Length - 1;
            float remaining = segments * (1f - Progress);

            if (_fuseSegments != null)
            {
                for (int i = 0; i < _fuseSegments.Length; i++)
                {
                    if (_fuseSegments[i] == null) continue;

                    bool alive = i < Mathf.CeilToInt(remaining - 0.001f);
                    if (_fuseSegments[i].gameObject.activeSelf != alive)
                        _fuseSegments[i].gameObject.SetActive(alive);
                }
            }

            // Position des Funkens auf dem Linienzug.
            int lower = Mathf.Clamp(Mathf.FloorToInt(remaining), 0, segments - 1);
            float frac = Mathf.Clamp01(remaining - lower);

            Vector3 position = Vector3.Lerp(
                _fusePoints[lower].position,
                _fusePoints[lower + 1].position,
                frac);

            if (_spark != null) _spark.position = position;

            UpdateSpark();
        }

        private void UpdateSpark()
        {
            float urgency = Progress;

            if (_sparkLight != null)
            {
                // Perlin-Rauschen statt Zufall: ergibt ein weiches Flackern wie bei einer
                // echten Flamme, nicht ein hektisches Blitzen.
                float flicker = 0.65f + 0.35f * Mathf.PerlinNoise(_flickerSeed, Time.time * 18f);
                _sparkLight.intensity = _sparkLightIntensity * flicker * Mathf.Lerp(1f, 2.2f, urgency);
            }

            if (_sparkParticles != null)
            {
                var emission = _sparkParticles.emission;
                emission.rateOverTime = Mathf.Lerp(_sparkRate.x, _sparkRate.y, urgency);
            }

            if (_sparkGlow != null)
            {
                float pulse = 1f + 0.25f * Mathf.Sin(Time.time * Mathf.Lerp(14f, 40f, urgency));
                _sparkGlow.transform.localScale = Vector3.one * (0.05f * pulse);
            }
        }

        private void UpdateBlink()
        {
            if (_material == null) return;

            float rate = Mathf.Lerp(_blinkStartRate, _blinkEndRate, Progress);
            // Sinus von -1..1 auf 0..1 bringen, damit er als Lerp-Faktor taugt.
            float pulse = (Mathf.Sin(Time.time * rate * Mathf.PI * 2f) + 1f) * 0.5f;
            _material.SetColor("_BaseColor", Color.Lerp(_baseColor, _blinkColor, pulse * Mathf.Lerp(0.35f, 1f, Progress)));
        }

        private void UpdateWobble()
        {
            if (_visual == null) return;

            // Je knapper die Zeit, desto nervöser zappelt sie.
            float intensity = Mathf.Lerp(0.4f, 1.6f, Progress);
            float t = Time.time * _wobbleSpeed;

            _visual.localPosition = _visualBasePosition + new Vector3(
                Mathf.Sin(t * 1.3f) * _wobbleAmount * intensity,
                Mathf.Abs(Mathf.Sin(t)) * _wobbleAmount * intensity,
                Mathf.Cos(t * 0.9f) * _wobbleAmount * intensity);

            _visual.localRotation = Quaternion.Euler(
                Mathf.Sin(t * 0.7f) * 8f * intensity,
                Mathf.Cos(t * 0.5f) * 8f * intensity,
                Mathf.Sin(t * 1.1f) * 6f * intensity);
        }
    }
}

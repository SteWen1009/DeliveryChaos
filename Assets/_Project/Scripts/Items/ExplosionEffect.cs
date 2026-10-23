using UnityEngine;

namespace DeliveryChaos.Items
{
    /// <summary>
    /// Die Explosion: Feuerball, Druckwelle, Lichtblitz und kurze Zeitlupe.
    /// Die Objekte werden vom Szenen-Generator einmal angelegt und hier nur
    /// animiert – so sind die Materialien/Shader garantiert im Build enthalten,
    /// was bei zur Laufzeit erzeugten Materialien nicht sicher wäre.
    /// </summary>
    public class ExplosionEffect : MonoBehaviour
    {
        [SerializeField] private Transform _fireball;
        [SerializeField] private Transform _shockwave;
        [SerializeField] private Light _flash;

        [Header("Zeiten")]
        [SerializeField] private float _duration = 1.8f;
        [SerializeField] private float _fireballRadius = 14f;
        [SerializeField] private float _shockwaveRadius = 34f;
        [SerializeField] private float _flashIntensity = 40f;

        [Header("Zeitlupe")]
        [SerializeField] private float _slowMotionScale = 0.25f;
        [SerializeField] private float _slowMotionSeconds = 0.9f;

        [Header("Wucht")]
        [SerializeField] private float _blastForce = 2600f;
        [SerializeField] private float _blastRadius = 22f;
        [SerializeField] private float _blastUpwards = 2.2f;

        /// <summary>Position und Stärke 0..1 – die Kamera hängt sich hier ein.</summary>
        public static event System.Action<Vector3, float> Triggered;

        private Material _fireballMaterial;
        private Material _shockwaveMaterial;
        private float _elapsed;
        private bool _playing;

        private void Awake()
        {
            if (_fireball != null)
                _fireballMaterial = _fireball.GetComponent<Renderer>().material;
            if (_shockwave != null)
                _shockwaveMaterial = _shockwave.GetComponent<Renderer>().material;

            gameObject.SetActive(false);
        }

        public void Play(Vector3 position)
        {
            transform.position = position;
            gameObject.SetActive(true);

            _elapsed = 0f;
            _playing = true;

            ApplyBlast(position);
            Triggered?.Invoke(position, 1f);

            Time.timeScale = _slowMotionScale;
            // fixedDeltaTime mitskalieren, sonst wird die Physik in Zeitlupe ruckelig.
            Time.fixedDeltaTime = 0.02f * Time.timeScale;
        }

        private void ApplyBlast(Vector3 origin)
        {
            foreach (var hit in Physics.OverlapSphere(origin, _blastRadius))
            {
                var body = hit.attachedRigidbody;
                if (body == null) continue;
                body.AddExplosionForce(_blastForce, origin, _blastRadius, _blastUpwards);
            }
        }

        private void Update()
        {
            if (!_playing) return;

            // unscaledDeltaTime, damit die Explosion trotz Zeitlupe normal schnell abläuft.
            _elapsed += Time.unscaledDeltaTime;
            float t = Mathf.Clamp01(_elapsed / _duration);

            AnimateFireball(t);
            AnimateShockwave(t);
            AnimateFlash(t);

            if (_elapsed >= _slowMotionSeconds && !Mathf.Approximately(Time.timeScale, 1f))
                RestoreTimeScale();

            if (t >= 1f)
            {
                _playing = false;
                gameObject.SetActive(false);
            }
        }

        private void AnimateFireball(float t)
        {
            if (_fireball == null) return;

            // Schnell aufreißen, dann auslaufen: 1-(1-t)^3 ist eine Ease-Out-Kurve.
            float ease = 1f - Mathf.Pow(1f - t, 3f);
            _fireball.localScale = Vector3.one * (ease * _fireballRadius);

            if (_fireballMaterial != null)
                SetAlpha(_fireballMaterial, Mathf.Clamp01(1f - t * 1.4f));
        }

        private void AnimateShockwave(float t)
        {
            if (_shockwave == null) return;

            float ease = 1f - Mathf.Pow(1f - t, 2f);
            float radius = ease * _shockwaveRadius;
            _shockwave.localScale = new Vector3(radius, 0.6f, radius);

            if (_shockwaveMaterial != null)
                SetAlpha(_shockwaveMaterial, Mathf.Clamp01(1f - t) * 0.7f);
        }

        private void AnimateFlash(float t)
        {
            if (_flash == null) return;
            // Kurzer harter Blitz, der deutlich schneller ausklingt als der Feuerball.
            _flash.intensity = Mathf.Lerp(_flashIntensity, 0f, Mathf.Clamp01(t * 3f));
        }

        private static void SetAlpha(Material material, float alpha)
        {
            Color c = material.GetColor("_BaseColor");
            c.a = alpha;
            material.SetColor("_BaseColor", c);
        }

        private void RestoreTimeScale()
        {
            Time.timeScale = 1f;
            Time.fixedDeltaTime = 0.02f;
        }

        private void OnDisable()
        {
            if (!Mathf.Approximately(Time.timeScale, 1f))
                RestoreTimeScale();
        }
    }
}

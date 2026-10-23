using DeliveryChaos.Core;
using DeliveryChaos.Items;
using UnityEngine;

namespace DeliveryChaos.Cart
{
    /// <summary>
    /// Die Spielfigur, die den Wagen schiebt. Sie hängt fest am Wagen; hier wird nur
    /// die Animation gesteuert: Beine laufen passend zum Tempo, die Arme halten den
    /// Griff (eigener Animator-Layer mit Avatar-Maske), bei der Explosion fällt sie um.
    /// </summary>
    public class CartPlayer : MonoBehaviour
    {
        [SerializeField] private CartController _cart;
        [SerializeField] private Animator _animator;
        [Tooltip("Meshes des Kopfes. Im Ego-Modus werden sie fuer die Kamera unsichtbar, werfen aber weiter Schatten. Ueber die Meshes statt ueber den Knochen, weil ein auf 0 skalierter Knochen alles darunter (Arme!) mit verschwinden laesst.")]
        [SerializeField] private Renderer[] _headRenderers;

        [Header("Laufanimation")]
        [Tooltip("Ab diesem Tempo laeuft die Figur mit der normalen Sprint-Geschwindigkeit.")]
        [SerializeField] private float _naturalSprintSpeed = 7f;
        [Tooltip("So schnell darf die Animation maximal abgespielt werden – die Figur muss einem 75-km/h-Wagen ja irgendwie hinterherkommen.")]
        [SerializeField] private float _maxAnimationSpeed = 2.4f;
        [SerializeField] private float _speedSmoothing = 0.12f;

        private static readonly int SpeedHash = Animator.StringToHash("Speed");
        private static readonly int DieHash = Animator.StringToHash("Die");
        private const int ArmsLayer = 1;

        private bool _firstPerson = true;
        private bool _dead;

        private void Start()
        {
            ApplyHeadVisibility();
        }

        private void OnEnable()
        {
            ExplosionEffect.Triggered += HandleExplosion;
            GameManager.Restarted += HandleRestart;
        }

        private void OnDisable()
        {
            ExplosionEffect.Triggered -= HandleExplosion;
            GameManager.Restarted -= HandleRestart;
        }

        /// <summary>Wird von der Kamera aufgerufen, wenn die Ansicht wechselt.</summary>
        public void SetFirstPerson(bool firstPerson)
        {
            _firstPerson = firstPerson;
            ApplyHeadVisibility();
        }

        private void Update()
        {
            if (_animator == null || _cart == null || _dead) return;

            float speed = Mathf.Abs(_cart.ForwardSpeed);

            // Damped-Overload glaettet den Uebergang zwischen Stehen, Gehen und Rennen.
            _animator.SetFloat(SpeedHash, speed, _speedSmoothing, Time.deltaTime);

            // Beim Stehen normal abspielen, mit steigendem Tempo schneller laufen.
            float t = Mathf.InverseLerp(_naturalSprintSpeed, _cart.MaxSpeed, speed);
            _animator.speed = speed < 0.3f ? 1f : Mathf.Lerp(1f, _maxAnimationSpeed, t);
        }

        private void ApplyHeadVisibility()
        {
            if (_headRenderers == null) return;

            // ShadowsOnly: Kopf unsichtbar, Schatten bleibt. Sonst waere im Ego-Modus ein
            // koepfloser Schatten zu sehen.
            var mode = _firstPerson
                ? UnityEngine.Rendering.ShadowCastingMode.ShadowsOnly
                : UnityEngine.Rendering.ShadowCastingMode.On;

            foreach (var head in _headRenderers)
            {
                if (head != null && head.shadowCastingMode != mode)
                    head.shadowCastingMode = mode;
            }
        }

        private void HandleExplosion(Vector3 position, float strength)
        {
            if (_animator == null || _dead) return;

            _dead = true;
            _animator.speed = 1f;
            // Die Arme loesen sich vom Griff, sonst steht die Figur im Tod mit
            // ausgestreckten Haenden da.
            _animator.SetLayerWeight(ArmsLayer, 0f);
            _animator.SetTrigger(DieHash);
        }

        private void HandleRestart()
        {
            if (_animator == null) return;

            _dead = false;
            _animator.ResetTrigger(DieHash);
            _animator.SetLayerWeight(ArmsLayer, 1f);
            _animator.speed = 1f;
            _animator.Play("Locomotion", 0, 0f);
        }
    }
}

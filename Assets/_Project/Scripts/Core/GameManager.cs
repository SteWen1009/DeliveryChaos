using DeliveryChaos.Cart;
using DeliveryChaos.Delivery;
using DeliveryChaos.Items;
using UnityEngine;

namespace DeliveryChaos.Core
{
    public enum GameState { Running, Exploding, GameOver }

    /// <summary>
    /// Spielablauf: Bombe scharf machen, Ziel auswählen, Lieferung verbuchen,
    /// bei Zeitablauf explodieren lassen. Hält bewusst nur den Ablauf – Optik,
    /// HUD und Physik liegen woanders.
    /// </summary>
    public class GameManager : MonoBehaviour
    {
        public static GameManager Instance { get; private set; }

        /// <summary>Wird nach einem Neustart gefeuert – Spielfigur und Effekte setzen sich zurueck.</summary>
        public static event System.Action Restarted;

        /// <summary>Wird gefeuert, wenn eine Lieferung geschafft ist - fuer Ton und Effekte.</summary>
        public static event System.Action DeliveryCompleted;

        [Header("Referenzen")]
        [SerializeField] private Bomb _bomb;
        [SerializeField] private ExplosionEffect _explosion;
        [SerializeField] private Rigidbody _cart;
        [SerializeField] private CartController _cartController;

        [Header("Schwierigkeit")]
        [Tooltip("Frist für die erste Lieferung in Sekunden.")]
        [SerializeField] private float _startSeconds = 75f;
        [Tooltip("Wieviel Zeit jede weitere Bombe weniger hat.")]
        [SerializeField] private float _secondsLostPerDelivery = 3f;
        [Tooltip("Untergrenze – darunter wird es unfair.")]
        [SerializeField] private float _minimumSeconds = 25f;

        [Header("Zielauswahl")]
        [Tooltip("Das neue Ziel muss mindestens so weit weg sein.")]
        [SerializeField] private float _minimumTargetDistance = 55f;

        [Header("Sicherheitsnetz")]
        [Tooltip("Faellt der Wagen unter diese Hoehe, wird er am Startpunkt neu abgesetzt.")]
        [SerializeField] private float _fallLimitY = -8f;

        [Header("Bombenfarben")]
        [SerializeField] private Color _calmColor = new Color(0.16f, 0.18f, 0.22f);
        [SerializeField] private Color _hotColor = new Color(0.65f, 0.12f, 0.06f);
        [Tooltip("Ab dieser Lieferung ist die Bombe komplett 'heiß' eingefärbt.")]
        [SerializeField] private int _colorRampDeliveries = 8;

        public GameState State { get; private set; } = GameState.Running;
        public int Score { get; private set; }
        public Bomb ActiveBomb => _bomb;
        public DeliveryPoint ActiveTarget { get; private set; }

        private Vector3 _cartSpawnPosition;
        private Quaternion _cartSpawnRotation;

        private void Awake()
        {
            Instance = this;

            if (_cart != null)
            {
                _cartSpawnPosition = _cart.position;
                _cartSpawnRotation = _cart.rotation;
            }
        }

        private void OnEnable()
        {
            DeliveryPoint.Reached += HandleDeliveryReached;
            if (_bomb != null) _bomb.Detonated += HandleBombDetonated;
            if (_cartController != null) _cartController.RestartRequested += Restart;
        }

        private void OnDisable()
        {
            DeliveryPoint.Reached -= HandleDeliveryReached;
            if (_bomb != null) _bomb.Detonated -= HandleBombDetonated;
            if (_cartController != null) _cartController.RestartRequested -= Restart;
        }

        private void Start()
        {
            BeginRun();
        }

        private void Update()
        {
            // Sollte der Wagen doch einmal durch die Welt fallen, holen wir ihn zurueck,
            // statt ihn endlos stuerzen zu lassen. Punktestand und Bombe bleiben erhalten.
            if (_cart != null && _cart.position.y < _fallLimitY)
                RespawnCart();
        }

        private void RespawnCart()
        {
            if (_cart == null) return;

            _cart.linearVelocity = Vector3.zero;
            _cart.angularVelocity = Vector3.zero;
            _cart.position = _cartSpawnPosition;
            _cart.rotation = _cartSpawnRotation;
        }

        private void BeginRun()
        {
            State = GameState.Running;
            Score = 0;
            ArmNextBomb();
        }

        private void ArmNextBomb()
        {
            float seconds = Mathf.Max(_minimumSeconds, _startSeconds - _secondsLostPerDelivery * Score);

            float ramp = _colorRampDeliveries <= 0 ? 1f : Mathf.Clamp01((float)Score / _colorRampDeliveries);
            Color bodyColor = Color.Lerp(_calmColor, _hotColor, ramp);

            if (_bomb != null) _bomb.Arm(seconds, Score, bodyColor);

            ChooseTarget();
        }

        private void ChooseTarget()
        {
            var points = DeliveryPoint.All;
            if (points.Count == 0) return;

            foreach (var point in points) point.SetActive(false);

            Vector3 from = _cart != null ? _cart.position : Vector3.zero;

            // Erst versuchen, ein weit genug entferntes Ziel zu finden, damit die
            // Lieferung nicht direkt vor der Nase liegt. Notfalls irgendeins nehmen.
            DeliveryPoint best = null;
            int candidates = 0;
            foreach (var point in points)
            {
                if (point == ActiveTarget) continue;
                if (Vector3.Distance(from, point.transform.position) < _minimumTargetDistance) continue;

                candidates++;
                if (Random.Range(0, candidates) == 0) best = point;
            }

            if (best == null)
            {
                foreach (var point in points)
                {
                    if (point == ActiveTarget) continue;
                    best = point;
                    break;
                }
            }

            ActiveTarget = best != null ? best : points[0];
            ActiveTarget.SetActive(true);
        }

        private void HandleDeliveryReached(DeliveryPoint point)
        {
            if (State != GameState.Running) return;
            if (point != ActiveTarget) return;

            Score++;
            DeliveryCompleted?.Invoke();
            ArmNextBomb();
        }

        private void HandleBombDetonated(Bomb bomb)
        {
            if (State != GameState.Running) return;

            State = GameState.Exploding;

            Vector3 origin = _cart != null ? _cart.position : transform.position;
            if (_explosion != null) _explosion.Play(origin);

            if (ActiveTarget != null) ActiveTarget.SetActive(false);

            Invoke(nameof(ShowGameOver), 2.2f);
        }

        private void ShowGameOver()
        {
            State = GameState.GameOver;
        }

        /// <summary>
        /// Weicher Neustart: Wagen zurücksetzen statt die Szene neu zu laden.
        /// Spart die Abhängigkeit von den Build Settings und ist sofort da.
        /// </summary>
        public void Restart()
        {
            CancelInvoke(nameof(ShowGameOver));

            Time.timeScale = 1f;
            Time.fixedDeltaTime = 0.02f;

            RespawnCart();
            Restarted?.Invoke();

            ActiveTarget = null;
            BeginRun();
        }
    }
}

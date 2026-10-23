using DeliveryChaos.Items;
using UnityEngine;

namespace DeliveryChaos.Cart
{
    public enum CameraView { FirstPerson, ThirdPerson }

    /// <summary>
    /// Kamera des Spielers mit zwei Ansichten, umschaltbar mit C:
    ///  - Ego: sitzt am Kopf der Figur hinter dem Griff. Headbob, Kurvenneigung und
    ///    Rappeln bei hohem Tempo.
    ///  - Third Person: schwebt hinter und über dem Wagen und folgt weich, damit man
    ///    die Figur beim Schieben sieht.
    /// Liest nur vom CartController – die Kamera beeinflusst die Physik nicht.
    /// </summary>
    public class CartCameraRig : MonoBehaviour
    {
        [SerializeField] private CartController _cart;
        [SerializeField] private CartPlayer _player;
        [SerializeField] private Camera _camera;
        [SerializeField] private CameraView _startView = CameraView.FirstPerson;

        [Header("Sichtfeld")]
        [SerializeField] private float _firstPersonFov = 76f;
        [SerializeField] private float _thirdPersonFov = 66f;
        [Tooltip("Zusaetzliches Sichtfeld bei Hoechstgeschwindigkeit – gibt ein Gefuehl von Tempo.")]
        [SerializeField] private float _speedFovBoost = 9f;

        [Header("Blickneigung (Ego)")]
        [Tooltip("Neigung nach unten im Stand und bei langsamer Fahrt (Grad). Hoch genug, dass Arme und Wagen im Bild sind.")]
        [SerializeField] private float _firstPersonPitchSlow = 36f;
        [Tooltip("Neigung bei hoher Geschwindigkeit (Grad). Flacher, damit man die Strasse voraus sieht.")]
        [SerializeField] private float _firstPersonPitchFast = 21f;
        [Tooltip("Ab diesem Tempo-Anteil (0..1) ist die flache Neigung erreicht.")]
        [Range(0.05f, 1f)]
        [SerializeField] private float _firstPersonPitchSpeedRange = 0.55f;
        [Tooltip("Wie weich die Neigung dem Tempo folgt.")]
        [SerializeField] private float _firstPersonPitchSmoothing = 3f;

        private float _currentPitch = 36f;

        [Header("Headbob (Ego)")]
        [Tooltip("Wie weit die Kamera beim Fahren auf/ab wippt (Meter).")]
        [SerializeField] private float _bobAmplitude = 0.035f;
        [Tooltip("Wipp-Frequenz bei voller Geschwindigkeit.")]
        [SerializeField] private float _bobFrequency = 8f;

        [Header("Rappeln / Shake")]
        [Tooltip("Stärke des Zitterns bei voller Geschwindigkeit (Grad).")]
        [SerializeField] private float _shakeStrength = 1.2f;
        [Tooltip("Wie hektisch das Zittern ist.")]
        [SerializeField] private float _shakeSpeed = 22f;
        [Tooltip("Erst ab diesem Tempo-Anteil (0..1) fängt das Rappeln an.")]
        [Range(0f, 1f)]
        [SerializeField] private float _shakeThreshold = 0.35f;

        [Header("Kurven-Lehnen")]
        [Tooltip("Wie stark sich die Kamera beim Driften zur Seite neigt (Grad pro m/s).")]
        [SerializeField] private float _leanPerLateralSpeed = 1.6f;
        [Tooltip("Maximaler Neigungswinkel (Grad).")]
        [SerializeField] private float _maxLean = 12f;
        [Tooltip("Wie weich das Lehnen nachzieht.")]
        [SerializeField] private float _leanSmoothing = 6f;

        [Header("Third Person")]
        [Tooltip("Abstand hinter dem Wagen in Metern.")]
        [SerializeField] private float _thirdPersonDistance = 5.2f;
        [Tooltip("Dreht die Kamera um den Wagen (Grad, negativ = nach rechts). So steht die Figur neben dem Wagen im Bild statt davor und verdeckt ihn.")]
        [SerializeField] private float _thirdPersonYawOffset = 0f;
        [Tooltip("Seitlicher Versatz (Over-the-Shoulder). Positiv = rechts.")]
        [SerializeField] private float _thirdPersonShoulder = 0f;
        [Tooltip("Hoehe der Kamera ueber dem Drehpunkt (Wagenmitte plus Schulterhoehe).")]
        [SerializeField] private float _thirdPersonHeight = 4.2f;
        [Tooltip("Wie weit vor dem Wagen der Blick zielt.")]
        [SerializeField] private float _thirdPersonLookAhead = 1.2f;
        [Tooltip("Positions-Nachzug in Sekunden. Klein = straff, gross = traege und weich.")]
        [SerializeField] private float _thirdPersonSmoothTime = 0.11f;
        [Tooltip("Wie schnell sich die Blickrichtung ausrichtet.")]
        [SerializeField] private float _thirdPersonTurnRate = 8f;
        [Tooltip("Mindestabstand zu Waenden, damit die Kamera nicht hineinschneidet.")]
        [SerializeField] private float _thirdPersonWallPadding = 0.3f;
        [SerializeField] private LayerMask _thirdPersonObstacles = ~0;

        [Header("Umsehen (Maustaste halten)")]
        [Tooltip("Grad pro Pixel Mausbewegung.")]
        [SerializeField] private float _lookSensitivity = 0.16f;
        [Tooltip("Wie weit man nach links/rechts schauen kann.")]
        [SerializeField] private float _maxLookYaw = 120f;
        [Tooltip("Wie weit man nach oben/unten schauen kann.")]
        [SerializeField] private float _maxLookPitch = 55f;
        [Tooltip("Wie schnell die Kamera nach dem Loslassen zurueckschwenkt.")]
        [SerializeField] private float _lookReturnSpeed = 8f;
        [SerializeField] private bool _invertLookY;

        [Header("Explosions-Kick")]
        [Tooltip("Zusaetzliche Shake-Staerke direkt nach einer Explosion (Grad).")]
        [SerializeField] private float _traumaShakeStrength = 11f;
        [Tooltip("Wie schnell der Explosions-Shake abklingt (pro Sekunde).")]
        [SerializeField] private float _traumaDecay = 1.1f;
        [Tooltip("Ab dieser Entfernung zur Explosion wackelt gar nichts mehr.")]
        [SerializeField] private float _traumaRadius = 30f;

        public CameraView View { get; private set; }

        /// <summary>Erzwingt einen Blickwinkel (x = links/rechts, y = oben/unten in Grad). Nur fuer die Bildertour.</summary>
        public Vector2? DebugLook { get; set; }

        private float _lookYaw;
        private float _lookPitch;
        private float _trauma;

        private Vector3 _basePosition;
        private Quaternion _baseRotation;
        private float _bobTimer;
        private float _currentLean;
        // Zufälliger Offset, damit die Perlin-Achsen nicht synchron zittern.
        private float _noiseSeedX;
        private float _noiseSeedY;

        // Third-Person-Zustand in Weltkoordinaten.
        private Vector3 _thirdPersonPosition;
        private Vector3 _thirdPersonVelocity;
        private Quaternion _thirdPersonRotation = Quaternion.identity;

        private void Awake()
        {
            // Ausgangs-Transform merken; alle Ego-Effekte sind Offsets darauf.
            _basePosition = transform.localPosition;
            _baseRotation = transform.localRotation;

            _noiseSeedX = Random.value * 100f;
            _noiseSeedY = Random.value * 100f;

            if (_cart == null) _cart = GetComponentInParent<CartController>();
            if (_camera == null) _camera = GetComponent<Camera>();
            if (_player == null) _player = GetComponentInParent<CartController>()?.GetComponentInChildren<CartPlayer>();
        }

        private void Start()
        {
            SetView(_startView, instant: true);
        }

        private void OnEnable()
        {
            ExplosionEffect.Triggered += HandleExplosion;
            if (_cart != null) _cart.CameraToggleRequested += ToggleView;
        }

        // Immer abmelden: ein statisches Event haelt sonst eine Referenz auf ein
        // zerstoertes Objekt und wirft beim naechsten Feuern eine Exception.
        private void OnDisable()
        {
            ExplosionEffect.Triggered -= HandleExplosion;
            if (_cart != null) _cart.CameraToggleRequested -= ToggleView;
        }

        public void ToggleView()
        {
            SetView(View == CameraView.FirstPerson ? CameraView.ThirdPerson : CameraView.FirstPerson, false);
        }

        private void SetView(CameraView view, bool instant)
        {
            View = view;

            if (_player != null) _player.SetFirstPerson(view == CameraView.FirstPerson);

            if (view == CameraView.ThirdPerson)
            {
                // Von der aktuellen Kameraposition losfliegen statt zu springen.
                _thirdPersonPosition = transform.position;
                _thirdPersonRotation = transform.rotation;
                _thirdPersonVelocity = Vector3.zero;
            }

            _lookYaw = 0f;
            _lookPitch = 0f;
        }

        private void HandleExplosion(Vector3 position, float strength)
        {
            float distance = Vector3.Distance(transform.position, position);
            float falloff = Mathf.Clamp01(1f - distance / _traumaRadius);
            _trauma = Mathf.Clamp01(_trauma + strength * falloff);
        }

        // LateUpdate, damit die Kamera erst nachzieht, nachdem die Physik den Wagen bewegt hat.
        private void LateUpdate()
        {
            if (_cart == null) return;

            // unscaledDeltaTime, damit der Kick auch waehrend der Zeitlupe abklingt.
            _trauma = Mathf.Max(0f, _trauma - _traumaDecay * Time.unscaledDeltaTime);

            UpdateFreeLook();
            UpdateFieldOfView();

            if (View == CameraView.FirstPerson) UpdateFirstPerson();
            else UpdateThirdPerson();
        }

        private void UpdateFieldOfView()
        {
            if (_camera == null) return;

            float target = (View == CameraView.FirstPerson ? _firstPersonFov : _thirdPersonFov)
                         + _speedFovBoost * _cart.NormalizedSpeed;

            _camera.fieldOfView = Mathf.Lerp(_camera.fieldOfView, target, 1f - Mathf.Exp(-6f * Time.unscaledDeltaTime));
        }

        // --- Ego ---

        private void UpdateFirstPerson()
        {
            float speed01 = _cart.NormalizedSpeed;

            // Im Stand auf Wagen und Arme schauen, mit Tempo den Blick heben.
            float target = Mathf.Lerp(_firstPersonPitchSlow, _firstPersonPitchFast,
                Mathf.Clamp01(speed01 / _firstPersonPitchSpeedRange));
            _currentPitch = Mathf.Lerp(_currentPitch, target,
                1f - Mathf.Exp(-_firstPersonPitchSmoothing * Time.deltaTime));

            transform.localPosition = _basePosition + CalculateBob(speed01);
            // Reihenfolge: erst die Blickrichtung, dann Rappeln und Kurvenneigung
            // obendrauf - sonst wuerde der Shake den Blickwinkel verdrehen.
            transform.localRotation = _baseRotation
                                    * Quaternion.Euler(_currentPitch + _lookPitch, _lookYaw, 0f)
                                    * CalculateShake(speed01)
                                    * CalculateLean();
        }

        // --- Third Person ---

        private void UpdateThirdPerson()
        {
            Transform cart = _cart.transform;

            // Nur die Fahrtrichtung (Gierwinkel) uebernehmen: Nicken und Rollen des
            // Wagens auf Huegeln und Bordsteinen wuerden die Kamera sonst schuetteln.
            Quaternion heading = Quaternion.Euler(0f, cart.eulerAngles.y, 0f);
            Quaternion orbit = heading * Quaternion.Euler(_lookPitch * 0.5f, _lookYaw + _thirdPersonYawOffset, 0f);

            Vector3 pivot = cart.position + Vector3.up * 0.55f;
            Vector3 desired = pivot + orbit * new Vector3(_thirdPersonShoulder, _thirdPersonHeight, -_thirdPersonDistance);

            desired = AvoidWalls(pivot, desired);

            _thirdPersonPosition = Vector3.SmoothDamp(_thirdPersonPosition, desired,
                ref _thirdPersonVelocity, _thirdPersonSmoothTime);

            Vector3 lookTarget = pivot + heading * new Vector3(_thirdPersonShoulder * 0.3f, 0.05f, _thirdPersonLookAhead);
            Quaternion wanted = Quaternion.LookRotation(lookTarget - _thirdPersonPosition, Vector3.up);

            _thirdPersonRotation = Quaternion.Slerp(_thirdPersonRotation, wanted,
                1f - Mathf.Exp(-_thirdPersonTurnRate * Time.deltaTime));

            float speed01 = _cart.NormalizedSpeed;

            transform.SetPositionAndRotation(
                _thirdPersonPosition,
                _thirdPersonRotation * CalculateShake(speed01 * 0.5f) * CalculateLean(0.35f));
        }

        /// <summary>
        /// Zieht die Kamera vor Hindernissen heran. Ohne das stuende sie in engen
        /// Gassen mitten in einem Haus und man saehe nur noch die Innenseite der Waende.
        /// </summary>
        private Vector3 AvoidWalls(Vector3 from, Vector3 to)
        {
            Vector3 direction = to - from;
            float distance = direction.magnitude;
            if (distance < 0.01f) return to;

            direction /= distance;

            if (Physics.SphereCast(from, 0.22f, direction, out RaycastHit hit, distance,
                    _thirdPersonObstacles, QueryTriggerInteraction.Ignore))
            {
                float safe = Mathf.Max(0.6f, hit.distance - _thirdPersonWallPadding);
                return from + direction * safe;
            }

            return to;
        }

        // --- gemeinsame Effekte ---

        /// <summary>
        /// Solange eine Maustaste gehalten wird, sammelt sich der Blickwinkel auf.
        /// Beim Loslassen schwenkt die Kamera weich in die Fahrtrichtung zurueck.
        /// </summary>
        private void UpdateFreeLook()
        {
            if (DebugLook.HasValue)
            {
                _lookYaw = DebugLook.Value.x;
                _lookPitch = DebugLook.Value.y;
                return;
            }

            if (_cart.IsFreeLooking)
            {
                Vector2 look = _cart.LookInput * _lookSensitivity;

                _lookYaw = Mathf.Clamp(_lookYaw + look.x, -_maxLookYaw, _maxLookYaw);
                // Maus nach oben bedeutet positives Y, Blick nach oben ist aber ein
                // negativer Pitch - deshalb das Minus.
                float pitchDelta = _invertLookY ? look.y : -look.y;
                _lookPitch = Mathf.Clamp(_lookPitch + pitchDelta, -_maxLookPitch, _maxLookPitch);
                return;
            }

            if (Mathf.Abs(_lookYaw) < 0.01f && Mathf.Abs(_lookPitch) < 0.01f)
            {
                _lookYaw = 0f;
                _lookPitch = 0f;
                return;
            }

            float t = 1f - Mathf.Exp(-_lookReturnSpeed * Time.deltaTime);
            _lookYaw = Mathf.Lerp(_lookYaw, 0f, t);
            _lookPitch = Mathf.Lerp(_lookPitch, 0f, t);
        }

        private Vector3 CalculateBob(float speed01)
        {
            _bobTimer += Time.deltaTime * _bobFrequency * speed01;
            float vertical = Mathf.Sin(_bobTimer) * _bobAmplitude * speed01;
            // Horizontal mit halber Frequenz → ergibt die typische Acht-Bewegung.
            float horizontal = Mathf.Cos(_bobTimer * 0.5f) * _bobAmplitude * 0.5f * speed01;
            return new Vector3(horizontal, vertical, 0f);
        }

        private Quaternion CalculateShake(float speed01)
        {
            // Über der Schwelle linear hochskalieren, damit das Rappeln nicht schlagartig einsetzt.
            float speedIntensity = speed01 < _shakeThreshold
                ? 0f
                : (speed01 - _shakeThreshold) / (1f - _shakeThreshold);

            // Trauma quadriert: der Kick faellt erst sanft, dann schnell ab.
            float amount = speedIntensity * _shakeStrength + _trauma * _trauma * _traumaShakeStrength;
            if (amount <= 0.001f) return Quaternion.identity;

            float t = Time.time * _shakeSpeed;

            // PerlinNoise liefert 0..1 – auf -1..1 umrechnen für ein Zittern um die Mitte.
            float pitch = (Mathf.PerlinNoise(_noiseSeedX, t) - 0.5f) * 2f;
            float yaw = (Mathf.PerlinNoise(_noiseSeedY, t) - 0.5f) * 2f;
            float roll = (Mathf.PerlinNoise(_noiseSeedX + _noiseSeedY, t) - 0.5f) * 2f;

            return Quaternion.Euler(pitch * amount, yaw * amount, roll * amount * 0.5f);
        }

        private Quaternion CalculateLean(float strength = 1f)
        {
            float targetLean = Mathf.Clamp(
                -_cart.LateralVelocity * _leanPerLateralSpeed,
                -_maxLean, _maxLean) * strength;

            _currentLean = Mathf.Lerp(_currentLean, targetLean, _leanSmoothing * Time.deltaTime);
            return Quaternion.Euler(0f, 0f, _currentLean);
        }
    }
}

using UnityEngine;
using UnityEngine.InputSystem;
using UnityEngine.InputSystem.Utilities;

namespace DeliveryChaos.Cart
{
    /// <summary>
    /// Physikbasierter Einkaufswagen mit Raycast-Federung.
    ///
    /// Das Chassis liegt NICHT auf dem Boden auf, sondern schwebt auf vier
    /// Federbeinen, die per Raycast den Untergrund abtasten. Das ist der übliche
    /// Aufbau für Arcade-Fahrzeuge und löst gleich mehrere Probleme: eine auf dem
    /// Boden schleifende Box verhakt sich an jeder Bordsteinkante und an jeder Naht
    /// zwischen zwei Mesh-Flächen, und bei mehreren übereinanderliegenden Collidern
    /// drückt die Kollisionsauflösung sie sogar durch den Boden.
    ///
    /// Antrieb, Seitenführung und Lenkung greifen an den Radaufstandspunkten an.
    /// Dadurch entsteht die Drehung wie bei einem echten Fahrzeug von selbst,
    /// statt über ein künstliches Drehmoment.
    /// </summary>
    [RequireComponent(typeof(Rigidbody))]
    public class CartController : MonoBehaviour
    {
        [Header("Input")]
        [SerializeField] private InputActionAsset _inputAsset;

        [Header("Radstand")]
        [Tooltip("Abstand der Räder quer zur Fahrtrichtung.")]
        [SerializeField] private float _trackWidth = 0.58f;
        [Tooltip("Abstand der Räder in Fahrtrichtung.")]
        [SerializeField] private float _wheelBase = 0.86f;
        [Tooltip("Höhe der Federbein-Aufhängung relativ zum Wagen-Ursprung.")]
        [SerializeField] private float _wheelAnchorHeight = -0.05f;

        [Header("Federung")]
        [Tooltip("Ruhelänge des Federbeins – so weit steht der Wagen über dem Boden.")]
        [SerializeField] private float _suspensionRestLength = 0.45f;
        [Tooltip("Zusätzlicher Tastweg, bevor das Rad als 'in der Luft' gilt.")]
        [SerializeField] private float _suspensionExtraTravel = 0.25f;
        [Tooltip("Federhärte in Newton bei voller Einfederung.")]
        [SerializeField] private float _springStrength = 340f;
        [Tooltip("Dämpfung – zu wenig und der Wagen schaukelt sich auf. Bei Federhärte 340 und 25 kg Masse liegt das Dämpfungsverhältnis bei 90 etwa bei 0,66 (ca. 6 % Überschwingen); bei 55 waren es 0,4 (ca. 25 %).")]
        [SerializeField] private float _damper = 90f;

        [Header("Antrieb")]
        [Tooltip("Schubkraft in Newton. Bei 25 kg Masse: 240 N = ca. 10 m/s² am Start, 0 auf 70 km/h dauert rund 3-4 s. (Vorher 1150 N = 46 m/s², also 0 auf 70 in 0,45 s.)")]
        [SerializeField] private float _driveForce = 240f;
        [Tooltip("Kraft beim Rückwärtsfahren (Wagen steht oder rollt rückwärts).")]
        [SerializeField] private float _reverseForce = 110f;
        [Tooltip("Bremskraft, wenn man bei Vorwärtsfahrt die Rückwärts-Taste drückt.")]
        [SerializeField] private float _brakeForce = 420f;
        [Tooltip("Höchstgeschwindigkeit rückwärts in m/s (5,5 m/s = 20 km/h).")]
        [SerializeField] private float _maxReverseSpeed = 5.5f;
        [SerializeField] private float _maxSpeed = 21f;
        [Tooltip("Wie schnell der Gas-Input nachzieht. Klein = träges, schwammiges Anfahren.")]
        [SerializeField] private float _throttleResponse = 3.5f;
        [Tooltip("Rollwiderstand – bremst den rollenden Wagen ab.")]
        [SerializeField] private float _rollingResistance = 9f;
        [Tooltip("Zusaetzliche Bremskraft im Leerlauf bei Schrittgeschwindigkeit – haelt den Wagen am Hang.")]
        [SerializeField] private float _parkingBrake = 70f;

        [Header("Lenkung")]
        [Tooltip("Maximaler Einschlag der Vorderräder in Grad.")]
        [SerializeField] private float _maxSteerAngle = 26f;
        [Tooltip("Wie schnell der Lenk-Input nachzieht.")]
        [SerializeField] private float _steerResponse = 5f;
        [Tooltip("Bei welchem Tempo der Einschlag auf die Hälfte reduziert wird – verhindert Übersteuern bei Vollgas.")]
        [SerializeField] private float _steerSpeedFalloff = 16f;
        [Tooltip("Einschlag der Vorderräder im Stand, in Grad. Mit dem Tempo geht er auf den normalen Wert zurück.")]
        [SerializeField] private float _standSteerAngle = 45f;
        [Tooltip("Bis zu diesem Tempo (m/s) wird vom Stand-Einschlag auf den normalen Einschlag übergeblendet.")]
        [SerializeField] private float _standSteerRange = 4f;
        [Tooltip("Mindest-Einschlag beim Rückwärtsfahren, in Grad. Rückwärts ist man langsam und braucht engere Kurven.")]
        [SerializeField] private float _reverseSteerAngle = 35f;

        [Header("Rangieren")]
        [Tooltip("Zusaetzliches Drehmoment im Stand, um aus Ecken herauszukommen.")]
        [SerializeField] private float _pivotTorque = 26f;
        [Tooltip("Bis zu diesem Tempo wirkt die Rangierhilfe voll.")]
        [SerializeField] private float _pivotSpeedRange = 3.5f;

        [Header("Sprung")]
        [Tooltip("Sprunghöhe in Metern.")]
        [SerializeField] private float _jumpHeight = 1.98f;
        [Tooltip("Mindestabstand zwischen zwei Sprüngen in Sekunden.")]
        [SerializeField] private float _jumpCooldown = 0.5f;

        [Header("Gamepad")]
        [Tooltip("Umsehen mit dem rechten Stick in Mauspixeln pro Sekunde bei voller Auslenkung.")]
        [SerializeField] private float _gamepadLookSpeed = 700f;

        [Header("Seitenführung")]
        [Tooltip("Seitlicher Halt pro Rad. Niedrig = mehr Drift.")]
        [SerializeField] private float _lateralGrip = 26f;

        [Header("Kippverhalten")]
        [SerializeField] private float _centerOfMassHeight = -0.25f;
        [Tooltip("Sanftes Aufrichten, damit der Wagen nicht endgültig liegen bleibt. 0 = nie.")]
        [SerializeField] private float _uprightTorque = 6f;
        [SerializeField] private float _uprightThreshold = 40f;

        [Header("Kollision")]
        [Tooltip("Ebenen, die als Fahrbahn zählen. Standard: alles ausser Triggern.")]
        [SerializeField] private LayerMask _groundMask = ~0;

        private Rigidbody _rb;
        private InputAction _moveAction;
        private InputAction _restartAction;
        private InputAction _lookAction;
        private InputAction _freeLookAction;
        private InputAction _cameraToggleAction;
        private InputAction _throttleAction;
        private InputAction _jumpAction;
        private InputActionAsset _runtimeInput;
        private bool _devicesAssigned;
        private Gamepad _pad;
        private bool _jumpQueued;
        private float _lastJumpTime = -10f;
        private float _fallSpeed;

        private float _currentThrottle;
        private float _currentSteer;
        private int _groundedWheels;

        private Vector3[] _wheelAnchors;

        // --- Zustand für Kamera, HUD und andere Systeme ---
        public float ForwardSpeed { get; private set; }
        public float NormalizedSpeed { get; private set; }
        /// <summary>Waagrechte Geschwindigkeit in km/h – fuer den Tacho.</summary>
        public float SpeedKmh { get; private set; }
        /// <summary>Aktueller Einschlag der Vorderraeder in Grad (negativ = links).</summary>
        public float SteerAngle { get; private set; }
        /// <summary>Hoechstgeschwindigkeit in km/h – Skalenende des Tachos.</summary>
        public float MaxSpeedKmh => _maxSpeed * 3.6f;
        /// <summary>Hoechstgeschwindigkeit in m/s.</summary>
        public float MaxSpeed => _maxSpeed;
        public float LateralVelocity { get; private set; }
        public Vector2 MoveInput { get; private set; }
        /// <summary>Ersetzt die Tastatur-Eingabe. Nur fuer den automatischen Benchmark.</summary>
        public Vector2? DebugInputOverride { get; set; }
        /// <summary>Mausbewegung dieses Frames – nur gefüllt, solange umgeschaut wird.</summary>
        public Vector2 LookInput { get; private set; }
        /// <summary>True, solange eine Maustaste zum Umsehen gehalten wird.</summary>
        public bool IsFreeLooking { get; private set; }
        public bool IsGrounded => _groundedWheels > 0;
        public bool InputReady => _moveAction != null && _moveAction.enabled;

        /// <summary>Zaehlt alle Physikschritte. Das HUD vergleicht ihn pro Frame – schwankt die Zahl zwischen 0, 1 und 2, wirkt die Bewegung unruhig.</summary>
        public static int FixedStepCount { get; private set; }

        /// <summary>Wird bei einem Aufprall gefeuert, Parameter ist die Aufprallgeschwindigkeit in m/s - fuer den Ton.</summary>
        public static event System.Action<float> Collided;

        /// <summary>Wird beim Absprung gefeuert - fuer den Ton.</summary>
        public static event System.Action Jumped;

        /// <summary>
        /// Online: Dieser Wagen wird nicht hier gefahren, sondern von den Netzwerkdaten bewegt (NetCartProxy).
        /// Dann laeuft weder Eingabe noch Fahrphysik; die Anzeigewerte kommen aus SetRemoteMotion.
        /// </summary>
        public bool RemoteControlled { get; set; }

        /// <summary>Setzt Tempo, Lenkwinkel und Bodenkontakt eines ferngesteuerten Wagens (fuer Raeder und Figur-Animation).</summary>
        public void SetRemoteMotion(Vector3 velocity, float steerAngle, bool grounded)
        {
            float horizontal = new Vector2(velocity.x, velocity.z).magnitude;
            ForwardSpeed = Vector3.Dot(velocity, transform.forward);
            LateralVelocity = Vector3.Dot(velocity, transform.right);
            NormalizedSpeed = Mathf.Clamp01(horizontal / _maxSpeed);
            SpeedKmh = horizontal * 3.6f;
            SteerAngle = steerAngle;
            _groundedWheels = grounded ? 4 : 0;
        }

        /// <summary>Ein Spiel (Mehrspieler) kann die Eingabe dieses Wagens sperren, z.B. im Countdown.</summary>
        public bool InputBlocked { get; set; }

        /// <summary>Aufprall dieses Wagens (Geschwindigkeit in m/s) - Wand, anderer Wagen oder harte Landung.</summary>
        public event System.Action<float> Impact;

        public event System.Action RestartRequested;
        /// <summary>Wird gefeuert, wenn der Spieler die Kameraansicht wechseln will (C).</summary>
        public event System.Action CameraToggleRequested;

        private void Awake()
        {
            _rb = GetComponent<Rigidbody>();
            _rb.centerOfMass = new Vector3(0f, _centerOfMassHeight, 0f);

            // Optische Kurvenlage: der Wagen legt sich in die Kurve (siehe CartLean).
            if (GetComponent<CartLean>() == null) gameObject.AddComponent<CartLean>();

            BuildWheelAnchors();

            ResolveActions();
        }

        /// <summary>Holt die Actions aus dem Input-Asset (oder aus der eigenen Kopie, falls ConfigureInput benutzt wurde).</summary>
        private void ResolveActions()
        {
            var asset = _runtimeInput != null ? _runtimeInput : _inputAsset;
            if (asset == null) return;

            var map = asset.FindActionMap("Cart", throwIfNotFound: true);
            _moveAction = map.FindAction("Move", throwIfNotFound: true);
            _restartAction = map.FindAction("Restart", throwIfNotFound: true);

            // Ohne throwIfNotFound: ein aelteres Input-Asset ohne diese Actions
            // soll das Fahren nicht komplett lahmlegen.
            _lookAction = map.FindAction("Look", throwIfNotFound: false);
            _freeLookAction = map.FindAction("FreeLook", throwIfNotFound: false);
            _cameraToggleAction = map.FindAction("CameraToggle", throwIfNotFound: false);
            // Gamepad-Trigger: rechter Trigger = Gas, linker = Bremse/Rückwärts.
            _throttleAction = map.FindAction("Throttle", throwIfNotFound: false);
            _jumpAction = map.FindAction("Jump", throwIfNotFound: false);
        }

        /// <summary>
        /// Mehrspieler: Dieser Wagen hoert nur auf bestimmte Geraete und eine Tastengruppe
        /// ("Keyboard", "Arrows" oder "Gamepad" aus CartControls). Jeder Wagen bekommt dafuer
        /// eine eigene Kopie der Actions, damit sich die Spieler nicht gegenseitig beeinflussen.
        /// Darf vor oder nach der Aktivierung des Wagens aufgerufen werden.
        /// </summary>
        public void ConfigureInput(string bindingGroup, Gamepad pad, params InputDevice[] devices)
        {
            if (_inputAsset == null) return;

            bool wasActive = isActiveAndEnabled;
            if (wasActive) DisableActions();

            if (_runtimeInput != null) Destroy(_runtimeInput);
            _runtimeInput = Instantiate(_inputAsset);
            _runtimeInput.devices = new ReadOnlyArray<InputDevice>(devices);
            _runtimeInput.bindingMask = InputBinding.MaskByGroup(bindingGroup);

            _devicesAssigned = true;
            _pad = pad;

            ResolveActions();
            if (wasActive) EnableActions();
        }

        private void OnDestroy()
        {
            if (_runtimeInput != null) Destroy(_runtimeInput);
        }

        private void OnCollisionEnter(Collision collision)
        {
            float speed = collision.relativeVelocity.magnitude;
            if (speed > 1.5f)
            {
                Collided?.Invoke(speed);
                Impact?.Invoke(speed);
            }
        }

        private void BuildWheelAnchors()
        {
            float x = _trackWidth * 0.5f;
            float z = _wheelBase * 0.5f;
            float y = _wheelAnchorHeight;

            // Reihenfolge: vorne links, vorne rechts, hinten links, hinten rechts.
            _wheelAnchors = new[]
            {
                new Vector3(-x, y, z),
                new Vector3(x, y, z),
                new Vector3(-x, y, -z),
                new Vector3(x, y, -z)
            };
        }

        private void OnEnable()
        {
            EnableActions();
        }

        private void OnDisable()
        {
            DisableActions();
        }

        private void EnableActions()
        {
            _moveAction?.Enable();
            _restartAction?.Enable();
            _lookAction?.Enable();
            _freeLookAction?.Enable();
            _cameraToggleAction?.Enable();
            _throttleAction?.Enable();
            _jumpAction?.Enable();
        }

        private void DisableActions()
        {
            _moveAction?.Disable();
            _restartAction?.Disable();
            _lookAction?.Disable();
            _freeLookAction?.Disable();
            _cameraToggleAction?.Disable();
            _throttleAction?.Disable();
            _jumpAction?.Disable();
        }

        private void Update()
        {
            // Offenes Menue: keine Eingabe an den Wagen (Klicks aufs Menue sollen ihn nicht umsehen lassen).
            if (UI.GameMenu.IsOpen || InputBlocked || RemoteControlled)
            {
                MoveInput = Vector2.zero;
                IsFreeLooking = false;
                LookInput = Vector2.zero;
                _jumpQueued = false;
                return;
            }

            Vector2 move = _moveAction != null ? _moveAction.ReadValue<Vector2>() : Vector2.zero;
            // Trigger addieren sich zur Tastatur/Stick-Eingabe; Clamp verhindert Doppelgas.
            if (_throttleAction != null)
                move.y = Mathf.Clamp(move.y + _throttleAction.ReadValue<float>(), -1f, 1f);

            MoveInput = DebugInputOverride ?? move;

            IsFreeLooking = _freeLookAction != null && _freeLookAction.IsPressed();

            // Rechter Stick: schaltet das Umsehen von selbst ein, ohne Taste halten.
            // Der Stick liefert eine Auslenkung (-1..1), die Maus liefert Pixel pro Frame.
            // Damit beides in derselben Kamera-Logik laeuft, wird der Stick in
            // "Pixel pro Frame" umgerechnet.
            // Mehrspieler: nur der zugewiesene Controller, sonst wuerde jeder Wagen auf jeden Stick hoeren.
            Gamepad lookPad = _devicesAssigned ? _pad : Gamepad.current;
            Vector2 stick = lookPad != null ? lookPad.rightStick.ReadValue() : Vector2.zero;
            bool stickLook = stick.sqrMagnitude > 0.04f;
            // Maus-Delta ist bereits eine Bewegung pro Frame und darf NICHT zusaetzlich
            // mit deltaTime multipliziert werden.
            LookInput = IsFreeLooking && _lookAction != null ? _lookAction.ReadValue<Vector2>() : Vector2.zero;

            if (stickLook)
            {
                IsFreeLooking = true;
                LookInput = stick * (_gamepadLookSpeed * Time.deltaTime);
            }

            if (_restartAction != null && _restartAction.WasPressedThisFrame())
                RestartRequested?.Invoke();

            if (_cameraToggleAction != null && _cameraToggleAction.WasPressedThisFrame())
                CameraToggleRequested?.Invoke();

            if (_jumpAction != null && _jumpAction.WasPressedThisFrame())
                _jumpQueued = true;
        }

        // FixedUpdate, weil alle Kräfte im Physik-Takt wirken müssen.
        private void FixedUpdate()
        {
            // Ferngesteuert: keine eigene Physik (Position kommt aus dem Netzwerk).
            if (RemoteControlled) return;

            FixedStepCount++;
            UpdateState();
            SmoothInput();

            _groundedWheels = 0;
            for (int i = 0; i < _wheelAnchors.Length; i++)
                UpdateWheel(i);

            TrackLanding();
            ApplyJump();
            ApplyPivotAssist();
            ApplyUpright();
        }

        /// <summary>Loest einen Sprung aus, ohne Taste - fuer automatische Tests.</summary>
        public void RequestJump() => _jumpQueued = true;

        /// <summary>Merkt sich die Fallgeschwindigkeit in der Luft und meldet die Landung wie einen Aufprall (Ton).</summary>
        private void TrackLanding()
        {
            if (_groundedWheels == 0)
            {
                _fallSpeed = Mathf.Max(_fallSpeed, -_rb.linearVelocity.y);
                return;
            }

            if (_fallSpeed > 2.5f)
            {
                Collided?.Invoke(_fallSpeed);
                Impact?.Invoke(_fallSpeed);
            }
            _fallSpeed = 0f;
        }

        private void ApplyJump()
        {
            if (!_jumpQueued) return;
            _jumpQueued = false;

            // Nur vom Boden aus (mindestens zwei Raeder), sonst koennte man in der Luft weiterspringen.
            if (_groundedWheels < 2 || Time.time - _lastJumpTime < _jumpCooldown) return;
            _lastJumpTime = Time.time;

            // Startgeschwindigkeit fuer die gewuenschte Hoehe: v = Wurzel(2 * g * h).
            float jumpSpeed = Mathf.Sqrt(2f * Physics.gravity.magnitude * _jumpHeight);

            // Eine eventuelle Abwaertsbewegung (Federn) wird aufgehoben, damit die Hoehe stimmt.
            Vector3 velocity = _rb.linearVelocity;
            velocity.y = Mathf.Max(velocity.y, 0f) + jumpSpeed;
            _rb.linearVelocity = velocity;
            Jumped?.Invoke();
        }

        private void UpdateState()
        {
            Vector3 velocity = _rb.linearVelocity;

            ForwardSpeed = Vector3.Dot(velocity, transform.forward);
            LateralVelocity = Vector3.Dot(velocity, transform.right);
            float horizontal = new Vector3(velocity.x, 0f, velocity.z).magnitude;
            NormalizedSpeed = Mathf.Clamp01(horizontal / _maxSpeed);
            // 3.6 rechnet m/s in km/h um.
            SpeedKmh = horizontal * 3.6f;
        }

        private void SmoothInput()
        {
            float dt = Time.fixedDeltaTime;
            _currentThrottle = Mathf.Lerp(_currentThrottle, MoveInput.y, _throttleResponse * dt);
            _currentSteer = Mathf.Lerp(_currentSteer, MoveInput.x, _steerResponse * dt);

            // Gleicher Winkel wie in ApplyTyreForces, damit die Optik zur Physik passt.
            SteerAngle = _currentSteer * FullLockAngle();
        }

        /// <summary>
        /// Einschlag der Vorderraeder bei voll gedrueckter Lenkung. Schnell: kleiner, damit der
        /// Wagen nicht ausbricht. Im Stand: gross, damit man eng wendet. Rueckwaerts: nie unter
        /// dem Rueckwaerts-Mindestwert.
        /// </summary>
        private float FullLockAngle()
        {
            float speed = Mathf.Abs(ForwardSpeed);
            float angle = _maxSteerAngle / (1f + speed / _steerSpeedFalloff);

            float stand = 1f - Mathf.Clamp01(speed / Mathf.Max(0.01f, _standSteerRange));
            angle = Mathf.Lerp(angle, Mathf.Max(angle, _standSteerAngle), stand);

            if (ForwardSpeed < 0f) angle = Mathf.Max(angle, _reverseSteerAngle);
            return angle;
        }

        private void UpdateWheel(int index)
        {
            bool isFront = index < 2;

            Vector3 anchor = transform.TransformPoint(_wheelAnchors[index]);
            float rayLength = _suspensionRestLength + _suspensionExtraTravel;

            // QueryTriggerInteraction.Ignore: die Lieferzonen sind Trigger und dürfen
            // den Wagen nicht tragen.
            if (!Physics.Raycast(anchor, -transform.up, out RaycastHit hit, rayLength,
                    _groundMask, QueryTriggerInteraction.Ignore))
                return;

            _groundedWheels++;

            Vector3 pointVelocity = _rb.GetPointVelocity(anchor);

            ApplySuspension(anchor, hit.distance, pointVelocity);
            ApplyTyreForces(anchor, pointVelocity, isFront);
        }

        private void ApplySuspension(Vector3 anchor, float distance, Vector3 pointVelocity)
        {
            float compression = Mathf.Clamp01((_suspensionRestLength - distance) / _suspensionRestLength);

            float spring = compression * _springStrength;
            float damping = Vector3.Dot(pointVelocity, transform.up) * _damper;

            float force = Mathf.Max(0f, spring - damping);
            _rb.AddForceAtPosition(transform.up * force, anchor);
        }

        private void ApplyTyreForces(Vector3 anchor, Vector3 pointVelocity, bool isFront)
        {
            float steerAngle = isFront ? _currentSteer * FullLockAngle() : 0f;

            Vector3 wheelForward = Quaternion.AngleAxis(steerAngle, transform.up) * transform.forward;
            Vector3 wheelRight = Vector3.Cross(transform.up, wheelForward).normalized;

            // Seitenführung: der seitliche Schlupf wird weggebremst. Weil die Kraft am
            // Radaufstandspunkt angreift, entsteht die Drehung des Wagens von selbst.
            float lateralSpeed = Vector3.Dot(pointVelocity, wheelRight);
            _rb.AddForceAtPosition(-wheelRight * (lateralSpeed * _lateralGrip), anchor);

            float forwardSpeed = Vector3.Dot(pointVelocity, wheelForward);

            // Rollwiderstand, plus im Leerlauf eine Feststellbremse. Ohne sie rollt der
            // Wagen auf dem huegeligen Gelaende dauerhaft weg, statt stehen zu bleiben.
            float resistance = _rollingResistance * 0.25f;
            if (Mathf.Abs(_currentThrottle) < 0.05f)
            {
                float slow = 1f - Mathf.Clamp01(Mathf.Abs(forwardSpeed) / 2f);
                resistance += _parkingBrake * slow;
            }

            _rb.AddForceAtPosition(-wheelForward * (forwardSpeed * resistance), anchor);

            if (isFront) return;

            // Angetrieben wird hinten – der Spieler schiebt den Wagen ja von dort.
            if (_currentThrottle > 0.01f)
            {
                if (ForwardSpeed < _maxSpeed)
                    _rb.AddForceAtPosition(transform.forward * (_currentThrottle * _driveForce * 0.5f), anchor);
            }
            else if (_currentThrottle < -0.01f)
            {
                // Rollt der Wagen noch vorwärts, wirkt die Taste als Bremse. Erst im Stand
                // oder rückwärts wird daraus der Rückwärtsgang – und der hat ein eigenes,
                // niedriges Tempolimit. Vorher fehlte es, und rückwärts war schneller als vorwärts.
                float pull = 0f;
                if (ForwardSpeed > 1f) pull = _brakeForce;
                else if (ForwardSpeed > -_maxReverseSpeed) pull = _reverseForce;

                _rb.AddForceAtPosition(transform.forward * (_currentThrottle * pull * 0.5f), anchor);
            }
        }

        /// <summary>
        /// Drehhilfe bei Schrittgeschwindigkeit. Die Lenkung entsteht sonst allein aus
        /// den Seitenfuehrungskraeften der Raeder – und die brauchen Fahrt. Ohne diese
        /// Hilfe steht man in einer Ecke fest, weil Lenken im Stand wirkungslos ist.
        /// </summary>
        private void ApplyPivotAssist()
        {
            if (_groundedWheels == 0 || _pivotTorque <= 0f) return;

            float lowSpeed = 1f - Mathf.Clamp01(Mathf.Abs(ForwardSpeed) / _pivotSpeedRange);
            if (lowSpeed <= 0f) return;

            // Rueckwaerts drehen die eingeschlagenen Raeder den Wagen in die Gegenrichtung
            // (wie beim Auto: Lenkrad rechts, Heck geht nach rechts). Die Hilfe muss dann
            // mitziehen, sonst arbeitet sie gegen die Raeder und der Wagen "haengt".
            float direction = Mathf.Abs(ForwardSpeed) > 0.3f
                ? Mathf.Sign(ForwardSpeed)
                : (_currentThrottle < -0.3f ? -1f : 1f);

            _rb.AddTorque(transform.up * (_currentSteer * _pivotTorque * lowSpeed * direction), ForceMode.Acceleration);
        }

        private void ApplyUpright()
        {
            if (_uprightTorque <= 0f) return;

            float tilt = Vector3.Angle(transform.up, Vector3.up);
            if (tilt < _uprightThreshold) return;

            Vector3 axis = Vector3.Cross(transform.up, Vector3.up);
            float strength = (tilt - _uprightThreshold) / (180f - _uprightThreshold);
            _rb.AddTorque(axis * (strength * _uprightTorque), ForceMode.Acceleration);
        }

        private void OnValidate()
        {
            if (_rb != null)
                _rb.centerOfMass = new Vector3(0f, _centerOfMassHeight, 0f);

            BuildWheelAnchors();
        }

        // Federbeine im Editor sichtbar machen – hilft beim Einstellen der Ruhelänge.
        private void OnDrawGizmosSelected()
        {
            if (_wheelAnchors == null) BuildWheelAnchors();

            Gizmos.color = Color.cyan;
            foreach (var local in _wheelAnchors)
            {
                Vector3 anchor = transform.TransformPoint(local);
                Gizmos.DrawLine(anchor, anchor - transform.up * _suspensionRestLength);
                Gizmos.DrawWireSphere(anchor - transform.up * _suspensionRestLength, 0.06f);
            }
        }
    }
}

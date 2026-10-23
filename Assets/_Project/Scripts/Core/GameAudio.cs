using DeliveryChaos.Cart;
using DeliveryChaos.Items;
using UnityEngine;
using UnityEngine.InputSystem;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Der gesamte Ton des Spiels an einer Stelle. Legt sich beim Start selbst an,
    /// muss also in keiner Szene eingebaut werden.
    ///
    /// Eigene Dateien: einfach in Assets/_Project/Resources/Audio/ legen und genau so
    /// benennen wie in der Liste unten (Endung egal: wav, mp3 oder ogg). Fehlt eine
    /// Datei, spielt das Spiel einen selbst erzeugten Ersatzton - nur fuer "Music"
    /// gibt es keinen Ersatz, dann bleibt es still.
    ///
    ///   Music       Hintergrundmusik, laeuft in Schleife
    ///   Explosion   Knall, wenn die Bombe hochgeht
    ///   CartRoll    Rollgeraeusch des Wagens, Schleife (Lautstaerke und Tonhoehe folgen dem Tempo)
    ///   CartRattle  Geklapper des Gitters, Schleife (ohne Datei bleibt es still)
    ///   Bump        Anstossen an Waende und Hindernisse (auch die Landung nach einem Sprung)
    ///   Jump        Absprung
    ///   Pickup      Paket aufgehoben (Lagerhalle)
    ///   Wrong       Falsche Station oder Paket verloren (Lagerhalle)
    ///   Boost       Boost-Feld (Lagerhalle)
    ///   Delivery    Ablieferung geschafft
    ///   BombTick    Ticken der Bombe (wird zum Schluss schneller)
    ///   Fuse        Zischen der Zuendschnur, Schleife
    /// </summary>
    public class GameAudio : MonoBehaviour
    {
        public const string Folder = "Audio/";

        [Header("Lautstaerke (0 bis 1)")]
        [SerializeField, Range(0f, 1f)] private float _musicVolume = 0.45f;
        [SerializeField, Range(0f, 1f)] private float _effectsVolume = 0.9f;
        [SerializeField, Range(0f, 1f)] private float _cartVolume = 0.7f;

        [Tooltip("Musik wird bei der Explosion auf diesen Anteil leiser gezogen.")]
        [SerializeField, Range(0f, 1f)] private float _musicDuck = 0.25f;

        /// <summary>M schaltet die Musik stumm.</summary>
        public static bool MusicMuted { get; private set; }

        private AudioSource _music;
        private AudioSource _explosion;
        private AudioSource _effects;
        private AudioSource _roll;
        private AudioSource _rattle;
        private AudioSource _fuse;

        private AudioClip _explosionClip;
        private AudioClip _bumpClip;
        private AudioClip _deliveryClip;
        private AudioClip _tickClip;
        private AudioClip _jumpClip;
        private AudioClip _pickupClip;
        private AudioClip _wrongClip;
        private AudioClip _boostClip;
        private AudioClip _fanfareClip;
        private static GameAudio _instance;
        private float _nextFind;

        private CartController _cart;
        private Bomb _bomb;

        private float _duck = 1f;
        private float _nextTick;
        private float _lastBump;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            if (FindFirstObjectByType<GameAudio>() != null) return;
            DontDestroyOnLoad(new GameObject("GameAudio").AddComponent<GameAudio>());
        }

        private void Awake()
        {
            _instance = this;

            _music = CreateSource("Music", true);
            _explosion = CreateSource("Explosion", false);
            _effects = CreateSource("Effects", false);
            _roll = CreateSource("CartRoll", true);
            _rattle = CreateSource("CartRattle", true);
            _fuse = CreateSource("Fuse", true);

            _music.clip = Load("Music");
            _explosionClip = Load("Explosion") ?? ProceduralSounds.Explosion();
            _bumpClip = Load("Bump") ?? ProceduralSounds.Bump();
            _deliveryClip = Load("Delivery") ?? ProceduralSounds.Delivery();
            _tickClip = Load("BombTick") ?? ProceduralSounds.Tick();
            _jumpClip = Load("Jump") ?? ProceduralSounds.Jump();
            _pickupClip = Load("Pickup") ?? ProceduralSounds.Pickup();
            _wrongClip = Load("Wrong") ?? ProceduralSounds.Wrong();
            _boostClip = Load("Boost") ?? ProceduralSounds.Boost();
            _fanfareClip = Load("Fanfare") ?? ProceduralSounds.Fanfare();
            _roll.clip = Load("CartRoll") ?? ProceduralSounds.Roll();
            // Das erzeugte Klappern klang nur nach Klimpern - ohne eigene Datei bleibt es still.
            _rattle.clip = Load("CartRattle");
            _fuse.clip = Load("Fuse") ?? ProceduralSounds.Fuse();

            // Zeigt im Log, welche eigenen Dateien gefunden wurden (Editor: Console, Programm: Player.log).
            Debug.Log("[Audio] Music: " + (_music.clip != null ? _music.clip.name + " (" + _music.clip.length.ToString("0") + " s)" : "keine Datei")
                      + ", Explosion: " + (Load("Explosion") != null ? "eigene Datei" : "Ersatzton"));

            if (_music.clip != null) _music.Play();
            _roll.Play();
            if (_rattle.clip != null) _rattle.Play();
            _fuse.Play();

            _roll.volume = 0f;
            _rattle.volume = 0f;
            _fuse.volume = 0f;
        }

        private void OnEnable()
        {
            ExplosionEffect.Triggered += OnExplosion;
            GameManager.Restarted += OnRestarted;
            GameManager.DeliveryCompleted += OnDelivery;
            CartController.Collided += OnCollided;
            CartController.Jumped += OnJumped;
        }

        private void OnDisable()
        {
            ExplosionEffect.Triggered -= OnExplosion;
            GameManager.Restarted -= OnRestarted;
            GameManager.DeliveryCompleted -= OnDelivery;
            CartController.Collided -= OnCollided;
            CartController.Jumped -= OnJumped;
        }

        private static AudioClip Load(string name)
        {
            return Resources.Load<AudioClip>(Folder + name);
        }

        private AudioSource CreateSource(string name, bool loop)
        {
            var go = new GameObject(name);
            go.transform.SetParent(transform, false);

            var source = go.AddComponent<AudioSource>();
            source.playOnAwake = false;
            source.loop = loop;
            source.spatialBlend = 0f;
            return source;
        }

        private void Update()
        {
            if (Keyboard.current != null && Keyboard.current.mKey.wasPressedThisFrame)
                MusicMuted = !MusicMuted;

            // Nicht jeden Frame suchen: GameAudio bleibt ueber Szenenwechsel erhalten, und in der
            // Lagerhalle gibt es keine Bombe - die Suche ginge sonst ins Leere.
            if ((_cart == null || _bomb == null) && Time.unscaledTime >= _nextFind)
            {
                _nextFind = Time.unscaledTime + 0.5f;
                if (_cart == null) _cart = FindFirstObjectByType<CartController>();
                if (_bomb == null) _bomb = FindFirstObjectByType<Bomb>();
            }

            // Nach der Explosion kommt die Musik langsam zurueck.
            _duck = Mathf.MoveTowards(_duck, 1f, Time.unscaledDeltaTime * 0.15f);
            _music.volume = MusicMuted ? 0f : _musicVolume * _duck;
            _music.mute = MusicMuted;

            // Im Menue ruhen Wagen- und Bombengeraeusche (die Musik laeuft weiter).
            bool running = !UI.GameMenu.IsOpen
                           && Time.timeScale > 0f
                           && (GameManager.Instance == null || GameManager.Instance.State == GameState.Running);

            UpdateCartSounds(running);
            UpdateBombSounds(running);
        }

        // --- Wagen ---

        private void UpdateCartSounds(bool running)
        {
            float speed = _cart != null && running ? Mathf.Abs(_cart.ForwardSpeed) : 0f;
            float max = _cart != null ? Mathf.Max(1f, _cart.MaxSpeed) : 21f;
            float t = Mathf.Clamp01(speed / max);
            bool grounded = _cart == null || _cart.IsGrounded;

            // Rollen: leises Grundrauschen, das mit dem Tempo lauter und hoeher wird.
            float roll = grounded ? Mathf.Sqrt(t) : 0f;
            _roll.volume = Mathf.MoveTowards(_roll.volume, roll * 0.85f * _cartVolume * _effectsVolume, Time.unscaledDeltaTime * 2f);
            _roll.pitch = Mathf.Lerp(0.7f, 1.5f, t);

            // Klappern: das Gitter scheppert erst bei Tempo richtig.
            float rattle = grounded ? Mathf.SmoothStep(0f, 1f, Mathf.InverseLerp(0.15f, 1f, t)) : 0f;
            _rattle.volume = Mathf.MoveTowards(_rattle.volume, rattle * 0.5f * _cartVolume * _effectsVolume, Time.unscaledDeltaTime * 2f);
            _rattle.pitch = Mathf.Lerp(0.85f, 1.25f, t);
        }

        public static void PlayDelivered() { if (_instance != null) _instance.OnDelivery(); }

        public static void PlayPickup()
        {
            if (_instance == null) return;
            _instance._effects.pitch = 1f;
            _instance._effects.PlayOneShot(_instance._pickupClip, 0.8f * _instance._effectsVolume);
        }

        public static void PlayBoost()
        {
            if (_instance == null) return;
            _instance._effects.pitch = 1f;
            _instance._effects.PlayOneShot(_instance._boostClip, 0.7f * _instance._effectsVolume);
        }

        /// <summary>Siegerfanfare auf dem Podest (Lagerhalle).</summary>
        public static void PlayFanfare()
        {
            if (_instance == null) return;
            _instance._effects.pitch = 1f;
            _instance._effects.PlayOneShot(_instance._fanfareClip, 0.85f * _instance._effectsVolume);
        }

        /// <summary>Tick fuer den Countdown (Lagerhalle); hoeher = naeher am Start.</summary>
        public static void PlayTick(float pitch)
        {
            if (_instance == null) return;
            _instance._effects.pitch = pitch;
            _instance._effects.PlayOneShot(_instance._tickClip, 0.9f * _instance._effectsVolume);
        }

        public static void PlayWrong()
        {
            if (_instance == null) return;
            _instance._effects.pitch = 1f;
            _instance._effects.PlayOneShot(_instance._wrongClip, 0.8f * _instance._effectsVolume);
        }

        private void OnJumped()
        {
            _effects.pitch = 1f;
            _effects.PlayOneShot(_jumpClip, 0.8f * _effectsVolume);
        }

        private void OnCollided(float strength)
        {
            // Schutz gegen Dauerfeuer, wenn der Wagen an einer Wand entlangschrammt.
            if (Time.unscaledTime - _lastBump < 0.12f) return;
            _lastBump = Time.unscaledTime;

            float volume = Mathf.Clamp01(strength / 8f) * _effectsVolume;
            _effects.pitch = Random.Range(0.85f, 1.15f);
            _effects.PlayOneShot(_bumpClip, volume);
        }

        // --- Bombe ---

        private void UpdateBombSounds(bool running)
        {
            bool live = running && _bomb != null && _bomb.IsLive;

            float target = live ? Mathf.Lerp(0.08f, 0.35f, _bomb.Progress) * _effectsVolume : 0f;
            _fuse.volume = Mathf.MoveTowards(_fuse.volume, target, Time.unscaledDeltaTime * 2f);
            _fuse.pitch = live ? Mathf.Lerp(0.9f, 1.3f, _bomb.Progress) : 1f;

            if (!live || Bomb.DebugFreeze) return;

            // Ticken: erst ruhig einmal pro Sekunde, kurz vor Ablauf fast durchgehend.
            if (Time.unscaledTime < _nextTick) return;

            float interval = Mathf.Lerp(1f, 0.18f, Mathf.Pow(_bomb.Progress, 2f));
            _nextTick = Time.unscaledTime + interval;

            _effects.pitch = 1f;
            _effects.PlayOneShot(_tickClip, Mathf.Lerp(0.35f, 0.8f, _bomb.Progress) * _effectsVolume);
        }

        // --- Ereignisse ---

        private void OnExplosion(Vector3 position, float strength)
        {
            _duck = _musicDuck;
            _explosion.pitch = 1f;
            _explosion.PlayOneShot(_explosionClip, _effectsVolume);
        }

        private void OnDelivery()
        {
            _effects.pitch = 1f;
            _effects.PlayOneShot(_deliveryClip, _effectsVolume);
        }

        private void OnRestarted()
        {
            _duck = 1f;
            _nextTick = 0f;
            _explosion.Stop();
        }
    }
}

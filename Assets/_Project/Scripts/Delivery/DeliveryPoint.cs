using System.Collections.Generic;
using UnityEngine;

namespace DeliveryChaos.Delivery
{
    /// <summary>
    /// Ein Lieferziel. Liegt immer auf einer Straße, damit es mit dem Wagen
    /// erreichbar ist. Sichtbar durch einen hellblauen, halbtransparenten Zylinder.
    /// Meldet sich selbst an einer statischen Liste an, damit GameManager und Minimap
    /// alle Punkte kennen, ohne sie im Inspector verdrahten zu müssen.
    /// </summary>
    public class DeliveryPoint : MonoBehaviour
    {
        [SerializeField] private Transform _beam;
        [SerializeField] private float _pulseSpeed = 1.6f;
        [SerializeField] private float _pulseAmount = 0.12f;

        private static readonly List<DeliveryPoint> _all = new List<DeliveryPoint>();
        public static IReadOnlyList<DeliveryPoint> All => _all;

        /// <summary>Wird gefeuert, wenn der Spieler in einen aktiven Punkt fährt.</summary>
        public static event System.Action<DeliveryPoint> Reached;

        public bool IsActive { get; private set; }

        private Vector3 _beamBaseScale;

        private void Awake()
        {
            if (_beam != null) _beamBaseScale = _beam.localScale;
            SetActive(false);
        }

        private void OnEnable() { if (!_all.Contains(this)) _all.Add(this); }
        private void OnDisable() { _all.Remove(this); }

        public void SetActive(bool active)
        {
            IsActive = active;
            if (_beam != null) _beam.gameObject.SetActive(active);
        }

        private void Update()
        {
            if (!IsActive || _beam == null) return;

            // Leichtes Pulsieren, damit das Ziel auch aus der Entfernung ins Auge fällt.
            float pulse = 1f + Mathf.Sin(Time.time * _pulseSpeed) * _pulseAmount;
            _beam.localScale = new Vector3(
                _beamBaseScale.x * pulse,
                _beamBaseScale.y,
                _beamBaseScale.z * pulse);
        }

        private void OnTriggerEnter(Collider other)
        {
            if (!IsActive) return;
            // Der Wagen trägt den Tag "Player"; seine Teil-Collider hängen als Kinder
            // am selben Rigidbody, deshalb über attachedRigidbody prüfen.
            if (other.attachedRigidbody == null || !other.attachedRigidbody.CompareTag("Player")) return;

            Reached?.Invoke(this);
        }
    }
}

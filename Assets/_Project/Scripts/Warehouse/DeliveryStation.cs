using System.Collections.Generic;
using DeliveryChaos.Cart;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>Ablagestation mit einer Zahl. Nur ein Paket mit derselben Zahl zaehlt.</summary>
    public class DeliveryStation : MonoBehaviour
    {
        public static readonly List<DeliveryStation> All = new List<DeliveryStation>();

        [SerializeField] private int _number = 1;
        [Tooltip("Optional: wird beim Abliefern kurz groesser (Rueckmeldung).")]
        [SerializeField] private Transform _pulseTarget;

        private Vector3 _pulseBase = Vector3.one;
        private float _pulse;

        public int Number => _number;

        private void OnEnable() { All.Add(this); }
        private void OnDisable() { All.Remove(this); }

        private void Awake()
        {
            if (_pulseTarget != null) _pulseBase = _pulseTarget.localScale;
        }

        private void Update()
        {
            if (_pulseTarget == null || _pulse <= 0f) return;

            _pulse = Mathf.Max(0f, _pulse - Time.deltaTime * 2.5f);
            _pulseTarget.localScale = _pulseBase * (1f + Mathf.Sin(_pulse * Mathf.PI) * 0.15f);
        }

        public void Pulse() { _pulse = 1f; }

        private void OnTriggerStay(Collider other)
        {
            if (WarehouseGame.Instance == null) return;

            var body = other.attachedRigidbody;
            if (body == null) return;

            var cart = body.GetComponent<CartController>();
            if (cart != null) WarehouseGame.Instance.TryDeliver(cart, this);
        }

        /// <summary>Station mit der gegebenen Zahl (oder null).</summary>
        public static DeliveryStation Find(int number)
        {
            foreach (var station in All)
                if (station.Number == number) return station;
            return null;
        }
    }
}

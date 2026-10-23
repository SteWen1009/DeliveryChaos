using System.Collections.Generic;
using DeliveryChaos.Cart;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Ein Paket mit Zahl. Liegt auf dem Boden (und leuchtet als farbiger Strahl), bis ein Wagen
    /// ohne Paket hineinfaehrt. Danach sitzt es im Korb, bis es abgeliefert oder verloren wird.
    /// </summary>
    public class WarehousePackage : MonoBehaviour
    {
        public static readonly List<WarehousePackage> All = new List<WarehousePackage>();

        [SerializeField] private Renderer _box;
        [SerializeField] private Renderer _beam;
        [SerializeField] private Collider _trigger;
        [SerializeField] private Transform _visual;

        private float _grow;

        public int Number { get; private set; }
        /// <summary>Kennnummer fuer das Netzwerk (der Host vergibt sie, die Mitspieler spiegeln sie).</summary>
        public int NetId { get; set; } = -1;
        /// <summary>Wert beim Abliefern: normal 1, Express-Paket 3.</summary>
        public int Points { get; private set; } = 1;
        public bool IsExpress => Points > 1;
        /// <summary>Zeitpunkt des Erscheinens (Time.time) - Express-Pakete verschwinden nach einer Weile.</summary>
        public float SpawnedAt { get; private set; }
        /// <summary>True, solange das Paket auf dem Boden liegt und aufgehoben werden kann.</summary>
        public bool IsFree { get; private set; } = true;

        private void OnEnable() { All.Add(this); }
        private void OnDisable() { All.Remove(this); }

        public void Init(int number, Material boxMaterial, Material beamMaterial, int points = 1)
        {
            Number = number;
            Points = points;
            SpawnedAt = Time.time;
            _box.sharedMaterial = boxMaterial;
            if (_beam != null)
            {
                _beam.sharedMaterial = beamMaterial;
                // Express-Pakete haben einen dickeren Strahl und sind schon von weitem zu sehen.
                if (points > 1) _beam.transform.localScale = new Vector3(0.8f, 4.5f, 0.8f);
            }

            // Waechst beim Erscheinen kurz aus dem Boden - so sieht man neue Pakete.
            _grow = 0f;
            if (_visual != null) _visual.localScale = Vector3.zero;
        }

        private void Update()
        {
            if (_grow >= 1f || _visual == null) return;

            _grow = Mathf.Min(1f, _grow + Time.deltaTime * 3f);
            // Leichtes Ueberschwingen ("Pop").
            float s = 1f + Mathf.Sin(_grow * Mathf.PI) * 0.25f;
            _visual.localScale = Vector3.one * (_grow * s);
        }

        private void OnTriggerStay(Collider other)
        {
            if (!IsFree || WarehouseGame.Instance == null) return;

            var body = other.attachedRigidbody;
            if (body == null) return;

            var cart = body.GetComponent<CartController>();
            if (cart != null) WarehouseGame.Instance.TryPickup(cart, this);
        }

        public void SetCarried(Transform carryPoint)
        {
            IsFree = false;
            _trigger.enabled = false;
            if (_beam != null) _beam.enabled = false;

            transform.SetParent(carryPoint, false);
            transform.localPosition = Vector3.zero;
            transform.localRotation = Quaternion.identity;

            _grow = 1f;
            if (_visual != null) _visual.localScale = Vector3.one;
        }

        public void SetDropped(Vector3 position)
        {
            transform.SetParent(null, true);
            transform.position = position;
            transform.rotation = Quaternion.Euler(0f, Random.Range(0f, 360f), 0f);

            IsFree = true;
            _trigger.enabled = true;
            if (_beam != null) _beam.enabled = true;
        }
    }
}

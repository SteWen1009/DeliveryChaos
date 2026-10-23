using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Richtungspfeil auf dem Hallenboden, kurz vor dem eigenen Wagen: zeigt zum naechsten eigenen Paket
    /// oder zur passenden Station. Nur der Besitzer sieht ihn (eigene Ebene, die andere Kameras ausblenden).
    /// Ersetzt den grossen Bildschirm-Pfeil: schmaler, in der Spielwelt, farbig nach Ziel.
    /// </summary>
    public class GroundArrow : MonoBehaviour
    {
        [SerializeField] private Renderer _renderer;

        private Transform _cart;
        private Material _material;
        private bool _visible;
        private Vector3 _direction = Vector3.forward;
        private Color _color = Color.white;

        public void Init(Transform cart, int layer)
        {
            _cart = cart;
            SetLayerRecursive(gameObject, layer);

            // Eigene Materialkopie, damit jeder Pfeil seine eigene Farbe haben kann.
            _material = _renderer.material;
            _renderer.shadowCastingMode = UnityEngine.Rendering.ShadowCastingMode.Off;
            _renderer.receiveShadows = false;
            Hide();
        }

        public void Show(Vector3 target, Color color)
        {
            if (_cart == null) return;

            Vector3 flat = target - _cart.position;
            flat.y = 0f;
            if (flat.sqrMagnitude < 4f) { Hide(); return; }   // schon fast am Ziel

            _direction = flat.normalized;
            _color = color;
            _visible = true;
            _renderer.enabled = true;
        }

        public void Hide()
        {
            _visible = false;
            if (_renderer != null) _renderer.enabled = false;
        }

        private void LateUpdate()
        {
            if (!_visible || _cart == null) return;

            // Etwas vor dem Wagen in Zielrichtung, flach auf dem Boden, leicht pulsierend.
            float pulse = 1f + Mathf.Sin(Time.unscaledTime * 5f) * 0.07f;
            Vector3 ground = new Vector3(_cart.position.x, 0.07f, _cart.position.z);

            transform.position = ground + _direction * (2.5f + (pulse - 1f) * 2f);
            transform.rotation = Quaternion.LookRotation(_direction, Vector3.up) * Quaternion.Euler(90f, 0f, 0f);
            transform.localScale = new Vector3(0.95f * pulse, 1.35f * pulse, 1f);

            _material.SetColor("_BaseColor", _color);
        }

        private static void SetLayerRecursive(GameObject root, int layer)
        {
            root.layer = layer;
            foreach (Transform child in root.transform)
                SetLayerRecursive(child.gameObject, layer);
        }
    }
}

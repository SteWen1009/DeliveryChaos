using UnityEngine;

namespace DeliveryChaos.UI
{
    /// <summary>
    /// Vogelperspektive für die Minimap. Eine zweite, orthografische Kamera rendert
    /// senkrecht von oben in eine RenderTexture; gezeichnet wird die dann vom HUD.
    /// Die Karte ist nordausgerichtet (dreht sich nicht mit) – das ist beim Orientieren
    /// ruhiger als eine mitdrehende Karte.
    /// </summary>
    public class Minimap : MonoBehaviour
    {
        [SerializeField] private Camera _camera;
        [SerializeField] private Transform _target;

        [Tooltip("Sichtbarer Radius in Metern um den Wagen.")]
        [SerializeField] private float _viewSize = 75f;
        [Tooltip("Kantenlänge der RenderTexture in Pixeln.")]
        [SerializeField] private int _resolution = 320;
        [Tooltip("Höhe der Kamera über dem Wagen.")]
        [SerializeField] private float _height = 120f;
        [Tooltip("Wie oft pro Sekunde die Karte neu gezeichnet wird. Die Kamera rendert sonst jeden Frame die ganze Stadt ein zweites Mal – für eine Karte reichen wenige Bilder.")]
        [SerializeField] private float _refreshRate = 12f;

        private float _nextRender;

        public RenderTexture Texture { get; private set; }
        public float ViewSize => _viewSize;
        public Transform Target => _target;

        private void Awake()
        {
            if (_camera == null) return;

            // Tiefe 16 Bit: die Karte zeigt Geometrie, braucht also einen Depth-Buffer,
            // aber keinen Stencil.
            Texture = new RenderTexture(_resolution, _resolution, 16)
            {
                name = "MinimapRT"
            };

            _camera.targetTexture = Texture;
            // Die Kamera wird nicht mehr automatisch gerendert, sondern von Hand mit
            // begrenzter Frequenz (siehe LateUpdate).
            _camera.enabled = false;
            _camera.orthographic = true;
            _camera.orthographicSize = _viewSize;
            _camera.transform.rotation = Quaternion.Euler(90f, 0f, 0f);
        }

        private void LateUpdate()
        {
            if (_camera == null || _target == null) return;

            Vector3 p = _target.position;
            _camera.transform.position = new Vector3(p.x, p.y + _height, p.z);
            _camera.orthographicSize = _viewSize;

            // unscaledTime: die Karte soll auch in der Explosions-Zeitlupe aktuell bleiben.
            if (Time.unscaledTime < _nextRender) return;
            _nextRender = Time.unscaledTime + 1f / Mathf.Max(1f, _refreshRate);

            _camera.Render();
        }

        /// <summary>
        /// Rechnet eine Weltposition in 0..1-Koordinaten innerhalb der Karte um.
        /// (0,0) ist unten links. Werte außerhalb 0..1 liegen jenseits des Kartenrands.
        /// </summary>
        public Vector2 WorldToMap01(Vector3 world)
        {
            if (_camera == null) return new Vector2(0.5f, 0.5f);

            Vector3 center = _camera.transform.position;
            float span = _viewSize * 2f;

            return new Vector2(
                (world.x - center.x) / span + 0.5f,
                (world.z - center.z) / span + 0.5f);
        }

        private void OnDestroy()
        {
            if (Texture == null) return;

            // RenderTextures sind unmanaged – ohne Release bleibt der Speicher belegt.
            if (_camera != null) _camera.targetTexture = null;
            Texture.Release();
            Destroy(Texture);
        }
    }
}

using UnityEngine;

namespace DeliveryChaos.Cart
{
    /// <summary>
    /// Einblendung links oben im Spiel: zeigt Tempo und den rohen Input-Wert.
    /// Damit sieht man sofort, ob Tastendrücke überhaupt ankommen – ohne raten zu müssen,
    /// ob es an der Steuerung, der Physik oder am Fokus des Game-Fensters liegt.
    /// Zum Abschalten den Haken der Komponente im Inspector entfernen.
    /// </summary>
    public class CartDebugHud : MonoBehaviour
    {
        [SerializeField] private CartController _cart;
        [SerializeField] private bool _showHud = true;

        private GUIStyle _style;

        private void Awake()
        {
            if (_cart == null)
                _cart = GetComponentInParent<CartController>();
        }

        // OnGUI ist Unitys altes Sofort-GUI. Für ein Debug-Overlay ideal,
        // weil es ohne Canvas, Prefab oder Szenen-Setup auskommt.
        private void OnGUI()
        {
            if (!_showHud || _cart == null) return;

            _style ??= new GUIStyle(GUI.skin.label)
            {
                fontSize = 20,
                normal = { textColor = Color.white }
            };

            Vector2 input = _cart.MoveInput;
            bool inputArrives = input.sqrMagnitude > 0.001f;

            GUI.Box(new Rect(10f, 10f, 330f, 190f), string.Empty);
            GUI.Label(new Rect(20f, 18f, 320f, 28f),
                $"Tempo: {_cart.ForwardSpeed:0.0} m/s", _style);
            GUI.Label(new Rect(20f, 46f, 320f, 28f),
                $"Input: X {input.x:0.00}   Y {input.y:0.00}", _style);
            GUI.Label(new Rect(20f, 74f, 320f, 28f),
                inputArrives ? "Tasten kommen an" : "kein Input", _style);
            GUI.Label(new Rect(20f, 102f, 320f, 28f),
                _cart.InputReady ? "Input-System bereit" : "Input-Asset FEHLT", _style);
            // Time.time steht still, wenn das Spiel pausiert ist – damit sieht man
            // sofort, ob wirklich gerechnet wird oder nur das Bild noch da ist.
            GUI.Label(new Rect(20f, 130f, 320f, 28f),
                $"Uhr: {Time.time:0.0} s", _style);
            GUI.Label(new Rect(20f, 158f, 320f, 28f),
                $"Hoehe Y: {_cart.transform.position.y:0.00}", _style);
        }
    }
}

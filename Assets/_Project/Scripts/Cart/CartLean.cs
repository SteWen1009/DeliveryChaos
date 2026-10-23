using System.Collections.Generic;
using UnityEngine;

namespace DeliveryChaos.Cart
{
    /// <summary>
    /// Der Wagen (samt Figur, Bombe, Paketen) legt sich in Kurven in die Kurve - nur optisch, die Physik
    /// bleibt unveraendert. Dafuer wandern beim Start alle sichtbaren Teile unter einen Dreh-Punkt am Boden
    /// (LeanPivot); Collider, Federbeine und Kamera bleiben am Wagen.
    ///
    /// Geneigt wird nach der Fliehkraft: Tempo mal Drehgeschwindigkeit. Wer schnell und eng lenkt, legt sich
    /// stark in die Kurve, wie ein Motorrad.
    /// </summary>
    public class CartLean : MonoBehaviour
    {
        [Tooltip("Hoechste Neigung in Grad.")]
        [SerializeField] private float _maxLean = 20f;
        [Tooltip("Grad Neigung pro m/s² Fliehkraft.")]
        [SerializeField] private float _degreesPerAcceleration = 1.8f;
        [Tooltip("Wie schnell die Neigung nachzieht.")]
        [SerializeField] private float _smoothing = 8f;
        [Tooltip("Hoehe des Dreh-Punkts (Boden unter dem Wagen).")]
        [SerializeField] private float _pivotHeight = -0.45f;

        private Rigidbody _body;
        private Transform _pivot;
        private float _roll;

        /// <summary>Hier haengen alle Teile, die sich mitneigen sollen (auch Pakete im Korb).</summary>
        public Transform Pivot => _pivot;

        private void Awake()
        {
            _body = GetComponent<Rigidbody>();
            BuildPivot();
        }

        private void BuildPivot()
        {
            _pivot = new GameObject("LeanPivot").transform;
            _pivot.SetParent(transform, false);
            _pivot.localPosition = new Vector3(0f, _pivotHeight, 0f);

            var movable = new List<Transform>();
            foreach (Transform child in transform)
            {
                if (child == _pivot) continue;
                // Die Kamera bleibt am Wagen: Sie hat ihre eigene, schwaechere Neigung.
                if (child.GetComponentInChildren<Camera>(true) != null) continue;
                movable.Add(child);
            }

            foreach (var child in movable) child.SetParent(_pivot, true);
        }

        private void LateUpdate()
        {
            if (_pivot == null || _body == null) return;

            // Fliehkraft in einer Kurve: Tempo x Drehgeschwindigkeit (rechts = positiv).
            float forward = Vector3.Dot(_body.linearVelocity, transform.forward);
            float lateral = forward * _body.angularVelocity.y;

            // Positive Drehung um z kippt die Oberkante nach LINKS - in eine Rechtskurve neigt man sich also negativ.
            float target = Mathf.Clamp(-lateral * _degreesPerAcceleration, -_maxLean, _maxLean);
            _roll = Mathf.Lerp(_roll, target, 1f - Mathf.Exp(-_smoothing * Time.deltaTime));

            _pivot.localRotation = Quaternion.Euler(0f, 0f, _roll);
        }
    }
}

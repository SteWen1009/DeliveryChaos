using System.Collections.Generic;
using DeliveryChaos.Cart;
using DeliveryChaos.Core;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Boost-Feld auf dem Hallenboden: Faehrt ein Wagen darueber, bekommt er einen Schub in
    /// Richtung der Pfeile (die Vorwaertsrichtung dieses Objekts).
    /// </summary>
    public class BoostPad : MonoBehaviour
    {
        [Tooltip("Zusaetzliche Geschwindigkeit in m/s (9 m/s = gut 30 km/h).")]
        [SerializeField] private float _boost = 9f;
        [Tooltip("Pro Wagen so lange gesperrt, damit der Schub nicht mehrfach feuert.")]
        [SerializeField] private float _cooldown = 0.8f;

        private readonly Dictionary<Rigidbody, float> _last = new Dictionary<Rigidbody, float>();

        private void OnTriggerEnter(Collider other)
        {
            var body = other.attachedRigidbody;
            // Ferngesteuerte Wagen (kinematisch) schiebt nur ihr eigener Besitzer an.
            if (body == null || body.isKinematic || body.GetComponent<CartController>() == null) return;

            if (_last.TryGetValue(body, out float time) && Time.time - time < _cooldown) return;
            _last[body] = Time.time;

            Vector3 direction = transform.forward;
            direction.y = 0f;
            direction.Normalize();

            body.linearVelocity += direction * _boost;
            GameAudio.PlayBoost();
        }
    }
}

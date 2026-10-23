using DeliveryChaos.Cart;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Ein Wagen, der nicht hier gefahren wird, sondern von den Netzwerkdaten bewegt: Auf dem Host die
    /// Wagen der Mitspieler, bei den Mitspielern alle fremden Wagen. Er faehrt sanft zur zuletzt
    /// gemeldeten Position (mit Vorausberechnung aus der Geschwindigkeit), bleibt aber ein richtiger
    /// Koerper mit Collidern, damit Pakete und Stationen ihn erkennen und man gegen ihn fahren kann.
    /// Raeder und Spielfigur werden ueber CartController.SetRemoteMotion weiter animiert.
    /// </summary>
    public class NetCartProxy : MonoBehaviour
    {
        private Rigidbody _body;
        private CartController _cart;
        private CollisionDetectionMode _savedDetection;

        private Vector3 _targetPosition;
        private Quaternion _targetRotation = Quaternion.identity;
        private bool _hasTarget;
        private float _lastUpdate;

        public Vector3 Velocity { get; private set; }
        public float Steer { get; private set; }
        public bool Grounded { get; private set; } = true;
        public Vector3 Position => _hasTarget ? _targetPosition : transform.position;
        public Quaternion Rotation => _hasTarget ? _targetRotation : transform.rotation;

        public void Begin(CartController cart)
        {
            _cart = cart;
            _body = cart.GetComponent<Rigidbody>();

            _savedDetection = _body.collisionDetectionMode;
            _body.collisionDetectionMode = CollisionDetectionMode.Discrete;
            _body.isKinematic = true;

            _cart.RemoteControlled = true;
            _hasTarget = false;
            Velocity = Vector3.zero;
            enabled = true;
        }

        public void End()
        {
            if (_body != null)
            {
                _body.isKinematic = false;
                _body.collisionDetectionMode = _savedDetection;
            }

            if (_cart != null) _cart.RemoteControlled = false;
            enabled = false;
        }

        public void SetTarget(Vector3 position, Quaternion rotation, Vector3 velocity, float steer, bool grounded)
        {
            _targetPosition = position;
            _targetRotation = rotation;
            Velocity = velocity;
            Steer = steer;
            Grounded = grounded;
            _lastUpdate = Time.time;

            // Erste Meldung: sofort dorthin springen.
            if (!_hasTarget)
            {
                _hasTarget = true;
                if (_body != null)
                {
                    _body.position = position;
                    _body.rotation = rotation;
                }
                transform.SetPositionAndRotation(position, rotation);
            }
        }

        private void FixedUpdate()
        {
            if (!_hasTarget || _body == null) return;

            // Seit der letzten Meldung ist etwas Zeit vergangen: dort steht der Wagen jetzt wohl schon weiter vorn.
            float age = Mathf.Min(0.25f, Time.time - _lastUpdate);
            Vector3 predicted = _targetPosition + Velocity * age;

            Vector3 position;
            Quaternion rotation;

            if ((predicted - _body.position).sqrMagnitude > 36f)
            {
                // Zu weit weg (z.B. nach Zuruecksetzen): nicht gleiten, sondern springen.
                position = predicted;
                rotation = _targetRotation;
            }
            else
            {
                float k = 1f - Mathf.Exp(-14f * Time.fixedDeltaTime);
                position = Vector3.Lerp(_body.position, predicted, k);
                rotation = Quaternion.Slerp(_body.rotation, _targetRotation, k);
            }

            _body.MovePosition(position);
            _body.MoveRotation(rotation);

            if (_cart != null) _cart.SetRemoteMotion(Velocity, Steer, Grounded);
        }
    }
}

using UnityEngine;

namespace DeliveryChaos.Cart
{
    /// <summary>
    /// Rein optische Radbewegung: Die Räder drehen sich passend zum Tempo und die
    /// vorderen schlagen mit der Lenkung ein. Mit der Physik hat das nichts zu tun –
    /// gefahren wird über die Federbeine im CartController.
    /// </summary>
    public class CartVisuals : MonoBehaviour
    {
        [SerializeField] private CartController _cart;

        [Tooltip("Reihenfolge: vorne links, vorne rechts, hinten links, hinten rechts.")]
        [SerializeField] private Transform[] _wheelPivots;
        [SerializeField] private Transform[] _wheelSpinners;
        [SerializeField] private float _wheelRadius = 0.075f;

        [Tooltip("Hinterraeder lenken in der Realitaet kaum, bei Einkaufswaegen aber leicht.")]
        [SerializeField] private float _rearSteerFactor = 0.0f;

        private float _spin;

        private void Update()
        {
            if (_cart == null || _wheelPivots == null || _wheelSpinners == null) return;

            // Winkelgeschwindigkeit = Bahngeschwindigkeit / Radius.
            _spin += _cart.ForwardSpeed / _wheelRadius * Mathf.Rad2Deg * Time.deltaTime;
            _spin = Mathf.Repeat(_spin, 360f);

            float steer = _cart.SteerAngle;

            for (int i = 0; i < _wheelPivots.Length && i < _wheelSpinners.Length; i++)
            {
                if (_wheelPivots[i] == null || _wheelSpinners[i] == null) continue;

                bool front = i < 2;
                float yaw = front ? steer : steer * _rearSteerFactor;

                _wheelPivots[i].localRotation = Quaternion.Euler(0f, yaw, 0f);
                _wheelSpinners[i].localRotation = Quaternion.Euler(_spin, 0f, 0f);
            }
        }
    }
}

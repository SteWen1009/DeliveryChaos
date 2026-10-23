using DeliveryChaos.Cart;
using UnityEngine;
using UnityEngine.AI;

namespace DeliveryChaos.Warehouse
{
    /// <summary>
    /// Computergegner: steuert einen Wagen wie ein Spieler, indem er die Fahreingabe
    /// (CartController.DebugInputOverride) setzt. Den Weg um die Regale findet das NavMesh,
    /// zwei Fuehler-Strahlen weichen Hindernissen und anderen Wagen aus, und bleibt der Wagen
    /// haengen, setzt er kurz zurueck.
    ///
    /// Ziel: ohne Paket das naechste freie Paket (Express-Pakete zaehlen staerker),
    /// mit Paket die Station mit der passenden Zahl.
    /// </summary>
    public class BotDriver : MonoBehaviour
    {
        private WarehouseGame _game;
        private PlayerData _data;
        private CartController _cart;
        private Rigidbody _body;

        private readonly NavMeshPath _path = new NavMeshPath();
        private Vector3[] _corners = new Vector3[0];
        private Vector3 _pathTarget;
        private float _nextRepath;

        private float _skill = 0.9f;
        private float _stuckTime;
        private float _reverseUntil;
        private float _reverseSteer;

        public void Begin(WarehouseGame game, PlayerData data)
        {
            _game = game;
            _data = data;
            _cart = data.Cart;
            _body = data.Body;

            // Jeder Bot faehrt ein bisschen anders gut.
            _skill = Random.Range(0.62f, 0.82f);
            _stuckTime = 0f;
            _reverseUntil = 0f;
            _corners = new Vector3[0];
            _nextRepath = 0f;
            enabled = true;
        }

        /// <summary>Nur fuer Tests: was der Bot gerade vorhat.</summary>
        public string DebugInfo()
        {
            Vector3 target;
            bool has = _data != null && TryGetTarget(out target);
            target = default;
            if (_data != null) TryGetTarget(out target);
            return "Ziel " + (has ? target.ToString("0") : "keins") + ", Wegpunkte " + _corners.Length
                   + ", festgefahren " + _stuckTime.ToString("0.0") + ", rueckwaerts " + (Time.time < _reverseUntil)
                   + ", Eingabe " + (_cart != null && _cart.DebugInputOverride.HasValue ? _cart.DebugInputOverride.Value.ToString("0.00") : "-");
        }

        public void End()
        {
            if (_cart != null) _cart.DebugInputOverride = null;
            enabled = false;
        }

        private void Update()
        {
            if (_game == null || _cart == null) return;

            if (_game.State != RoundState.Playing || !TryGetTarget(out Vector3 target))
            {
                _cart.DebugInputOverride = Vector2.zero;
                return;
            }

            Vector3 position = transform.position;
            UpdatePath(position, target);

            Vector3 waypoint = NextWaypoint(position, target);
            Vector3 toWaypoint = waypoint - position;
            toWaypoint.y = 0f;

            Vector3 forward = transform.forward;
            forward.y = 0f;
            float angle = Vector3.SignedAngle(forward, toWaypoint, Vector3.up);

            // Zurueckgesetzt wird nach dem Festfahren fuer kurze Zeit.
            if (Time.time < _reverseUntil)
            {
                _cart.DebugInputOverride = new Vector2(_reverseSteer, -1f);
                return;
            }

            float steer = Mathf.Clamp(angle / 30f, -1f, 1f) + Avoidance(position);
            steer = Mathf.Clamp(steer, -1f, 1f);

            // Wunschtempo: schnell, solange das Ziel weit weg ist und vor dem Wagen liegt. Kurz vor dem Ziel
            // oder bei schlechter Ausrichtung nur noch Schritttempo - dann dreht die Rangierhilfe den Wagen fast
            // auf der Stelle zum Ziel. (Frueher gab es nur "weniger Gas": Die Bots kamen zu schnell an und
            // kreisten dann um das Paket, ohne es je zu beruehren.)
            float abs = Mathf.Abs(angle);
            float distance = new Vector2(target.x - position.x, target.z - position.z).magnitude;
            float alignment = Mathf.Clamp01(1.15f - abs / 75f);
            float arrive = Mathf.Clamp01(distance / 12f);
            float desired = Mathf.Lerp(2.2f, 17f * _skill, arrive) * Mathf.Lerp(0.25f, 1f, alignment);

            float forwardSpeed = _cart.ForwardSpeed;
            float throttle = Mathf.Clamp((desired - forwardSpeed) * 0.7f, -1f, 1f);

            // Unter Schritttempo nicht rueckwaerts "bremsen": sonst rollt der Wagen in den Rueckwaertsgang.
            if (forwardSpeed < 1.2f && throttle < 0f) throttle = 0f;

            _cart.DebugInputOverride = new Vector2(steer, throttle);

            // Festgefahren? Gas gegeben, aber kaum Bewegung.
            float speed = _body != null ? _body.linearVelocity.magnitude : 0f;
            if (throttle > 0.3f && speed < 0.7f) _stuckTime += Time.deltaTime;
            else _stuckTime = Mathf.Max(0f, _stuckTime - Time.deltaTime);

            if (_stuckTime > 1.3f)
            {
                _stuckTime = 0f;
                _reverseUntil = Time.time + 0.9f;
                _reverseSteer = Random.value < 0.5f ? -1f : 1f;
            }
        }

        private bool TryGetTarget(out Vector3 target)
        {
            target = default;

            if (_data.Carrying != null)
            {
                var station = DeliveryStation.Find(_data.Carrying.Number);
                if (station == null) return false;
                target = station.transform.position;
                return true;
            }

            WarehousePackage best = null;
            float bestScore = float.MaxValue;
            Vector3 from = transform.position;

            foreach (var package in WarehousePackage.All)
            {
                // Jeder hat seine eigenen Pakete: fremde fasst der Bot nicht an.
                if (!package.IsFree || package.Owner != _data.Index) continue;

                // Express-Pakete sind bis zu doppelt so weit weg noch interessant.
                float score = (package.transform.position - from).sqrMagnitude * (package.IsExpress ? 0.25f : 1f);
                if (score < bestScore) { bestScore = score; best = package; }
            }

            if (best == null) return false;
            target = best.transform.position;
            return true;
        }

        private void UpdatePath(Vector3 position, Vector3 target)
        {
            bool targetMoved = (target - _pathTarget).sqrMagnitude > 1f;
            if (Time.time < _nextRepath && !targetMoved) return;

            _nextRepath = Time.time + 0.4f;
            _pathTarget = target;

            if (!NavMesh.SamplePosition(position, out NavMeshHit from, 6f, NavMesh.AllAreas)) return;
            if (!NavMesh.SamplePosition(target, out NavMeshHit to, 6f, NavMesh.AllAreas)) return;

            if (NavMesh.CalculatePath(from.position, to.position, NavMesh.AllAreas, _path)
                && _path.status != NavMeshPathStatus.PathInvalid)
            {
                _corners = _path.corners;
            }
        }

        /// <summary>Der erste Wegpunkt, der weit genug vor dem Wagen liegt (so schneidet er Kurven nicht zu knapp).</summary>
        private Vector3 NextWaypoint(Vector3 position, Vector3 target)
        {
            for (int i = 1; i < _corners.Length; i++)
            {
                Vector3 flat = _corners[i] - position;
                flat.y = 0f;
                if (flat.sqrMagnitude > 3.5f * 3.5f) return _corners[i];
            }

            return target;
        }

        /// <summary>Zwei Fuehler-Strahlen nach vorn links/rechts: trifft einer, lenkt der Wagen zur anderen Seite.</summary>
        private float Avoidance(Vector3 position)
        {
            const float length = 3.5f;
            Vector3 origin = position + Vector3.up * 0.5f;
            Vector3 forward = transform.forward;

            float result = 0f;

            if (Physics.Raycast(origin, Quaternion.Euler(0f, -28f, 0f) * forward, out RaycastHit left, length, ~0, QueryTriggerInteraction.Ignore)
                && left.rigidbody != _body)
                result += 1f - left.distance / length;

            if (Physics.Raycast(origin, Quaternion.Euler(0f, 28f, 0f) * forward, out RaycastHit right, length, ~0, QueryTriggerInteraction.Ignore)
                && right.rigidbody != _body)
                result -= 1f - right.distance / length;

            return result * 1.2f;
        }
    }
}

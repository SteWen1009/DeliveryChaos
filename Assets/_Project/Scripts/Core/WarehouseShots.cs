using System.Collections;
using System.IO;
using DeliveryChaos.Warehouse;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Automatischer Durchlauf der Lagerhalle mit Fotos. Startet nur mit
    /// "-whshots Ordner [Spielerzahl]": Lobby, Countdown, Spiel, Paket aufheben, abliefern, Ranking.
    /// Fehlen Controller, werden zusaetzliche Spielplaetze vorgetaeuscht (nur fuer die Fotos).
    /// </summary>
    public class WarehouseShots : MonoBehaviour
    {
        private string _folder;
        private int _players = 4;
        private int _bots = 0;

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            string[] args = System.Environment.GetCommandLineArgs();

            for (int i = 0; i < args.Length; i++)
            {
                if (args[i] != "-whshots") continue;

                var shots = new GameObject("WarehouseShots").AddComponent<WarehouseShots>();
                shots._folder = i + 1 < args.Length && !args[i + 1].StartsWith("-")
                    ? args[i + 1]
                    : Path.GetFullPath(Path.Combine(Application.dataPath, "..", "shots"));
                if (i + 2 < args.Length && int.TryParse(args[i + 2], out int n)) shots._players = Mathf.Clamp(n, 1, 4);
                if (i + 3 < args.Length && int.TryParse(args[i + 3], out int b)) shots._bots = Mathf.Clamp(b, 0, 4);

                PlayerSlot.DebugMinimumSlots = 4;
                return;
            }
        }

        private IEnumerator Start()
        {
            Directory.CreateDirectory(_folder);

            // Das Programm startet in der Stadt - die Halle wird hier direkt geladen.
            DontDestroyOnLoad(gameObject);
            if (WarehouseGame.Instance == null)
            {
                SceneManager.LoadScene("Warehouse");
                yield return null;
                yield return null;
            }

            yield return new WaitForSecondsRealtime(2.5f);
            var game = WarehouseGame.Instance;
            if (game == null) { Debug.Log("[WH] Keine Lagerhalle in dieser Szene."); Application.Quit(); yield break; }

            yield return Shot("w1_lobby");

            // Lobby einrichten: erst alles abbauen, dann so viele weitere Spieler am PC und Computergegner wie gewuenscht.
            while (game.CountOf(EntryKind.Bot) > 0) game.ChangeBots(-1);
            while (game.CountOf(EntryKind.Local) > 1) game.ChangeExtraLocals(-1);
            while (game.CountOf(EntryKind.Local) < _players) game.ChangeExtraLocals(1);
            for (int i = 0; i < _bots; i++) game.ChangeBots(1);

            string lobby = "";
            foreach (var e in game.Entries) lobby += e.Name + "(" + e.Kind + ", Farbe " + e.Color + ") ";
            Debug.Log("[WH] Lobby: " + lobby);
            yield return new WaitForSecondsRealtime(0.4f);
            yield return Shot("w1b_lobby_voll");

            game.BeginRound();
            Debug.Log("[WH] Runde gestartet mit " + game.Players.Count + " Spielern");

            yield return new WaitForSecondsRealtime(1.2f);
            yield return Shot("w2_countdown");

            while (game.State != RoundState.Playing) yield return null;

            // Spieler 1 faehrt los.
            var first = game.Players[0];

            // Steht die Figur hinter dem Wagen (und nicht im Korb)? Seitenansicht.
            var figure = first.Cart.transform.Find("Player");
            if (figure == null) foreach (var t in first.Cart.GetComponentsInChildren<Transform>()) if (t.name == "Player") figure = t;
            if (figure != null)
            {
                Vector3 local = first.Cart.transform.InverseTransformPoint(figure.position);
                Debug.Log("[WH] Figur im Wagen-Raum: " + local.ToString("0.00") + " (z < 0 = hinter dem Wagen)");
            }

            var sideRig = first.Cart.GetComponentInChildren<DeliveryChaos.Cart.CartCameraRig>();
            sideRig.DebugLook = new Vector2(90f, 25f);
            yield return new WaitForSecondsRealtime(1.2f);
            yield return Shot("w3a_seite");
            sideRig.DebugLook = new Vector2(0f, 0f);
            yield return new WaitForSecondsRealtime(0.8f);
            sideRig.DebugLook = null;

            // Kurve: auf einer freien Bahn (x = 3) erst Tempo holen, dann einlenken - der Wagen soll sich in die Kurve legen.
            Teleport(first, new Vector3(3f, 0.6f, -31f));
            first.Body.rotation = Quaternion.identity;
            first.Cart.transform.rotation = Quaternion.identity;
            yield return new WaitForSecondsRealtime(0.5f);
            first.Cart.DebugInputOverride = new Vector2(0f, 1f);
            yield return new WaitForSecondsRealtime(2.4f);
            first.Cart.DebugInputOverride = new Vector2(1f, 1f);
            yield return new WaitForSecondsRealtime(0.8f);
            var lean = first.Cart.GetComponent<DeliveryChaos.Cart.CartLean>();
            float roll = lean != null && lean.Pivot != null ? Mathf.DeltaAngle(0f, lean.Pivot.localEulerAngles.z) : 0f;
            Debug.Log("[WH] Kurve: Tempo " + first.Body.linearVelocity.magnitude.ToString("0.0") + " m/s, Neigung " + roll.ToString("0.0") + " Grad");
            yield return Shot("w3b_kurve");
            first.Cart.DebugInputOverride = new Vector2(0f, 0f);
            yield return new WaitForSecondsRealtime(0.5f);

            first.Cart.DebugInputOverride = new Vector2(0f, 1f);
            int frames0 = Time.frameCount;
            float real0 = Time.realtimeSinceStartup;
            yield return new WaitForSecondsRealtime(3f);
            Debug.Log("[WH] Bildrate waehrend der Fahrt: " + ((Time.frameCount - frames0) / (Time.realtimeSinceStartup - real0)).ToString("0") + " FPS");
            first.Cart.DebugInputOverride = new Vector2(0f, 0f);
            yield return Shot("w3_spiel");

            // Paket aufheben: Wagen zum naechsten freien Paket versetzen.
            WarehousePackage package = game.NearestOwnPackage(first);
            if (package != null)
            {
                Teleport(first, package.transform.position + Vector3.up * 0.55f);
                yield return new WaitForSecondsRealtime(1.5f);
            }

            Debug.Log("[WH] Spieler 1 traegt: " + (first.Carrying != null ? first.Carrying.Number.ToString() : "nichts"));
            yield return Shot("w4_traegt");

            // Zur passenden Station fahren (versetzen) = abliefern.
            if (first.Carrying != null)
            {
                int number = first.Carrying.Number;

                // Erst zur falschen Station: darf nichts bringen.
                var wrong = DeliveryStation.Find(number % WarehouseColors.StationCount + 1);
                if (wrong != null)
                {
                    Teleport(first, wrong.transform.position + Vector3.up * 0.55f);
                    yield return new WaitForSecondsRealtime(1.0f);
                    Debug.Log("[WH] Falsche Station: Pakete " + first.Delivered + ", traegt noch " + (first.Carrying != null));
                    yield return Shot("w5_falsch");
                }

                var right = DeliveryStation.Find(number);
                Teleport(first, right.transform.position + Vector3.up * 0.55f);
                yield return new WaitForSecondsRealtime(1.2f);
                Debug.Log("[WH] Richtige Station: Pakete " + first.Delivered + ", traegt noch " + (first.Carrying != null));
                yield return Shot("w6_geliefert");
            }

            // Express-Paket: erscheint es, wird es aufgehoben und zaehlt dreifach?
            if (game.DebugSpawnExpress())
            {
                WarehousePackage express = null;
                foreach (var pkg in WarehousePackage.All) if (pkg.IsExpress) express = pkg;
                if (express != null)
                {
                    Teleport(first, express.transform.position + Vector3.up * 0.55f);
                    yield return new WaitForSecondsRealtime(1.5f);
                    Debug.Log("[WH] Express aufgehoben: " + (first.Carrying != null && first.Carrying.IsExpress));
                    yield return Shot("w6b_express");

                    int before = first.Points;
                    var station = DeliveryStation.Find(first.Carrying.Number);
                    Teleport(first, station.transform.position + Vector3.up * 0.55f);
                    yield return new WaitForSecondsRealtime(0.5f);
                    yield return Shot("w6c_popup");
                    yield return new WaitForSecondsRealtime(0.7f);
                    Debug.Log("[WH] Express geliefert: +" + (first.Points - before) + " Punkte, Serie " + first.Streak);
                }
            }

            // Boost-Feld: Hoechsttempo auf dem gleichen Stueck Strecke einmal ueber das Feld (x = 0),
            // einmal daneben (x = 6) - der Unterschied ist der Schub.
            float withPad = 0f, withoutPad = 0f;
            yield return MeasurePeak(first, 0f, v => withPad = v);
            yield return MeasurePeak(first, 6f, v => withoutPad = v);
            Debug.Log("[WH] Boost: Spitzentempo mit Feld " + withPad.ToString("0.0") + " m/s, ohne Feld " + withoutPad.ToString("0.0") + " m/s");

            // Bots eine Weile fahren lassen und schauen, ob sie Punkte machen.
            if (_bots > 0)
            {
                for (int step = 0; step < 8; step++)
                {
                    yield return new WaitForSecondsRealtime(5f);
                    foreach (var bot in game.Players)
                    {
                        if (!bot.IsBot) continue;
                        var driver = bot.Cart.GetComponent<BotDriver>();
                        Debug.Log("[WH] t=" + (step + 1) * 5 + " " + bot.Name + " Pos " + bot.Cart.transform.position.ToString("0")
                                  + " Tempo " + bot.Body.linearVelocity.magnitude.ToString("0.0") + " traegt " + (bot.Carrying != null)
                                  + " Punkte " + bot.Points + " | " + (driver != null ? driver.DebugInfo() : "kein Fahrer"));
                    }
                }
                foreach (var p in game.Players)
                    Debug.Log("[WH] " + p.Name + (p.IsBot ? " (Bot)" : "") + ": " + p.Points + " Punkte, traegt " + (p.Carrying != null) + ", Position " + p.Cart.transform.position);
                yield return Shot("w7_bots");
            }

            // Runde sofort beenden: Zeit abgelaufen, dann das Siegerpodest.
            game.DebugSetTimeLeft(0.5f);
            yield return new WaitForSecondsRealtime(1.6f);
            yield return Shot("w8_zeit_abgelaufen");
            yield return new WaitForSecondsRealtime(3.0f);
            Debug.Log("[WH] Podest aktiv: " + game.PodiumActive);
            yield return Shot("w9_podest");
            yield return new WaitForSecondsRealtime(3.5f);
            yield return Shot("w9b_podest");

            Application.Quit();
        }

        private IEnumerator MeasurePeak(PlayerData player, float x, System.Action<float> result)
        {
            // Feld bei (0, -26) mit Blick nach +z: von weiter hinten losfahren, gleiches Gas.
            Teleport(player, new Vector3(x, 0.6f, -31f));
            player.Body.rotation = Quaternion.identity;
            player.Cart.transform.rotation = Quaternion.identity;
            yield return new WaitForSecondsRealtime(1.2f);

            player.Cart.DebugInputOverride = new Vector2(0f, 0.35f);
            float peak = 0f;
            for (float t = 0f; t < 3.2f; t += Time.deltaTime)
            {
                peak = Mathf.Max(peak, player.Body.linearVelocity.magnitude);
                yield return null;
            }

            player.Cart.DebugInputOverride = new Vector2(0f, 0f);
            result(peak);
        }

        private static WarehousePackage Nearest(Vector3 from)
        {
            WarehousePackage best = null;
            float distance = float.MaxValue;

            foreach (var package in WarehousePackage.All)
            {
                if (!package.IsFree) continue;
                float d = (package.transform.position - from).sqrMagnitude;
                if (d < distance) { distance = d; best = package; }
            }

            return best;
        }

        private static void Teleport(PlayerData player, Vector3 position)
        {
            player.Body.linearVelocity = Vector3.zero;
            player.Body.angularVelocity = Vector3.zero;
            player.Body.position = position;
            player.Cart.transform.position = position;
        }

        private IEnumerator Shot(string name)
        {
            yield return new WaitForEndOfFrame();
            ScreenCapture.CaptureScreenshot(Path.Combine(_folder, name + ".png"));
            yield return new WaitForSecondsRealtime(0.5f);
        }
    }
}

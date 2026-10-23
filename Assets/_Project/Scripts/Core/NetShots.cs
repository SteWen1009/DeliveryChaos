using System.Collections;
using System.IO;
using DeliveryChaos.Warehouse;
using UnityEngine;
using UnityEngine.SceneManagement;

namespace DeliveryChaos.Core
{
    /// <summary>
    /// Automatischer Online-Test: Startet man zwei Programme, eins mit "-netshots Ordner host" und eins
    /// mit "-netshots Ordner join 127.0.0.1", verbinden sie sich, spielen eine Runde (Paket aufheben,
    /// abliefern, Ranking) und schreiben ihre Beobachtungen mit "[NET]" ins Log und Fotos in den Ordner.
    /// </summary>
    public class NetShots : MonoBehaviour
    {
        private string _folder;
        private bool _host;
        private string _address = "127.0.0.1";

        [RuntimeInitializeOnLoadMethod(RuntimeInitializeLoadType.AfterSceneLoad)]
        private static void AutoStart()
        {
            string[] args = System.Environment.GetCommandLineArgs();

            for (int i = 0; i < args.Length; i++)
            {
                if (args[i] != "-netshots") continue;

                var shots = new GameObject("NetShots").AddComponent<NetShots>();
                shots._folder = i + 1 < args.Length ? args[i + 1] : Path.GetFullPath(Path.Combine(Application.dataPath, "..", "netshots"));
                shots._host = i + 2 < args.Length && args[i + 2] == "host";
                if (i + 3 < args.Length) shots._address = args[i + 3];
                return;
            }
        }

        private IEnumerator Start()
        {
            Directory.CreateDirectory(_folder);
            DontDestroyOnLoad(gameObject);

            SceneManager.LoadScene("Warehouse");
            yield return null;
            yield return null;
            yield return new WaitForSecondsRealtime(1.5f);

            var game = WarehouseGame.Instance;
            if (game == null) { Debug.Log("[NET] Keine Lagerhalle."); Application.Quit(); yield break; }

            if (_host) yield return RunHost(game);
            else yield return RunClient(game);

            Debug.Log("[NET] Fertig.");
            Application.Quit();
        }

        // --- Host ---

        private IEnumerator RunHost(WarehouseGame game)
        {
            bool ok = game.StartHosting("Host");
            Debug.Log("[NET] Host gestartet: " + ok + " " + game.Net.LastError);

            // Den Spielcode vom Vermittlungsserver abwarten und fuer den Mitspieler in eine Datei legen.
            float codeWait = 0f;
            while (game.Net.RoomCode == null && codeWait < 25f)
            {
                codeWait += Time.unscaledDeltaTime;
                yield return null;
            }

            Debug.Log("[NET] Host: Spielcode = " + game.Net.RoomCode + ", Server-Status: " + game.Net.RelayStatus
                      + ", direkter Weg moeglich: " + game.Net.DirectJoinPossible);
            if (game.Net.RoomCode != null) File.WriteAllText(Path.Combine(_folder, "code.txt"), game.Net.RoomCode);

            float waited = 0f;
            while (game.Net.Clients.Count == 0 && waited < 90f)
            {
                waited += Time.unscaledDeltaTime;
                yield return null;
            }

            Debug.Log("[NET] Host: verbundene Mitspieler = " + game.Net.Clients.Count);
            yield return new WaitForSecondsRealtime(2f);
            yield return Shot("n1_host_warteraum");

            string lobby = "";
            foreach (var e in game.Entries) lobby += e.Name + "(" + e.Kind + ", Farbe " + e.Color + ") ";
            Debug.Log("[NET] Host: Lobby = " + lobby);

            while (game.CountOf(EntryKind.Bot) > 0) game.ChangeBots(-1);
            game.ChangeBots(1);
            game.BeginRound();

            while (game.State != RoundState.Playing) yield return null;
            Debug.Log("[NET] Host: Runde laeuft, Teilnehmer = " + game.Players.Count);

            var me = game.LocalPlayer;
            me.Cart.DebugInputOverride = new Vector2(0f, 1f);
            yield return new WaitForSecondsRealtime(3f);
            me.Cart.DebugInputOverride = new Vector2(0f, 0f);

            LogPlayers(game, "Host nach 3 s");
            yield return Shot("n2_host_spiel");

            // Dem Mitspieler Zeit geben: aufheben, abliefern.
            yield return new WaitForSecondsRealtime(22f);
            LogPlayers(game, "Host nach 25 s");
            yield return Shot("n3_host_spiel");

            game.DebugSetTimeLeft(0.5f);
            yield return new WaitForSecondsRealtime(4f);
            LogPlayers(game, "Host Ende");
            yield return Shot("n4_host_rangliste");
            yield return new WaitForSecondsRealtime(3f);
        }

        // --- Mitspieler ---

        private IEnumerator RunClient(WarehouseGame game)
        {
            string address = _address;

            // "file:Pfad" = Spielcode aus einer Datei des Hosts lesen (der Code entsteht erst beim Start).
            if (address.StartsWith("file:"))
            {
                string path = address.Substring(5);
                float fileWait = 0f;
                while (!File.Exists(path) && fileWait < 60f)
                {
                    fileWait += Time.unscaledDeltaTime;
                    yield return null;
                }

                yield return new WaitForSecondsRealtime(0.5f);
                address = File.Exists(path) ? File.ReadAllText(path).Trim() : "";
                Debug.Log("[NET] Mitspieler: Spielcode des Hosts = " + address);

                // Spieleliste: taucht das Spiel des Hosts dort auf?
                game.Net.StartBrowsing();
                float listWait = 0f;
                while (listWait < 12f)
                {
                    listWait += Time.unscaledDeltaTime;
                    bool found = false;
                    foreach (var room in game.Net.Browser.Rooms) if (room.Code == address) found = true;
                    if (found) break;
                    yield return null;
                }

                string rooms = "";
                foreach (var room in game.Net.Browser.Rooms)
                    rooms += room.Code + " (" + room.HostName + ", " + room.Players + " Spieler, " + room.Bots + " Bots, " + (room.InLobby ? "Lobby" : "Runde") + ")  ";
                Debug.Log("[NET] Mitspieler: Spieleliste nach " + listWait.ToString("0.0") + " s: " + (rooms.Length > 0 ? rooms : "leer"));
                game.Net.StopBrowsing();
            }

            game.JoinGame(address, "Gast");

            float waited = 0f;
            while ((game.Net.Phase != NetPhase.Connected || game.Net.MyId == 0) && waited < 40f)
            {
                waited += Time.unscaledDeltaTime;
                if (game.Net.Role == NetRole.Offline) break;
                yield return null;
            }

            Debug.Log("[NET] Mitspieler: Phase " + game.Net.Phase + ", Nummer " + game.Net.MyId + ", Fehler: " + game.Net.LastError);
            if (game.Net.Role != NetRole.Client) yield break;

            yield return new WaitForSecondsRealtime(1.2f);
            Debug.Log("[NET] Mitspieler sieht in der Lobby: " + LobbyText(game));

            // Farbe wechseln: der Host darf keine doppelte Farbe zulassen.
            game.CycleOwnColorOnline(1);
            yield return new WaitForSecondsRealtime(1.0f);
            Debug.Log("[NET] Mitspieler nach Farbwechsel: " + LobbyText(game));
            yield return Shot("n1_client_warteraum");

            waited = 0f;
            while ((game.Players.Count == 0 || game.State != RoundState.Playing) && waited < 120f)
            {
                waited += Time.unscaledDeltaTime;
                yield return null;
            }

            var me = game.LocalPlayer;
            Debug.Log("[NET] Mitspieler: Runde laeuft, ich bin " + (me != null ? me.Name : "?") + ", Teilnehmer = " + game.Players.Count);
            if (me == null) yield break;

            // Kurz selbst fahren: der Host muss die Bewegung sehen.
            Vector3 start = me.Cart.transform.position;
            me.Cart.DebugInputOverride = new Vector2(0f, 1f);
            yield return new WaitForSecondsRealtime(2f);
            me.Cart.DebugInputOverride = new Vector2(0f, 0f);
            Debug.Log("[NET] Mitspieler gefahren: " + Vector3.Distance(start, me.Cart.transform.position).ToString("0.0") + " m");
            LogPlayers(game, "Mitspieler nach Fahrt");
            yield return Shot("n2_client_spiel");

            // Paket holen (der Host entscheidet, ob es aufgehoben wird).
            WarehousePackage package = game.NearestOwnPackage(me);
            if (package != null)
            {
                Teleport(me, package.transform.position + Vector3.up * 0.55f);
                yield return new WaitForSecondsRealtime(2f);
            }

            bool carrying = me.Carrying != null;
            Debug.Log("[NET] Mitspieler traegt Paket: " + carrying + (carrying ? " Nummer " + me.Carrying.Number : ""));
            yield return Shot("n3_client_traegt");

            if (carrying)
            {
                var station = DeliveryStation.Find(me.Carrying.Number);
                int before = me.Points;
                Teleport(me, station.transform.position + Vector3.up * 0.55f);
                yield return new WaitForSecondsRealtime(2f);
                Debug.Log("[NET] Mitspieler Punkte: " + before + " -> " + me.Points);
                yield return Shot("n4_client_geliefert");
            }

            while (game.State != RoundState.Finished && game.State != RoundState.Lobby) yield return null;
            yield return new WaitForSecondsRealtime(3.5f);
            LogPlayers(game, "Mitspieler Ende");
            yield return Shot("n5_client_rangliste");
        }

        // --- Helfer ---

        private static void LogPlayers(WarehouseGame game, string title)
        {
            string text = "[NET] " + title + ": Zeit " + game.TimeLeft.ToString("0") + " s, Pakete " + WarehousePackage.All.Count;
            foreach (var p in game.Players)
            {
                text += "\n[NET]    " + p.Name + (p.IsBot ? " (Bot)" : "") + (p.IsRemote ? " [fern]" : " [hier]")
                        + " Punkte " + p.Points + " traegt " + (p.Carrying != null) + " Pos " + p.Cart.transform.position.ToString("0");
            }
            Debug.Log(text);
        }

        private static string LobbyText(WarehouseGame game)
        {
            string text = "";
            foreach (var e in game.Net.LobbyView.Entries)
                text += e.Name + "(Art " + e.Kind + ", Farbe " + e.Color + ") ";
            return text;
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

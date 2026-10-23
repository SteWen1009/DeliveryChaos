using System;
using System.Collections.Generic;
using System.Net.Sockets;
using System.Text;
using System.Threading.Tasks;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    public class MqttMessage
    {
        public string Topic;
        public byte[] Payload;
        public bool Retained;
    }

    /// <summary>
    /// Ein winziger MQTT-3.1.1-Client (nur das, was das Spiel braucht: verbinden, abonnieren, senden,
    /// Last-Will). MQTT ist ein einfaches Nachrichtenprotokoll, das viele kostenlose oeffentliche
    /// Server sprechen. Das Spiel nutzt sie als Vermittler, damit sich Spieler in verschiedenen
    /// Netzwerken finden, ohne Router-Einstellungen oder IP-Adressen. Alles laeuft ohne Threads:
    /// Update() wird aus dem Spiel-Takt aufgerufen.
    /// </summary>
    public class MqttConnection
    {
        public enum Phase { Connecting, WaitingForAck, Ready, Failed, Closed }

        public Phase Status { get; private set; } = Phase.Connecting;
        public string Error { get; private set; }
        public readonly Queue<MqttMessage> Incoming = new Queue<MqttMessage>();

        private readonly string _host;
        private readonly string _clientId;
        private readonly string _willTopic;
        private readonly TcpClient _tcp;
        private readonly Task _connectTask;
        private NetworkStream _stream;

        private readonly List<byte> _pending = new List<byte>();
        private readonly byte[] _buffer = new byte[16384];
        private readonly List<string> _subscriptions = new List<string>();
        private readonly List<byte[]> _queuedPublishes = new List<byte[]>();
        private float _deadline;
        private float _lastSend;
        private ushort _packetId;

        /// <param name="willTopic">
        /// Optional: Bricht die Verbindung unsauber ab (Absturz, Netz weg), loescht der Server dieses Thema
        /// selbst (leere, gespeicherte Nachricht). So bleiben keine Geister-Spiele in der Liste.
        /// </param>
        public MqttConnection(string host, int port, string willTopic = null)
        {
            _host = host;
            _willTopic = willTopic;
            _clientId = "dc" + Guid.NewGuid().ToString("N").Substring(0, 14);

            _tcp = new TcpClient(AddressFamily.InterNetwork);
            _connectTask = _tcp.ConnectAsync(host, port);
            _deadline = Time.unscaledTime + 8f;
        }

        public string Host => _host;

        public void Subscribe(string topic)
        {
            _subscriptions.Add(topic);
            if (Status == Phase.Ready) SendSubscribe(topic);
        }

        public void Publish(string topic, byte[] payload, bool retain = false)
        {
            byte[] packet = BuildPublish(topic, payload, retain);

            if (Status == Phase.Ready) SendRaw(packet);
            else if (Status != Phase.Failed && Status != Phase.Closed && _queuedPublishes.Count < 50) _queuedPublishes.Add(packet);
        }

        public void Update()
        {
            switch (Status)
            {
                case Phase.Connecting:
                    if (_connectTask.IsCompleted)
                    {
                        if (_connectTask.IsFaulted || !_tcp.Connected)
                        {
                            string why = _connectTask.Exception != null && _connectTask.Exception.InnerException != null
                                ? _connectTask.Exception.InnerException.Message
                                : "keine Antwort";
                            Fail(_host + ": " + why);
                            return;
                        }

                        _tcp.NoDelay = true;
                        _stream = _tcp.GetStream();
                        SendConnect();
                        Status = Phase.WaitingForAck;
                        _deadline = Time.unscaledTime + 8f;
                    }
                    else if (Time.unscaledTime > _deadline)
                    {
                        Fail(_host + ": Zeitueberschreitung");
                    }
                    break;

                case Phase.WaitingForAck:
                    Receive();
                    if (Status == Phase.WaitingForAck && Time.unscaledTime > _deadline) Fail(_host + ": keine Bestaetigung");
                    break;

                case Phase.Ready:
                    Receive();
                    // Haelt die Verbindung am Leben, wenn lange nichts gesendet wurde.
                    if (Status == Phase.Ready && Time.unscaledTime - _lastSend > 12f) SendRaw(new byte[] { 0xC0, 0x00 });
                    break;
            }
        }

        public void Close()
        {
            if (Status == Phase.Closed || Status == Phase.Failed) return;

            if (Status == Phase.Ready) SendRaw(new byte[] { 0xE0, 0x00 });
            Status = Phase.Closed;

            try { _stream?.Close(); } catch { }
            try { _tcp.Close(); } catch { }
        }

        // --- Senden ---

        private void SendConnect()
        {
            var body = new List<byte>();
            WriteString(body, "MQTT");
            body.Add(4);                                     // Protokollversion 3.1.1

            byte flags = 0x02;                               // saubere Sitzung
            if (_willTopic != null) flags |= 0x04 | 0x20;    // Last-Will, gespeichert
            body.Add(flags);

            body.Add(0); body.Add(60);                       // Keep-Alive: 60 Sekunden
            WriteString(body, _clientId);

            if (_willTopic != null)
            {
                WriteString(body, _willTopic);
                body.Add(0); body.Add(0);                    // leere Nachricht = loescht den gespeicherten Eintrag
            }

            SendPacket(0x10, body);
        }

        private void SendSubscribe(string topic)
        {
            var body = new List<byte>();
            _packetId++;
            if (_packetId == 0) _packetId = 1;
            body.Add((byte)(_packetId >> 8));
            body.Add((byte)(_packetId & 0xFF));
            WriteString(body, topic);
            body.Add(0);                                     // Dienstguete 0
            SendPacket(0x82, body);
        }

        private static byte[] BuildPublish(string topic, byte[] payload, bool retain)
        {
            var body = new List<byte>();
            WriteString(body, topic);
            body.AddRange(payload);
            return Frame((byte)(0x30 | (retain ? 1 : 0)), body);
        }

        private void SendPacket(byte first, List<byte> body)
        {
            SendRaw(Frame(first, body));
        }

        private static byte[] Frame(byte first, List<byte> body)
        {
            var packet = new List<byte> { first };

            // "Restlaenge" in MQTT-Zahlenschreibweise (7 Bit pro Byte).
            int length = body.Count;
            do
            {
                byte b = (byte)(length % 128);
                length /= 128;
                if (length > 0) b |= 128;
                packet.Add(b);
            }
            while (length > 0);

            packet.AddRange(body);
            return packet.ToArray();
        }

        private void SendRaw(byte[] packet)
        {
            if (_stream == null) return;

            try
            {
                _stream.Write(packet, 0, packet.Length);
                _lastSend = Time.unscaledTime;
            }
            catch (Exception e)
            {
                Fail(_host + ": " + e.Message);
            }
        }

        private static void WriteString(List<byte> target, string text)
        {
            byte[] bytes = Encoding.UTF8.GetBytes(text);
            target.Add((byte)(bytes.Length >> 8));
            target.Add((byte)(bytes.Length & 0xFF));
            target.AddRange(bytes);
        }

        // --- Empfangen ---

        private void Receive()
        {
            try
            {
                while (_stream.DataAvailable)
                {
                    int n = _stream.Read(_buffer, 0, _buffer.Length);
                    if (n <= 0) { Fail(_host + ": Verbindung getrennt"); return; }
                    for (int i = 0; i < n; i++) _pending.Add(_buffer[i]);
                }

                if (_tcp.Client.Poll(0, SelectMode.SelectRead) && _tcp.Client.Available == 0)
                {
                    Fail(_host + ": Verbindung getrennt");
                    return;
                }
            }
            catch (Exception e)
            {
                Fail(_host + ": " + e.Message);
                return;
            }

            ParsePackets();
        }

        private void ParsePackets()
        {
            while (Status == Phase.WaitingForAck || Status == Phase.Ready)
            {
                if (_pending.Count < 2) return;

                int index = 1;
                int remaining = 0;
                int multiplier = 1;

                while (true)
                {
                    if (index >= _pending.Count) return;

                    byte b = _pending[index++];
                    remaining += (b & 127) * multiplier;
                    multiplier *= 128;
                    if ((b & 128) == 0) break;

                    if (index > 4) { Fail(_host + ": ungueltige Nachricht"); return; }
                }

                int total = index + remaining;
                if (_pending.Count < total) return;

                byte first = _pending[0];
                byte[] body = _pending.GetRange(index, remaining).ToArray();
                _pending.RemoveRange(0, total);

                Handle(first, body);
            }
        }

        private void Handle(byte first, byte[] body)
        {
            int type = first >> 4;

            switch (type)
            {
                case 2: // Verbindungsbestaetigung
                    if (body.Length < 2 || body[1] != 0)
                    {
                        Fail(_host + ": Verbindung abgelehnt (Code " + (body.Length > 1 ? body[1] : -1) + ")");
                        return;
                    }

                    Status = Phase.Ready;
                    foreach (string topic in _subscriptions) SendSubscribe(topic);
                    foreach (byte[] packet in _queuedPublishes) SendRaw(packet);
                    _queuedPublishes.Clear();
                    break;

                case 3: // eine Nachricht
                {
                    if (body.Length < 2) return;

                    int qos = (first >> 1) & 3;
                    int topicLength = (body[0] << 8) | body[1];
                    if (body.Length < 2 + topicLength) return;

                    string topic = Encoding.UTF8.GetString(body, 2, topicLength);
                    int offset = 2 + topicLength + (qos > 0 ? 2 : 0);
                    if (offset > body.Length) return;

                    var payload = new byte[body.Length - offset];
                    Buffer.BlockCopy(body, offset, payload, 0, payload.Length);

                    Incoming.Enqueue(new MqttMessage { Topic = topic, Payload = payload, Retained = (first & 1) != 0 });
                    break;
                }

                // 9 = Abo bestaetigt, 13 = Ping-Antwort: nichts zu tun.
            }
        }

        private void Fail(string message)
        {
            if (Status == Phase.Failed || Status == Phase.Closed) return;

            Status = Phase.Failed;
            Error = message;

            try { _stream?.Close(); } catch { }
            try { _tcp.Close(); } catch { }
        }
    }
}

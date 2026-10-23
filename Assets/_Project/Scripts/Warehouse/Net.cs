using System;
using System.Collections.Generic;
using System.IO;
using System.Net.Sockets;
using UnityEngine;

namespace DeliveryChaos.Warehouse
{
    public enum NetRole { Offline, Host, Client }
    public enum NetPhase { Idle, Connecting, Connected }

    /// <summary>Klang, den ein Mitspieler zu einer Meldung hoeren soll.</summary>
    public enum Sfx : byte { None = 0, Pickup = 1, Delivered = 2, Wrong = 3 }

    /// <summary>Nachrichtentypen der Verbindung zwischen Host und Mitspielern.</summary>
    public enum Msg : byte
    {
        Hello = 1,      // Mitspieler -> Host: Name, Protokollversion
        Welcome = 2,    // Host -> Mitspieler: eigene Kennnummer
        Lobby = 3,      // Host -> alle: wer ist in der Wartelobby, Einstellungen
        Start = 4,      // Host -> alle: Runde beginnt (wer faehrt welchen Wagen)
        CartState = 5,  // Mitspieler -> Host: Position des eigenen Wagens
        Snapshot = 6,   // Host -> alle: Zustand der ganzen Runde
        Event = 7,      // Host -> ein Mitspieler: Meldung und Klang
        Impact = 8,     // Mitspieler -> Host: harter Aufprall (Paket verloren?)
        ToLobby = 9,    // Host -> alle: zurueck in die Wartelobby
        Full = 10,      // Host -> Mitspieler: abgelehnt (voll / Runde laeuft)
        Ping = 11,      // Mitspieler -> Host: "ich bin noch da" (ohne Verbindungsabbruch-Erkennung, z.B. ueber den Vermittlungsserver)
        Bye = 12,       // beide Richtungen: ich gehe
        Profile = 13    // Mitspieler -> Host: ich moechte diese Farbe
    }

    // --- Nachrichteninhalt ---

    public class ParticipantInfo
    {
        public int Cart;
        public bool IsBot;
        public string Name;
        public int Color;
        /// <summary>0 = Host, 1..4 = Mitspieler, 255 = Computer.</summary>
        public int ClientId;
    }

    public class StartInfo
    {
        public float Duration;
        public List<ParticipantInfo> Participants = new List<ParticipantInfo>();
    }

    /// <summary>Ein Platz in der Wartelobby: Name, Farbe, Art (0 = am Host-PC, 1 = Mitspieler im Netz, 2 = Computer).</summary>
    public class LobbyEntryInfo
    {
        public string Name;
        public int Color;
        public int Kind;
        public int ClientId = 255;
    }

    public class LobbyInfo
    {
        public List<LobbyEntryInfo> Entries = new List<LobbyEntryInfo>();
        public float Duration;
    }

    public class CartSnap
    {
        public int Cart;
        public Vector3 Position;
        public Quaternion Rotation;
        public Vector3 Velocity;
        public float Steer;
        public bool Grounded;
        public int Points;
        public int Delivered;
        public float LastDelivery;
        public int CarryingId = -1;
    }

    public class PackageSnap
    {
        public int Id;
        public int Number;
        public int Points;
        /// <summary>Wem das Paket gehoert (Nummer des Wagens): Nur der Besitzer darf es aufheben.</summary>
        public int Owner;
        public bool Free;
        public Vector3 Position;
    }

    public class Snapshot
    {
        public RoundState State;
        public float TimeLeft;
        public float Countdown;
        public List<CartSnap> Carts = new List<CartSnap>();
        public List<PackageSnap> Packages = new List<PackageSnap>();
    }

    // --- Lesen und Schreiben ---

    public static class NetIO
    {
        public static void Write(BinaryWriter w, Vector3 v)
        {
            w.Write(v.x); w.Write(v.y); w.Write(v.z);
        }

        public static Vector3 ReadVector3(BinaryReader r)
        {
            return new Vector3(r.ReadSingle(), r.ReadSingle(), r.ReadSingle());
        }

        public static void Write(BinaryWriter w, Quaternion q)
        {
            w.Write(q.x); w.Write(q.y); w.Write(q.z); w.Write(q.w);
        }

        public static Quaternion ReadQuaternion(BinaryReader r)
        {
            return new Quaternion(r.ReadSingle(), r.ReadSingle(), r.ReadSingle(), r.ReadSingle());
        }

        public static byte[] Build(Msg type, Action<BinaryWriter> fill = null)
        {
            var stream = new MemoryStream();
            var writer = new BinaryWriter(stream);
            writer.Write((byte)type);
            fill?.Invoke(writer);
            writer.Flush();
            return stream.ToArray();
        }

        public static void Write(BinaryWriter w, Snapshot s)
        {
            w.Write((byte)s.State);
            w.Write(s.TimeLeft);
            w.Write(s.Countdown);

            w.Write((byte)s.Carts.Count);
            foreach (var c in s.Carts)
            {
                w.Write((byte)c.Cart);
                Write(w, c.Position);
                Write(w, c.Rotation);
                Write(w, c.Velocity);
                w.Write(c.Steer);
                w.Write(c.Grounded);
                w.Write((short)c.Points);
                w.Write((short)c.Delivered);
                w.Write(c.LastDelivery);
                w.Write((short)c.CarryingId);
            }

            w.Write((short)s.Packages.Count);
            foreach (var p in s.Packages)
            {
                w.Write((short)p.Id);
                w.Write((byte)p.Number);
                w.Write((byte)p.Points);
                w.Write((byte)p.Owner);
                w.Write(p.Free);
                Write(w, p.Position);
            }
        }

        public static Snapshot ReadSnapshot(BinaryReader r)
        {
            var s = new Snapshot
            {
                State = (RoundState)r.ReadByte(),
                TimeLeft = r.ReadSingle(),
                Countdown = r.ReadSingle()
            };

            int carts = r.ReadByte();
            for (int i = 0; i < carts; i++)
            {
                s.Carts.Add(new CartSnap
                {
                    Cart = r.ReadByte(),
                    Position = ReadVector3(r),
                    Rotation = ReadQuaternion(r),
                    Velocity = ReadVector3(r),
                    Steer = r.ReadSingle(),
                    Grounded = r.ReadBoolean(),
                    Points = r.ReadInt16(),
                    Delivered = r.ReadInt16(),
                    LastDelivery = r.ReadSingle(),
                    CarryingId = r.ReadInt16()
                });
            }

            int packages = r.ReadInt16();
            for (int i = 0; i < packages; i++)
            {
                s.Packages.Add(new PackageSnap
                {
                    Id = r.ReadInt16(),
                    Number = r.ReadByte(),
                    Points = r.ReadByte(),
                    Owner = r.ReadByte(),
                    Free = r.ReadBoolean(),
                    Position = ReadVector3(r)
                });
            }

            return s;
        }
    }

    /// <summary>
    /// Eine Verbindung zwischen Host und Mitspieler, egal wie sie zustande kommt (direktes TCP oder
    /// ueber den Vermittlungsserver). Nachrichten sind kleine Byte-Pakete (erstes Byte = Msg).
    /// </summary>
    public abstract class NetLink
    {
        public abstract bool Closed { get; }
        public abstract string Remote { get; }
        public abstract void Send(byte[] body);
        /// <summary>Holt neu Angekommenes ab und erkennt getrennte Verbindungen.</summary>
        public abstract void Poll();
        public abstract bool TryRead(out byte[] body);
        public abstract void Close();
    }

    /// <summary>
    /// Eine TCP-Verbindung ohne Threads: Nachrichten werden mit einer 4-Byte-Laenge davor verschickt,
    /// empfangen wird per Poll() im Update. Reicht fuer ein kleines Spiel; TCP kommt problemlos durch
    /// Router mit Portfreigabe und durch VPN-Programme.
    /// </summary>
    public class NetConnection : NetLink
    {
        private readonly TcpClient _client;
        private readonly NetworkStream _stream;
        private readonly List<byte> _pending = new List<byte>();
        private readonly byte[] _buffer = new byte[16384];

        private bool _closed;
        private string _remote;

        public override bool Closed => _closed;
        public override string Remote => _remote;

        public NetConnection(TcpClient client)
        {
            _client = client;
            _client.NoDelay = true;
            _stream = client.GetStream();

            try { _remote = client.Client.RemoteEndPoint?.ToString(); } catch { _remote = "?"; }
        }

        public override void Send(byte[] body)
        {
            if (_closed) return;

            try
            {
                _stream.Write(BitConverter.GetBytes(body.Length), 0, 4);
                _stream.Write(body, 0, body.Length);
            }
            catch
            {
                Close();
            }
        }

        /// <summary>Liest alles, was gerade angekommen ist, in den Zwischenspeicher und erkennt getrennte Verbindungen.</summary>
        public override void Poll()
        {
            if (_closed) return;

            try
            {
                while (_stream.DataAvailable)
                {
                    int n = _stream.Read(_buffer, 0, _buffer.Length);
                    if (n <= 0) { Close(); return; }
                    for (int i = 0; i < n; i++) _pending.Add(_buffer[i]);
                }

                // Lesbar, aber nichts da = die Gegenseite hat getrennt.
                if (_client.Client.Poll(0, SelectMode.SelectRead) && _client.Client.Available == 0)
                    Close();
            }
            catch
            {
                Close();
            }
        }

        public override bool TryRead(out byte[] body)
        {
            body = null;
            if (_pending.Count < 4) return false;

            int length = _pending[0] | (_pending[1] << 8) | (_pending[2] << 16) | (_pending[3] << 24);
            if (length < 1 || length > 1_000_000) { Close(); return false; }
            if (_pending.Count < 4 + length) return false;

            body = _pending.GetRange(4, length).ToArray();
            _pending.RemoveRange(0, 4 + length);
            return true;
        }

        public override void Close()
        {
            if (_closed) return;
            _closed = true;

            try { _stream.Close(); } catch { }
            try { _client.Close(); } catch { }
        }
    }
}

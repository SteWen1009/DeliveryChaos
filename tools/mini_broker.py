"""Winziger MQTT-Broker NUR FÜR TESTS (QoS 0, retained, Wildcards + und #, Last Will).
Start: python tools/mini_broker.py [port]   (Standard 1883, nur 127.0.0.1)
Das Spiel nutzt dann: --broker 127.0.0.1:1883
"""
import asyncio
import sys

clients = {}  # writer -> {"subs": [...], "will": (topic, payload, retain) | None}
retained = {}


def topic_match(sub, topic):
    sp, tp = sub.split("/"), topic.split("/")
    for i, s in enumerate(sp):
        if s == "#":
            return True
        if i >= len(tp):
            return False
        if s != "+" and s != tp[i]:
            return False
    return len(sp) == len(tp)


def enc_len(n):
    out = bytearray()
    while True:
        d = n % 128
        n //= 128
        if n:
            d |= 0x80
        out.append(d)
        if not n:
            break
    return bytes(out)


def publish_packet(topic, payload, retain=False):
    t = topic.encode()
    body = len(t).to_bytes(2, "big") + t + payload
    return bytes([0x30 | (1 if retain else 0)]) + enc_len(len(body)) + body


async def deliver(topic, payload, retain):
    if retain:
        if payload:
            retained[topic] = payload
        else:
            retained.pop(topic, None)
    pkt = publish_packet(topic, payload)
    for w, st in list(clients.items()):
        if any(topic_match(s, topic) for s in st["subs"]):
            try:
                w.write(pkt)
            except Exception:
                pass


async def handle(reader, writer):
    clients[writer] = {"subs": [], "will": None}
    try:
        while True:
            first = (await reader.readexactly(1))[0]
            mult, length = 1, 0
            while True:
                d = (await reader.readexactly(1))[0]
                length += (d & 0x7F) * mult
                mult *= 128
                if not d & 0x80:
                    break
            body = await reader.readexactly(length) if length else b""
            ptype = first >> 4
            if ptype == 1:  # CONNECT
                off = 2 + int.from_bytes(body[0:2], "big")
                off += 1  # Level
                flags = body[off]
                off += 1 + 2  # flags + keepalive
                cl = int.from_bytes(body[off:off + 2], "big")
                off += 2 + cl
                if flags & 0x04:
                    tl = int.from_bytes(body[off:off + 2], "big")
                    wt = body[off + 2:off + 2 + tl].decode()
                    off += 2 + tl
                    pl = int.from_bytes(body[off:off + 2], "big")
                    wp = body[off + 2:off + 2 + pl]
                    clients[writer]["will"] = (wt, wp, bool(flags & 0x20))
                writer.write(bytes([0x20, 0x02, 0x00, 0x00]))
            elif ptype == 8:  # SUBSCRIBE
                pid = body[0:2]
                off = 2
                codes = bytearray()
                while off < len(body):
                    tl = int.from_bytes(body[off:off + 2], "big")
                    topic = body[off + 2:off + 2 + tl].decode()
                    off += 2 + tl + 1
                    clients[writer]["subs"].append(topic)
                    codes.append(0)
                    for t, p in list(retained.items()):
                        if topic_match(topic, t):
                            writer.write(publish_packet(t, p))
                writer.write(bytes([0x90]) + enc_len(2 + len(codes)) + pid + bytes(codes))
            elif ptype == 3:  # PUBLISH
                tl = int.from_bytes(body[0:2], "big")
                topic = body[2:2 + tl].decode()
                payload = body[2 + tl:]
                await deliver(topic, payload, bool(first & 1))
            elif ptype == 12:  # PINGREQ
                writer.write(bytes([0xD0, 0x00]))
            elif ptype == 14:  # DISCONNECT
                clients[writer]["will"] = None
                break
            await writer.drain()
    except (asyncio.IncompleteReadError, ConnectionError):
        pass
    finally:
        will = clients.pop(writer, {}).get("will")
        if will:
            await deliver(will[0], will[1], will[2])
        try:
            writer.close()
        except Exception:
            pass


async def main(port):
    server = await asyncio.start_server(handle, "127.0.0.1", port)
    print("mini_broker läuft auf 127.0.0.1:%d" % port, flush=True)
    async with server:
        await server.serve_forever()


if __name__ == "__main__":
    asyncio.run(main(int(sys.argv[1]) if len(sys.argv) > 1 else 1883))

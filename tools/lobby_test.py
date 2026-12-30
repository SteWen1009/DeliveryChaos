"""Testprogramm statt Steam: spielt Lobby, Freundesliste und Leitung für mehrere Spiele auf einem PC.
Aufruf: python tools/lobby_test.py <port> [verzögerung_ms] [schwankung_ms] [verlust 0..1]
Unzuverlässige Pakete gehen ab und zu verloren und kommen auch einmal durcheinander an, wie im echten Netz."""
import asyncio, json, random, sys

PORT = int(sys.argv[1])
DELAY, JITTER, LOSS = (float(a) for a in (sys.argv[2:5] + ["45", "15", "0.03"][len(sys.argv[2:5]):]))
people, lobbies, count = {}, {}, [1000]


def put(who, msg):
    p = people.get(who)
    if p:
        p["w"].write((json.dumps(msg) + "\n").encode())


def lobby_of(who):
    return next((l for l in lobbies.values() if who in l["members"]), None)


def tell(l, kind="lobby", only=None):
    for m in l["members"]:
        if only is None or m == only:
            put(m, {"t": kind, "lobby": l["id"], "members": l["members"], "owner": l["members"][0], "data": l["data"], "mine": l["mine"]})


def friends():
    for who in people:
        put(who, {"t": "friends", "list": [{"id": o, "name": p["name"], "lobby": (lobby_of(o) or {"id": 0})["id"]} for o, p in people.items() if o != who]})


def leave(who):
    l = lobby_of(who)
    if l:
        l["members"].remove(who)
        l["mine"].pop(str(who), None)
        if l["members"]:
            tell(l)
        else:
            del lobbies[l["id"]]
        friends()


async def client(r, w):
    who = 0
    try:
        while line := await r.readline():
            m = json.loads(line)
            t = m["t"]
            if t == "hello":
                who = int(m["id"])
                people[who] = {"w": w, "name": m["name"]}
                friends()
            elif t == "host":
                leave(who)
                count[0] += 1
                l = lobbies[count[0]] = {"id": count[0], "max": m["max"], "members": [who], "data": m["data"], "mine": {}}
                tell(l, "joined")
                friends()
            elif t == "join":
                l = lobbies.get(int(m["lobby"]))
                if not l or len(l["members"]) >= l["max"]:
                    put(who, {"t": "failed", "why": "Die Runde ist schon voll." if l else "Diese Runde gibt es nicht mehr."})
                else:
                    leave(who)
                    l["members"].append(who)
                    tell(l, "joined", who)
                    tell(l)
                    friends()
            elif t == "leave":
                leave(who)
            elif t in ("data", "mine"):
                l = lobby_of(who)
                if l:
                    (l["data"] if t == "data" else l["mine"].setdefault(str(who), {}))[m["k"]] = m["v"]
                    tell(l)
            elif t == "invite":
                put(int(m["to"]), {"t": "invited", "lobby": lobby_of(who)["id"], "name": people[who]["name"]})
            elif t == "send" and (m["r"] or random.random() > LOSS):
                late = DELAY / 1000 if m["r"] else max(0, random.gauss(DELAY, JITTER)) / 1000
                asyncio.get_running_loop().call_later(late, put, int(m["to"]), {"t": "pkt", "from": who, "d": m["d"]})
    except ConnectionError:
        pass
    leave(who)
    people.pop(who, None)
    friends()


async def main():
    async with await asyncio.start_server(client, "127.0.0.1", PORT) as s:
        await s.serve_forever()

asyncio.run(main())

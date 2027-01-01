extends RefCounted
## Leitung zwischen dem Spiel und seinem Steam-Helfer (steam_host.gd) auf demselben PC: ganze Werte hin und her, ohne zu warten.

const TOO_BIG := 1 << 22

var tcp: StreamPeerTCP
var _in := PackedByteArray()
var _out := PackedByteArray()


func _init(t: StreamPeerTCP) -> void:
	tcp = t


func alive() -> bool:
	return tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED


## So viele Bytes stecken noch fest, weil die andere Seite gerade nicht liest (z. B. beim Laden der Karte).
func waiting() -> int:
	return _out.size()


func send(v: Dictionary) -> void:
	var b := var_to_bytes(v)
	var head := PackedByteArray()
	head.resize(4)
	head.encode_u32(0, b.size())
	_out.append_array(head)
	_out.append_array(b)
	_flush()


func _flush() -> void:
	if _out.is_empty() or not alive():
		return
	var r: Array = tcp.put_partial_data(_out)
	if r[0] == OK and int(r[1]) > 0:
		_out = _out.slice(int(r[1]))


## Alles, was seit dem letzten Mal angekommen ist.
func poll() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	tcp.poll()
	if not alive():
		return out
	_flush()
	var n := tcp.get_available_bytes()
	if n > 0:
		var r: Array = tcp.get_partial_data(n)
		if r[0] == OK:
			_in.append_array(r[1])
	var at := 0
	while _in.size() - at >= 4:
		var len := _in.decode_u32(at)
		if len > TOO_BIG:
			tcp.disconnect_from_host()
			return out
		if _in.size() - at - 4 < len:
			break
		var v: Variant = bytes_to_var(_in.slice(at + 4, at + 4 + len))
		if v is Dictionary:
			out.append(v)
		at += 4 + len
	if at > 0:
		_in = _in.slice(at)
	return out

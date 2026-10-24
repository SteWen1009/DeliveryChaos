class_name MqttClient
extends Node
## Schlanker MQTT-3.1.1-Client über StreamPeerTCP (QoS 0): CONNECT mit Last Will, SUBSCRIBE,
## PUBLISH (auch retained), PINGREQ alle 12 s. Reicht für Spielnachrichten über öffentliche Broker.

signal connected
signal disconnected(reason: String)
signal message(topic: String, payload: PackedByteArray)

const KEEPALIVE := 30
const PING_EVERY := 12.0
const CONNECT_TIMEOUT := 7.0

var host: String = ""
var port: int = 1883
var is_connected_mqtt: bool = false

var _tcp := StreamPeerTCP.new()
var _buf := PackedByteArray()
var _client_id: String = ""
var _will_topic: String = ""
var _will_payload := PackedByteArray()
var _will_retain: bool = false
var _state: int = 0  # 0 aus, 1 TCP verbindet, 2 warte auf CONNACK, 3 verbunden
var _t_state: float = 0.0
var _t_ping: float = 0.0
var _packet_id: int = 1
var _pending_subs: Array[String] = []


func connect_to(h: String, p: int, client_id: String, will_topic: String = "",
		will_payload: PackedByteArray = PackedByteArray(), will_retain: bool = false) -> void:
	close()
	host = h
	port = p
	_client_id = client_id
	_will_topic = will_topic
	_will_payload = will_payload
	_will_retain = will_retain
	_buf.clear()
	var err := _tcp.connect_to_host(host, port)
	if err != OK:
		disconnected.emit("Verbindung zu %s fehlgeschlagen." % host)
		return
	_state = 1
	_t_state = 0.0


func close() -> void:
	if _state >= 3:
		_tcp.put_data(PackedByteArray([0xE0, 0x00]))
	_tcp.disconnect_from_host()
	_state = 0
	is_connected_mqtt = false
	_pending_subs.clear()


func subscribe(topic: String) -> void:
	if _state < 3:
		if topic not in _pending_subs:
			_pending_subs.append(topic)
		return
	var body := PackedByteArray()
	body.append((_packet_id >> 8) & 0xFF)
	body.append(_packet_id & 0xFF)
	_packet_id = (_packet_id % 65000) + 1
	body.append_array(_utf8(topic))
	body.append(0)  # QoS 0
	_send_packet(0x82, body)


func publish(topic: String, payload: PackedByteArray, retain: bool = false) -> void:
	if _state < 3:
		return
	var body := _utf8(topic)
	body.append_array(payload)
	_send_packet(0x30 | (1 if retain else 0), body)


func _utf8(s: String) -> PackedByteArray:
	var b := s.to_utf8_buffer()
	var out := PackedByteArray()
	out.append((b.size() >> 8) & 0xFF)
	out.append(b.size() & 0xFF)
	out.append_array(b)
	return out


func _send_packet(first: int, body: PackedByteArray) -> void:
	var out := PackedByteArray()
	out.append(first)
	var n := body.size()
	while true:
		var d := n % 128
		n = n / 128
		if n > 0:
			d |= 0x80
		out.append(d)
		if n == 0:
			break
	out.append_array(body)
	_tcp.put_data(out)


func _send_connect() -> void:
	var body := PackedByteArray()
	body.append_array(_utf8("MQTT"))
	body.append(4)  # Protokoll-Level 3.1.1
	var flags := 0x02  # clean session
	if _will_topic != "":
		flags |= 0x04
		if _will_retain:
			flags |= 0x20
	body.append(flags)
	body.append((KEEPALIVE >> 8) & 0xFF)
	body.append(KEEPALIVE & 0xFF)
	body.append_array(_utf8(_client_id))
	if _will_topic != "":
		body.append_array(_utf8(_will_topic))
		body.append((_will_payload.size() >> 8) & 0xFF)
		body.append(_will_payload.size() & 0xFF)
		body.append_array(_will_payload)
	_send_packet(0x10, body)


func _process(delta: float) -> void:
	if _state == 0:
		return
	_tcp.poll()
	var st := _tcp.get_status()
	match _state:
		1:
			_t_state += delta
			if st == StreamPeerTCP.STATUS_CONNECTED:
				_state = 2
				_t_state = 0.0
				_send_connect()
			elif st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE or _t_state > CONNECT_TIMEOUT:
				_fail("Keine Verbindung zu %s." % host)
		2, 3:
			if st != StreamPeerTCP.STATUS_CONNECTED:
				_fail("Verbindung zu %s verloren." % host)
				return
			if _state == 2:
				_t_state += delta
				if _t_state > CONNECT_TIMEOUT:
					_fail("%s antwortet nicht." % host)
					return
			var avail := _tcp.get_available_bytes()
			if avail > 0:
				var res := _tcp.get_data(avail)
				if res[0] == OK:
					_buf.append_array(res[1] as PackedByteArray)
					_parse()
			if _state == 3:
				_t_ping += delta
				if _t_ping >= PING_EVERY:
					_t_ping = 0.0
					_tcp.put_data(PackedByteArray([0xC0, 0x00]))


func _fail(reason: String) -> void:
	_tcp.disconnect_from_host()
	var was := _state
	_state = 0
	is_connected_mqtt = false
	if was > 0:
		disconnected.emit(reason)


func _parse() -> void:
	while _buf.size() >= 2:
		var first := _buf[0]
		var mult := 1
		var length := 0
		var idx := 1
		var complete := false
		while idx < _buf.size() and idx < 5:
			var d := _buf[idx]
			length += (d & 0x7F) * mult
			mult *= 128
			idx += 1
			if (d & 0x80) == 0:
				complete = true
				break
		if not complete or _buf.size() < idx + length:
			return
		var body := _buf.slice(idx, idx + length)
		_buf = _buf.slice(idx + length)
		_handle(first, body)


func _handle(first: int, body: PackedByteArray) -> void:
	match first >> 4:
		2:  # CONNACK
			if body.size() >= 2 and body[1] == 0:
				_state = 3
				is_connected_mqtt = true
				_t_ping = 0.0
				for t in _pending_subs:
					subscribe(t)
				_pending_subs.clear()
				connected.emit()
			else:
				_fail("Broker %s hat die Verbindung abgelehnt." % host)
		3:  # PUBLISH
			if body.size() < 2:
				return
			var tl := (body[0] << 8) | body[1]
			if body.size() < 2 + tl:
				return
			var topic := body.slice(2, 2 + tl).get_string_from_utf8()
			var qos := (first >> 1) & 0x03
			var off := 2 + tl + (2 if qos > 0 else 0)
			message.emit(topic, body.slice(off))
		_:
			pass  # SUBACK, PINGRESP ...

extends Node
## オンライン通信（サーバーとのやりとり）
## Hub：名前・フレンド・招待・パーティ・クイックマッチ ／ Room：試合中のメッセージ

signal hub_changed
signal friends_changed
signal info_received(msg: String, extra: String)
signal invite_received(from_name: String, room: String)
signal matched(room: String, team: String, party: String)
signal party_changed
signal party_invite_received(from_name: String, party: String)
signal room_update
signal room_msg(m: Dictionary)
signal room_closed(reason: String)

var CFG := "user://net.cfg"

var server_url := ""
var hub := WebSocketPeer.new()
var hub_state := "off"  # off / connecting / online / error
var want_hub := false
var retry_t := 0.0

var my_id := ""
var secret := ""
var my_name := ""
var my_code := ""
var friends: Array = []
var incoming: Array = []
var outgoing: Array = []

# パーティ（2人以上で「パーティ中」）
var party_id := ""
var party_leader := ""
var party_mode := "5v5"
var party_members: Array = []   # [{id, name, look, online, room, leader}]
var party_invites: Array = []   # まだ返事していない招待 [{from, party}]
var sent_look := ""
var look_t := 0.0

var room: WebSocketPeer
var room_id := ""
var room_state := "off"  # off / connecting / in
var room_host := ""
var room_members: Array = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if OS.get_environment("NEON_PROFILE") != "":
		CFG = "user://net_%s.cfg" % OS.get_environment("NEON_PROFILE")
	var cf := ConfigFile.new()
	if cf.load(CFG) == OK:
		my_id = cf.get_value("net", "id", "")
		secret = cf.get_value("net", "secret", "")
		my_name = cf.get_value("net", "name", "")
		server_url = cf.get_value("net", "server_override", "")
	if server_url == "":
		var sc := ConfigFile.new()
		if sc.load("res://config/server.cfg") == OK:
			server_url = sc.get_value("net", "url", "")
	var env_url := OS.get_environment("NEON_SERVER")
	if env_url != "":
		server_url = env_url
	if my_name == "":
		my_name = "Player%d" % (randi() % 9000 + 1000)


func _save() -> void:
	var cf := ConfigFile.new()
	cf.load(CFG)
	cf.set_value("net", "id", my_id)
	cf.set_value("net", "secret", secret)
	cf.set_value("net", "name", my_name)
	cf.save(CFG)


func has_server() -> bool:
	return server_url.begins_with("ws://") or server_url.begins_with("wss://")


# ------------------------------------------------------------ Hub
func connect_hub() -> void:
	want_hub = true
	if not has_server():
		hub_state = "error"
		hub_changed.emit()
		return
	if hub_state == "online" or hub_state == "connecting":
		return
	hub = WebSocketPeer.new()
	var err := hub.connect_to_url(server_url + "/hub")
	hub_state = "connecting" if err == OK else "error"
	hub_changed.emit()


func send_hub(obj: Dictionary) -> void:
	if hub.get_ready_state() == WebSocketPeer.STATE_OPEN:
		hub.send_text(JSON.stringify(obj))


func set_player_name(n: String) -> void:
	my_name = n.strip_edges().substr(0, 12)
	_save()
	send_hub({"t": "set_name", "name": my_name})


func add_friend(code: String) -> void:
	send_hub({"t": "friend_add", "code": code})


func accept_friend(id: String) -> void:
	send_hub({"t": "friend_accept", "id": id})


func remove_friend(id: String) -> void:
	send_hub({"t": "friend_remove", "id": id})


const MODE_CODES := {"2v2": "a", "5v5": "b", "rank2": "c", "rank5": "d"}


func quick_match(mode := "5v5") -> void:
	send_hub({"t": "quick_match", "mode": mode})


const MAP_CODES := {"city": "p", "harbor": "q", "snow": "r", "ruins": "s"}


func map_of(room: String) -> String:
	# 部屋のIDの2文字目でマップがわかる（なければランダム）
	if room.length() >= 2:
		for m in MAP_CODES:
			if room[1] == MAP_CODES[m]:
				return m
	return "city"


func mode_of(room: String) -> String:
	# 部屋のIDの1文字目でモードがわかる
	for m in MODE_CODES:
		if room.begins_with(MODE_CODES[m]):
			return m
	return "5v5"


func invite(id: String) -> void:
	send_hub({"t": "invite", "to": id})


# ------------------------------------------------------------ パーティ
func in_party() -> bool:
	return party_id != "" and party_members.size() >= 2


func is_party_leader() -> bool:
	return not in_party() or party_leader == my_id


func party_invite(friend_id: String) -> void:
	send_hub({"t": "party_invite", "to": friend_id})


func party_join(pid: String) -> void:
	_drop_invite(pid)
	send_hub({"t": "party_join", "party": pid})


func party_decline(pid: String) -> void:
	_drop_invite(pid)
	send_hub({"t": "party_decline", "party": pid})


func party_leave() -> void:
	send_hub({"t": "party_leave"})


func party_kick(id: String) -> void:
	send_hub({"t": "party_kick", "id": id})


func set_party_mode(mode: String) -> void:
	if in_party() and is_party_leader():
		send_hub({"t": "party_mode", "mode": mode})


func party_others() -> Array:
	# 自分以外のなかま（入った順）
	var out := []
	for m in party_members:
		if m["id"] != my_id:
			out.append(m)
	return out


func _drop_invite(pid: String) -> void:
	for i in range(party_invites.size() - 1, -1, -1):
		if party_invites[i]["party"] == pid:
			party_invites.remove_at(i)


func _on_hub(m: Dictionary) -> void:
	match m.get("t", ""):
		"welcome":
			my_id = m["id"]
			if m.get("secret") != null:
				secret = m["secret"]
			my_name = m["name"]
			my_code = m["code"]
			hub_state = "online"
			sent_look = ""
			_save()
			hub_changed.emit()
			if room_id != "":
				send_hub({"t": "status", "room": room_id})
		"friends":
			friends = m["friends"]
			incoming = m["incoming"]
			outgoing = m["outgoing"]
			friends_changed.emit()
		"name":
			my_name = m["name"]
			hub_changed.emit()
		"match":
			var tm = m.get("team")
			var pt = m.get("party")
			matched.emit(m["room"], tm if tm is String else "", pt if pt is String else "")
		"party":
			var pid = m.get("id")
			if pid is String and pid != "":
				party_id = pid
				party_leader = str(m.get("leader", ""))
				party_mode = str(m.get("mode", "5v5"))
				party_members = m.get("members", [])
			else:
				if in_party() and m.get("kicked", false):
					info_received.emit("party_kicked", "")
				party_id = ""
				party_leader = ""
				party_members = []
			party_changed.emit()
		"party_invite":
			var pid2 := str(m.get("party", ""))
			_drop_invite(pid2)
			party_invites.append({"from": m["from"]["name"], "party": pid2})
			party_invite_received.emit(m["from"]["name"], pid2)
		"invite":
			invite_received.emit(m["from"]["name"], m["room"])
		"info":
			info_received.emit(m.get("msg", ""), m.get("name", ""))
		"error":
			var extra = m.get("name", m.get("n", ""))
			info_received.emit("error_" + str(m.get("msg", "")), str(extra) if extra != null else "")


# ------------------------------------------------------------ Room
func join_room(id: String, skins: String, team := "", party := "") -> void:
	leave_room()
	room_id = id
	room = WebSocketPeer.new()
	var url := "%s/room/%s?id=%s&name=%s&skins=%s&team=%s&party=%s" % [server_url, id, my_id, my_name.uri_encode(), skins.uri_encode(), team, party]
	room.connect_to_url(url)
	room_state = "connecting"
	room_host = ""
	room_members = []
	send_hub({"t": "status", "room": id})


func leave_room() -> void:
	if room != null:
		room.close()
	room = null
	room_id = ""
	room_state = "off"
	room_members = []
	send_hub({"t": "status", "room": null})


func send_room(obj: Dictionary) -> void:
	if room != null and room.get_ready_state() == WebSocketPeer.STATE_OPEN:
		room.send_text(JSON.stringify(obj))


func my_team() -> String:
	for m in room_members:
		if m["id"] == my_id:
			return m["team"]
	return "blue"


func is_host() -> bool:
	return room_host == my_id


# ------------------------------------------------------------ 毎フレーム
func _process(delta: float) -> void:
	# Hub
	hub.poll()
	var hs := hub.get_ready_state()
	if hs == WebSocketPeer.STATE_OPEN:
		if hub_state == "connecting":
			hub_state = "hello"
			send_hub({"t": "hello", "id": my_id, "secret": secret, "name": my_name})
		while hub.get_available_packet_count() > 0:
			var j = JSON.parse_string(hub.get_packet().get_string_from_utf8())
			if j is Dictionary:
				_on_hub(j)
	elif hs == WebSocketPeer.STATE_CLOSED and hub_state != "off" and hub_state != "error":
		hub_state = "error"
		hub_changed.emit()
		retry_t = 3.0
	# 見た目（キャラ）がかわったらパーティのなかまに知らせる
	if hub_state == "online":
		look_t -= delta
		if look_t <= 0.0:
			look_t = 1.0
			if Settings.character != sent_look:
				sent_look = Settings.character
				send_hub({"t": "look", "look": sent_look})
	if want_hub and hub_state == "error" and has_server():
		retry_t -= delta
		if retry_t <= 0.0:
			hub_state = "off"
			connect_hub()
	# Room
	if room != null:
		room.poll()
		var rs := room.get_ready_state()
		if rs == WebSocketPeer.STATE_OPEN:
			while room.get_available_packet_count() > 0:
				var j = JSON.parse_string(room.get_packet().get_string_from_utf8())
				if not (j is Dictionary):
					continue
				var t: String = j.get("t", "")
				if t == "room":
					room_host = str(j["host"])
					room_members = j["members"]
					room_state = "in"
					room_update.emit()
				elif t == "full":
					room_closed.emit("full")
				else:
					room_msg.emit(j)
		elif rs == WebSocketPeer.STATE_CLOSED:
			var was := room_state
			room = null
			room_state = "off"
			if was != "off":
				room_closed.emit("closed")

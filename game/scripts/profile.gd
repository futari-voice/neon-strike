extends Node
## 自分の記録：レベル・カギ・ラップ（ぶきのスキン）・デイリークエスト・ランク
## （スマホやPCの中に保存する）

signal changed

const XP_PER_LEVEL := 500
const START_KEYS := 3
const WEAPON_IDS := ["AR_Rifle", "Shotgun", "Sniper", "Knife"]
# ケースから出るレア度のかくりつ（ノーマルは出ない）
const RARITY_ODDS := [0.0, 70.0, 24.0, 6.0]
# ケースからキャラが出るかくりつ（のこりはラップ）
const CHAR_CHANCE := 0.25
# ダブったときにもらえる経験値
const DUP_XP := [0, 100, 200, 400]
const QUEST_REWARD_KEYS := 1
const QUEST_REWARD_XP := 150
const TIER_SIZE := 300
const TIERS := [
	["ブロンズ", Color(0.85, 0.55, 0.32)],
	["シルバー", Color(0.8, 0.86, 0.94)],
	["ゴールド", Color(1.0, 0.8, 0.25)],
	["プラチナ", Color(0.35, 1.0, 0.85)],
	["ダイヤ", Color(0.45, 0.7, 1.0)],
	["マスター", Color(0.8, 0.4, 1.0)],
	["ネオン", Color(1.0, 0.25, 0.75)],
]
const DIVS := ["III", "II", "I"]
const QUEST_POOL := [
	{"id": "kills", "text": "てきを %d 人たおす", "goals": [10, 15, 20], "ev": "kill"},
	{"id": "heads", "text": "ヘッドショットで %d 人たおす", "goals": [3, 5], "ev": "head"},
	{"id": "wins", "text": "試合に %d 回勝つ", "goals": [1, 2], "ev": "win"},
	{"id": "play", "text": "試合を %d 回あそぶ", "goals": [2, 3], "ev": "match"},
	{"id": "ar", "text": "アサルトで %d 人たおす", "goals": [8], "ev": "kill_AR_Rifle"},
	{"id": "sg", "text": "ショットガンで %d 人たおす", "goals": [5], "ev": "kill_Shotgun"},
	{"id": "sr", "text": "スナイパーで %d 人たおす", "goals": [3], "ev": "kill_Sniper"},
	{"id": "kn", "text": "ナイフで %d 人たおす", "goals": [1], "ev": "kill_Knife"},
	{"id": "duo", "text": "2v2 を %d 回あそぶ", "goals": [1, 2], "ev": "match_2"},
	{"id": "big", "text": "5v5 を %d 回あそぶ", "goals": [1, 2], "ev": "match_5"},
	{"id": "rank", "text": "ランクを %d 回あそぶ", "goals": [1], "ev": "match_rank"},
]

var xp := 0
var keys := START_KEYS
var owned := {}          # ぶきID → [スキン名, ...]
var rp := {"rank2": 0, "rank5": 0}
var stats := {"matches": 0, "wins": 0, "kills": 0, "cases": 0}
var quests: Array = []   # [{id, text, goal, ev, prog, claimed}]
var quest_day := ""
var rerolls := 1
var path := "user://profile.cfg"


func _ready() -> void:
	if OS.get_environment("NEON_PROFILE") != "":
		path = "user://profile_%s.cfg" % OS.get_environment("NEON_PROFILE")
	_load()
	for w in WEAPON_IDS:
		if not owned.has(w):
			owned[w] = ["Default"]
		elif not "Default" in owned[w]:
			owned[w].insert(0, "Default")
	if not owned.has("Char"):
		owned["Char"] = []
	# 持っていないラップをつけていたら、ノーマルにもどす
	var fixed := false
	for w in WEAPON_IDS:
		if not owns(w, Settings.skin_for(w)):
			Settings.weapon_skins[w] = "Default"
			fixed = true
	if not owns("Char", Settings.character):
		Settings.character = "hayato"
		fixed = true
	if fixed:
		Settings.save()
	refresh_quests()
	save()


func _load() -> void:
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return
	xp = int(cf.get_value("p", "xp", 0))
	keys = int(cf.get_value("p", "keys", START_KEYS))
	var o = cf.get_value("p", "owned", {})
	if o is Dictionary:
		for w in o:
			if w in WEAPON_IDS and o[w] is Array:
				owned[w] = (o[w] as Array).filter(func(s): return Mats.SKIN_DEFS.has(s))
			elif w == "Char" and o[w] is Array:
				owned[w] = (o[w] as Array).filter(func(s): return Chars.DEFS.has(s) and not s in Chars.STARTERS)
	var r = cf.get_value("p", "rp", {})
	if r is Dictionary:
		for k in rp:
			rp[k] = maxi(0, int(r.get(k, 0)))
	var s = cf.get_value("p", "stats", {})
	if s is Dictionary:
		for k in stats:
			stats[k] = int(s.get(k, 0))
	var q = cf.get_value("p", "quests", [])
	if q is Array:
		quests = q
	quest_day = str(cf.get_value("p", "quest_day", ""))
	rerolls = int(cf.get_value("p", "rerolls", 1))


func save() -> void:
	var cf := ConfigFile.new()
	cf.set_value("p", "xp", xp)
	cf.set_value("p", "keys", keys)
	cf.set_value("p", "owned", owned)
	cf.set_value("p", "rp", rp)
	cf.set_value("p", "stats", stats)
	cf.set_value("p", "quests", quests)
	cf.set_value("p", "quest_day", quest_day)
	cf.set_value("p", "rerolls", rerolls)
	cf.save(path)
	changed.emit()


# ------------------------------------------------------------ レベル
func level() -> int:
	return 1 + xp / XP_PER_LEVEL


func level_frac() -> float:
	return float(xp % XP_PER_LEVEL) / XP_PER_LEVEL


func add_xp(n: int) -> int:
	# 経験値をたす。レベルが上がった数だけカギをもらえる
	var before := level()
	xp += maxi(0, n)
	var up := level() - before
	keys += up
	return up


# ------------------------------------------------------------ ラップ
func owns(weapon: String, skin: String) -> bool:
	# weapon が "Char" のときは キャラスキン
	if weapon == "Char":
		return skin in Chars.STARTERS or skin in owned.get("Char", [])
	return skin == "Default" or skin in owned.get(weapon, [])


func owned_count() -> int:
	var n: int = Chars.STARTERS.size() + (owned.get("Char", []) as Array).size()
	for w in WEAPON_IDS:
		n += owned.get(w, []).size()
	return n


func total_count() -> int:
	return WEAPON_IDS.size() * Mats.SKIN_DEFS.size() + Chars.DEFS.size()


func equip(weapon: String, skin: String) -> bool:
	if not owns(weapon, skin):
		return false
	if weapon == "Char":
		Settings.character = skin
	else:
		Settings.weapon_skins[weapon] = skin
	Settings.save()
	changed.emit()
	return true


static func item_name(weapon: String, skin: String) -> String:
	if weapon == "Char":
		return Chars.DEFS[skin]["name"]
	return Mats.SKIN_DEFS[skin]["name"]


static func item_rarity(weapon: String, skin: String) -> int:
	if weapon == "Char":
		return Chars.DEFS[skin]["rarity"]
	return Mats.SKIN_DEFS[skin]["rarity"]


static func item_kind(weapon: String, skin: String) -> String:
	# タイルの上に出す小さい文字（ぶきの名前・キャラのしゅるい）
	if weapon == "Char":
		return "キャラ・" + Chars.DEFS[skin]["kind"]
	var i := WEAPON_IDS.find(weapon)
	return Player.WEAPONS[i]["name"] if i >= 0 else weapon


func roll_item() -> Dictionary:
	# ケースの中身をランダムに1つえらぶ（まだもらわない）
	var total := 0.0
	for v in RARITY_ODDS:
		total += v
	var r := randf() * total
	var rarity := 1
	for i in RARITY_ODDS.size():
		if r < RARITY_ODDS[i]:
			rarity = i
			break
		r -= RARITY_ODDS[i]
	if randf() < CHAR_CHANCE:
		var cs := []
		for c in Chars.DEFS:
			if Chars.DEFS[c]["rarity"] == rarity:
				cs.append(c)
		if not cs.is_empty():
			return {"weapon": "Char", "skin": cs.pick_random(), "rarity": rarity}
	var skins := []
	for s in Mats.SKIN_DEFS:
		if Mats.SKIN_DEFS[s]["rarity"] == rarity:
			skins.append(s)
	return {"weapon": WEAPON_IDS.pick_random(), "skin": skins.pick_random(), "rarity": rarity}


func open_case() -> Dictionary:
	# カギを1つ使ってケースをあける
	if keys <= 0:
		return {}
	keys -= 1
	stats["cases"] += 1
	var it := roll_item()
	it["dup"] = owns(it["weapon"], it["skin"])
	it["xp"] = 0
	it["levels"] = 0
	if it["dup"]:
		it["xp"] = DUP_XP[it["rarity"]]
		it["levels"] = add_xp(it["xp"])
	else:
		if not owned.has(it["weapon"]):
			owned[it["weapon"]] = ["Default"]
		owned[it["weapon"]].append(it["skin"])
	save()
	return it


# ------------------------------------------------------------ デイリークエスト
func today() -> String:
	return Time.get_date_string_from_system()


func seconds_to_reset() -> int:
	var t := Time.get_time_dict_from_system()
	return 86400 - (int(t["hour"]) * 3600 + int(t["minute"]) * 60 + int(t["second"]))


func _new_quest(exclude: Array) -> Dictionary:
	var pool := QUEST_POOL.filter(func(q): return not q["id"] in exclude)
	var d: Dictionary = pool.pick_random()
	var goal: int = d["goals"].pick_random()
	return {"id": d["id"], "text": d["text"] % goal, "goal": goal, "ev": d["ev"], "prog": 0, "claimed": false}


func refresh_quests() -> void:
	if quest_day == today() and quests.size() == 3:
		return
	quest_day = today()
	rerolls = 1
	quests = []
	var ids := []
	for i in 3:
		var q := _new_quest(ids)
		ids.append(q["id"])
		quests.append(q)
	save()


func reroll(i: int) -> bool:
	if rerolls <= 0 or i < 0 or i >= quests.size():
		return false
	if quests[i]["prog"] >= quests[i]["goal"]:
		return false
	var ids := quests.map(func(q): return q["id"])
	quests[i] = _new_quest(ids)
	rerolls -= 1
	save()
	return true


func claim(i: int) -> int:
	# 終わったクエストのごほうびをもらう（上がったレベルの数を返す）
	if i < 0 or i >= quests.size():
		return -1
	var q: Dictionary = quests[i]
	if q["claimed"] or q["prog"] < q["goal"]:
		return -1
	q["claimed"] = true
	keys += QUEST_REWARD_KEYS
	var up := add_xp(QUEST_REWARD_XP)
	save()
	return up


func claimable() -> int:
	var n := 0
	for q in quests:
		if not q["claimed"] and q["prog"] >= q["goal"]:
			n += 1
	return n


func _event(ev: String, n := 1) -> Array:
	# クエストを進める。いま終わったクエストの文を返す
	var done := []
	for q in quests:
		if q["ev"] == ev and q["prog"] < q["goal"]:
			q["prog"] = mini(q["goal"], int(q["prog"]) + n)
			if q["prog"] >= q["goal"]:
				done.append(q["text"])
	return done


# ------------------------------------------------------------ 試合のきろく
func note_kill(weapon_id: String, headshot: bool) -> Array:
	stats["kills"] += 1
	var done := _event("kill")
	done += _event("kill_" + weapon_id)
	if headshot:
		done += _event("head")
	save()
	return done


func finish_match(mode: String, result: String, kills: int, heads: int) -> Dictionary:
	# result: "win" / "lose" / "draw" / "leave"
	var m: Dictionary = Game.MODES.get(mode, Game.MODES["5v5"])
	var out := {"mode": mode, "result": result, "xp": 0, "levels": 0, "keys": 0, "quests": [], "ranked": m["ranked"]}
	refresh_quests()
	if result != "leave":
		stats["matches"] += 1
		var gain := 100 + kills * 15 + heads * 10 + (100 if result == "win" else 0)
		out["quests"] += _event("match")
		out["quests"] += _event("match_%d" % m["team"])
		if m["ranked"]:
			out["quests"] += _event("match_rank")
		if result == "win":
			stats["wins"] += 1
			out["quests"] += _event("win")
		out["xp"] = gain
		out["levels"] = add_xp(gain)
		out["keys"] = out["levels"]
	if m["ranked"]:
		var before: Dictionary = rank_info(mode)
		var d := 0
		match result:
			"win":
				d = 20 + mini(kills, 8) * 2
			"lose":
				d = -(22 - mini(kills, 8))
			"draw":
				d = 2
			"leave":
				d = -25
		rp[mode] = maxi(0, rp[mode] + d)
		var after: Dictionary = rank_info(mode)
		out["rp_delta"] = d
		out["rank_before"] = before
		out["rank_after"] = after
	out["level"] = level()
	save()
	return out


# ------------------------------------------------------------ ランク
func rank_info(mode: String) -> Dictionary:
	var p: int = rp.get(mode, 0)
	var tier := mini(p / TIER_SIZE, TIERS.size() - 1)
	var nm: String = TIERS[tier][0]
	var frac := 1.0
	if tier < TIERS.size() - 1:
		var div := (p % TIER_SIZE) / 100
		nm += " " + DIVS[div]
		frac = float(p % 100) / 100.0
	return {"name": nm, "color": TIERS[tier][1], "tier": tier, "rp": p, "frac": frac}


func ranked_difficulty(mode: String) -> int:
	# ボットと戦うランクでは、ランクが上がるほど てきが強くなる
	var t: int = rank_info(mode)["tier"]
	return 0 if t <= 1 else (1 if t <= 3 else 2)

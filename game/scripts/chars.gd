class_name Chars
## キャラスキン：10しゅるい（男・女・ロボット・宇宙飛行士）
## どのキャラも、服の一部がチームの色になる（てき・みかたがわかるように）

const ORDER := ["hayato", "aoi", "robot", "soldier", "street", "twintail", "agent", "ninja", "cyber", "astro"]
const DEFS := {
	"hayato": {"name": "ハヤト", "kind": "男の子", "rarity": 0},
	"aoi": {"name": "アオイ", "kind": "女の子", "rarity": 0},
	"robot": {"name": "ネオンボット", "kind": "ロボット", "rarity": 0},
	"soldier": {"name": "ソルジャー", "kind": "男", "rarity": 1},
	"street": {"name": "ストリート", "kind": "男", "rarity": 1},
	"twintail": {"name": "ツインテール", "kind": "女の子", "rarity": 2},
	"agent": {"name": "エージェント", "kind": "女", "rarity": 2},
	"ninja": {"name": "ニンジャ", "kind": "男", "rarity": 2},
	"cyber": {"name": "サイバー", "kind": "女", "rarity": 3},
	"astro": {"name": "アストロ", "kind": "宇宙飛行士", "rarity": 3},
}
# 最初から使えるキャラ
const STARTERS := ["hayato", "aoi", "robot"]


static func valid(id: String) -> String:
	return id if DEFS.has(id) else "hayato"


static func make(id: String) -> Node3D:
	id = valid(id)
	var p := "res://assets/chars/%s.fbx" % id
	var m: Node3D = load(p).instantiate()
	# ひじから先はうでの子、ひざから下はふとももの子につなぎ直す（関節で曲がるように）
	for pair in [["Bot_ForeArmL", "Bot_ArmL"], ["Bot_ForeArmR", "Bot_ArmR"], ["Bot_ShinL", "Bot_LegL"], ["Bot_ShinR", "Bot_LegR"]]:
		var c := m.find_child(pair[0], true, false) as Node3D
		var par := m.find_child(pair[1], true, false) as Node3D
		if c == null or par == null or c.get_parent() == par:
			continue
		var t: Transform3D = par.transform.affine_inverse() * c.transform
		c.get_parent().remove_child(c)
		par.add_child(c)
		c.transform = t
	return m

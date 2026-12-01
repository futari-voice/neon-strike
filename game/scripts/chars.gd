class_name Chars
## キャラスキン：10しゅるい
## モデルは Quaternius「Ultimate Modular Men / Women」（CC0）。assets/people/CREDITS.md
## キャラの ID は前と同じ（セーブデータの「持っているキャラ」がそのまま使えるように）

const ORDER := ["hayato", "aoi", "robot", "soldier", "street", "twintail", "agent", "ninja", "cyber", "astro"]
const DEFS := {
	"hayato": {"name": "ハヤト", "kind": "ストライカー", "rarity": 0, "file": "hoodie"},
	"aoi": {"name": "アオイ", "kind": "スカウト", "rarity": 0, "file": "woman_casual"},
	"robot": {"name": "ケンジ", "kind": "ルーキー", "rarity": 0, "file": "casual"},
	"soldier": {"name": "ゴウ", "kind": "エンジニア", "rarity": 1, "file": "worker"},
	"street": {"name": "カイ", "kind": "サーファー", "rarity": 1, "file": "beach"},
	"twintail": {"name": "ユズ", "kind": "パンク", "rarity": 2, "file": "punk"},
	"agent": {"name": "ミオ", "kind": "ディーバ", "rarity": 2, "file": "woman_formal"},
	"ninja": {"name": "リン", "kind": "ストリート", "rarity": 2, "file": "punk_red"},
	"cyber": {"name": "ブラボー", "kind": "特殊部隊", "rarity": 3, "file": "swat"},
	"astro": {"name": "クロウ", "kind": "エージェント", "rarity": 3, "file": "suit"},
}
# 最初から使えるキャラ
const STARTERS := ["hayato", "aoi", "robot"]


static func valid(id: String) -> String:
	return id if DEFS.has(id) else "hayato"


## アニメつきのキャラを作る（Rig）
static func make(id: String) -> Rig:
	id = valid(id)
	return Rig.make("res://assets/people/%s.glb" % DEFS[id]["file"])

extends Node
## アップデートの確認と自動アップデート
##  ・ゲームの版（バージョン）は res://config/version.cfg に書いてある（GitHub Actions が自動で書く）
##  ・サイトの version.json を見て、新しい版があればロビーで知らせる
##  ・Windows：新しい .exe をダウンロードして、入れかえて、自動で再起動
##  ・Android：新しい .apk のダウンロードページをひらく

signal found(info: Dictionary)
signal progress(frac: float)
signal failed(msg: String)
signal ready_to_restart

const SITE := "https://futari-voice.github.io/neon-strike/"
const VERSION_URL := SITE + "version.json"
const API_URL := "https://api.github.com/repos/futari-voice/neon-strike/releases/latest"
const DL_BASE := "https://github.com/futari-voice/neon-strike/releases/latest/download/"
const MIN_EXE_SIZE := 5 * 1024 * 1024

var version := "dev"
var build := 0
var latest := {}          # {"version": "1.0.12", "build": 12, "exe": url, "apk": url, "notes": ""}
var checked := false
var popup_shown := false
var downloading := false
var _http: HTTPRequest
var _dl: HTTPRequest
var _new_path := ""


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load("res://config/version.cfg") == OK:
		version = str(cf.get_value("app", "version", "dev"))
		build = int(cf.get_value("app", "build", 0))
	if OS.get_environment("NEON_FAKE_BUILD") != "":
		build = int(OS.get_environment("NEON_FAKE_BUILD"))
		version = "1.0.%d" % build
	set_process(false)
	_cleanup_old()


## ロビーの右下に出す文字
func label() -> String:
	return "v" + version if build > 0 else "DEV BUILD"


func has_update() -> bool:
	return not latest.is_empty() and int(latest.get("build", 0)) > build


## 新しい版があるか しらべる（1回の起動で1回だけ）
func check() -> void:
	if checked:
		if has_update():
			found.emit(latest)
		return
	if build <= 0 and OS.get_environment("NEON_UPDATE_URL") == "":
		return   # 自分で作った開発版は しらべない
	checked = true
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	add_child(_http)
	_http.request_completed.connect(_on_site_done)
	var url := OS.get_environment("NEON_UPDATE_URL")
	if url == "":
		url = VERSION_URL
	if _http.request(url + "?t=%d" % int(Time.get_unix_time_from_system())) != OK:
		_ask_api()


func _on_site_done(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var d = JSON.parse_string(body.get_string_from_utf8())
		if d is Dictionary and d.has("build"):
			_got(parse_site(d))
			return
	_ask_api()


## サイトがまだ無いときは GitHub の Releases を直接見る
func _ask_api() -> void:
	if _http == null or OS.get_environment("NEON_UPDATE_URL") != "":
		return
	for c in _http.request_completed.get_connections():
		_http.request_completed.disconnect(c["callable"])
	_http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		if result == HTTPRequest.RESULT_SUCCESS and code == 200:
			var d = JSON.parse_string(body.get_string_from_utf8())
			if d is Dictionary:
				_got(parse_release(d)))
	_http.request(API_URL, ["User-Agent: NeonStrike", "Accept: application/vnd.github+json"])


static func parse_site(d: Dictionary) -> Dictionary:
	var b := int(d.get("build", 0))
	return {"version": str(d.get("version", "1.0.%d" % b)), "build": b,
		"exe": str(d.get("exe", DL_BASE + "NeonStrike.exe")), "apk": str(d.get("apk", DL_BASE + "NeonStrike.apk")),
		"notes": str(d.get("notes", ""))}


## タグ名（v1.0.12 や build-12）から番号をとりだす
static func parse_release(d: Dictionary) -> Dictionary:
	var tag := str(d.get("tag_name", ""))
	var num := tag.get_slice("-", 1) if tag.begins_with("build-") else tag.get_slice(".", tag.get_slice_count(".") - 1)
	var b := int(num) if num.is_valid_int() else 0
	var info := {"version": tag.trim_prefix("v") if tag.begins_with("v") else "1.0.%d" % b, "build": b,
		"exe": DL_BASE + "NeonStrike.exe", "apk": DL_BASE + "NeonStrike.apk", "notes": str(d.get("body", ""))}
	for a in d.get("assets", []):
		var n := str(a.get("name", ""))
		if n.ends_with(".exe"):
			info["exe"] = str(a.get("browser_download_url", info["exe"]))
		elif n.ends_with(".apk"):
			info["apk"] = str(a.get("browser_download_url", info["apk"]))
	return info


func _got(info: Dictionary) -> void:
	if int(info.get("build", 0)) <= 0:
		return
	latest = info
	print("アップデート確認: いま %d / さいしん %d" % [build, int(info["build"])])
	if has_update():
		found.emit(latest)


## ボタン1つで自動アップデートできるか（Windows だけ）
func can_self_update() -> bool:
	return OS.get_name() == "Windows" and not OS.has_feature("editor")


func start_update() -> void:
	if not has_update():
		return
	match OS.get_name():
		"Windows":
			_download_exe()
		"Android":
			OS.shell_open(str(latest.get("apk", DL_BASE + "NeonStrike.apk")))
		_:
			OS.shell_open(SITE)


func _download_exe(target := "") -> void:
	if downloading:
		return
	var exe := OS.get_executable_path()
	_new_path = target if target != "" else exe.get_base_dir().path_join(exe.get_file().get_basename() + "_new.exe")
	# このフォルダに書きこめるか ためす（書けないときはサイトをひらく）
	var f := FileAccess.open(_new_path, FileAccess.WRITE)
	if f == null:
		failed.emit("このフォルダには書き込めないため、自動アップデートできません。公式サイトからダウンロードしてください")
		OS.shell_open(SITE)
		return
	f.close()
	downloading = true
	_dl = HTTPRequest.new()
	_dl.download_file = _new_path
	_dl.use_threads = true
	_dl.timeout = 0.0
	add_child(_dl)
	_dl.request_completed.connect(_on_exe_done)
	if _dl.request(str(latest.get("exe", DL_BASE + "NeonStrike.exe"))) != OK:
		_fail("ダウンロードを開始できませんでした")
		return
	set_process(true)


func _process(_d: float) -> void:
	if _dl != null and downloading:
		var total := _dl.get_body_size()
		if total > 0:
			progress.emit(clampf(float(_dl.get_downloaded_bytes()) / total, 0.0, 1.0))


func _on_exe_done(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray) -> void:
	set_process(false)
	downloading = false
	var size := 0
	var f := FileAccess.open(_new_path, FileAccess.READ)
	if f != null:
		size = f.get_length()
		f.close()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200 or size < MIN_EXE_SIZE:
		_fail("ダウンロードに失敗しました（%d / %d）" % [result, code])
		return
	progress.emit(1.0)
	ready_to_restart.emit()


## 入れかえて 再起動する
##  Windows は「動いている .exe の名前をかえる」ことはできるので、
##  いまの .exe → _old.exe にして、新しい .exe をもとの名前にする
func restart() -> void:
	var exe := OS.get_executable_path()
	# ウイルスチェックが ファイルを少しのあいだ つかんでいることがあるので、何回かためす
	for i in 10:
		if swap(exe, _new_path):
			OS.create_process(exe, [])
			get_tree().quit()
			return
		await get_tree().create_timer(0.5).timeout
	_fail("ファイルの置き換えに失敗しました。公式サイトからダウンロードしてください")
	OS.shell_open(SITE)


static func old_path(exe: String) -> String:
	return exe.get_base_dir().path_join(exe.get_file().get_basename() + "_old.exe")


static func swap(exe: String, new_exe: String) -> bool:
	var old := old_path(exe)
	if FileAccess.file_exists(old):
		DirAccess.remove_absolute(old)
	if DirAccess.rename_absolute(exe, old) != OK:
		return false
	if DirAccess.rename_absolute(new_exe, exe) != OK:
		DirAccess.rename_absolute(old, exe)   # もとにもどす
		return false
	return true


func _fail(msg: String) -> void:
	downloading = false
	set_process(false)
	if _new_path != "" and FileAccess.file_exists(_new_path):
		DirAccess.remove_absolute(_new_path)
	failed.emit(msg)


## 前のアップデートで のこった古い .exe をけす
func _cleanup_old() -> void:
	if OS.get_name() != "Windows" or OS.has_feature("editor"):
		return
	var exe := OS.get_executable_path()
	for p in [old_path(exe), exe.get_base_dir().path_join(exe.get_file().get_basename() + "_new.exe")]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)
	# 古いほうが まだ終わっていなかったときのために、少しあとでもう一回
	get_tree().create_timer(5.0).timeout.connect(func():
		if FileAccess.file_exists(old_path(exe)):
			DirAccess.remove_absolute(old_path(exe)))

extends SceneTree
## headless の自動テスト。実行:
##   Godot --headless --path . --script res://tests/headless_test.gd
## 最後に TEST OK / TEST FAIL を出す。ゲーム本体からは使わない。

const TEST_SAVE := "user://test_save.json"

var failures: Array = []


func check(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)
		print("  NG: ", msg)


func _initialize() -> void:
	print("=== 第1回テスト ===")
	test_fmt()
	test_same_seed()
	test_presets()
	test_long_run()
	test_save_load()
	test_bad_files()
	# 画面のテストはノードの _ready が済んだ次のフレームで行う
	_main = load("res://main.tscn").instantiate()
	root.add_child(_main)


var _main = null
var _done := false
var _frames := 0


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 1:
		test_ui_smoke()
	elif _frames >= 3 and not _done:
		_done = true
		finish()
	return false


func finish() -> void:
	if _main != null:
		check(_main.game != null and int(_main.game.state["time"]["month"]) == 6, "画面から2ヶ月進む")
		_main.queue_free()
		_main = null
	if failures.is_empty():
		print("TEST OK")
		quit(0)
	else:
		print("失敗: %d件" % failures.size())
		print("TEST FAIL")
		quit(1)


# --- 第1回 ---

func test_fmt() -> void:
	print("- 数値の書式")
	check(UiTheme.fmt_num(1234567) == "1,234,567", "fmt_num 1234567")
	check(UiTheme.fmt_num(-9876) == "-9,876", "fmt_num -9876")
	check(UiTheme.fmt_num(0) == "0", "fmt_num 0")
	check(UiTheme.fmt_num(999) == "999", "fmt_num 999")
	check(UiTheme.fmt_num(1000) == "1,000", "fmt_num 1000")
	check(UiTheme.fmt_date(1, 4) == "1年4月", "fmt_date")
	check(UiTheme.fmt_yen_short(212549900000000.0) == "212.5兆円", "fmt_yen_short 兆")
	check(UiTheme.fmt_yen_short(756600000000.0) == "7,566億円", "fmt_yen_short 億")


func test_same_seed() -> void:
	print("- 同じシードで同じ国になる")
	var cfg := GameState.default_config()
	GameState.apply_scale_preset(cfg, "国家")
	var a := GameState.new()
	a.new_game(cfg, 12345)
	var b := GameState.new()
	b.new_game(cfg, 12345)
	check(a.total_population() == b.total_population(), "人口合計が同じ")
	check(a.state["parties"].size() == b.state["parties"].size(), "政党数が同じ")
	check(a.state["corporations"].size() == b.state["corporations"].size(), "企業数が同じ")
	check(a.to_json_string() == b.to_json_string(), "state全体が同じ")
	check(a.total_population() == 10000000, "人口合計=設定人口")
	check(int(a.state["nation"]["population"]) == 10000000, "nation.population=設定人口")
	check(_seat_sum(a) == int(a.state["config"]["election"]["seats"]), "議席合計=定数")
	var c := GameState.new()
	c.new_game(cfg, 999)
	check(c.to_json_string() != a.to_json_string(), "別シードなら別の国")


func _seat_sum(g: GameState) -> int:
	var s := 0
	for p in g.state["parties"]:
		s += int(p["seats"])
	return s


func _support_sum(g: GameState) -> float:
	var s := 0.0
	for p in g.state["parties"]:
		s += float(p["support"])
	return s


func test_presets() -> void:
	print("- 全プリセットが生成結果に反映される")
	var seed_v := 100
	for wp in GameState.WORLD_PRESET_NAMES:
		for sp in GameState.SCALE_PRESET_NAMES:
			var cfg := GameState.default_config()
			GameState.apply_world_preset(cfg, wp)
			GameState.apply_scale_preset(cfg, sp)
			var g := GameState.new()
			g.new_game(cfg, seed_v)
			seed_v += 1
			var s: Dictionary = GameState.scale_presets()[sp]
			var tag := "%s/%s" % [wp, sp]
			check(g.total_population() == int(s["population"]), tag + " 人口")
			check(g.state["cities"].size() == int(s["cities"]), tag + " 都市数")
			check(g.state["regions"].size() == mini(int(s["regions"]), int(s["cities"])), tag + " 地方数")
			check(g.state["corporations"].size() == int(s["corporations"]), tag + " 企業数")
			check(g.state["parties"].size() == int(s["parties"]), tag + " 政党数")
			check(_seat_sum(g) == int(s["seats"]), tag + " 議席合計")
			check(absf(_support_sum(g) - 100.0) < 0.01, tag + " 支持率合計100")
			var names := {}
			for c in g.state["cities"]:
				names[c["name"]] = true
			check(names.size() == g.state["cities"].size(), tag + " 都市名の重複なし")
			var cn := {}
			for c in g.state["corporations"]:
				cn[c["name"]] = true
			check(cn.size() == g.state["corporations"].size(), tag + " 社名の重複なし")
			var regions_used := {}
			for c in g.state["cities"]:
				regions_used[int(c["region_id"])] = true
			check(regions_used.size() == g.state["regions"].size(), tag + " 全地方に都市がある")
			if wp != "カスタム":
				var w: Dictionary = GameState.world_presets()[wp]
				check(bool(g.state["config"]["world"]["guns"]) == bool(w["guns"]), tag + " 銃の有無")
				check(str(g.state["map"]["terrain"]) == str(w["terrain"]), tag + " 地形")
				var ind: Dictionary = g.state["config"]["scale"]["industry"]
				check(int(ind["agri"]) + int(ind["manu"]) + int(ind["service"]) + int(ind["it"]) == 100, tag + " 産業構成の合計100")
				if int(w["industry"]["it"]) == 0:
					var it_count := 0
					for c in g.state["corporations"]:
						if GameState.INDUSTRY_SECTOR.get(c["industry"], "") == "it":
							it_count += 1
					check(it_count == 0, tag + " IT比率0ならIT企業なし")
	# 文化圏 → 名前
	var cfg2 := GameState.default_config()
	GameState.apply_world_preset(cfg2, "現代・アメリカ型")
	var g2 := GameState.new()
	g2.new_game(cfg2, 7)
	check(not str(g2.state["cities"][0]["name"]).ends_with("市"), "欧米風の都市名")
	check(str(g2.state["nation"]["name"]).ends_with("共和国"), "欧米風の国名（議院内閣制）")
	GameState.apply_regime_preset(cfg2, "大統領制")
	g2.new_game(cfg2, 7)
	check(str(g2.state["nation"]["name"]).ends_with("合衆国"), "大統領制の国名")
	var cfg3 := GameState.default_config()
	check(str(GameState.default_config()["player"]["name"]) == "佐藤 一郎", "プレイヤー名の初期値")
	# 地形
	cfg3["world"]["terrain"] = "内陸"
	var g3 := GameState.new()
	g3.new_game(cfg3, 8)
	check(g3.state["map"]["land"].size() == 4, "内陸の地図")
	cfg3["world"]["terrain"] = "島国"
	g3.new_game(cfg3, 8)
	check(g3.state["map"]["land"].size() == 72, "島国の地図")
	var poly := g3.land_polygon()
	var inside := true
	for c in g3.state["cities"]:
		if not Geometry2D.is_point_in_polygon(Vector2(float(c["x"]), float(c["y"])), poly):
			inside = false
	check(inside, "都市は島の中にある")
	# 政体
	for rp in GameState.REGIME_PRESET_NAMES:
		var cfg4 := GameState.default_config()
		GameState.apply_regime_preset(cfg4, rp)
		var g4 := GameState.new()
		g4.new_game(cfg4, 9)
		check(_seat_sum(g4) == int(cfg4["election"]["seats"]), rp + " 議席合計")
		check(not g4.ruling_party().is_empty(), rp + " 与党がある")
		if rp != "カスタム":
			check(bool(g4.state["config"]["regime"]["has_elections"]) == bool(GameState.regime_presets()[rp]["has_elections"]), rp + " 選挙の有無")
			var p0: Dictionary = g4.state["parties"][0]
			check(absi(int(p0["ideology"]["econ"]) - int(GameState.regime_presets()[rp]["econ"])) <= 25, rp + " 政党の経済軸が国の軸±25")
	var cfg5 := GameState.default_config()
	GameState.apply_regime_preset(cfg5, "独裁")
	var g5 := GameState.new()
	g5.new_game(cfg5, 10)
	check(int(g5.ruling_party()["seats"]) == int(cfg5["election"]["seats"]), "独裁は与党が全議席")
	# 選挙制度の自由設定
	var cfg6 := GameState.default_config()
	cfg6["election"]["seats"] = 123
	cfg6["scale"]["parties"] = 7
	var g6 := GameState.new()
	g6.new_game(cfg6, 11)
	check(_seat_sum(g6) == 123, "定数123の議席合計")
	check(g6.state["parties"].size() == 7, "政党数7")
	# カスタム値の反映（範囲外は丸める）
	var cfg7 := GameState.default_config()
	cfg7["scale"]["population"] = 123456
	cfg7["scale"]["cities"] = 99
	cfg7["scale"]["corporations"] = 5
	cfg7["scale"]["industry"] = {"agri": 1, "manu": 1, "service": 1, "it": 1}
	var g7 := GameState.new()
	g7.new_game(cfg7, 12)
	check(g7.total_population() == 123456, "自由設定の人口")
	check(g7.state["cities"].size() == 30, "都市数は30に丸める")
	check(g7.state["corporations"].size() == 10, "企業数は10に丸める")
	check(int(g7.state["config"]["scale"]["industry"]["agri"]) == 25, "産業構成の正規化")
	# プレイヤー
	for role in GameState.ROLE_NAMES:
		for diff in GameState.DIFFICULTIES:
			var cfg8 := GameState.default_config()
			GameState.apply_role_preset(cfg8, role)
			cfg8["difficulty"] = diff
			cfg8["player"]["city_index"] = 3
			var g8 := GameState.new()
			g8.new_game(cfg8, 13)
			var mult: float = {"easy": 2.0, "normal": 1.0, "hard": 0.5}[diff]
			var expect: float = float(GameState.role_presets()[role]["cash"]) * mult
			check(is_equal_approx(float(g8.state["player"]["cash"]), expect), "%s/%s 初期資金" % [role, diff])
			check(int(g8.state["player"]["skills"]["study"]) == int(GameState.role_presets()[role]["skills"][0]), role + " 学力")
			check(int(g8.state["player"]["city_id"]) == 3, role + " 出身都市")


func test_long_run() -> void:
	print("- 100年分 tick しても例外なし")
	var cfg := GameState.default_config()
	GameState.apply_scale_preset(cfg, "大国")
	var g := GameState.new()
	g.new_game(cfg, 4242)
	var t0 := Time.get_ticks_msec()
	for i in range(1200):
		g.tick()
	print("  1200ヶ月: %d ms" % (Time.get_ticks_msec() - t0))
	check(int(g.state["time"]["year"]) == 101 and int(g.state["time"]["month"]) == 4, "年月が100年進む")
	check(g.state["history"]["snapshots"].size() == 100, "年次スナップショット100件")
	check(g.state["log"].size() <= GameState.LOG_MAX, "ログの上限")
	check(absf(_support_sum(g) - 100.0) < 0.01, "支持率合計100（100年後）")
	check(int(g.state["nation"]["population"]) == g.total_population(), "人口の整合")


func test_save_load() -> void:
	print("- セーブ→ロードで元に戻る")
	var cfg := GameState.default_config()
	GameState.apply_scale_preset(cfg, "県")
	var g := GameState.new()
	g.new_game(cfg, 777)
	for i in range(30):
		g.tick()
	var before := g.to_json_string()
	check(g.save_to_path(TEST_SAVE) == "", "保存できる")
	var h := GameState.new()
	var err := h.load_from_path(TEST_SAVE)
	check(err == "", "読み込める: " + err)
	check(int(h.state["time"]["year"]) == int(g.state["time"]["year"]) and int(h.state["time"]["month"]) == int(g.state["time"]["month"]), "同じ年月")
	check(typeof(h.state["time"]["year"]) == TYPE_INT, "年は int")
	check(typeof(h.state["cities"][0]["pop"]) == TYPE_INT, "人口は int")
	check(typeof(h.state["parties"][0]["seats"]) == TYPE_INT, "議席は int")
	var diff := deep_diff(g.state, h.state, "state")
	check(diff == "", "同じ数値に戻る（state全体）" + diff)
	var k := GameState.new()
	k.load_from_string(before)
	check(deep_diff(h.state, k.state, "state") == "", "同じ文字列から読めば同じ")
	# 乱数の続きも同じ
	for i in range(24):
		g.tick()
		h.tick()
	check(str(g.rng.state) == str(h.rng.state), "ロード後の乱数の続きが同じ")
	var diff2 := deep_diff(g.state, h.state, "state")
	check(diff2 == "", "ロード後に2年進めても同じ" + diff2)
	check(GameState.read_summary(TEST_SAVE) != "", "セーブの要約")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE))


## 2つの値を比べる。int/文字列/真偽は完全一致、float は誤差1e-9まで（JSONの小数の最下位ビットの差は許す）
func deep_diff(a, b, path: String) -> String:
	if typeof(a) != typeof(b):
		return " / 型が違う: %s (%s と %s)" % [path, type_string(typeof(a)), type_string(typeof(b))]
	match typeof(a):
		TYPE_DICTIONARY:
			if a.size() != b.size():
				return " / キー数が違う: " + path
			for k in a:
				if not b.has(k):
					return " / キーがない: %s.%s" % [path, k]
				var d := deep_diff(a[k], b[k], "%s.%s" % [path, k])
				if d != "":
					return d
		TYPE_ARRAY:
			if a.size() != b.size():
				return " / 要素数が違う: " + path
			for i in range(a.size()):
				var d := deep_diff(a[i], b[i], "%s[%d]" % [path, i])
				if d != "":
					return d
		TYPE_FLOAT:
			if absf(a - b) > 1e-9 * maxf(1.0, absf(a)):
				return " / 値が違う: %s (%s と %s)" % [path, a, b]
		_:
			if a != b:
				return " / 値が違う: %s (%s と %s)" % [path, a, b]
	return ""


func test_bad_files() -> void:
	print("- 壊れたファイルは例外にせずメッセージ")
	var g := GameState.new()
	check(g.load_from_string("これはJSONではない") != "", "JSONでない")
	check(g.load_from_string("[1,2,3]") != "", "配列")
	check(g.load_from_string("{\"version\": 0}") != "", "古い形式")
	check(g.load_from_string("{}") != "", "空")
	check(g.load_from_path("user://no_such_file.json") != "", "ファイルなし")


func test_ui_smoke() -> void:
	print("- 画面の組み立て（見た目以外）")
	var wiz := NewGameWizard.new()
	root.add_child(wiz)
	var got := []
	wiz.finished.connect(func(cfg, s): got.append([cfg, s]))
	for i in range(8):
		if got.is_empty():
			wiz.go_next()
	check(got.size() == 1, "ウィザードを最後まで進められる")
	wiz.queue_free()
	var main = _main
	main.show_continue()
	main.show_title()
	if got.size() == 1:
		main.start_new_game(got[0][0], int(got[0][1]))
		check(main.game != null, "ゲーム開始")
		for tab in ["ホーム", "マップ", "政治", "選挙", "経済", "企業", "仕事・人生", "犯罪", "メディア", "記録室", "設定"]:
			main.select_tab(tab)
		main.select_tab("ホーム")
		main.advance_months(2)

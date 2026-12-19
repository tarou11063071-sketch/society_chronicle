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
	print("=== 第2回テスト ===")
	test_cohorts()
	test_catalog()
	test_ratio_and_switches()
	test_amend_repeal_sunset()
	test_party_policies()
	test_one_year_opinion()
	test_ten_years_bills()
	test_hundred_years_politics()
	test_save_load_politics()
	test_old_save()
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
		test_politics_ui(main)
		main.select_tab("ホーム")
		main.advance_months(2)


# --- 第2回 ---

func _new(scale: String, seed_value: int) -> GameState:
	var cfg := GameState.default_config()
	GameState.apply_scale_preset(cfg, scale)
	var g := GameState.new()
	g.new_game(cfg, seed_value)
	return g


func _cohort_sum(g: GameState) -> int:
	var n := 0
	for co in g.state["citizens"]["cohorts"]:
		n += int(co["pop"])
	return n


func _plain_policy(g: GameState) -> Dictionary:
	for p in g.state["policy"]["catalog"]["tax"]:
		if not p.has("opt") and not p.has("opt2"):
			return p
	return {}


func test_cohorts() -> void:
	print("- 市民コホート（人口の合計が一致）")
	var g := _new("国", 2024)
	var cos: Array = g.state["citizens"]["cohorts"]
	check(cos.size() == g.state["cities"].size() * 21 and cos.size() <= 630, "コホート数＝都市×7年齢×3所得（%d）" % cos.size())
	check(_cohort_sum(g) == int(g.state["nation"]["population"]), "コホート人口の合計＝人口（開始時）")
	var keys := ["id", "city_id", "age", "income", "pop", "income_avg", "party_id", "interest", "satisfaction", "ideo_econ", "ideo_social"]
	var ok := true
	for co in cos:
		for k in keys:
			if not co.has(k):
				ok = false
	check(ok, "コホートの項目がそろう")
	for i in range(24):
		g.tick()
	check(_cohort_sum(g) == int(g.state["nation"]["population"]), "コホート人口の合計＝人口（2年後）")


func test_catalog() -> void:
	print("- 政策カタログ（24分野・384本）")
	var g := _new("県", 11)
	var pol: Dictionary = g.state["policy"]
	check(pol["fields"].size() == 24, "分野は24")
	var total := 0
	var all_ok := true
	var both_dirs := true
	var varied := true
	for fid in pol["catalog"]:
		var arr: Array = pol["catalog"][fid]
		total += arr.size()
		var has_p := false
		var has_m := false
		var first := ""
		var same := true
		for p in arr:
			if int(p["dir"]) == 1:
				has_p = true
			elif int(p["dir"]) == -1:
				has_m = true
			for k in ["id", "name", "knob", "unit"]:
				if typeof(p.get(k)) != TYPE_STRING or (k != "unit" and str(p[k]) == ""):
					all_ok = false
			for k in ["base", "std", "min", "max", "step"]:
				if typeof(p.get(k)) != TYPE_FLOAT:
					all_ok = false
			if not (float(p["min"]) < float(p["max"]) and float(p["base"]) >= float(p["min"]) and float(p["base"]) <= float(p["max"]) and float(p["std"]) >= float(p["min"]) and float(p["std"]) <= float(p["max"]) and float(p["base"]) != float(p["std"]) and float(p["step"]) > 0.0):
				all_ok = false
				print("    値がおかしい: ", p["id"])
			var nz := false
			for k in p["effect"]:
				if not PolicyMath.KEYS.has(k):
					all_ok = false
				if absf(float(p["effect"][k])) > 0.0:
					nz = true
			if not nz:
				all_ok = false
				print("    効果がすべて0: ", p["id"])
			var sig := JSON.stringify(p["effect"])
			if first == "":
				first = sig
			elif sig != first:
				same = false
		if not (has_p and has_m):
			both_dirs = false
		if same:
			varied = false
	check(total == 384, "政策は384本（%d）" % total)
	check(both_dirs, "どの分野にも＋と−の両方がある")
	check(all_ok, "全政策の項目が正しい")
	check(varied, "どの分野でも効果が全部同じではない")


func test_ratio_and_switches() -> void:
	print("- r の式とスイッチ")
	var g := _new("県", 12)
	var p := _plain_policy(g)
	check(not p.is_empty(), "オプションの無い政策がある")
	var sw := PolicyMath.default_switches()
	var std := float(p["std"])
	var base := float(p["base"])
	var c := PolicyMath.compute(p, std, 0, 0, sw)
	var ok := true
	for k in p["effect"]:
		if absf(float(c["e"][k]) - float(p["effect"][k])) > 1e-9:
			ok = false
	check(ok and absf(float(c["r"]) - 1.0) < 1e-9, "value==std なら e==effect")
	var half := PolicyMath.compute(p, (base + std) / 2.0, 0, 0, sw)
	ok = true
	for k in p["effect"]:
		if absf(float(half["e"][k]) - 0.5 * float(p["effect"][k])) > 1e-9:
			ok = false
	check(ok, "中間の値なら0.5倍")
	var big := {"base": 0.0, "std": 1.0, "min": -10.0, "max": 10.0, "step": 1.0}
	check(absf(PolicyMath.ratio(big, 10.0) - 3.0) < 1e-9 and absf(PolicyMath.ratio(big, 0.0) - 0.1) < 1e-9 and absf(PolicyMath.ratio(big, -5.0) - 0.1) < 1e-9, "r は0.1〜3.0に収まる")
	var sw2 := PolicyMath.default_switches()
	sw2["funding"] = "歳出削減"
	var any_spend: Dictionary = {}
	for fid in g.state["policy"]["catalog"]:
		for q in g.state["policy"]["catalog"][fid]:
			if any_spend.is_empty() and absf(float(q["effect"].get("歳出", 0.0))) > 0.0 and not q.has("opt"):
				any_spend = q
	var cut := PolicyMath.compute(any_spend, float(any_spend["std"]), 0, 0, sw2)
	check(float(cut["e"]["歳出"]) == 0.0, "財源=歳出削減なら歳出0")
	var sw3 := PolicyMath.default_switches()
	sw3["scope"] = "大都市先行"
	var city := PolicyMath.compute(p, std, 0, 0, sw3)
	ok = true
	for k in PolicyMath.KEYS:
		if absf(float(city["e"][k]) - 0.6 * float(c["e"][k])) > 1e-9:
			ok = false
	check(ok, "大都市先行なら×0.6")
	var lim := PolicyMath.clamp_score({"支持": 99.0, "景気": -9.0})
	check(float(lim["支持"]) == 15.0 and float(lim["景気"]) == -3.0 and float(lim["歳入"]) == 0.0, "スコアの上限")


func _force_enact(g: GameState, pid: String, value: float, sw: Dictionary) -> Dictionary:
	var b := Politics.submit_bill(g, pid, value, 0, 0, sw, "テスト", -1)
	if b.has("error"):
		return b
	b["status"] = "可決"
	b["stage"] = "成立"
	b["votes"] = {"for": 1, "against": 0, "abstain": 0}
	Politics.enact(g, b)
	return b


func test_amend_repeal_sunset() -> void:
	print("- 改正は上書き・基準に戻すと廃止・サンセット")
	var g := _new("県", 13)
	var p := _plain_policy(g)
	var pid: String = p["id"]
	var en: Dictionary = g.state["policy"]["enacted"]
	var b1 := _force_enact(g, pid, float(p["std"]), PolicyMath.default_switches())
	check(not b1.has("error") and str(b1.get("kind", "")) == "新規" and en.has(pid), "新規で成立")
	var v2 := PolicyMath.snap(p, float(p["base"]) + (float(p["std"]) - float(p["base"])) * 1.5)
	var b2 := _force_enact(g, pid, v2, PolicyMath.default_switches())
	var cnt := 0
	for k in en:
		if k == pid:
			cnt += 1
	check(str(b2.get("kind", "")) == "改正" and cnt == 1 and absf(float(en[pid]["value"]) - v2) < 1e-6, "改正しても記録は1つ（上書き）")
	var b3 := _force_enact(g, pid, float(p["base"]), PolicyMath.default_switches())
	check(str(b3.get("kind", "")) == "廃止" and not en.has(pid), "基準値に戻すと廃止")
	check(Politics.submit_bill(g, pid, float(p["base"]), 0, 0, {}, "テスト", -1).has("error"), "施行されていない政策を基準値で出すとエラー")
	# サンセット
	var sw := PolicyMath.default_switches()
	sw["sunset"] = true
	_force_enact(g, pid, float(p["std"]), sw)
	var t: Dictionary = g.state["time"]
	var start := int(t["year"]) * 12 + int(t["month"]) - 1
	var set_idx := func(idx: int) -> void:
		t["year"] = idx / 12
		t["month"] = idx % 12 + 1
	set_idx.call(start + 59)
	Politics._sunset(g)
	check(en.has(pid), "59ヶ月ではまだ有効")
	set_idx.call(start + 60)
	Politics._sunset(g)
	check(not en.has(pid), "60ヶ月でサンセット失効")
	# 水準の上限
	var fid := "welfare"
	var plus := []
	for q in g.state["policy"]["catalog"][fid]:
		if int(q["dir"]) == 1:
			plus.append(q)
	var blocked := false
	for q in plus:
		var r := _force_enact(g, q["id"], float(q["max"]), PolicyMath.default_switches())
		if r.has("error"):
			blocked = true
		check(int(g.state["policy"]["fields"][fid]["level"]) <= 3, "水準は+3以下")
	check(int(g.state["policy"]["fields"][fid]["level"]) == 3 and blocked, "+3で同じ向きの新規は出せない")


func test_party_policies() -> void:
	print("- 政党の24分野の方針")
	var g := _new("国", 14)
	var ok := true
	for p in g.state["parties"]:
		var pol: Dictionary = p["policies"]
		if pol.size() != 24:
			ok = false
		for fid in Politics.field_ids():
			if typeof(pol.get(fid)) != TYPE_INT or int(pol[fid]) < -2 or int(pol[fid]) > 2:
				ok = false
		if p["factions"].size() < 2 or p["factions"].size() > 4 or not Politics.ATTITUDES.has(p["coalition_attitude"]):
			ok = false
	check(ok, "全政党が24分野を−2〜+2で持つ・派閥2〜4・連立態度")
	var gov: Dictionary = g.state["government"]
	check(gov["cabinet"].size() == 9, "内閣は首相＋8閣僚")
	check(Politics.ruling_seats(g.state) * 2 > Politics.total_seats(g.state) or gov["coalition"].size() >= 1, "与党が決まる")


func test_one_year_opinion() -> void:
	print("- 1年後の支持率")
	var g := _new("国", 15)
	for i in range(12):
		g.tick()
	var a := float(g.state["nation"]["approval"])
	check(a >= 0.0 and a <= 100.0, "内閣支持率0〜100")
	var ok := true
	for p in g.state["parties"]:
		if float(p["support"]) < 0.0 or float(p["support"]) > 100.0:
			ok = false
	check(ok, "政党支持率0〜100")
	check(absf(_support_sum(g) - 100.0) <= 1.0, "政党支持率の合計100±1")


func test_ten_years_bills() -> void:
	print("- 10年で法案が提出・決着する")
	var g := _new("国", 16)
	for i in range(120):
		g.tick()
	var bills: Array = g.state["policy"]["bills"]
	var h: Array = g.state["history"]["policies"]
	var decided := 0
	for b in bills:
		if b["status"] != "審議中":
			decided += 1
	check(int(g.state["policy"]["next_bill_id"]) > 10, "法案が提出された（%d件）" % (int(g.state["policy"]["next_bill_id"]) - 1))
	check(decided > 0, "決着した法案がある")
	check(h.size() > 0, "history.policies に記録がある（%d件）" % h.size())
	var ok := true
	for b in bills:
		var p := Politics.find_policy(g.state, b["policy_id"])
		if str(b["title"]) != str(p.get("name", "?")) + "法案":
			ok = false
	check(ok, "法案名＝政策名＋「法案」")
	print("  10年: 提出%d件・記録%d件・施行中%d本" % [int(g.state["policy"]["next_bill_id"]) - 1, h.size(), g.state["policy"]["enacted"].size()])


func _has_nan(v) -> bool:
	match typeof(v):
		TYPE_FLOAT:
			return is_nan(v) or is_inf(v)
		TYPE_DICTIONARY:
			for k in v:
				if _has_nan(v[k]):
					return true
		TYPE_ARRAY:
			for x in v:
				if _has_nan(x):
					return true
	return false


func test_hundred_years_politics() -> void:
	print("- 100年の政治（NaNなし・上限内・予算は毎年）")
	var g := _new("国", 17)
	var level_ok := true
	var budget_years := 0
	var last_year := int(g.state["policy"]["budget"]["year"])
	for i in range(1200):
		g.tick()
		var y := int(g.state["policy"]["budget"]["year"])
		if y != last_year:
			last_year = y
			budget_years += 1
		if i % 12 == 0:
			for f in g.state["policy"]["fields"].values():
				if int(f["level"]) < -3 or int(f["level"]) > 3:
					level_ok = false
	check(not _has_nan(g.state), "state に NaN なし")
	var sc: Dictionary = g.state["policy"]["score"]
	var ok := true
	for k in PolicyMath.KEYS:
		if absf(float(sc[k])) > float(PolicyMath.LIMITS[k]) + 1e-9:
			ok = false
	check(ok, "スコアは上限内")
	check(level_ok, "分野の水準は±3以内")
	check(budget_years == 100, "予算は毎年編成（%d回）" % budget_years)
	check(g.state["policy"]["budget_history"].size() == 100, "予算の記録")
	check(_cohort_sum(g) == int(g.state["nation"]["population"]), "100年後もコホート人口＝人口")
	print("  100年: 記録%d件・施行中%d本・支持率%.1f%%" % [g.state["history"]["policies"].size(), g.state["policy"]["enacted"].size(), float(g.state["nation"]["approval"])])


func test_save_load_politics() -> void:
	print("- セーブ→ロード（カタログ・施行中・スコア）")
	var g := _new("県", 18)
	for i in range(120):
		g.tick()
	var p := _plain_policy(g)
	_force_enact(g, p["id"], float(p["std"]), PolicyMath.default_switches())
	var h := GameState.new()
	check(h.load_from_string(g.to_json_string()) == "", "読み込める")
	check(deep_diff(g.state["policy"], h.state["policy"], "policy") == "", "policy（カタログ・施行中・スコア・法案・予算）が同じ" + deep_diff(g.state["policy"], h.state["policy"], "policy"))
	check(deep_diff(g.state, h.state, "state") == "", "state全体が同じ" + deep_diff(g.state, h.state, "state"))
	for i in range(24):
		g.tick()
		h.tick()
	check(deep_diff(g.state, h.state, "state") == "", "ロード後2年進めても同じ" + deep_diff(g.state, h.state, "state"))


func test_old_save() -> void:
	print("- 第1回のセーブを読み込める")
	var g := _new("県", 19)
	var d: Dictionary = JSON.parse_string(g.to_json_string())
	d.erase("citizens")
	d.erase("government")
	for k in ["fields", "catalog", "enacted", "score", "bills", "next_bill_id", "budget_history", "news", "alloc"]:
		d["policy"].erase(k)
	d["policy"]["budget"] = {"total": 0}
	for p in d["parties"]:
		for k in ["policies", "members", "factions", "coalition_attitude"]:
			p.erase(k)
	d["history"].erase("policies")
	var h := GameState.new()
	var err := h.load_from_string(JSON.stringify(d))
	check(err == "", "第1回形式のセーブを読み込める: " + err)
	if err == "":
		check(h.state["policy"]["catalog"].size() == 24 and h.state["citizens"]["cohorts"].size() > 0, "足りない項目が補われる")
		check(_cohort_sum(h) == int(h.state["nation"]["population"]), "補ったコホートの人口＝人口")
		for i in range(12):
			h.tick()
		check(not _has_nan(h.state), "補ったあと1年進めてもNaNなし")


func test_politics_ui(main) -> void:
	print("- 政治タブと法案提出の画面")
	main.select_tab("政治")
	var tab = main._tab_node
	check(tab is PoliticsTab, "政治タブが開く")
	if not (tab is PoliticsTab):
		return
	for t in PoliticsTab.SUBTABS:
		tab.select_sub(t)
	var s: Dictionary = main.game.state
	var pid := "tax_p01"
	var dlg: BillDialog = tab.open_bill_dialog(pid)
	check(dlg.policy.get("id", "") == pid, "政策を選んだ状態で開ける")
	var p := Politics.find_policy(s, pid)
	dlg.set_value(float(p["std"]))
	var pv := dlg.preview_result()
	check(pv.get("kind", "") == "新規" and pv["delta"].size() == 10, "プレビューは10指標")
	s["player"]["office"] = "議員"
	var before := Politics.pending_bills(s).size()
	var res := dlg.submit()
	check(not res.has("error") and Politics.pending_bills(s).size() == before + 1, "議員なら提出できる " + str(res.get("error", "")))
	s["player"]["office"] = ""
	var dlg2: BillDialog = tab.open_bill_dialog("")
	dlg2.submit()
	check(true, "議員でなければ働きかけ（失敗しても例外なし）")
	if is_instance_valid(dlg2):
		dlg2.queue_free()
	PoliticsTab.current_sub = "予算"
	s["player"]["office"] = "財務大臣"
	main.select_tab("政治")
	main._tab_node._save_alloc()
	check(typeof(s["policy"].get("player_alloc")) == TYPE_DICTIONARY and s["policy"]["player_alloc"].size() == 24, "財務大臣なら配分を編集できる")
	s["player"]["office"] = ""
	s["policy"].erase("player_alloc")
	PoliticsTab.current_sub = "概要"

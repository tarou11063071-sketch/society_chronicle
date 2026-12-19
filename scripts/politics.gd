class_name Politics
extends RefCounted
## 第2回: 市民コホート・世論・政党の政策スタンス・内閣・法案と立法・政策スコア・予算。
## GameState（gs.state と gs.rng）を受け取って処理する関数をまとめたもの。
##
## 追加する state のキー:
##   "citizens": {"cohorts": [ {"id", "city_id", "age": "25-34", "income": "low/mid/high", "pop", "income_avg",
##                              "party_id", "interest"(0-10), "satisfaction"(0-100), "ideo_econ", "ideo_social"} ]}
##   parties[] に "policies"(24分野 -2〜+2), "members", "factions": [{"name", "ideology", "influence"}], "coalition_attitude"
##   "government": {"pm_party": id, "coalition": [id...], "cabinet": [{"post", "name", "party_id"}]}
##   policy: "fields"(24キー), "catalog"(分野→政策の配列), "enacted"(policy_id→記録), "score"(10キー),
##           "bills"(法案), "next_bill_id", "budget", "budget_history", "news"
##   history.policies: [{"year", "month", "kind", "title", "detail", "field", "votes", "text"}]

const AGE_BANDS := ["18-24", "25-34", "35-44", "45-54", "55-64", "65-74", "75+"]
const AGE_SHARE := [10.0, 16.0, 18.0, 18.0, 15.0, 12.0, 11.0]
const AGE_INCOME := [0.6, 0.85, 1.0, 1.1, 1.05, 0.7, 0.6]
const AGE_SOCIAL := [15.0, 10.0, 5.0, 0.0, -5.0, -10.0, -15.0]
const INCOME_BANDS := ["low", "mid", "high"]
const INCOME_SHARE := [30.0, 50.0, 20.0]
const INCOME_MULT := {"low": 0.5, "mid": 1.0, "high": 2.5}
const INCOME_KEY := {"low": "低", "mid": "中", "high": "高"}
const INCOME_NAMES := {"low": "低所得", "mid": "中所得", "high": "高所得"}
const INCOME_SAT := {"low": 40.0, "mid": 55.0, "high": 70.0}
const INCOME_ECON := {"low": -12.0, "mid": 0.0, "high": 12.0}
const CABINET_POSTS := ["財務", "外務", "防衛", "厚生", "教育", "治安", "経済", "総務"]
const ATTITUDES := ["協調的", "条件付き", "拒否"]
const FACTION_NAMES := ["主流派", "改革派", "保守派", "若手の会", "地方議員連合", "政策研究会", "リベラル派", "中道派"]
const HISTORY_MAX := 3000
const NEWS_MAX := 200
const BILLS_KEEP := 80

const ECON_FIELDS := ["tax", "welfare", "pension", "health", "education", "labor", "housing", "infra", "disaster", "finance"]
const AUTH_PLUS := ["police", "media", "defense"]
const AUTH_MINUS := ["justice", "local"]
const SOCIAL_FIELDS := ["childcare", "environment", "energy", "science", "culture", "digital"]
const FOREIGN_PLUS := ["immigration", "diplomacy"]
const FOREIGN_MINUS := ["agriculture"]


# =====================================================================
# 初期化（新規ゲーム・古いセーブの補完）
# =====================================================================

static func field_ids() -> Array:
	var out := []
	for f in PolicyCatalog.FIELDS:
		out.append(f["id"])
	return out


static func field_name(fid: String) -> String:
	for f in PolicyCatalog.FIELDS:
		if f["id"] == fid:
			return f["name"]
	return fid


static func init_all(gs: GameState, r: RandomNumberGenerator) -> void:
	var s: Dictionary = gs.state
	for p in s["parties"]:
		_init_party(gs, p, r)
	_init_policy(s)
	form_government(gs, r)
	_init_cohorts(gs, r)
	run_budget(gs)


## 第1回のセーブなど、今回のキーが無い state を補う（乱数は専用のものを使い、ゲームの乱数を動かさない）
static func ensure(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var r := RandomNumberGenerator.new()
	r.seed = int(s.get("seed", 1)) + 7919
	var changed := false
	for p in s["parties"]:
		if typeof(p.get("policies")) != TYPE_DICTIONARY or p["policies"].size() != PolicyCatalog.FIELDS.size():
			_init_party(gs, p, r)
			changed = true
	var pol: Dictionary = s["policy"]
	if typeof(pol.get("fields")) != TYPE_DICTIONARY or typeof(pol.get("catalog")) != TYPE_DICTIONARY or typeof(pol.get("enacted")) != TYPE_DICTIONARY:
		_init_policy(s)
		changed = true
	if typeof(s.get("government")) != TYPE_DICTIONARY or not s["government"].has("pm_party"):
		form_government(gs, r)
	if typeof(s.get("citizens")) != TYPE_DICTIONARY or typeof(s["citizens"].get("cohorts")) != TYPE_ARRAY or s["citizens"]["cohorts"].is_empty():
		_init_cohorts(gs, r)
	if typeof(s["history"].get("policies")) != TYPE_ARRAY:
		s["history"]["policies"] = []
	if changed or typeof(pol.get("budget")) != TYPE_DICTIONARY or not pol["budget"].has("revenue"):
		run_budget(gs)


static func stance_value(p: Dictionary, fid: String) -> float:
	var ideo: Dictionary = p["ideology"]
	var econ := float(ideo.get("econ", 50))
	var auth := float(ideo.get("authority", 50))
	var social := float(ideo.get("social", 50))
	var foreign := float(ideo.get("foreign", 50))
	var religion := float(ideo.get("religion", 50))
	var x := 0.0
	if ECON_FIELDS.has(fid):
		x = -(econ - 50.0) / 25.0
	elif AUTH_PLUS.has(fid):
		x = (auth - 50.0) / 25.0
	elif AUTH_MINUS.has(fid):
		x = -(auth - 50.0) / 25.0
	elif SOCIAL_FIELDS.has(fid):
		x = (social - 50.0) / 25.0
	elif FOREIGN_PLUS.has(fid):
		x = (foreign - 50.0) / 25.0
	elif FOREIGN_MINUS.has(fid):
		x = -(foreign - 50.0) / 25.0
	if fid == "education" or fid == "culture":
		x += -(religion - 50.0) / 50.0
	return x


static func _init_party(gs: GameState, p: Dictionary, r: RandomNumberGenerator) -> void:
	var pol := {}
	for fid in field_ids():
		var v := clampi(int(round(stance_value(p, fid))), -2, 2)
		v = clampi(v + r.randi_range(-1, 1), -2, 2)
		pol[fid] = v
	p["policies"] = pol
	var pop := int(gs.state["nation"].get("population", 0))
	p["members"] = int(float(pop) * r.randf_range(0.005, 0.03) * maxf(0.2, float(p["support"]) / 25.0))
	var factions := []
	var names := FACTION_NAMES.duplicate()
	var n := r.randi_range(2, 4)
	for i in range(n):
		var nm: String = names[r.randi_range(0, names.size() - 1)]
		names.erase(nm)
		factions.append({"name": nm, "ideology": clampi(int(p["ideology"].get("econ", 50)) + r.randi_range(-20, 20), 0, 100), "influence": r.randi_range(10, 100)})
	p["factions"] = factions
	p["coalition_attitude"] = ATTITUDES[r.randi_range(0, 2)]


static func _init_policy(s: Dictionary) -> void:
	var pol: Dictionary = s["policy"]
	var fields := {}
	for f in PolicyCatalog.FIELDS:
		fields[f["id"]] = {"id": f["id"], "name": f["name"], "core": f["core"], "level": 0, "min": -3, "max": 3, "count": PolicyCatalog.CATALOG[f["id"]].size()}
	pol["fields"] = fields
	pol["catalog"] = PolicyCatalog.CATALOG.duplicate(true)
	pol["enacted"] = {}
	pol["score"] = PolicyMath.zero_effects()
	pol["bills"] = []
	pol["next_bill_id"] = 1
	pol["budget_history"] = []
	pol["news"] = []
	pol["alloc"] = PolicyCatalog.BASE_ALLOC.duplicate()


static func _nat_avg_income(s: Dictionary) -> float:
	var pop := float(s["nation"].get("population", 0))
	var gdp := float(s["nation"].get("gdp", 0))
	if pop <= 0.0 or gdp <= 0.0:
		return 4000000.0
	return gdp / pop


static func _init_cohorts(gs: GameState, r: RandomNumberGenerator) -> void:
	var s: Dictionary = gs.state
	var urban := float(s["config"]["world"].get("urban", 50))
	var shift := (urban - 50.0) / 500.0
	var ages := []
	for a in range(AGE_BANDS.size()):
		ages.append(AGE_SHARE[a] * (1.0 + shift if a <= 2 else 1.0 - shift))
	var nat_avg := _nat_avg_income(s)
	var regime: Dictionary = s["config"]["regime"]
	var cohorts := []
	for c in s["cities"]:
		var weights := []
		for a in range(AGE_BANDS.size()):
			for i in range(INCOME_BANDS.size()):
				weights.append(float(ages[a]) * INCOME_SHARE[i])
		var pops := allocate_int(int(c["pop"]), weights)
		var k := 0
		for a in range(AGE_BANDS.size()):
			for i in range(INCOME_BANDS.size()):
				var band: String = INCOME_BANDS[i]
				var co := {
					"id": cohorts.size(), "city_id": int(c["id"]), "age": AGE_BANDS[a], "income": band, "pop": pops[k],
					"income_avg": snappedf(nat_avg * float(INCOME_MULT[band]) * AGE_INCOME[a], 1.0),
					"party_id": 0,
					"interest": snappedf(clampf(3.0 + a * 0.6 + (1.5 if band == "high" else 0.0) + r.randf_range(-1.0, 1.0), 0.0, 10.0), 0.01),
					"satisfaction": snappedf(50.0 + r.randf_range(-5.0, 5.0), 0.01),
					"ideo_econ": snappedf(clampf(float(regime.get("econ", 50)) + INCOME_ECON[band] + r.randf_range(-8.0, 8.0), 0.0, 100.0), 0.01),
					"ideo_social": snappedf(clampf(float(regime.get("social", 50)) + AGE_SOCIAL[a] + r.randf_range(-8.0, 8.0), 0.0, 100.0), 0.01),
				}
				co["party_id"] = _pick_party(s, co, r, false)
				cohorts.append(co)
				k += 1
	s["citizens"] = {"cohorts": cohorts}


## 合計 total を重みで整数に分ける（最大剰余法。合計は必ず total）
static func allocate_int(total: int, weights: Array) -> Array:
	var wsum := 0.0
	for w in weights:
		wsum += float(w)
	var out := []
	var rem := []
	var given := 0
	for i in range(weights.size()):
		var q := float(total) * float(weights[i]) / wsum if wsum > 0.0 else 0.0
		var f := int(floor(q))
		out.append(f)
		given += f
		rem.append([q - float(f), i])
	rem.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var idx := 0
	while given < total and not rem.is_empty():
		out[rem[idx % rem.size()][1]] += 1
		given += 1
		idx += 1
	return out


## 距離の二乗に反比例する重みで政党を選ぶ（経済・社会の2軸）
static func _pick_party(s: Dictionary, co: Dictionary, r: RandomNumberGenerator, use_satisfaction: bool) -> int:
	var parties: Array = s["parties"]
	if parties.is_empty():
		return -1
	var weights := []
	for p in parties:
		var de := float(co["ideo_econ"]) - float(p["ideology"].get("econ", 50))
		var ds := float(co["ideo_social"]) - float(p["ideology"].get("social", 50))
		var w := maxf(0.5, float(p["support"])) / (de * de + ds * ds + 25.0)
		if use_satisfaction and bool(p.get("is_ruling", false)):
			w *= pow(clampf(float(co["satisfaction"]) / 50.0, 0.2, 2.0), 1.5)
		weights.append(w)
	var total := 0.0
	for w in weights:
		total += w
	var x := r.randf() * total
	for i in range(weights.size()):
		x -= weights[i]
		if x <= 0.0:
			return int(parties[i]["id"])
	return int(parties[parties.size() - 1]["id"])


# =====================================================================
# 内閣
# =====================================================================

static func form_government(gs: GameState, r: RandomNumberGenerator) -> void:
	var s: Dictionary = gs.state
	var parties: Array = s["parties"]
	var total := 0
	for p in parties:
		total += int(p["seats"])
		p["is_ruling"] = false
	var order := parties.duplicate()
	order.sort_custom(func(a, b): return int(a["seats"]) > int(b["seats"]) if int(a["seats"]) != int(b["seats"]) else int(a["id"]) < int(b["id"]))
	if order.is_empty():
		s["government"] = {"pm_party": -1, "coalition": [], "cabinet": []}
		return
	var pm: Dictionary = order[0]
	var coalition := [int(pm["id"])]
	var seats := int(pm["seats"])
	while seats * 2 <= total:
		var best = null
		var best_score := 1.0e9
		for p in order:
			if coalition.has(int(p["id"])) or str(p.get("coalition_attitude", "")) == "拒否" or int(p["seats"]) <= 0:
				continue
			var d := absf(float(p["ideology"]["econ"]) - float(pm["ideology"]["econ"])) + absf(float(p["ideology"]["social"]) - float(pm["ideology"]["social"]))
			if str(p.get("coalition_attitude", "")) == "協調的":
				d -= 20.0
			if d < best_score:
				best_score = d
				best = p
		if best == null:
			break
		coalition.append(int(best["id"]))
		seats += int(best["seats"])
	for p in parties:
		p["is_ruling"] = coalition.has(int(p["id"]))
	var cabinet := [{"post": "首相", "name": str(pm["leader"]), "party_id": int(pm["id"])}]
	for i in range(CABINET_POSTS.size()):
		var pid := int(pm["id"])
		if coalition.size() > 1 and i % 3 == 2:
			pid = int(coalition[1 + (i / 3) % (coalition.size() - 1)])
		cabinet.append({"post": CABINET_POSTS[i] + "大臣", "name": _person(gs, r), "party_id": pid})
	s["government"] = {"pm_party": int(pm["id"]), "coalition": coalition, "cabinet": cabinet}


static func _person(gs: GameState, r: RandomNumberGenerator) -> String:
	var keep := gs.rng
	gs.rng = r
	var n := gs._person_name()
	gs.rng = keep
	return n


static func party_by_id(s: Dictionary, pid: int) -> Dictionary:
	for p in s["parties"]:
		if int(p["id"]) == pid:
			return p
	return {}


static func ruling_seats(s: Dictionary) -> int:
	var n := 0
	for p in s["parties"]:
		if bool(p.get("is_ruling", false)):
			n += int(p["seats"])
	return n


static func total_seats(s: Dictionary) -> int:
	var n := 0
	for p in s["parties"]:
		n += int(p["seats"])
	return n


# =====================================================================
# 月次処理
# =====================================================================

static func month_index(s: Dictionary) -> int:
	return int(s["time"]["year"]) * 12 + int(s["time"]["month"]) - 1


static func date_text(s: Dictionary) -> String:
	return UiTheme.fmt_date(int(s["time"]["year"]), int(s["time"]["month"]))


static func monthly(gs: GameState) -> void:
	var s: Dictionary = gs.state
	_sunset(gs)
	_update_score(s, false)
	_update_cohorts(gs)
	_update_opinion(gs)
	var m := int(s["time"]["month"])
	if m in [1, 4, 7, 10]:
		auto_submit(gs)
	process_bills(gs)
	if m == 3:
		run_budget(gs)
	if (m == 6 or m == 12) and float(s["nation"]["approval"]) < 25.0 and GameState.has_elections(s["config"]) and gs.rng.randf() < 0.3:
		_no_confidence(gs)
	if m == 5 and gs.rng.randf() < 0.1:
		_constitution(gs)


static func _update_cohorts(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var cohorts: Array = s["citizens"]["cohorts"]
	var cities: Array = s["cities"]
	# 人口の同期（都市の人口の増減を、その都市で一番大きいコホートに反映）
	var sums := {}
	var biggest := {}
	for co in cohorts:
		var cid := int(co["city_id"])
		sums[cid] = int(sums.get(cid, 0)) + int(co["pop"])
		if not biggest.has(cid) or int(co["pop"]) > int(cohorts[biggest[cid]]["pop"]):
			biggest[cid] = int(co["id"])
	for c in cities:
		var cid := int(c["id"])
		if biggest.has(cid):
			var delta := int(c["pop"]) - int(sums[cid])
			if delta != 0:
				var co: Dictionary = cohorts[biggest[cid]]
				co["pop"] = maxi(0, int(co["pop"]) + delta)
	var n: Dictionary = s["nation"]
	var infl := float(n["inflation"])
	var nat_avg := _nat_avg_income(s)
	var score: Dictionary = s["policy"]["score"]
	var price := clampf(100.0 - absf(infl - 2.0) * 12.0, 0.0, 100.0)
	var r := gs.rng
	for co in cohorts:
		var c: Dictionary = cities[int(co["city_id"])] if int(co["city_id"]) < cities.size() else cities[0]
		var band: String = co["income"]
		var a := AGE_BANDS.find(co["age"])
		co["income_avg"] = snappedf(nat_avg * float(INCOME_MULT[band]) * AGE_INCOME[maxi(a, 0)], 1.0)
		var inc := float(INCOME_SAT[band]) - maxf(0.0, infl - 2.0) * 3.0
		var emp := clampf(100.0 - float(c["unemployment"]) * 8.0, 0.0, 100.0)
		var safety := clampf(100.0 - float(c["crime"]), 0.0, 100.0)
		var util := clampf(float(score.get(INCOME_KEY[band], 0.0)), -20.0, 20.0)
		var target := clampf(0.45 * inc + 0.20 * emp + 0.15 * price + 0.10 * safety + 0.10 * (50.0 + 10.0 * util), 0.0, 100.0)
		var sat := float(co["satisfaction"])
		co["satisfaction"] = snappedf(clampf(sat + (target - sat) * 0.1, 0.0, 100.0), 0.01)
		var interest := float(co["interest"]) + r.randf_range(-0.05, 0.05) + (0.03 if sat < 35.0 else 0.0)
		co["interest"] = snappedf(clampf(interest, 0.0, 10.0), 0.01)
		if r.randf() < float(co["interest"]) * 0.005:
			co["party_id"] = _pick_party(s, co, r, true)


## 有権者全体と、政党ごとの支持者数
static func party_supporters(s: Dictionary) -> Dictionary:
	var out := {}
	var total := 0
	for co in s.get("citizens", {}).get("cohorts", []):
		var pid := int(co["party_id"])
		out[pid] = int(out.get(pid, 0)) + int(co["pop"])
		total += int(co["pop"])
	out["total"] = total
	return out


static func avg_satisfaction(s: Dictionary, band: String = "") -> float:
	var tp := 0.0
	var ts := 0.0
	for co in s.get("citizens", {}).get("cohorts", []):
		if band != "" and co["income"] != band:
			continue
		tp += float(co["pop"])
		ts += float(co["pop"]) * float(co["satisfaction"])
	return ts / tp if tp > 0.0 else 50.0


static func _update_opinion(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var r := gs.rng
	var n: Dictionary = s["nation"]
	var score: Dictionary = s["policy"]["score"]
	var before := float(n["approval"])
	var target := 50.0 + (avg_satisfaction(s) - 50.0) * 0.8 + clampf(float(score.get("支持", 0.0)), -15.0, 15.0)
	var appr := before + (target - before) * 0.15 + r.randf_range(-1.5, 1.5)
	n["approval"] = snappedf(clampf(appr, 0.0, 100.0), 0.1)
	var parties: Array = s["parties"]
	if parties.size() > 1:
		var sup := party_supporters(s)
		var total := float(maxi(1, int(sup["total"])))
		var ws := []
		for p in parties:
			var share := float(sup.get(int(p["id"]), 0)) * 100.0 / total
			var v := float(p["support"])
			v += (share - v) * 0.08 + r.randf_range(-0.3, 0.3)
			if bool(p.get("is_ruling", false)):
				v += (float(n["approval"]) - 50.0) * 0.01
			ws.append(maxf(0.1, v))
		var sp := GameState._to_percent(ws)
		for i in range(parties.size()):
			parties[i]["support"] = sp[i]
	if absf(float(n["approval"]) - before) >= 3.0:
		add_news(s, "内閣支持率が%.1f%%に%s（前月%.1f%%）" % [float(n["approval"]), "上昇" if float(n["approval"]) > before else "下落", before])


static func add_news(s: Dictionary, text: String) -> void:
	var news: Array = s["policy"]["news"]
	news.append({"year": int(s["time"]["year"]), "month": int(s["time"]["month"]), "text": text})
	while news.size() > NEWS_MAX:
		news.pop_front()


static func add_history(s: Dictionary, kind: String, bill: Dictionary, text: String) -> void:
	var h: Array = s["history"]["policies"]
	var votes: Dictionary = bill.get("votes", {"for": 0, "against": 0, "abstain": 0})
	h.append({"year": int(s["time"]["year"]), "month": int(s["time"]["month"]), "kind": kind,
		"title": str(bill.get("title", "")), "detail": str(bill.get("detail", "")), "field": str(bill.get("field", "")),
		"votes": {"for": int(votes.get("for", 0)), "against": int(votes.get("against", 0)), "abstain": int(votes.get("abstain", 0))}, "text": text})
	while h.size() > HISTORY_MAX:
		h.pop_front()


# =====================================================================
# 政策スコア・水準
# =====================================================================

static func find_policy(s: Dictionary, pid: String) -> Dictionary:
	var fid := pid.substr(0, pid.find("_p"))
	for p in s["policy"]["catalog"].get(fid, []):
		if p["id"] == pid:
			return p
	return {}


static func recompute_levels(s: Dictionary) -> void:
	var sums := {}
	for rec in s["policy"]["enacted"].values():
		var fid: String = rec["field"]
		sums[fid] = int(sums.get(fid, 0)) + int(rec["dir"]) * PolicyMath.magnitude(float(rec["r"]))
	for fid in s["policy"]["fields"]:
		s["policy"]["fields"][fid]["level"] = clampi(int(sums.get(fid, 0)), -3, 3)


## force=false なら、立ち上がり中の記録があるときだけ計算し直す
static func _update_score(s: Dictionary, force: bool) -> void:
	var now := month_index(s)
	var enacted: Dictionary = s["policy"]["enacted"]
	if not force:
		var ramping := false
		for rec in enacted.values():
			if now - int(rec["since_idx"]) <= int(rec["ramp_months"]):
				ramping = true
				break
		if not ramping:
			return
	var score := PolicyMath.zero_effects()
	for rec in enacted.values():
		var f := PolicyMath.ramp_factor(now - int(rec["since_idx"]), int(rec["ramp_months"]))
		for k in PolicyMath.KEYS:
			score[k] = float(score[k]) + float(rec["e"].get(k, 0.0)) * f
	s["policy"]["score"] = PolicyMath.clamp_score(score)


static func refresh_policy(s: Dictionary) -> void:
	recompute_levels(s)
	_update_score(s, true)


static func _sunset(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var now := month_index(s)
	var gone := []
	for pid in s["policy"]["enacted"]:
		var rec: Dictionary = s["policy"]["enacted"][pid]
		if bool(rec.get("sunset", false)) and now - int(rec["since_idx"]) >= 60:
			gone.append(pid)
	for pid in gone:
		var rec: Dictionary = s["policy"]["enacted"][pid]
		s["policy"]["enacted"].erase(pid)
		var text := "「%s」がサンセット条項により失効した" % (str(rec["name"]) + "法案")
		add_history(s, "失効", {"title": str(rec["name"]) + "法案", "field": rec["field"]}, text)
		add_news(s, text)
		gs.add_log(text)
	if not gone.is_empty():
		refresh_policy(s)


# =====================================================================
# 法案
# =====================================================================

static func pending_bills(s: Dictionary) -> Array:
	var out := []
	for b in s["policy"]["bills"]:
		if b["status"] == "審議中":
			out.append(b)
	return out


## 法案を出す。成功なら法案の Dictionary、だめなら {"error": 理由}
static func submit_bill(gs: GameState, policy_id: String, value: float, opt: int, opt2: int, sw: Dictionary, proposer: String, party_id: int) -> Dictionary:
	var s: Dictionary = gs.state
	var p := find_policy(s, policy_id)
	if p.is_empty():
		return {"error": "政策が見つかりません"}
	var v := PolicyMath.snap(p, value)
	var enacted: Dictionary = s["policy"]["enacted"]
	var cur: Dictionary = enacted.get(policy_id, {})
	var repeal := PolicyMath.is_repeal(p, v)
	var kind := "新規"
	if repeal:
		if cur.is_empty():
			return {"error": "つまみが現行制度のままです（値を動かしてください）"}
		kind = "廃止"
	elif not cur.is_empty():
		kind = "改正"
	var field: String = p["id"].substr(0, p["id"].find("_p"))
	var level := int(s["policy"]["fields"][field]["level"])
	if kind == "新規" and ((int(p["dir"]) == 1 and level >= 3) or (int(p["dir"]) == -1 and level <= -3)):
		return {"error": "この分野は水準が上限（%+d）に達しているため、この向きの新しい政策は出せません" % level}
	for b in pending_bills(s):
		if b["policy_id"] == policy_id:
			return {"error": "同じ政策の法案がすでに審議中です"}
	# 実際に分野を動かす向き（廃止や弱める改正は逆向き）
	var eff_dir := int(p["dir"])
	if kind == "廃止":
		eff_dir = -eff_dir
	elif kind == "改正" and PolicyMath.ratio(p, v) < float(cur["r"]):
		eff_dir = -eff_dir
	var sw2 := PolicyMath.default_switches()
	for k in sw:
		sw2[k] = sw[k]
	var bill := {
		"id": int(s["policy"]["next_bill_id"]), "policy_id": policy_id, "title": str(p["name"]) + "法案", "field": field,
		"dir": int(p["dir"]), "eff_dir": eff_dir, "kind": kind, "value": v, "opt": opt, "opt2": opt2,
		"pace": int(sw2["pace"]), "funding": str(sw2["funding"]), "scope": str(sw2["scope"]), "sunset": bool(sw2["sunset"]), "rider": str(sw2["rider"]),
		"detail": PolicyMath.detail(p, v), "stage": "委員会", "status": "審議中",
		"votes": {"for": 0, "against": 0, "abstain": 0}, "proposed": date_text(s), "decided": "",
		"months_left": gs.rng.randi_range(1, 3), "proposer": proposer, "party_id": party_id,
	}
	s["policy"]["next_bill_id"] = int(s["policy"]["next_bill_id"]) + 1
	s["policy"]["bills"].append(bill)
	add_news(s, "「%s」（%s）が提出された（%s・%s）" % [bill["title"], kind, proposer, bill["detail"]])
	return bill


## 議員に働きかける（成功率＝政治力）。失敗しても例外にしない
static func lobby(gs: GameState, party_id: int, policy_id: String, value: float, opt: int, opt2: int, sw: Dictionary) -> Dictionary:
	var s: Dictionary = gs.state
	var p := party_by_id(s, party_id)
	if p.is_empty() or int(p["seats"]) <= 0:
		return {"error": "その党には議員がいません"}
	var skill := int(s["player"]["skills"].get("politics", 0))
	if gs.rng.randf() * 100.0 >= float(skill):
		return {"error": "働きかけは失敗しました（政治力 %d）。議員は乗り気ではないようです" % skill}
	return submit_bill(gs, policy_id, value, opt, opt2, sw, "%s議員（あなたの働きかけ）" % p["name"], party_id)


static func is_legislator(s: Dictionary) -> bool:
	var office := str(s["player"].get("office", ""))
	return office.find("議員") >= 0 or office == "首相" or office.ends_with("大臣")


static func can_edit_budget(s: Dictionary) -> bool:
	var office := str(s["player"].get("office", ""))
	return office == "首相" or office == "財務大臣"


## 四半期ごとの自動提出
static func auto_submit(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var r := gs.rng
	var fields: Dictionary = s["policy"]["fields"]
	var gov: Dictionary = s.get("government", {})
	for p in s["parties"]:
		if int(p["seats"]) <= 0:
			continue
		var mine := 0
		for b in pending_bills(s):
			if int(b["party_id"]) == int(p["id"]):
				mine += 1
		if mine >= 2:
			continue
		var best := ""
		var best_gap := -1.0
		for fid in field_ids():
			var st := int(p["policies"].get(fid, 0))
			if st == 0:
				continue
			var lv := int(fields[fid]["level"])
			if (st > 0 and lv >= 3) or (st < 0 and lv <= -3):
				continue
			var gap := absf(float(st) * 1.5 - float(lv)) + r.randf() * 0.01
			if gap > best_gap:
				best_gap = gap
				best = fid
		if best == "":
			continue
		var st := int(p["policies"][best])
		var d := 1 if st > 0 else -1
		var cands := []
		for c in s["policy"]["catalog"][best]:
			if int(c["dir"]) == d:
				cands.append(c)
		if cands.is_empty():
			continue
		var pol: Dictionary = cands[r.randi_range(0, cands.size() - 1)]
		var rr := 1.0 if absi(st) == 1 else 1.5
		var value := clampf(float(pol["base"]) + (float(pol["std"]) - float(pol["base"])) * rr, float(pol["min"]), float(pol["max"]))
		var cur: Dictionary = s["policy"]["enacted"].get(pol["id"], {})
		if not cur.is_empty() and absf(float(cur["value"]) - PolicyMath.snap(pol, value)) < 0.0001:
			continue
		var is_cabinet := int(gov.get("pm_party", -1)) == int(p["id"])
		var proposer := "内閣" if is_cabinet else "%s（議員立法）" % p["name"]
		submit_bill(gs, pol["id"], value, 0, 0, PolicyMath.default_switches(), proposer, int(p["id"]))


static func process_bills(gs: GameState) -> void:
	var s: Dictionary = gs.state
	for b in pending_bills(s):
		b["months_left"] = int(b["months_left"]) - 1
		if int(b["months_left"]) > 0:
			continue
		b["stage"] = "本会議"
		var v := vote(gs, b)
		b["votes"] = v
		b["decided"] = date_text(s)
		if int(v["for"]) > int(v["against"]):
			b["status"] = "可決"
			b["stage"] = "成立"
			enact(gs, b)
		else:
			b["status"] = "否決"
			var text := "「%s」が否決された（賛成%s・反対%s）" % [b["title"], UiTheme.fmt_num(int(v["for"])), UiTheme.fmt_num(int(v["against"]))]
			add_history(s, "否決", b, text)
			add_news(s, text)
			gs.add_log(text)
	# 古い決着済みの法案は一覧から外す（記録は history.policies に残る）
	var bills: Array = s["policy"]["bills"]
	var decided := 0
	for b in bills:
		if b["status"] != "審議中":
			decided += 1
	while decided > BILLS_KEEP:
		for i in range(bills.size()):
			if bills[i]["status"] != "審議中":
				bills.remove_at(i)
				decided -= 1
				break


## 採決。党議拘束70%＋各議員の判断30%、棄権・欠席は数%
static func vote(gs: GameState, b: Dictionary) -> Dictionary:
	var s: Dictionary = gs.state
	var r := gs.rng
	var p := find_policy(s, b["policy_id"])
	var popular := float(p["effect"].get("支持", 0.0)) * float(b["eff_dir"]) * float(b["dir"])
	var cabinet_bill := str(b["proposer"]) == "内閣"
	var yes := 0
	var no := 0
	var abst := 0
	for party in s["parties"]:
		var seats := int(party["seats"])
		if seats <= 0:
			continue
		var st := int(party["policies"].get(b["field"], 0)) * int(b["eff_dir"])
		var line := 0
		if st > 0:
			line = 1
		elif st < 0:
			line = -1
		if cabinet_bill:
			if bool(party.get("is_ruling", false)):
				line = 1 if st > -2 else -1
			elif line == 0:
				line = -1
		elif int(b["party_id"]) == int(party["id"]):
			line = 1
		var absent := int(round(float(seats) * r.randf_range(0.01, 0.06)))
		var present := seats - absent
		abst += absent
		var whipped := 0 if line == 0 else int(round(float(present) * 0.7))
		if line > 0:
			yes += whipped
		elif line < 0:
			no += whipped
		var free := present - whipped
		var p_yes := clampf(0.5 + 0.12 * float(st) + 0.4 * tanh(popular) + r.randf_range(-0.1, 0.1), 0.02, 0.98)
		var y := int(round(float(free) * p_yes))
		yes += y
		no += free - y
	return {"for": yes, "against": no, "abstain": abst}


## 可決した法案を施行（新規・改正は上書き、廃止は削除）
static func enact(gs: GameState, b: Dictionary) -> void:
	var s: Dictionary = gs.state
	var p := find_policy(s, b["policy_id"])
	var enacted: Dictionary = s["policy"]["enacted"]
	var kind: String = b["kind"]
	var v: Dictionary = b["votes"]
	if kind == "廃止":
		enacted.erase(b["policy_id"])
	else:
		var sw := {"pace": int(b["pace"]), "funding": b["funding"], "scope": b["scope"], "sunset": bool(b["sunset"]), "rider": b["rider"]}
		var c := PolicyMath.compute(p, float(b["value"]), int(b["opt"]), int(b["opt2"]), sw)
		enacted[b["policy_id"]] = {
			"policy_id": b["policy_id"], "name": p["name"], "field": b["field"], "dir": int(p["dir"]), "value": float(b["value"]),
			"opt": int(b["opt"]), "opt2": int(b["opt2"]), "pace": int(b["pace"]), "funding": b["funding"], "scope": b["scope"],
			"sunset": bool(b["sunset"]), "rider": b["rider"], "r": float(c["r"]), "e": c["e"], "ramp_months": int(c["ramp_months"]),
			"since": date_text(s), "since_idx": month_index(s),
		}
	refresh_policy(s)
	var label: String = {"新規": "成立", "改正": "改正", "廃止": "廃止"}[kind]
	var text := "「%s」が可決・%s（%s／賛成%s・反対%s）" % [b["title"], label, b["detail"], UiTheme.fmt_num(int(v["for"])), UiTheme.fmt_num(int(v["against"]))]
	add_history(s, label, b, text)
	add_news(s, text)
	gs.add_log(text)


static func _no_confidence(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var total := total_seats(s)
	var ruling := ruling_seats(s)
	var opp := total - ruling
	if opp <= 0:
		return
	var defect := int(round(float(ruling) * maxf(0.0, (25.0 - float(s["nation"]["approval"])) / 100.0) * gs.rng.randf_range(0.5, 1.5)))
	var yes := opp + defect
	var bill := {"title": "内閣不信任案", "field": "", "detail": "", "votes": {"for": yes, "against": total - yes, "abstain": 0}}
	var text := ""
	if yes * 2 > total:
		text = "内閣不信任案が可決（賛成%s・反対%s）。解散総選挙または内閣総辞職へ" % [UiTheme.fmt_num(yes), UiTheme.fmt_num(total - yes)]
		add_history(s, "不信任可決", bill, text + "（総選挙の処理は第3回で実装）")
		s["nation"]["approval"] = snappedf(minf(100.0, float(s["nation"]["approval"]) + 10.0), 0.1)
	else:
		text = "内閣不信任案が否決（賛成%s・反対%s）" % [UiTheme.fmt_num(yes), UiTheme.fmt_num(total - yes)]
		add_history(s, "不信任否決", bill, text)
	add_news(s, text)
	gs.add_log(text)


static func _constitution(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var total := total_seats(s)
	if total <= 0 or ruling_seats(s) * 3 < total * 2:
		return
	var text := "与党が全議席の3分の2以上（%s／%s）で憲法改正を発議した（国民投票は第3回で実装）" % [UiTheme.fmt_num(ruling_seats(s)), UiTheme.fmt_num(total)]
	add_history(s, "憲法改正発議", {"title": "憲法改正の発議", "field": "", "detail": "", "votes": {"for": ruling_seats(s), "against": total - ruling_seats(s), "abstain": 0}}, text)
	add_news(s, text)
	gs.add_log(text)


# =====================================================================
# 予算（年1回・3月）
# =====================================================================

static func base_revenue(s: Dictionary) -> float:
	var gdp := float(s["nation"].get("gdp", 0))
	if gdp <= 0.0:
		gdp = float(s["nation"].get("population", 0)) * 4000000.0 * 0.6
	return gdp * 0.30


## 与党のスタンスに合わせた配分率（初期値に掛けてから合計100に正規化）
static func auto_alloc(s: Dictionary) -> Dictionary:
	var pm := party_by_id(s, int(s.get("government", {}).get("pm_party", -1)))
	var out := {}
	var total := 0.0
	for fid in field_ids():
		var st := int(pm.get("policies", {}).get(fid, 0)) if not pm.is_empty() else 0
		var v := float(PolicyCatalog.BASE_ALLOC[fid]) * (1.0 + 0.1 * float(st))
		out[fid] = v
		total += v
	for fid in out:
		out[fid] = snappedf(float(out[fid]) * 100.0 / total, 0.01) if total > 0.0 else 0.0
	return out


static func run_budget(gs: GameState) -> void:
	var s: Dictionary = gs.state
	var pol: Dictionary = s["policy"]
	var score: Dictionary = pol["score"]
	var alloc: Dictionary
	if can_edit_budget(s) and typeof(pol.get("player_alloc")) == TYPE_DICTIONARY and not pol["player_alloc"].is_empty():
		alloc = pol["player_alloc"].duplicate()
	else:
		alloc = auto_alloc(s)
	# 財源「歳出削減」の政策: その分を他の分野から比例して引く
	var cut_total := 0.0
	var cut_fields := {}
	var bond := 0.0
	for rec in pol["enacted"].values():
		var c := find_policy(s, rec["policy_id"])
		if c.is_empty():
			continue
		var raw := absf(float(c["effect"].get("歳出", 0.0)) * float(rec["r"]))
		if rec["funding"] == "歳出削減":
			cut_total += raw
			cut_fields[rec["field"]] = true
		elif rec["funding"] == "国債":
			bond += absf(float(rec["e"].get("歳出", 0.0)))
	if cut_total > 0.0:
		var others := 0.0
		for fid in alloc:
			if not cut_fields.has(fid):
				others += float(alloc[fid])
		if others > 0.0:
			for fid in alloc:
				if not cut_fields.has(fid):
					alloc[fid] = snappedf(maxf(0.0, float(alloc[fid]) - cut_total * float(alloc[fid]) / others), 0.01)
	var alloc_sum := 0.0
	for fid in alloc:
		alloc_sum += float(alloc[fid])
	var base := base_revenue(s)
	var revenue := base * (1.0 + float(score.get("歳入", 0.0)) / 100.0)
	var debt := float(s["nation"].get("debt", 0.0))
	var debt_service := debt * 0.015
	var expenditure := base * alloc_sum / 100.0 * (1.0 + float(score.get("歳出", 0.0)) / 100.0) + debt_service
	var balance := revenue - expenditure
	var bond_issue := base * bond / 100.0
	debt = maxf(0.0, debt - balance + bond_issue)
	s["nation"]["debt"] = snappedf(debt, 1.0)
	var year := int(s["time"]["year"])
	pol["alloc"] = alloc
	pol["budget"] = {
		"total": snappedf(expenditure, 1.0), "year": year, "base_revenue": snappedf(base, 1.0), "revenue": snappedf(revenue, 1.0),
		"expenditure": snappedf(expenditure, 1.0), "balance": snappedf(balance, 1.0), "debt_service": snappedf(debt_service, 1.0),
		"bond_issue": snappedf(bond_issue, 1.0), "debt": snappedf(debt, 1.0), "alloc_sum": snappedf(alloc_sum, 0.01),
	}
	var bh: Array = pol["budget_history"]
	bh.append({"year": year, "revenue": snappedf(revenue, 1.0), "expenditure": snappedf(expenditure, 1.0), "balance": snappedf(balance, 1.0), "debt": snappedf(debt, 1.0)})
	while bh.size() > 100:
		bh.pop_front()


# =====================================================================
# セーブの整数の復元
# =====================================================================

static func normalize(d: Dictionary) -> void:
	if typeof(d.get("citizens")) == TYPE_DICTIONARY and typeof(d["citizens"].get("cohorts")) == TYPE_ARRAY:
		for co in d["citizens"]["cohorts"]:
			GameState._int_keys(co, ["id", "city_id", "pop", "party_id"])
	for p in d["parties"]:
		GameState._int_keys(p, ["members"])
		if typeof(p.get("policies")) == TYPE_DICTIONARY:
			GameState._ints_in_tree(p["policies"])
		if typeof(p.get("factions")) == TYPE_ARRAY:
			for f in p["factions"]:
				GameState._int_keys(f, ["ideology", "influence"])
	if typeof(d.get("government")) == TYPE_DICTIONARY:
		var g: Dictionary = d["government"]
		GameState._int_keys(g, ["pm_party"])
		if typeof(g.get("coalition")) == TYPE_ARRAY:
			GameState._ints_in_tree(g["coalition"])
		for c in g.get("cabinet", []):
			GameState._int_keys(c, ["party_id"])
	var pol: Dictionary = d["policy"]
	if typeof(pol.get("fields")) == TYPE_DICTIONARY:
		for f in pol["fields"].values():
			GameState._int_keys(f, ["level", "min", "max", "count"])
	if typeof(pol.get("catalog")) == TYPE_DICTIONARY:
		for arr in pol["catalog"].values():
			for c in arr:
				GameState._int_keys(c, ["dir"])
	if typeof(pol.get("enacted")) == TYPE_DICTIONARY:
		for rec in pol["enacted"].values():
			GameState._int_keys(rec, ["dir", "opt", "opt2", "pace", "ramp_months", "since_idx"])
	if typeof(pol.get("bills")) == TYPE_ARRAY:
		for b in pol["bills"]:
			GameState._int_keys(b, ["id", "dir", "eff_dir", "opt", "opt2", "pace", "months_left", "party_id"])
			if typeof(b.get("votes")) == TYPE_DICTIONARY:
				GameState._ints_in_tree(b["votes"])
	GameState._int_keys(pol, ["next_bill_id"])
	if typeof(pol.get("budget")) == TYPE_DICTIONARY:
		GameState._int_keys(pol["budget"], ["year"])
	for key in ["budget_history", "news"]:
		if typeof(pol.get(key)) == TYPE_ARRAY:
			for e in pol[key]:
				GameState._int_keys(e, ["year", "month"])
	if typeof(d["history"].get("policies")) == TYPE_ARRAY:
		for e in d["history"]["policies"]:
			if typeof(e) == TYPE_DICTIONARY and typeof(e.get("votes")) == TYPE_DICTIONARY:
				GameState._ints_in_tree(e["votes"])

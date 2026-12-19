class_name PolicyMath
extends RefCounted
## 政策1本の実効効果を計算する純粋関数（UIのプレビューとゲームの処理の両方から呼ぶ）。
##   r = clamp((value - base) / (std - base), 0.1, 3.0)
##   e[key] = effect[key] * r + opt_mod + funding_mod + sunset_mod + rider_mod
##   財源=歳出削減 → e["歳出"] = 0 / 適用範囲=大都市先行 → 全キー×0.6 / ペース3年以上 → 支持・景気の負の値×0.6
##   ramp_months = max(pace*12, 60 if scope=="5年で全国" else 0)

const KEYS := ["支持", "低", "中", "高", "歳入", "歳出", "景気", "雇用", "物価", "治安"]
const LIMITS := {"支持": 15.0, "低": 20.0, "中": 20.0, "高": 20.0, "歳入": 30.0, "歳出": 30.0, "景気": 3.0, "雇用": 3.0, "物価": 3.0, "治安": 3.0}
const PACES := [1, 3, 10]
const PACE_NAMES := {1: "即時（1年）", 3: "3年", 10: "10年"}
const FUNDINGS := ["標準", "国債", "増税", "歳出削減"]
const SCOPES := ["全国一律", "大都市先行", "5年で全国"]
const RIDERS := ["なし", "減税併用", "給付併用", "規制緩和併用"]
## 財源スイッチの加算（「増税」は歳出ぶんを歳入で賄う加算を別に計算する）
const FUNDING_MOD := {
	"標準": {},
	"国債": {"支持": 0.2, "物価": 0.05},
	"増税": {"支持": -0.2, "中": -0.2, "高": -0.2},
	"歳出削減": {"支持": -0.1, "低": -0.2},
}
const SUNSET_MOD := {"支持": 0.4}
const RIDER_MOD := {
	"なし": {},
	"減税併用": {"歳入": -0.3, "高": 0.5, "支持": 0.2},
	"給付併用": {"歳出": 0.3, "低": 0.5, "支持": 0.3},
	"規制緩和併用": {"景気": 0.2, "治安": -0.3, "支持": 0.2},
}


static func default_switches() -> Dictionary:
	return {"pace": 1, "funding": "標準", "scope": "全国一律", "sunset": false, "rider": "なし"}


static func zero_effects() -> Dictionary:
	var d := {}
	for k in KEYS:
		d[k] = 0.0
	return d


## つまみの値を範囲内・目盛りに合わせる
static func snap(p: Dictionary, value: float) -> float:
	var mn: float = p["min"]
	var mx: float = p["max"]
	var st: float = p["step"]
	var v := clampf(value, mn, mx)
	v = mn + round((v - mn) / st) * st
	v = clampf(v, mn, mx)
	return snappedf(v, 0.0001)


static func ratio(p: Dictionary, value: float) -> float:
	var base: float = p["base"]
	var std: float = p["std"]
	return clampf((value - base) / (std - base), 0.1, 3.0)


## 基準値に戻す提出（＝廃止）かどうか
static func is_repeal(p: Dictionary, value: float) -> bool:
	return absf(value - float(p["base"])) < float(p["step"]) * 0.5


static func magnitude(r: float) -> int:
	if r < 0.75:
		return 1
	if r < 1.25:
		return 2
	return 3


static func _add(e: Dictionary, mod: Dictionary) -> void:
	for k in mod:
		e[k] = float(e.get(k, 0.0)) + float(mod[k])


static func _opt_mod(p: Dictionary, key: String, idx: int) -> Dictionary:
	if not p.has(key):
		return {}
	var ch: Array = p[key]["choices"]
	if idx < 0 or idx >= ch.size():
		return {}
	return ch[idx]["mod"]


## 実効効果。戻り値 {"r", "e"(10キー), "ramp_months", "magnitude"}
static func compute(p: Dictionary, value: float, opt: int, opt2: int, sw: Dictionary) -> Dictionary:
	var r := ratio(p, value)
	var e := zero_effects()
	var eff: Dictionary = p["effect"]
	for k in eff:
		e[k] = float(eff[k]) * r
	_add(e, _opt_mod(p, "opt", opt))
	_add(e, _opt_mod(p, "opt2", opt2))
	var funding: String = str(sw.get("funding", "標準"))
	_add(e, FUNDING_MOD.get(funding, {}))
	if funding == "増税":
		e["歳入"] = float(e["歳入"]) + maxf(0.0, float(e["歳出"]))
	if bool(sw.get("sunset", false)):
		_add(e, SUNSET_MOD)
	_add(e, RIDER_MOD.get(str(sw.get("rider", "なし")), {}))
	if funding == "歳出削減":
		e["歳出"] = 0.0
	var scope: String = str(sw.get("scope", "全国一律"))
	if scope == "大都市先行":
		for k in e:
			e[k] = float(e[k]) * 0.6
	var pace := int(sw.get("pace", 1))
	if pace >= 3:
		for k in ["支持", "景気"]:
			if float(e[k]) < 0.0:
				e[k] = float(e[k]) * 0.6
	var ramp := maxi(pace * 12, 60 if scope == "5年で全国" else 0)
	return {"r": r, "e": e, "ramp_months": ramp, "magnitude": magnitude(r)}


## 立ち上がりの割合（0〜1）
static func ramp_factor(months_since: int, ramp_months: int) -> float:
	if ramp_months <= 0:
		return 1.0
	return clampf(float(months_since) / float(ramp_months), 0.0, 1.0)


static func clamp_score(score: Dictionary) -> Dictionary:
	for k in KEYS:
		var lim: float = LIMITS[k]
		score[k] = clampf(float(score.get(k, 0.0)), -lim, lim)
	return score


static func fmt_value(v: float) -> String:
	if is_equal_approx(v, round(v)):
		return UiTheme.fmt_num(int(round(v)))
	var s := "%.2f" % v
	s = s.rstrip("0").rstrip(".")
	return s


## 「消費税率 10%→15%」
static func detail(p: Dictionary, value: float) -> String:
	var unit: String = p["unit"]
	return "%s %s%s→%s%s" % [p["knob"], fmt_value(float(p["base"])), unit, fmt_value(value), unit]


## 「最高税率 45→55（45-65 %）」
static func knob_text(p: Dictionary) -> String:
	return "%s %s→%s（%s-%s %s）" % [p["knob"], fmt_value(float(p["base"])), fmt_value(float(p["std"])), fmt_value(float(p["min"])), fmt_value(float(p["max"])), p["unit"]]


## 0でないキーだけ「支持 +0.3 低 +0.4 …」
static func effect_text(e: Dictionary, sep: String = " ") -> String:
	var parts := []
	for k in KEYS:
		var v := float(e.get(k, 0.0))
		if absf(v) >= 0.005:
			parts.append("%s %s" % [k, signed(v)])
	return sep.join(parts) if not parts.is_empty() else "効果なし"


static func signed(v: float) -> String:
	var s := "%.2f" % v
	s = s.rstrip("0").rstrip(".")
	if s == "-0":
		s = "0"
	return ("+" + s) if v > 0.0 else s


## プレビュー: 提出したときの差分（新規は e、改正は 新e−旧e、廃止は −旧e）。
## 戻り値 {"kind": "新規"/"改正"/"廃止"/"変更なし", "e": 新しい実効効果, "delta": 差分, "r", "magnitude", "ramp_months"}
static func preview(p: Dictionary, value: float, opt: int, opt2: int, sw: Dictionary, current: Dictionary) -> Dictionary:
	var has_cur := not current.is_empty()
	if is_repeal(p, value):
		var d := zero_effects()
		if has_cur:
			for k in KEYS:
				d[k] = -float(current["e"].get(k, 0.0))
		return {"kind": "廃止" if has_cur else "変更なし", "e": zero_effects(), "delta": d, "r": 0.0, "magnitude": 0, "ramp_months": 0}
	var c := compute(p, value, opt, opt2, sw)
	var delta := zero_effects()
	for k in KEYS:
		delta[k] = float(c["e"][k]) - (float(current["e"].get(k, 0.0)) if has_cur else 0.0)
	c["kind"] = "改正" if has_cur else "新規"
	c["delta"] = delta
	return c

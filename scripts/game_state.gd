class_name GameState
extends RefCounted
## ゲームの状態（state）・乱数・新規ゲーム生成・月次処理・セーブ/ロード。
##
## state: Dictionary
## {
##   "version": 1, "seed": 12345, "rng_state": "0",
##   "config": {"world": {}, "scale": {}, "regime": {}, "election": {}, "player": {}, "difficulty": "normal"},
##   "time": {"year": 1, "month": 4},
##   "nation": {"name": "", "population": 0, "gdp": 0, "inflation": 0.0, "unemployment": 0.0, "approval": 50.0, "debt": 0.0},
##   "regions": [ {"id": 0, "name": ""} ],
##   "cities": [ {"id": 0, "name": "", "region_id": 0, "pop": 0, "x": 0.0, "y": 0.0, "industry": {}, "unemployment": 0.0, "crime": 0.0, "land_price": 0.0} ],
##   "parties": [ {"id": 0, "name": "", "ideology": {"econ": 50, "social": 50, "authority": 50, "foreign": 50, "religion": 50}, "support": 0.0, "seats": 0, "leader": "", "is_ruling": false} ],
##   "corporations": [ {"id": 0, "name": "", "industry": "", "city_id": 0, "employees": 0, "cash": 0.0, "revenue": 0.0, "profit": 0.0, "listed": false, "owner": "cpu", "price": 0.0} ],
##   "media": [],
##   "player": {"name": "", "gender": "", "age": 30, "city_id": 0, "job": "", "cash": 0.0, "assets": 0.0, "skills": {"study": 0, "social": 0, "stamina": 0, "politics": 0, "management": 0, "fame": 0}, "health": 80.0, "happiness": 60.0, "notoriety": 0.0, "wanted": 0, "party_id": -1, "office": "", "company_id": -1, "criminal_record": []},
##   "policy": {"fields": [], "laws": [], "budget": {}, "tax": {}},
##   "history": {"chronicle": [], "elections": [], "policies": [], "snapshots": []},
##   "log": [],
##   "map": {"terrain": "島国", "land": [[x, y], ...]}   # 地図の陸地の多角形（0〜1の座標）
## }
## industry は {"agri": %, "manu": %, "service": %, "it": %}（整数、合計100）。
## log / chronicle の1件は {"year": int, "month": int, "text": String}。
## snapshots の1件は {"year": int, "population": int, "gdp": int, "unemployment": float, "inflation": float, "approval": float}。

const VERSION := 1
const START_YEAR := 1
const START_MONTH := 4
const LOG_MAX := 300
const SAVE_SLOTS := ["user://save_1.json", "user://save_2.json", "user://save_3.json"]
const AUTOSAVE_PATH := "user://autosave.json"

const INDUSTRIES := ["農業", "漁業", "食品", "小売", "飲食", "宿泊・観光", "建設", "不動産", "製造（機械）", "製造（電子部品）", "自動車", "化学", "医薬", "鉄鋼", "エネルギー", "通信", "IT・ソフトウェア", "ゲーム", "アニメ・映画", "出版", "放送", "広告", "運輸", "物流", "金融", "保険", "人材", "教育", "医療", "福祉", "コンサル", "警備", "スポーツ", "輸出入商社"]
const INDUSTRY_SECTOR := {
	"農業": "agri", "漁業": "agri",
	"食品": "manu", "建設": "manu", "製造（機械）": "manu", "製造（電子部品）": "manu", "自動車": "manu", "化学": "manu", "医薬": "manu", "鉄鋼": "manu", "エネルギー": "manu",
	"通信": "it", "IT・ソフトウェア": "it", "ゲーム": "it",
}
const INDUSTRY_WORD := {
	"農業": "農産", "漁業": "水産", "食品": "食品", "小売": "ストア", "飲食": "フーズ", "宿泊・観光": "観光", "建設": "建設", "不動産": "不動産",
	"製造（機械）": "機械", "製造（電子部品）": "電子", "自動車": "自動車", "化学": "化学", "医薬": "製薬", "鉄鋼": "製鉄", "エネルギー": "電力",
	"通信": "通信", "IT・ソフトウェア": "システムズ", "ゲーム": "ゲームス", "アニメ・映画": "映像", "出版": "出版", "放送": "放送", "広告": "広告",
	"運輸": "運輸", "物流": "ロジスティクス", "金融": "銀行", "保険": "保険", "人材": "キャリア", "教育": "学院", "医療": "メディカル", "福祉": "ケア",
	"コンサル": "コンサルティング", "警備": "警備保障", "スポーツ": "スポーツ", "輸出入商社": "商事",
}
const SECTOR_NAMES := {"agri": "農林水産業", "manu": "製造業", "service": "サービス業", "it": "IT"}
const SECTORS := ["agri", "manu", "service", "it"]
const SKILL_NAMES := {"study": "学力", "social": "社交性", "stamina": "体力", "politics": "政治力", "management": "経営力", "fame": "知名度"}
const SKILL_KEYS := ["study", "social", "stamina", "politics", "management", "fame"]

const WORLD_PRESET_NAMES := ["現代・日本型", "現代・アメリカ型", "近代（19世紀）", "中世", "近未来・SF", "カスタム"]
const SCALE_PRESET_NAMES := ["村", "町", "市", "県", "国家", "大国"]
const REGIME_PRESET_NAMES := ["議院内閣制", "大統領制", "半大統領制", "社会主義・計画経済", "権威主義", "独裁", "カスタム"]
const ROLE_NAMES := ["普通の市民", "学生", "会社員", "公務員", "起業家", "政治家志望", "犯罪者", "フリーター", "無職"]
const TERRAINS := ["島国", "大陸", "内陸"]
const CLIMATES := ["温帯", "寒冷", "熱帯", "乾燥"]
const CULTURES := ["日本風", "欧米風", "中世欧州風", "自由入力"]
const ELECTION_SYSTEMS := ["小選挙区", "比例代表", "中選挙区", "小選挙区＋比例の混合", "なし"]
const DIFFICULTIES := ["easy", "normal", "hard"]
const DIFFICULTY_NAMES := {"easy": "易しい", "normal": "普通", "hard": "難しい"}

# --- 名前の素材 ---
const JP_CITY := ["青葉", "港南", "霧ヶ丘", "桜井", "白浜", "緑川", "朝日", "東雲", "若松", "柏木", "高森", "鶴見", "星野", "宮浦", "浜崎", "北見", "南条", "千早", "春日", "美原", "大淀", "錦織", "清水", "松原", "竹原", "梅ヶ丘", "藤沢", "菊川", "葵", "和泉", "水沢", "月見", "光ヶ丘", "雲雀", "黒岩", "銀杏", "秋月", "夕陽ヶ丘", "石動", "富岡"]
const WEST_CITY := ["ニューポート", "リバーサイド", "スプリングフィールド", "オークヒル", "グレンウッド", "ハーバービュー", "メイプルトン", "フェアモント", "ブルックヘイブン", "クリアウォーター", "ウェストフィールド", "レイクランド", "ストーンブリッジ", "パインクレスト", "シルバーデール", "ノースゲート", "イーストン", "ハミルトン", "ベルビュー", "ミルフォード", "ロックポート", "グリーンビル", "エバーグレン", "サンセット", "ウィロウビー", "アッシュフォード", "キングストン", "ヘイブン", "ブライトン", "クレストウッド", "ハイランド", "ローズモント"]
const MED_CITY := ["ヴァルデン", "ロスベルク", "アイゼンハイム", "グラーフェン", "ミルトン", "オーヴェル", "サン・リュック", "ブランシュ", "エルムウッド", "ドラッヘンフェルス", "フォルクシュタット", "ラヴェンナ", "モンテロッサ", "カステルノ", "ヘルムガルト", "シルヴァリス", "ノルトマルク", "ズートブルク", "リンデンタール", "ヴィンターホルン", "ハイデルン", "ローゼンタール", "アルトドルフ", "ベルクハイム", "ケーニヒスホーフ", "マリエンブルク", "フロスティア", "オークエンド", "グレイモア", "ストーンホルム", "エーデルシュタイン", "ヴェストファル"]
const JP_NATION := ["日向", "大和", "瑞穂", "秋津", "扶桑", "敷島", "葦原", "八洲", "朝霧", "白鷺", "蒼海", "東和", "千歳", "常磐", "桜花", "明光"]
const WEST_NATION := ["アルドリア", "ノヴァリス", "ウェストリア", "エヴァランド", "フリーダニア", "コロナリア", "セレスティア", "リバティア"]
const MED_NATION := ["ヴァルトハイム", "ローレンシア", "グランメール", "アステリア", "ノルディア", "カレドール", "エストマルク", "ルミナール"]
const REGION_NAMES := ["北辺", "東海", "西海", "南洋", "中央", "山陽", "山陰", "北陸", "東山", "南海", "湖東", "浜手", "高原", "臨海"]
const JP_SURNAME := ["佐藤", "鈴木", "高橋", "田中", "伊藤", "渡辺", "山本", "中村", "小林", "加藤", "吉田", "山田", "佐々木", "山口", "松本", "井上", "木村", "林", "清水", "山崎", "森", "池田", "橋本", "阿部", "石川", "前田", "藤田", "小川", "岡田", "長谷川"]
const JP_MALE := ["一郎", "健太", "翔", "大輔", "拓也", "誠", "浩", "隆", "修", "直樹", "和也", "亮"]
const JP_FEMALE := ["花子", "陽子", "美咲", "由美", "恵", "彩", "真由美", "裕子", "愛", "智子", "沙織", "優子"]
const WEST_MALE := ["ジョン", "マイケル", "デヴィッド", "ロバート", "ジェームズ", "ウィリアム", "トーマス", "ダニエル"]
const WEST_FEMALE := ["メアリー", "エミリー", "サラ", "ジェシカ", "エリザベス", "アンナ", "ローラ", "ケイト"]
const WEST_LAST := ["スミス", "ジョンソン", "ブラウン", "ミラー", "デイヴィス", "ウィルソン", "テイラー", "アンダーソン", "クラーク", "ホワイト", "ハリス", "マーティン"]
const MED_MALE := ["ジャン", "ハインリヒ", "ギヨーム", "ルドルフ", "エドマンド", "アルブレヒト", "ロベール", "オットー"]
const MED_FEMALE := ["マルグリット", "イザベル", "エレオノーラ", "マティルダ", "ジャンヌ", "ベアトリクス", "ヘレナ", "アデル"]
const MED_LAST := ["フォン・アイゼン", "ド・ブランシュ", "フォン・リンデン", "ド・サンクレール", "フォン・ハイデ", "ド・ラ・トゥール", "フォン・シュタイン", "ド・ベルモン"]
const PARTY_MODERN := ["自由民主党", "立憲国民党", "社会民主党", "国民保守党", "未来改革党", "緑の党", "共和連合", "労働者党", "公正党", "維新の会", "平和市民党", "新進党", "中道連合", "地方の声", "自由市民党", "国家刷新党"]
const PARTY_MEDIEVAL := ["国王派", "貴族連合", "商人ギルド党", "教会派", "農民同盟", "騎士団派", "改革派", "都市同盟", "辺境伯派", "職人組合党", "学院派", "民衆派"]
const CORP_STEM := ["大和", "日の出", "富士見", "太陽", "北斗", "銀河", "三ツ星", "双葉", "旭", "光陽", "丸八", "東亜", "中央", "新星", "菱和", "協和", "共栄", "大成", "明和", "昭栄", "青空", "若葉", "白銀", "朝凪", "鳳凰", "瑞光", "黎明", "天馬", "蒼穹", "アトラス", "ノーザン", "パシフィック", "ユニオン", "ゼニス", "ブルーリッジ", "ギャラクシー", "オリオン", "フェニックス"]

var state: Dictionary = {}
var rng := RandomNumberGenerator.new()


# =====================================================================
# プリセット
# =====================================================================

static func world_presets() -> Dictionary:
	return {
		"現代・日本型": {"tech": 8, "guns": true, "religion": 2, "women": 6, "literacy": 99, "urban": 92, "terrain": "島国", "climate": "温帯", "resources": 4, "culture": "日本風", "industry": {"agri": 4, "manu": 24, "service": 62, "it": 10}},
		"現代・アメリカ型": {"tech": 8, "guns": true, "religion": 6, "women": 7, "literacy": 99, "urban": 83, "terrain": "大陸", "climate": "温帯", "resources": 8, "culture": "欧米風", "industry": {"agri": 3, "manu": 18, "service": 66, "it": 13}},
		"近代（19世紀）": {"tech": 4, "guns": true, "religion": 7, "women": 2, "literacy": 50, "urban": 30, "terrain": "島国", "climate": "温帯", "resources": 5, "culture": "日本風", "industry": {"agri": 50, "manu": 30, "service": 20, "it": 0}},
		"中世": {"tech": 1, "guns": false, "religion": 9, "women": 1, "literacy": 10, "urban": 8, "terrain": "大陸", "climate": "温帯", "resources": 5, "culture": "中世欧州風", "industry": {"agri": 75, "manu": 13, "service": 12, "it": 0}},
		"近未来・SF": {"tech": 10, "guns": true, "religion": 1, "women": 9, "literacy": 100, "urban": 97, "terrain": "島国", "climate": "温帯", "resources": 5, "culture": "日本風", "industry": {"agri": 2, "manu": 15, "service": 55, "it": 28}},
	}


static func scale_presets() -> Dictionary:
	return {
		"村": {"population": 3000, "cities": 2, "regions": 1, "corporations": 10, "parties": 2, "seats": 20},
		"町": {"population": 30000, "cities": 3, "regions": 1, "corporations": 30, "parties": 3, "seats": 24},
		"市": {"population": 200000, "cities": 6, "regions": 2, "corporations": 80, "parties": 4, "seats": 40},
		"県": {"population": 1000000, "cities": 12, "regions": 4, "corporations": 200, "parties": 5, "seats": 60},
		"国家": {"population": 10000000, "cities": 20, "regions": 8, "corporations": 600, "parties": 6, "seats": 300},
		"大国": {"population": 50000000, "cities": 30, "regions": 12, "corporations": 1500, "parties": 8, "seats": 465},
	}


static func regime_presets() -> Dictionary:
	return {
		"議院内閣制": {"econ": 60, "political": 80, "social": 55, "foreign": 60, "secular": 80, "ideology_name": "自由民主主義", "has_elections": true},
		"大統領制": {"econ": 70, "political": 80, "social": 50, "foreign": 55, "secular": 70, "ideology_name": "自由主義", "has_elections": true},
		"半大統領制": {"econ": 55, "political": 75, "social": 55, "foreign": 60, "secular": 85, "ideology_name": "共和主義", "has_elections": true},
		"社会主義・計画経済": {"econ": 10, "political": 30, "social": 50, "foreign": 30, "secular": 90, "ideology_name": "社会主義", "has_elections": true},
		"権威主義": {"econ": 50, "political": 25, "social": 30, "foreign": 35, "secular": 50, "ideology_name": "国家保守主義", "has_elections": true},
		"独裁": {"econ": 40, "political": 5, "social": 20, "foreign": 20, "secular": 40, "ideology_name": "全体主義", "has_elections": false},
	}


## 立場ごとの初期資金・スキル（学力・社交性・体力・政治力・経営力・知名度）
static func role_presets() -> Dictionary:
	return {
		"普通の市民": {"job": "一般市民", "cash": 3000000, "skills": [40, 40, 50, 10, 10, 5]},
		"学生": {"job": "学生", "cash": 300000, "skills": [60, 45, 60, 5, 5, 2]},
		"会社員": {"job": "会社員", "cash": 5000000, "skills": [50, 45, 50, 10, 25, 5]},
		"公務員": {"job": "公務員", "cash": 6000000, "skills": [60, 40, 45, 25, 15, 5]},
		"起業家": {"job": "起業家", "cash": 20000000, "skills": [50, 55, 50, 15, 60, 15]},
		"政治家志望": {"job": "政治家志望", "cash": 8000000, "skills": [55, 65, 45, 50, 20, 20]},
		"犯罪者": {"job": "無職（裏稼業）", "cash": 1000000, "skills": [20, 40, 65, 5, 15, 10]},
		"フリーター": {"job": "フリーター", "cash": 800000, "skills": [30, 45, 55, 5, 5, 2]},
		"無職": {"job": "無職", "cash": 100000, "skills": [30, 30, 40, 5, 5, 1]},
	}


static func apply_world_preset(config: Dictionary, preset: String) -> void:
	config["world"]["preset"] = preset
	var p: Dictionary = world_presets().get(preset, {})
	if p.is_empty():
		return
	for k in p:
		if k == "industry":
			config["scale"]["industry"] = p[k].duplicate()
		else:
			config["world"][k] = p[k]


static func apply_scale_preset(config: Dictionary, preset: String) -> void:
	config["scale"]["preset"] = preset
	var p: Dictionary = scale_presets().get(preset, {})
	if p.is_empty():
		return
	for k in p:
		if k == "seats":
			config["election"]["seats"] = p[k]
		else:
			config["scale"][k] = p[k]


static func apply_regime_preset(config: Dictionary, preset: String) -> void:
	config["regime"]["preset"] = preset
	var p: Dictionary = regime_presets().get(preset, {})
	for k in p:
		config["regime"][k] = p[k]


static func apply_role_preset(config: Dictionary, role: String) -> void:
	config["player"]["role"] = role
	var p: Dictionary = role_presets().get(role, {})
	if p.is_empty():
		return
	config["player"]["cash"] = p["cash"]
	var sk: Array = p["skills"]
	for i in range(SKILL_KEYS.size()):
		config["player"]["skills"][SKILL_KEYS[i]] = sk[i]


static func default_config() -> Dictionary:
	var c := {
		"world": {"preset": "", "tech": 5, "guns": true, "religion": 5, "women": 5, "literacy": 80, "urban": 50, "terrain": "島国", "climate": "温帯", "resources": 5, "culture": "日本風", "culture_custom": ""},
		"scale": {"preset": "", "population": 200000, "cities": 6, "regions": 2, "corporations": 80, "parties": 4, "budget_pct": 100, "industry": {"agri": 10, "manu": 25, "service": 55, "it": 10}},
		"regime": {"preset": "", "econ": 50, "political": 50, "social": 50, "foreign": 50, "secular": 50, "ideology_name": "", "has_elections": true},
		"election": {"system": "小選挙区＋比例の混合", "seats": 40, "term": 4, "vote_age": 18, "candidate_age": 25, "compulsory": false, "abstain_penalty": "なし", "deposit": "少額", "finance_reg": true, "subsidy": true, "malapportionment": "均等", "gerrymander": false, "referendum": true},
		"player": {"name": "佐藤 一郎", "gender": "男性", "age": 30, "city_index": 0, "role": "", "cash": 0, "skills": {"study": 0, "social": 0, "stamina": 0, "politics": 0, "management": 0, "fame": 0}},
		"difficulty": "normal",
	}
	apply_world_preset(c, "現代・日本型")
	apply_scale_preset(c, "市")
	apply_regime_preset(c, "議院内閣制")
	apply_role_preset(c, "会社員")
	return c


## 産業構成を合計100の整数に正規化する
static func normalize_industry(ind: Dictionary) -> Dictionary:
	var vals := []
	var total := 0.0
	for s in SECTORS:
		var v: float = maxf(0.0, float(ind.get(s, 0)))
		vals.append(v)
		total += v
	var out := {}
	if total <= 0.0:
		for s in SECTORS:
			out[s] = 25
		return out
	var sum := 0
	var max_i := 0
	for i in range(SECTORS.size()):
		var p := int(round(vals[i] * 100.0 / total))
		out[SECTORS[i]] = p
		sum += p
		if vals[i] > vals[max_i]:
			max_i = i
	out[SECTORS[max_i]] = int(out[SECTORS[max_i]]) + (100 - sum)
	return out


static func has_elections(config: Dictionary) -> bool:
	return bool(config["regime"].get("has_elections", true)) and str(config["election"].get("system", "")) != "なし"


# =====================================================================
# 乱数の小道具（RandomNumberGenerator のインスタンスだけを使う）
# =====================================================================

func _pick(arr: Array):
	return arr[rng.randi_range(0, arr.size() - 1)]


func _shuffled(arr: Array) -> Array:
	var a := arr.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = a[i]
		a[i] = a[j]
		a[j] = tmp
	return a


func _weighted_index(weights: Array) -> int:
	var total := 0.0
	for w in weights:
		total += float(w)
	if total <= 0.0:
		return rng.randi_range(0, weights.size() - 1)
	var r := rng.randf() * total
	for i in range(weights.size()):
		r -= float(weights[i])
		if r <= 0.0:
			return i
	return weights.size() - 1


func _culture() -> String:
	return str(state["config"]["world"].get("culture", "日本風"))


func _person_name(gender: String = "") -> String:
	if gender == "":
		gender = "男性" if rng.randf() < 0.5 else "女性"
	var female := gender == "女性"
	match _culture():
		"欧米風":
			return "%s・%s" % [_pick(WEST_FEMALE if female else WEST_MALE), _pick(WEST_LAST)]
		"中世欧州風":
			return "%s・%s" % [_pick(MED_FEMALE if female else MED_MALE), _pick(MED_LAST)]
		_:
			return "%s %s" % [_pick(JP_SURNAME), _pick(JP_FEMALE if female else JP_MALE)]


# =====================================================================
# 新規ゲーム
# =====================================================================

static func _merge(defaults: Dictionary, src: Dictionary) -> Dictionary:
	var out := defaults.duplicate(true)
	for k in src:
		if out.has(k) and typeof(out[k]) == TYPE_DICTIONARY and typeof(src[k]) == TYPE_DICTIONARY:
			out[k] = _merge(out[k], src[k])
		else:
			out[k] = src[k]
	return out


## 整数値の float を int に戻す（config・税率など、小数を持たない辞書用）
static func _ints_in_tree(v):
	match typeof(v):
		TYPE_DICTIONARY:
			for k in v:
				v[k] = _ints_in_tree(v[k])
			return v
		TYPE_ARRAY:
			for i in range(v.size()):
				v[i] = _ints_in_tree(v[i])
			return v
		TYPE_FLOAT:
			if is_equal_approx(v, round(v)):
				return int(round(v))
			return v
		_:
			return v


func new_game(config_in: Dictionary, seed_value: int) -> void:
	var config := _merge(default_config(), config_in)
	_ints_in_tree(config)
	var w: Dictionary = config["world"]
	var sc: Dictionary = config["scale"]
	sc["population"] = clampi(int(sc["population"]), 3000, 100000000)
	sc["cities"] = clampi(int(sc["cities"]), 2, 30)
	sc["regions"] = clampi(int(sc["regions"]), 1, 12)
	sc["corporations"] = clampi(int(sc["corporations"]), 10, 2000)
	sc["parties"] = clampi(int(sc["parties"]), 1, 12)
	sc["budget_pct"] = clampi(int(sc["budget_pct"]), 50, 300)
	sc["industry"] = normalize_industry(sc["industry"])
	config["election"]["seats"] = clampi(int(config["election"]["seats"]), 20, 500)
	if not DIFFICULTIES.has(config["difficulty"]):
		config["difficulty"] = "normal"

	rng = RandomNumberGenerator.new()
	rng.seed = seed_value
	state = {
		"version": VERSION, "seed": seed_value, "rng_state": "0",
		"config": config,
		"time": {"year": START_YEAR, "month": START_MONTH},
		"nation": {"name": "", "population": 0, "gdp": 0, "inflation": 0.0, "unemployment": 0.0, "approval": 50.0, "debt": 0.0},
		"regions": [], "cities": [], "parties": [], "corporations": [], "media": [],
		"player": {},
		"policy": {"fields": [], "laws": [], "budget": {}, "tax": {}},
		"history": {"chronicle": [], "elections": [], "policies": [], "snapshots": []},
		"log": [],
		"map": {"terrain": str(w["terrain"]), "land": []},
	}
	_gen_nation_name()
	_gen_map()
	_gen_cities()
	_gen_regions()
	_gen_parties()
	_gen_corporations()
	_gen_nation_stats()
	_gen_player()
	var n: Dictionary = state["nation"]
	add_log("%sの歴史が始まった（人口%s人・%d都市）" % [n["name"], UiTheme.fmt_num(int(n["population"])), state["cities"].size()])
	state["history"]["chronicle"].append({"year": START_YEAR, "month": START_MONTH, "text": "%s建国。政体は%s。" % [n["name"], config["regime"]["preset"] if str(config["regime"]["preset"]) != "" else "カスタム"]})
	state["rng_state"] = str(rng.state)


func _gen_nation_name() -> void:
	var regime: String = str(state["config"]["regime"]["preset"])
	match _culture():
		"欧米風":
			state["nation"]["name"] = _pick(WEST_NATION) + ("合衆国" if regime == "大統領制" else "共和国")
		"中世欧州風":
			state["nation"]["name"] = _pick(MED_NATION) + ("帝国" if regime == "独裁" else "王国")
		_:
			state["nation"]["name"] = _pick(JP_NATION) + "国"


func _gen_map() -> void:
	var terrain: String = state["map"]["terrain"]
	var land := []
	match terrain:
		"内陸":
			land = [[0.04, 0.05], [0.96, 0.05], [0.96, 0.95], [0.04, 0.95]]
		"大陸":
			land.append([0.0, 0.0])
			var p1 := rng.randf_range(0.0, TAU)
			var p2 := rng.randf_range(0.0, TAU)
			var steps := 20
			for i in range(steps + 1):
				var t := float(i) / float(steps)
				var x := 0.80 + 0.05 * sin(t * 7.0 + p1) + 0.03 * sin(t * 13.0 + p2) + rng.randf_range(-0.01, 0.01)
				land.append([snappedf(x, 0.0001), snappedf(t, 0.0001)])
			land.append([0.0, 1.0])
		_:
			var q1 := rng.randf_range(0.0, TAU)
			var q2 := rng.randf_range(0.0, TAU)
			var q3 := rng.randf_range(0.0, TAU)
			var n := 72
			for i in range(n):
				var a := TAU * float(i) / float(n)
				var r := 1.0 + 0.12 * sin(2.0 * a + q1) + 0.07 * sin(3.0 * a + q2) + 0.05 * sin(5.0 * a + q3) + rng.randf_range(-0.02, 0.02)
				var x := clampf(0.5 + cos(a) * 0.36 * r, 0.03, 0.97)
				var y := clampf(0.5 + sin(a) * 0.40 * r, 0.03, 0.97)
				land.append([snappedf(x, 0.0001), snappedf(y, 0.0001)])
	state["map"]["land"] = land


func land_polygon() -> PackedVector2Array:
	return GameState.polygon_of(state)


static func polygon_of(s: Dictionary) -> PackedVector2Array:
	var poly := PackedVector2Array()
	for p in s.get("map", {}).get("land", []):
		poly.append(Vector2(float(p[0]), float(p[1])))
	return poly


func _gen_cities() -> void:
	var config: Dictionary = state["config"]
	var w: Dictionary = config["world"]
	var sc: Dictionary = config["scale"]
	var n: int = sc["cities"]
	var total: int = sc["population"]
	# 人口の配分（都市化率が高いほど大都市に集中）
	var expo := 0.6 + float(w["urban"]) / 100.0 * 0.8
	var weights := []
	var wsum := 0.0
	for i in range(n):
		var wt := pow(1.0 / float(i + 1), expo) * rng.randf_range(0.8, 1.2)
		weights.append(wt)
		wsum += wt
	weights.sort()
	weights.reverse()
	var pops := []
	var assigned := 0
	for i in range(n):
		var p := int(floor(float(total) * weights[i] / wsum))
		p = maxi(p, 1)
		pops.append(p)
		assigned += p
	pops[0] = int(pops[0]) + (total - assigned)
	# 名前（重複なし）
	var stems: Array
	match _culture():
		"欧米風":
			stems = _shuffled(WEST_CITY)
		"中世欧州風":
			stems = _shuffled(MED_CITY)
		_:
			stems = _shuffled(JP_CITY)
	var jp := not (_culture() == "欧米風" or _culture() == "中世欧州風")
	# 位置
	var poly := land_polygon()
	var center := Vector2(0.5, 0.5)
	var positions := []
	var min_d := 0.55 / sqrt(float(n))
	for i in range(n):
		var placed := false
		var tries := 0
		var md := min_d
		while not placed:
			tries += 1
			if tries % 60 == 0:
				md *= 0.8
			var pt := Vector2(rng.randf_range(0.05, 0.95), rng.randf_range(0.06, 0.94))
			var outer := center + (pt - center) * 1.12
			if not Geometry2D.is_point_in_polygon(pt, poly) or not Geometry2D.is_point_in_polygon(outer, poly):
				continue
			var ok := true
			for q in positions:
				if _map_dist(pt, q) < md:
					ok = false
					break
			if ok or tries > 2000:
				positions.append(pt)
				placed = true
	# 都市データ
	var ind: Dictionary = sc["industry"]
	var tech: int = w["tech"]
	var cities := []
	for i in range(n):
		var pop: int = pops[i]
		var name: String = stems[i]
		if jp:
			if i == 0 or pop >= 50000:
				name += "市"
			elif pop >= 5000:
				name += "町"
			else:
				name += "村"
		var ci := {}
		for s in SECTORS:
			ci[s] = maxi(0, int(ind[s]) + rng.randi_range(-8, 8)) if int(ind[s]) > 0 else 0
		var base_crime := 10.0 + (100.0 - float(w["literacy"])) * 0.2 + float(w["urban"]) * 0.1 + (5.0 if bool(w["guns"]) else 0.0)
		var land_price := (5000.0 + pow(float(pop), 0.6) * 20.0) * (float(tech) + 1.0) / 9.0 * rng.randf_range(0.7, 1.3)
		cities.append({
			"id": i, "name": name, "region_id": 0, "pop": pop,
			"x": snappedf(positions[i].x, 0.0001), "y": snappedf(positions[i].y, 0.0001),
			"industry": normalize_industry(ci),
			"unemployment": snappedf(rng.randf_range(2.0, 8.0), 0.01),
			"crime": snappedf(clampf(base_crime + rng.randf_range(-6.0, 6.0), 0.0, 100.0), 0.01),
			"land_price": snappedf(maxf(100.0, land_price), 1.0),
		})
	state["cities"] = cities


static func _map_dist(a: Vector2, b: Vector2) -> float:
	# 地図は横長(1.6:1)なので x を伸ばして距離をとる
	return Vector2((a.x - b.x) * 1.6, a.y - b.y).length()


func _gen_regions() -> void:
	var cities: Array = state["cities"]
	var k := mini(int(state["config"]["scale"]["regions"]), cities.size())
	var names := _shuffled(REGION_NAMES)
	# 最遠点サンプリングで地方の中心都市を決める
	var seeds := [0]
	while seeds.size() < k:
		var best := -1
		var best_d := -1.0
		for i in range(cities.size()):
			if seeds.has(i):
				continue
			var d := 999.0
			for s in seeds:
				d = minf(d, _map_dist(_cpos(cities[i]), _cpos(cities[s])))
			if d > best_d:
				best_d = d
				best = i
		seeds.append(best)
	var regions := []
	for r in range(k):
		regions.append({"id": r, "name": str(names[r]) + "地方"})
	for c in cities:
		var best_r := 0
		var best_d := 999.0
		for r in range(k):
			var d := _map_dist(_cpos(c), _cpos(cities[seeds[r]]))
			if d < best_d:
				best_d = d
				best_r = r
		c["region_id"] = best_r
	state["regions"] = regions


static func _cpos(c: Dictionary) -> Vector2:
	return Vector2(float(c["x"]), float(c["y"]))


func _gen_parties() -> void:
	var config: Dictionary = state["config"]
	var rg: Dictionary = config["regime"]
	var n: int = config["scale"]["parties"]
	var names := _shuffled(PARTY_MEDIEVAL if _culture() == "中世欧州風" else PARTY_MODERN)
	var base := {"econ": int(rg["econ"]), "social": int(rg["social"]), "authority": 100 - int(rg["political"]), "foreign": int(rg["foreign"]), "religion": int(rg["secular"])}
	var weights := []
	var free := float(rg["political"]) / 100.0
	for i in range(n):
		# 自由度が低いほど第1党に支持が集中する
		weights.append(rng.randf_range(0.5, 1.5) * pow(1.0 / float(i + 1), 0.7 + (1.0 - free) * 1.5))
	var supports := _to_percent(weights)
	var parties := []
	for i in range(n):
		var ideo := {}
		for key in base:
			ideo[key] = clampi(int(base[key]) + rng.randi_range(-25, 25), 0, 100)
		parties.append({"id": i, "name": names[i], "ideology": ideo, "support": supports[i], "seats": 0, "leader": _person_name(), "is_ruling": false})
	state["parties"] = parties
	allocate_seats()


## 重みを合計100（小数1桁）の支持率にする
static func _to_percent(weights: Array) -> Array:
	var total := 0.0
	for w in weights:
		total += float(w)
	var out := []
	var sum := 0.0
	var max_i := 0
	for i in range(weights.size()):
		var p := snappedf(float(weights[i]) * 100.0 / total, 0.1) if total > 0.0 else snappedf(100.0 / weights.size(), 0.1)
		out.append(p)
		sum += p
		if out[i] > out[max_i]:
			max_i = i
	out[max_i] = snappedf(float(out[max_i]) + (100.0 - sum), 0.1)
	return out


## 定数×支持率を最大剰余法で配分（合計=定数）。選挙なしの政体では第1党が全議席。
func allocate_seats() -> void:
	var parties: Array = state["parties"]
	var seats: int = state["config"]["election"]["seats"]
	for p in parties:
		p["seats"] = 0
		p["is_ruling"] = false
	if parties.is_empty():
		return
	if not has_elections(state["config"]):
		var top := 0
		for i in range(parties.size()):
			if float(parties[i]["support"]) > float(parties[top]["support"]):
				top = i
		parties[top]["seats"] = seats
		parties[top]["is_ruling"] = true
		return
	var total := 0.0
	for p in parties:
		total += float(p["support"])
	var rem := []
	var given := 0
	for i in range(parties.size()):
		var q := float(seats) * float(parties[i]["support"]) / total if total > 0.0 else 0.0
		var f := int(floor(q))
		parties[i]["seats"] = f
		given += f
		rem.append([q - float(f), i])
	rem.sort_custom(func(a, b): return a[0] > b[0] if a[0] != b[0] else a[1] < b[1])
	var idx := 0
	while given < seats:
		var pi: int = rem[idx % rem.size()][1]
		parties[pi]["seats"] = int(parties[pi]["seats"]) + 1
		given += 1
		idx += 1
	var ruling := 0
	for i in range(parties.size()):
		if int(parties[i]["seats"]) > int(parties[ruling]["seats"]):
			ruling = i
	parties[ruling]["is_ruling"] = true


func _gen_corporations() -> void:
	var config: Dictionary = state["config"]
	var n: int = config["scale"]["corporations"]
	var ind: Dictionary = config["scale"]["industry"]
	var tech: int = config["world"]["tech"]
	var sector_count := {"agri": 0, "manu": 0, "service": 0, "it": 0}
	for name in INDUSTRIES:
		sector_count[INDUSTRY_SECTOR.get(name, "service")] += 1
	var ind_weights := []
	for name in INDUSTRIES:
		var s: String = INDUSTRY_SECTOR.get(name, "service")
		ind_weights.append(float(ind[s]) / float(sector_count[s]))
	var cities: Array = state["cities"]
	var city_weights := []
	var stems := CORP_STEM.duplicate()
	for c in cities:
		city_weights.append(float(c["pop"]))
		stems.append(str(c["name"]).trim_suffix("市").trim_suffix("町").trim_suffix("村"))
	var used := {}
	var corps := []
	for i in range(n):
		var industry: String = INDUSTRIES[_weighted_index(ind_weights)]
		var cid := _weighted_index(city_weights)
		var word: String = INDUSTRY_WORD[industry]
		var name := ""
		for t in range(8):
			name = str(_pick(stems)) + word
			if not used.has(name):
				break
		if used.has(name):
			for suffix in ["グループ", "ホールディングス", "工業", "産業"]:
				if not used.has(name + suffix):
					name = name + suffix
					break
		var base_name := name
		var k := 2
		while used.has(name):
			name = "%s第%d" % [base_name, k]
			k += 1
		used[name] = true
		var cap := maxi(5, int(float(cities[cid]["pop"]) * 0.3))
		var employees := clampi(int(exp(rng.randfn(3.5, 1.2))), 3, mini(50000, cap))
		var revenue := float(employees) * (2000000.0 + float(tech) * 1500000.0) * rng.randf_range(0.5, 1.8)
		var listed := employees >= 300 and tech >= 3 and rng.randf() < 0.6
		corps.append({
			"id": i, "name": name, "industry": industry, "city_id": cid, "employees": employees,
			"cash": snappedf(revenue * rng.randf_range(0.05, 0.4), 1.0),
			"revenue": snappedf(revenue, 1.0),
			"profit": snappedf(revenue * rng.randf_range(-0.05, 0.12), 1.0),
			"listed": listed, "owner": "cpu",
			"price": snappedf(rng.randf_range(300.0, 8000.0), 1.0) if listed else 0.0,
		})
	state["corporations"] = corps


func _gen_nation_stats() -> void:
	var config: Dictionary = state["config"]
	var tech: int = config["world"]["tech"]
	var n: Dictionary = state["nation"]
	n["population"] = total_population()
	var per_capita := 300000.0 + float(tech) * 450000.0
	per_capita *= 0.85 + float(config["world"]["resources"]) * 0.03
	n["gdp"] = int(float(n["population"]) * per_capita)
	n["inflation"] = snappedf(rng.randf_range(0.5, 2.5), 0.01)
	n["unemployment"] = snappedf(_avg_unemployment(), 0.01)
	n["approval"] = snappedf(rng.randf_range(35.0, 60.0), 0.1)
	n["debt"] = snappedf(float(n["gdp"]) * rng.randf_range(0.3, 1.5), 1.0)
	state["policy"]["budget"] = {"total": snappedf(float(n["gdp"]) * 0.18 * float(config["scale"]["budget_pct"]) / 100.0, 1.0)}
	state["policy"]["tax"] = {"income": 20, "consumption": 10, "corporate": 25}


func _gen_player() -> void:
	var config: Dictionary = state["config"]
	var pc: Dictionary = config["player"]
	var role: String = pc.get("role", "会社員")
	var rp: Dictionary = role_presets().get(role, role_presets()["会社員"])
	var mult: float = {"easy": 2.0, "normal": 1.0, "hard": 0.5}.get(config["difficulty"], 1.0)
	var cash := float(pc.get("cash", 0)) * mult
	var skills := {}
	for k in SKILL_KEYS:
		skills[k] = clampi(int(pc["skills"].get(k, 0)), 0, 100)
	state["player"] = {
		"name": str(pc["name"]) if str(pc["name"]).strip_edges() != "" else "名無し",
		"gender": str(pc["gender"]),
		"age": clampi(int(pc["age"]), 18, 70),
		"city_id": clampi(int(pc["city_index"]), 0, state["cities"].size() - 1),
		"job": rp["job"],
		"cash": cash, "assets": cash,
		"skills": skills,
		"health": 80.0, "happiness": 60.0,
		"notoriety": 30.0 if role == "犯罪者" else 0.0,
		"wanted": 0, "party_id": -1, "office": "", "company_id": -1, "criminal_record": [],
	}


func total_population() -> int:
	var t := 0
	for c in state.get("cities", []):
		t += int(c["pop"])
	return t


func _avg_unemployment() -> float:
	var tp := 0.0
	var tu := 0.0
	for c in state["cities"]:
		tp += float(c["pop"])
		tu += float(c["pop"]) * float(c["unemployment"])
	return tu / tp if tp > 0.0 else 0.0


func ruling_party() -> Dictionary:
	for p in state.get("parties", []):
		if bool(p["is_ruling"]):
			return p
	return {}


# =====================================================================
# 時間
# =====================================================================

func add_log(text: String) -> void:
	var t: Dictionary = state["time"]
	state["log"].append({"year": int(t["year"]), "month": int(t["month"]), "text": text})
	while state["log"].size() > LOG_MAX:
		state["log"].pop_front()


## 1ヶ月ぶんの世界の処理
func tick() -> void:
	var t: Dictionary = state["time"]
	t["month"] = int(t["month"]) + 1
	var new_year := false
	if int(t["month"]) > 12:
		t["month"] = 1
		t["year"] = int(t["year"]) + 1
		new_year = true
	var n: Dictionary = state["nation"]
	var infl: float = n["inflation"]
	n["inflation"] = snappedf(clampf(infl + rng.randf_range(-0.15, 0.15), -3.0, 20.0), 0.01)
	for c in state["cities"]:
		c["unemployment"] = snappedf(clampf(float(c["unemployment"]) * (1.0 + rng.randf_range(-0.04, 0.04)), 0.5, 30.0), 0.01)
		c["crime"] = snappedf(clampf(float(c["crime"]) * (1.0 + rng.randf_range(-0.03, 0.03)), 0.0, 100.0), 0.01)
		c["land_price"] = snappedf(maxf(100.0, float(c["land_price"]) * (1.0 + rng.randf_range(-0.02, 0.022) + float(n["inflation"]) / 1200.0)), 1.0)
		var pop: int = c["pop"]
		c["pop"] = maxi(1, pop + int(round(float(pop) * rng.randf_range(-0.0006, 0.0008))))
	n["population"] = total_population()
	n["unemployment"] = snappedf(_avg_unemployment(), 0.01)
	n["gdp"] = int(float(n["gdp"]) * (1.0 + rng.randf_range(-0.004, 0.006) + float(n["inflation"]) / 1200.0))
	n["approval"] = snappedf(clampf(float(n["approval"]) + rng.randf_range(-2.0, 2.0), 5.0, 95.0), 0.1)
	n["debt"] = snappedf(maxf(0.0, float(n["debt"]) + float(n["gdp"]) * rng.randf_range(-0.001, 0.004)), 1.0)
	var parties: Array = state["parties"]
	if parties.size() > 1:
		var ws := []
		for p in parties:
			ws.append(maxf(0.1, float(p["support"]) * (1.0 + rng.randf_range(-0.03, 0.03))))
		var sp := _to_percent(ws)
		for i in range(parties.size()):
			parties[i]["support"] = sp[i]
	_monthly_events()
	if new_year:
		_yearly()


func _monthly_events() -> void:
	var cities: Array = state["cities"]
	var corps: Array = state["corporations"]
	var parties: Array = state["parties"]
	var count := rng.randi_range(1, 3)
	for i in range(count):
		var city: String = _pick(cities)["name"]
		var kind := rng.randi_range(0, 9)
		var text := ""
		match kind:
			0: text = "%sで新しい商業施設が開業した" % city
			1: text = "%sの地価が上昇傾向にある" % city
			2: text = ("%sが新製品を発表した" % _pick(corps)["name"]) if not corps.is_empty() else "%sで新しい店が開いた" % city
			3:
				var p: Dictionary = _pick(parties)
				text = "%sの党首・%sが記者会見を開いた" % [p["name"], p["leader"]]
			4: text = "%sで住民集会が開かれた" % city
			5: text = ("%sが従業員の採用を拡大した" % _pick(corps)["name"]) if not corps.is_empty() else "%sで求人が増えた" % city
			6: text = "物価上昇率が%.1f%%になった" % float(state["nation"]["inflation"])
			7: text = "%sで交通事故が相次いだ" % city
			8: text = "%sで祭りが開催された" % city
			_: text = "内閣支持率が%.1f%%になった" % float(state["nation"]["approval"])
		add_log(text)


func _yearly() -> void:
	var n: Dictionary = state["nation"]
	var y: int = state["time"]["year"]
	state["history"]["snapshots"].append({
		"year": y, "population": int(n["population"]), "gdp": int(n["gdp"]),
		"unemployment": float(n["unemployment"]), "inflation": float(n["inflation"]), "approval": float(n["approval"]),
	})
	state["history"]["chronicle"].append({"year": y, "month": 1, "text": "%d年: 人口%s人、GDP %s" % [y, UiTheme.fmt_num(int(n["population"])), UiTheme.fmt_yen(float(n["gdp"]))]})
	state["player"]["age"] = int(state["player"]["age"]) + 1


# =====================================================================
# セーブ / ロード
# =====================================================================

func to_json_string() -> String:
	state["rng_state"] = str(rng.state)
	return JSON.stringify(state, "\t", true, true)


## 戻り値: 空文字なら成功、それ以外はエラーメッセージ
func save_to_path(path: String) -> String:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return "保存できません（%s）" % error_string(FileAccess.get_open_error())
	f.store_string(to_json_string())
	f.close()
	return ""


func load_from_path(path: String) -> String:
	if not FileAccess.file_exists(path):
		return "セーブデータがありません"
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return "読み込めません（ファイルを開けません）"
	var text := f.get_as_text()
	f.close()
	return load_from_string(text)


func load_from_string(text: String) -> String:
	var parsed = _parse_and_validate(text)
	if typeof(parsed) == TYPE_STRING:
		return parsed
	var d: Dictionary = parsed
	_normalize(d)
	state = d
	rng = RandomNumberGenerator.new()
	rng.seed = int(d["seed"])
	rng.state = str(d["rng_state"]).to_int()
	return ""


## セーブ一覧用の短い説明。読めなければ空文字。
static func read_summary(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var parsed = _parse_and_validate(f.get_as_text())
	f.close()
	if typeof(parsed) == TYPE_STRING:
		return "（読み込めません）"
	var d: Dictionary = parsed
	return "%s　%s　%s" % [str(d["nation"].get("name", "")), UiTheme.fmt_date(int(d["time"]["year"]), int(d["time"]["month"])), str(d["player"].get("name", ""))]


## Dictionary か、エラーメッセージの String を返す
static func _parse_and_validate(text: String):
	var j := JSON.new()
	if j.parse(text) != OK:
		return "読み込めません（JSONの形式が正しくありません）"
	var d = j.data
	if typeof(d) != TYPE_DICTIONARY:
		return "読み込めません（形式が違います）"
	var need_dict := ["config", "time", "nation", "player", "policy", "history"]
	var need_arr := ["regions", "cities", "parties", "corporations", "log"]
	for k in need_dict:
		if typeof(d.get(k)) != TYPE_DICTIONARY:
			return "読み込めません（古い形式か、壊れています）"
	for k in need_arr:
		if typeof(d.get(k)) != TYPE_ARRAY:
			return "読み込めません（古い形式か、壊れています）"
	var ver = d.get("version")
	if not (typeof(ver) in [TYPE_INT, TYPE_FLOAT]) or int(ver) != VERSION:
		return "読み込めません（対応していないバージョンです）"
	if not (typeof(d["time"].get("year")) in [TYPE_INT, TYPE_FLOAT]) or not (typeof(d["time"].get("month")) in [TYPE_INT, TYPE_FLOAT]):
		return "読み込めません（年月が壊れています）"
	if typeof(d.get("rng_state")) != TYPE_STRING or not (typeof(d.get("seed")) in [TYPE_INT, TYPE_FLOAT]):
		return "読み込めません（乱数の情報が壊れています）"
	if (d["cities"] as Array).is_empty():
		return "読み込めません（都市がありません）"
	for arr_key in need_arr:
		for e in d[arr_key]:
			if typeof(e) != TYPE_DICTIONARY:
				return "読み込めません（データが壊れています）"
	for c in d["cities"]:
		for k in ["id", "name", "region_id", "pop", "x", "y", "industry", "unemployment", "crime", "land_price"]:
			if not c.has(k):
				return "読み込めません（都市データが壊れています）"
	if typeof(d["player"].get("skills")) != TYPE_DICTIONARY:
		return "読み込めません（プレイヤーデータが壊れています）"
	return d


static func _int_keys(d: Dictionary, keys: Array) -> void:
	for k in keys:
		if d.has(k) and typeof(d[k]) in [TYPE_INT, TYPE_FLOAT]:
			d[k] = int(d[k])


## JSONの数値は float で戻るので、整数の項目を int に戻す
static func _normalize(d: Dictionary) -> void:
	_int_keys(d, ["version", "seed"])
	_ints_in_tree(d["config"])
	_int_keys(d["time"], ["year", "month"])
	_int_keys(d["nation"], ["population", "gdp"])
	for r in d["regions"]:
		_int_keys(r, ["id"])
	for c in d["cities"]:
		_int_keys(c, ["id", "region_id", "pop"])
		if typeof(c["industry"]) == TYPE_DICTIONARY:
			_ints_in_tree(c["industry"])
	for p in d["parties"]:
		_int_keys(p, ["id", "seats"])
		if typeof(p.get("ideology")) == TYPE_DICTIONARY:
			_ints_in_tree(p["ideology"])
	for c in d["corporations"]:
		_int_keys(c, ["id", "city_id", "employees"])
	_int_keys(d["player"], ["age", "city_id", "wanted", "party_id", "company_id"])
	_ints_in_tree(d["player"]["skills"])
	if typeof(d["policy"].get("tax")) == TYPE_DICTIONARY:
		_ints_in_tree(d["policy"]["tax"])
	for key in ["chronicle", "snapshots", "elections", "policies"]:
		if typeof(d["history"].get(key)) == TYPE_ARRAY:
			for e in d["history"][key]:
				if typeof(e) == TYPE_DICTIONARY:
					_int_keys(e, ["year", "month", "population", "gdp"])
		else:
			d["history"][key] = []
	for e in d["log"]:
		_int_keys(e, ["year", "month"])
	if typeof(d.get("media")) != TYPE_ARRAY:
		d["media"] = []
	if typeof(d.get("map")) != TYPE_DICTIONARY:
		d["map"] = {"terrain": "内陸", "land": [[0.04, 0.05], [0.96, 0.05], [0.96, 0.95], [0.04, 0.95]]}

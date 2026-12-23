class_name CatPersonalityConfig
extends Resource

## Editable Breed-Tendency Personality Resource (Spec Section 5.4 & Sprint 6)
## Maps all 13 built-in cat breeds to natural baseline personality tendencies (courage, sociability,
## activity, curiosity, appetite) while keeping every individual cat freely customizable/overridable!

@export var skin_id: String = "cyber_egyptian"
@export var archetype_label: String = "警觉独立"
@export_range(-50.0, 50.0) var courage: float = 18.0
@export_range(-50.0, 50.0) var sociability: float = -6.0
@export_range(-50.0, 50.0) var activity: float = 14.0
@export_range(-50.0, 50.0) var curiosity: float = 24.0
@export_range(-50.0, 50.0) var appetite: float = 4.0

const BREED_TENDENCIES := {
	"cyber_egyptian":   {"label": "赛博警觉 · 好奇先锋", "courage": 22.0,  "sociability": -4.0,  "activity": 18.0,  "curiosity": 30.0, "appetite": 4.0},
	"obsidian_night":   {"label": "独立警觉 · 暗夜猎手", "courage": 16.0,  "sociability": -16.0, "activity": 14.0,  "curiosity": 20.0, "appetite": 2.0},
	"ginger_sun":       {"label": "活泼贪玩 · 干饭王者", "courage": 14.0,  "sociability": 22.0,  "activity": 16.0,  "curiosity": 12.0, "appetite": 36.0},
	"lucky_calico":     {"label": "灵巧古怪 · 探索达人", "courage": 10.0,  "sociability": 8.0,   "activity": 15.0,  "curiosity": 24.0, "appetite": 12.0},
	"tuxedo_gentleman": {"label": "午夜跑酷 · 活力绅士", "courage": 18.0,  "sociability": 14.0,  "activity": 32.0,  "curiosity": 22.0, "appetite": 14.0},
	"silver_mist":      {"label": "沉稳慵懒 · 窗边观察", "courage": 4.0,   "sociability": -8.0,  "activity": -18.0, "curiosity": 18.0, "appetite": 8.0},
	"mocha_siamese":    {"label": "好奇话痨 · 敏捷探险", "courage": 12.0,  "sociability": 24.0,  "activity": 22.0,  "curiosity": 34.0, "appetite": 6.0},
	"scottish_fold":    {"label": "软糯佛系 · 居家宅猫", "courage": -12.0, "sociability": 16.0,  "activity": -24.0, "curiosity": 4.0,  "appetite": 16.0},
	"ragdoll_cloud":    {"label": "温顺亲近 · 贴贴天使", "courage": -6.0,  "sociability": 36.0,  "activity": -14.0, "curiosity": 8.0,  "appetite": 10.0},
	"bengal_spot":      {"label": "野性矫健 · 捕鼠大师", "courage": 34.0,  "sociability": 4.0,   "activity": 36.0,  "curiosity": 28.0, "appetite": 14.0},
	"sakura_cream":     {"label": "温柔细腻 · 治愈软糖", "courage": -8.0,  "sociability": 26.0,  "activity": -8.0,  "curiosity": 10.0, "appetite": 8.0},
	"snow_pearl":       {"label": "优雅傲娇 · 洁癖仙女", "courage": 2.0,   "sociability": -12.0, "activity": -6.0,  "curiosity": 14.0, "appetite": -14.0},
	"starlight_nebula": {"label": "神秘星灵 · 深夜伴读", "courage": 20.0,  "sociability": 12.0,  "activity": 10.0,  "curiosity": 32.0, "appetite": 0.0}
}

static func for_skin(target_skin_id: String) -> CatPersonalityConfig:
	var cfg := CatPersonalityConfig.new()
	cfg.skin_id = target_skin_id
	var data: Dictionary = BREED_TENDENCIES.get(target_skin_id, BREED_TENDENCIES["cyber_egyptian"])
	cfg.archetype_label = str(data["label"])
	cfg.courage = float(data["courage"])
	cfg.sociability = float(data["sociability"])
	cfg.activity = float(data["activity"])
	cfg.curiosity = float(data["curiosity"])
	cfg.appetite = float(data["appetite"])
	return cfg

## Builds a Personality dictionary seeded from the breed's tendency + mild organic individual variation (+/-10).
static func create_for_breed(target_skin_id: String, rng: RandomNumberGenerator = null, jitter: float = 10.0) -> Dictionary:
	var cfg := for_skin(target_skin_id)
	var j := func() -> float:
		return rng.randf_range(-jitter, jitter) if rng != null else 0.0
	return Personality.create(
		cfg.courage + j.call(),
		cfg.sociability + j.call(),
		cfg.activity + j.call(),
		cfg.curiosity + j.call(),
		cfg.appetite + j.call()
	)

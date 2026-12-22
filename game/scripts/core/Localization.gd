extends Node

signal language_changed(lang: String)

var current_language: String = "zh"

const STRINGS := {
	"zh": {
		"app_title": "桌面猫语 · OysterCat",
		"fish_unit": "小鱼干",
		"furball_unit": "奇迹毛球",
		"tab_cats": "我的猫咪",
		"tab_shop": "商店与猫窝",
		"tab_studio": "捏猫工坊",
		"tab_catpedia": "图鉴与日记",
		"tab_focus": "成就与专注",
		"tab_settings": "设置与性能",
		"ghost_mode": "穿透模式",
		"boss_hide": "老板键隐藏",
		"recall_cats": "召回底部",
		"typing_mode": "趴桌敲键盘",
		"free_roam": "自由巡逻",
		"feed_kibble": "喂猫粮 (8)",
		"feed_can": "豪华罐头 (25)",
		"pet": "撸猫",
		"groom": "梳毛",
		"medicine": "喂药 (20)",
		"adopt": "领养新猫",
		"laser_pointer": "激光笔逗猫",
		"dashboard": "打开猫窝面板",
		"quit": "退出桌面猫语",
		"onboard_1_title": "欢迎来到《桌面猫语》！",
		"onboard_1_body": "你的小猫住在 macOS Dock 上方的专属透明猫窝里，不会遮挡工作区。试着左键点点小猫撸它吧！",
		"onboard_2_title": "右键快捷菜单与拖拽",
		"onboard_2_body": "按住小猫或家具可自由拖拽位置；右键小猫可快速喂食、切换「趴桌敲键盘」陪伴模式或拿出激光笔！",
		"onboard_3_title": "突发事件：抓老鼠神助攻！",
		"onboard_3_body": "桌面会随机窜出老鼠、空降快递盒或迎来流浪猫访客。老鼠出现时，用鼠标挡在它前面能大幅提升捕鼠率！",
		"onboard_4_title": "零打扰快捷键",
		"onboard_4_body": "随时点击右下角小肉垫打开商店/捏猫工坊/白噪音番茄钟；需要专心工作时开启「穿透模式」即可完全不挡点击！"
	},
	"en": {
		"app_title": "OysterCat · Desktop Cat Companion",
		"fish_unit": "Fish",
		"furball_unit": "Furballs",
		"tab_cats": "My Cats",
		"tab_shop": "Shop & Home",
		"tab_studio": "Skin Studio",
		"tab_catpedia": "Catpedia & Diary",
		"tab_focus": "Achievements & Focus",
		"tab_settings": "Settings & Perf",
		"ghost_mode": "Ghost Mode",
		"boss_hide": "Boss Hide",
		"recall_cats": "Recall Cats",
		"typing_mode": "Typing Desk",
		"free_roam": "Free Roam",
		"feed_kibble": "Kibble (8)",
		"feed_can": "Tuna Can (25)",
		"pet": "Pet",
		"groom": "Groom",
		"medicine": "Medicine (20)",
		"adopt": "Adopt Cat",
		"laser_pointer": "Laser Pointer",
		"dashboard": "Open Dashboard",
		"quit": "Quit OysterCat",
		"onboard_1_title": "Welcome to OysterCat!",
		"onboard_1_body": "Your cat lives right above your macOS Dock in a transparent territory. Left-click your cat to pet it!",
		"onboard_2_title": "Drag & Quick Menu",
		"onboard_2_body": "Drag cats or furniture anywhere along your home strip. Right-click a cat to feed, toggle Typing Desk mode, or grab the laser pointer!",
		"onboard_3_title": "Dynamic Desktop Events!",
		"onboard_3_body": "Watch out for desktop mice, parachuting boxes, thunderstorms, and stray visitors. Block a mouse with your cursor to boost catch rate!",
		"onboard_4_title": "Zero-Distraction Controls",
		"onboard_4_body": "Click the corner paw badge anytime to open the Shop, Skin Studio, or Pomodoro + ASMR Soundscape. Toggle Ghost Mode for full click-through!"
	}
}

func t(key: String) -> String:
	var table: Dictionary = STRINGS.get(current_language, STRINGS["zh"])
	return str(table.get(key, key))

func set_language(lang: String) -> void:
	if lang != "zh" and lang != "en":
		return
	if current_language != lang:
		current_language = lang
		language_changed.emit(lang)

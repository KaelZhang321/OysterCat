class_name Catalogs
extends RefCounted

## Master data catalogs for Phase 1 & Phase 2:
## - 20 Interactive & Automated Furniture items
## - 12 Wearable Accessories
## - 40 Steam-style Achievements
## - Collectible Keepsakes/Trophies & Stray Visitor Roster (Catpedia)

static func furniture_list() -> Array[Dictionary]:
	return [
		{"id": "cardboard_box", "name": "快递纸箱", "cat": "play", "price": 0, "w": 84, "h": 54, "comfort": 15, "agility": 0, "hiding": 40, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "没有猫能拒绝纸箱，也是胆小猫雷雨/遇鼠的避难所。"},
		{"id": "food_bowl", "name": "陶瓷小食盆", "cat": "food", "price": 0, "w": 58, "h": 28, "comfort": 0, "agility": 0, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": true, "desc": "盛满脆香小鱼干的釉面猫碗。"},
		{"id": "cozy_bed", "name": "云朵软绵猫窝", "cat": "sleep", "price": 60, "w": 92, "h": 42, "comfort": 35, "agility": 0, "hiding": 10, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "柔软绒布大窝，睡眠精力恢复速度 +35%。"},
		{"id": "litter_box", "name": "简约猫砂盆", "cat": "hygiene", "price": 70, "w": 78, "h": 40, "comfort": 0, "agility": 0, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "保持猫窝清爽的基础设施。"},
		{"id": "scratch_post", "name": "剑麻猫抓柱", "cat": "play", "price": 85, "w": 58, "h": 88, "comfort": 0, "agility": 18, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "带晃动毛球的剑麻抓柱，磨爪提升敏捷与心情。"},
		{"id": "yarn_basket", "name": "毛线球藤篮", "cat": "play", "price": 95, "w": 68, "h": 44, "comfort": 10, "agility": 12, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "五彩毛线球篮子，好奇猫最爱把线头滚满桌面。"},
		{"id": "outdoor_dish", "name": "窗外爱心粮碗", "cat": "food", "price": 110, "w": 62, "h": 30, "comfort": 0, "agility": 0, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": true, "desc": "摆放后大幅提升「流浪猫访客」来访做客的概率！"},
		{"id": "cozy_lamp", "name": "暖光小台灯", "cat": "decor", "price": 120, "w": 52, "h": 92, "comfort": 20, "agility": 0, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "柔和暖黄光晕，夜间陪伴氛围感拉满。"},
		{"id": "radiator", "name": "复古暖气片", "cat": "sleep", "price": 145, "w": 88, "h": 64, "comfort": 45, "agility": 0, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "冬日猫猫收割机，慵懒猫会在旁边烤成一张大猫饼。"},
		{"id": "water_fountain", "name": "活水循环饮水机", "cat": "automation", "price": 160, "w": 58, "h": 48, "comfort": 20, "agility": 0, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "潺潺流动的洁净活水，减缓精力与健康衰减 25%。"},
		{"id": "fish_tank", "name": "迷你观赏鱼缸", "cat": "decor", "price": 185, "w": 96, "h": 66, "comfort": 15, "agility": 10, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": true, "desc": "小金鱼在缸里游来游去，猫咪可以盯着发呆一整天。"},
		{"id": "sunbeam_sill", "name": "阳光窗台吊床", "cat": "sleep", "price": 195, "w": 98, "h": 74, "comfort": 42, "agility": 10, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "洒满午后阳光的小吊床，心情回复加倍。"},
		{"id": "cat_tree", "name": "豪华三层猫爬架", "cat": "play", "price": 230, "w": 104, "h": 138, "comfort": 30, "agility": 35, "hiding": 15, "auto_feed": false, "auto_clean": false, "strays": true, "desc": "装备后全员抓老鼠成功率 +10%，高冷猫的专属观景台。"},
		{"id": "bookshelf_perch", "name": "原木猫跳台书架", "cat": "decor", "price": 240, "w": 92, "h": 118, "comfort": 25, "agility": 22, "hiding": 15, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "兼顾文艺书架与猫猫跳板，大幅提升好奇心成长。"},
		{"id": "gaming_desk", "name": "RGB 迷你码农桌", "cat": "decor", "price": 250, "w": 108, "h": 62, "comfort": 15, "agility": 0, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "强化「趴桌敲键盘」模式产出，击键收益提升 50%！"},
		{"id": "robot_vacuum", "name": "巡航扫地机器人", "cat": "decor", "price": 270, "w": 76, "h": 26, "comfort": 0, "agility": 15, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "会沿猫窝巡航的炫酷坐骑！顺便帮主子收集地板毛球。"},
		{"id": "kotatsu", "name": "日式暖桌被炉", "cat": "sleep", "price": 290, "w": 116, "h": 54, "comfort": 55, "agility": 0, "hiding": 35, "auto_feed": false, "auto_clean": false, "strays": false, "desc": "极致的冬日幸福感！多猫可一起钻进暖桌取暖打盹。"},
		{"id": "sakura_tree", "name": "盆栽樱花树", "cat": "decor", "price": 310, "w": 96, "h": 132, "comfort": 25, "agility": 15, "hiding": 0, "auto_feed": false, "auto_clean": false, "strays": true, "desc": "微微飘落樱花花瓣的梦幻造景，极大吸引稀有流浪猫。"},
		{"id": "auto_feeder", "name": "智能定时喂食器", "cat": "automation", "price": 330, "w": 66, "h": 84, "comfort": 0, "agility": 0, "hiding": 0, "auto_feed": true, "auto_clean": false, "strays": false, "desc": "【护肝自动化】饱食度低于 42 自动投粮，开会一整天都不饿。"},
		{"id": "auto_litter", "name": "太空舱自动猫砂盆", "cat": "automation", "price": 390, "w": 88, "h": 78, "comfort": 0, "agility": 0, "hiding": 10, "auto_feed": false, "auto_clean": true, "strays": false, "desc": "【护肝自动化】清洁度低于 45 自动清理除味，多猫家庭必备。"}
	]

static func find_furniture(def_id: String) -> Dictionary:
	for f in furniture_list():
		if f["id"] == def_id:
			return f
	return {}

static func accessory_list() -> Array[Dictionary]:
	return [
		{"id": "red_bell", "name": "红绳金铃铛", "slot": "neck", "price": 0, "desc": "走起路来叮当作响的经典项圈。"},
		{"id": "bow_tie", "name": "绅士小领结", "slot": "neck", "price": 60, "desc": "优雅体面，敲代码更有仪式感。"},
		{"id": "blue_scarf", "name": "暖冬条纹围巾", "slot": "neck", "price": 95, "desc": "软糯针织围巾，贴着暖气片绝配。"},
		{"id": "orange_hat", "name": "大吉小橘子", "slot": "head", "price": 85, "desc": "头顶一颗鲜嫩小橘子，大吉大利。"},
		{"id": "detective_hat", "name": "福尔摩斯捕鼠帽", "slot": "head", "price": 130, "desc": "桌面第一大侦探，老鼠无所遁形。"},
		{"id": "crown_mini", "name": "黄金小皇冠", "slot": "head", "price": 220, "desc": "桌面唯一真王，全体铲屎官听令。"},
		{"id": "leaf_sprout", "name": "元气小嫩芽", "slot": "head", "price": 75, "desc": "头顶长出一颗随风轻晃的绿色嫩芽。"},
		{"id": "witch_hat", "name": "午夜魔法帽", "slot": "head", "price": 175, "desc": "玄猫绝配的尖尖巫师帽。"},
		{"id": "pixel_shades", "name": "酷炫墨镜", "slot": "eyes", "price": 150, "desc": "Deal With It，全桌面最酷的猫。"},
		{"id": "round_glasses", "name": "学霸金丝眼镜", "slot": "eyes", "price": 120, "desc": "戴上它，看文档效率仿佛都翻倍了。"},
		{"id": "angel_wings", "name": "小天使羽翼", "slot": "back", "price": 240, "desc": "背上一对会轻扇的洁白小翅膀。"},
		{"id": "hero_cape", "name": "捕鼠英雄披风", "slot": "back", "price": 190, "desc": "迎风飘扬的红色小披风，守护胆小伙伴！"}
	]

static func keepsake_catalog() -> Array[Dictionary]:
	return [
		{"id": "mouse_plush", "name": "灰鼠战利品徽章", "source": "抓鼠成功掉落", "icon": "🐭"},
		{"id": "shiny_bottlecap", "name": "亮晶晶汽水瓶盖", "source": "专注赠礼/拆快递盒", "icon": "✨"},
		{"id": "clover_leaf", "name": "幸运四叶草", "source": "番茄钟专注奖励", "icon": "🍀"},
		{"id": "golden_yarn", "name": "黄金毛线团", "source": "拆开神秘快递盒", "icon": "🧶"},
		{"id": "rain_crystal", "name": "雨天水滴挂坠", "source": "雷雨天安抚胆小猫", "icon": "💧"},
		{"id": "moth_feather", "name": "月光蛾绒羽", "source": "成功捕获窗外飞蛾", "icon": "🦋"},
		{"id": "stray_bell", "name": "流浪猫的友谊铃铛", "source": "收编流浪猫访客", "icon": "🔔"},
		{"id": "fish_fossil", "name": "远古小鱼干化石", "source": "超高好奇心探索发现", "icon": "🐟"}
	]

static func stray_visitor_roster() -> Array[Dictionary]:
	return [
		{"id": "stray_mochi", "name": "糯米团子", "skin_id": "snow_pearl", "bio": "住在楼下便利店门口的白猫，特别爱吃金枪鱼罐头。", "courage": -10, "sociability": 32, "activity": 5, "curiosity": 25, "appetite": 35},
		{"id": "stray_captain", "name": "船长", "skin_id": "tuxedo_gentleman", "bio": "眼神犀利的街区捕鼠队长，总能轻松搞定大老鼠。", "courage": 42, "sociability": -8, "activity": 35, "curiosity": 18, "appetite": 12},
		{"id": "stray_mikan", "name": "蜜柑", "skin_id": "ginger_sun", "bio": "晒太阳专业户，最喜欢被摸下巴和蹭暖气片。", "courage": 5, "sociability": 40, "activity": -28, "curiosity": 10, "appetite": 42},
		{"id": "stray_sakura", "name": "绯樱", "skin_id": "sakura_cream", "bio": "只在温暖微风中造访的梦幻三花少女。", "courage": -25, "sociability": 22, "activity": 14, "curiosity": 36, "appetite": -15},
		{"id": "stray_nova", "name": "星尘", "skin_id": "starlight_nebula", "bio": "深夜加班时偶尔路过桌面的神秘星辰猫。", "courage": 28, "sociability": -18, "activity": 22, "curiosity": 44, "appetite": 0}
	]

static func achievement_list() -> Array[Dictionary]:
	return [
		{"id": "pet_1", "title": "初次撸猫", "desc": "第 1 次抚摸桌面小猫", "reward": 20, "cat": "care"},
		{"id": "pet_25", "title": "吸猫成瘾", "desc": "累计撸猫 25 次", "reward": 45, "cat": "care"},
		{"id": "pet_100", "title": "呼噜按摩大师", "desc": "累计撸猫 100 次", "reward": 90, "cat": "care"},
		{"id": "feed_1", "title": "开饭啦", "desc": "第 1 次给小猫投喂食物", "reward": 20, "cat": "care"},
		{"id": "feed_30", "title": "五星米其林铲屎官", "desc": "累计投喂 30 次", "reward": 75, "cat": "care"},
		{"id": "groom_10", "title": "顺毛理发师", "desc": "累计为猫咪梳毛 10 次", "reward": 50, "cat": "care"},
		{"id": "mouse_1", "title": "桌面捕鼠官", "desc": "成功捕获第 1 只桌面老鼠", "reward": 50, "cat": "event"},
		{"id": "mouse_5", "title": "捉鼠小能手", "desc": "累计捕获 5 只桌面老鼠", "reward": 90, "cat": "event"},
		{"id": "mouse_15", "title": "十五鼠斩", "desc": "累计捕获 15 只桌面老鼠", "reward": 160, "cat": "event"},
		{"id": "mouse_assist", "title": "最佳人猫拍档", "desc": "通过鼠标拦截成功助攻抓鼠 1 次", "reward": 60, "cat": "event"},
		{"id": "mouse_miss", "title": "假装无事发生", "desc": "目睹小猫扑空后淡定舔爪子", "reward": 25, "cat": "event"},
		{"id": "box_1", "title": "快递签收", "desc": "拆开第 1 个空降神秘快递盒", "reward": 30, "cat": "event"},
		{"id": "box_5", "title": "纸箱哲学家", "desc": "累计拆开 5 个神秘快递盒", "reward": 80, "cat": "event"},
		{"id": "moth_3", "title": "空中飞猫", "desc": "累计扑中 3 只窗外飞蛾", "reward": 65, "cat": "event"},
		{"id": "thunder_comfort", "title": "雷雨避风港", "desc": "在雷雨天及时安抚受惊的小猫", "reward": 60, "cat": "event"},
		{"id": "zoomies_1", "title": "速度与猫情", "desc": "见证全员疯狂桌面跑酷", "reward": 35, "cat": "event"},
		{"id": "stray_meet", "title": "不速之客", "desc": "迎来第 1 只流浪猫访客", "reward": 40, "cat": "social"},
		{"id": "stray_recruit", "title": "给你一个家", "desc": "成功收编 1 只流浪猫访客", "reward": 120, "cat": "social"},
		{"id": "cats_2", "title": "双倍快乐", "desc": "同时拥有 2 只猫咪", "reward": 80, "cat": "social"},
		{"id": "cats_3", "title": "三猫行", "desc": "同时拥有 3 只猫咪", "reward": 120, "cat": "social"},
		{"id": "cats_5", "title": "满屋猫毛", "desc": "猫窝住满 5 只猫咪", "reward": 220, "cat": "social"},
		{"id": "brave_ally", "title": "大哥罩着你", "desc": "触发勇敢猫在老鼠突袭时保护胆小猫", "reward": 85, "cat": "social"},
		{"id": "furn_5", "title": "温馨小窝", "desc": "同时摆放 5 件猫窝家具", "reward": 60, "cat": "home"},
		{"id": "furn_10", "title": "精装猫舍", "desc": "累计解锁 10 件猫窝家具", "reward": 120, "cat": "home"},
		{"id": "furn_all", "title": "全家具收藏家", "desc": "解锁全部 20 件猫窝家具", "reward": 300, "cat": "home"},
		{"id": "auto_feed", "title": "科技养猫", "desc": "拥有智能定时喂食器", "reward": 80, "cat": "home"},
		{"id": "auto_litter", "title": "解放双手", "desc": "拥有太空舱自动猫砂盆", "reward": 90, "cat": "home"},
		{"id": "skin_4", "title": "花色收藏家", "desc": "解锁 4 款不同猫咪皮肤", "reward": 70, "cat": "fashion"},
		{"id": "skin_8", "title": "猫界时尚教主", "desc": "解锁 8 款不同猫咪皮肤", "reward": 150, "cat": "fashion"},
		{"id": "custom_skin", "title": "灵魂画师", "desc": "在捏猫工坊创作或导入 1 款 .ocskin 皮肤", "reward": 100, "cat": "fashion"},
		{"id": "acc_4", "title": "精致穿搭", "desc": "收集 4 件猫咪配饰", "reward": 65, "cat": "fashion"},
		{"id": "typing_100", "title": "敲代码搭子", "desc": "趴桌敲键盘模式陪伴累计 100 次击键", "reward": 55, "cat": "focus"},
		{"id": "typing_1000", "title": "千行代码喵", "desc": "趴桌敲键盘模式陪伴累计 1000 次击键", "reward": 140, "cat": "focus"},
		{"id": "pomo_1", "title": "专注启航", "desc": "与猫咪完成 1 轮番茄钟专注", "reward": 60, "cat": "focus"},
		{"id": "pomo_5", "title": "心流大师", "desc": "与猫咪完成 5 轮番茄钟专注", "reward": 150, "cat": "focus"},
		{"id": "bond_5", "title": "心有灵犀", "desc": "任意一只猫亲密度达到 Lv.5", "reward": 90, "cat": "growth"},
		{"id": "agility_60", "title": "敏捷闪电", "desc": "任意一只猫敏捷度达到 60", "reward": 85, "cat": "growth"},
		{"id": "courage_60", "title": "无畏狮心", "desc": "任意一只猫胆量达到 60", "reward": 85, "cat": "growth"},
		{"id": "keepsake_4", "title": "桌面寻宝者", "desc": "收集 4 种不同的猫咪战利品/纪念品", "reward": 95, "cat": "collection"},
		{"id": "fish_1000", "title": "小鱼干大亨", "desc": "累计赚取 1000 枚小鱼干", "reward": 120, "cat": "collection"}
	]

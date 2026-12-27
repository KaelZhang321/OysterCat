import Foundation

struct BuiltInSkinDef: Identifiable {
    let id: String
    let name: String
    let coatIndex: Int       // 0..11 classic coats, 12 = Cyber Egyptian
    let priceFish: Int
    let priceHairballs: Int
    let tagline: String
    let isCyber: Bool
}

struct AccessoryDef: Identifiable {
    let id: String
    let name: String
    let slot: String // neck, head, eyes, back
    let priceFish: Int
    let priceHairballs: Int
    let accentHex: UInt32
}

struct FoodDef: Identifiable {
    let id: String
    let name: String
    let priceFish: Int
    let hungerRestore: Double
    let moodRestore: Double
    let bondGain: Double
    let curesSickness: Bool
    let desc: String
}

enum Catalog {
    // MARK: - 13 Built-In Skins (12 realistic breeds + Kael's Cyber Egyptian Cat!)
    static let skins: [BuiltInSkinDef] = [
        BuiltInSkinDef(id: "black_cat",      name: "玄猫 · 煤球",    coatIndex: 0,  priceFish: 0,   priceHairballs: 0, tagline: "致敬 KuroCat 的丝绒黑猫", isCyber: false),
        BuiltInSkinDef(id: "orange_tabby",   name: "橘猫 · 胖橘",    coatIndex: 1,  priceFish: 0,   priceHairballs: 0, tagline: "十只橘猫九只胖，还有一只压塌炕", isCyber: false),
        BuiltInSkinDef(id: "white_heart",    name: "白猫 · 灰心",    coatIndex: 2,  priceFish: 80,  priceHairballs: 0, tagline: "额头带灰心印记的软萌雪球", isCyber: false),
        BuiltInSkinDef(id: "calico",         name: "三花 · 招财",    coatIndex: 3,  priceFish: 0,   priceHairballs: 0, tagline: "自带好运的温暖三花猫", isCyber: false),
        BuiltInSkinDef(id: "silver_tabby",   name: "美短 · 银虎斑",  coatIndex: 4,  priceFish: 100, priceHairballs: 0, tagline: "敏捷矫健的经典银虎斑", isCyber: false),
        BuiltInSkinDef(id: "lihua",          name: "中华狸花",       coatIndex: 5,  priceFish: 100, priceHairballs: 0, tagline: "天生捕鼠专家，满格战斗力", isCyber: false),
        BuiltInSkinDef(id: "siamese",        name: "暹罗 · 挖煤工",  coatIndex: 6,  priceFish: 0,   priceHairballs: 0, tagline: "话痨粘人的蓝眼重点色", isCyber: false),
        BuiltInSkinDef(id: "tuxedo",         name: "奶牛 · 警长",    coatIndex: 7,  priceFish: 90,  priceHairballs: 0, tagline: "猫中哈士奇，午夜跑酷主力", isCyber: false),
        BuiltInSkinDef(id: "ragdoll",        name: "布偶 · 仙女",    coatIndex: 8,  priceFish: 140, priceHairballs: 1, tagline: "温顺蓬松的蓝眼长毛布偶", isCyber: false),
        BuiltInSkinDef(id: "british_blue",   name: "英短蓝猫",       coatIndex: 9,  priceFish: 120, priceHairballs: 0, tagline: "圆润敦厚的慵懒小蓝胖", isCyber: false),
        BuiltInSkinDef(id: "golden_shaded",  name: "金渐层",         coatIndex: 10, priceFish: 160, priceHairballs: 1, tagline: "贵气暖金渐变大圆脸", isCyber: false),
        BuiltInSkinDef(id: "silver_shaded",  name: "银渐层",         coatIndex: 11, priceFish: 160, priceHairballs: 1, tagline: "清冷高级的祖母绿眼银渐层", isCyber: false),
        BuiltInSkinDef(id: "cyber_egyptian", name: "赛博埃及猫",     coatIndex: 12, priceFish: 0,   priceHairballs: 0, tagline: "Kael 定制：黑金回路纹 + 悬浮全息金字塔", isCyber: true)
    ]

    static func skin(id: String) -> BuiltInSkinDef {
        skins.first { $0.id == id } ?? skins[0]
    }

    // MARK: - Interactive Furniture (Home Strip Ecosystem + Auto Facilities)
    static let furniture: [FurnitureDefinition] = [
        FurnitureDefinition(id: "food_bowl", name: "陶瓷小食盆", category: .feed, priceFish: 0, priceHairballs: 0, width: 64, height: 34, perchHeight: 0, hasForegroundMask: false, tags: ["food"], description: "放满香脆猫粮，猫咪饿了会跑来低头干饭。"),
        FurnitureDefinition(id: "auto_feeder", name: "定时自动喂食器", category: .autoFacility, priceFish: 240, priceHairballs: 2, width: 76, height: 84, perchHeight: 0, hasForegroundMask: false, tags: ["food", "auto"], description: "护肝神器：饱食度低于 40 自动补粮！"),
        FurnitureDefinition(id: "water_fountain", name: "循环活水饮水机", category: .autoFacility, priceFish: 180, priceHairballs: 1, width: 68, height: 56, perchHeight: 0, hasForegroundMask: false, tags: ["auto", "warm"], description: "减缓精力与健康衰减，猫咪爱看流水。"),
        FurnitureDefinition(id: "cozy_bed", name: "云朵软猫窝", category: .rest, priceFish: 0, priceHairballs: 0, width: 96, height: 42, perchHeight: 8, hasForegroundMask: true, tags: ["warm", "sleep"], description: "柔软嵌套猫窝，睡眠精力恢复 +35%。"),
        FurnitureDefinition(id: "cardboard_box", name: "神秘快递纸箱", category: .play, priceFish: 0, priceHairballs: 0, width: 94, height: 64, perchHeight: 10, hasForegroundMask: true, tags: ["hidden", "play"], description: "没有猫能拒绝纸箱！钻进去只露小脑袋，胆小猫避风港。"),
        FurnitureDefinition(id: "scratch_post", name: "剑麻猫抓板", category: .play, priceFish: 75, priceHairballs: 0, width: 58, height: 96, perchHeight: 0, hasForegroundMask: false, tags: ["active", "play"], description: "释放精力与磨爪天性，提升敏捷成长与捕鼠熟练度。"),
        FurnitureDefinition(id: "cat_tree", name: "三层实木猫爬架", category: .play, priceFish: 220, priceHairballs: 1, width: 124, height: 158, perchHeight: 112, hasForegroundMask: false, tags: ["high", "active", "sleep"], description: "高冷猫最爱！跃上顶层平台居高临下俯视桌面。"),
        FurnitureDefinition(id: "robot_vacuum", name: "扫地机器人", category: .play, priceFish: 280, priceHairballs: 2, width: 88, height: 28, perchHeight: 20, hasForegroundMask: false, tags: ["active", "play"], description: "底部自动巡航，猫咪可直接跳上去稳如泰山兜风！"),
        FurnitureDefinition(id: "fish_tank", name: "迷你生态鱼缸", category: .play, priceFish: 160, priceHairballs: 1, width: 98, height: 76, perchHeight: 0, hasForegroundMask: false, tags: ["curious", "play"], description: "两条游动小金鱼，激发好奇心与观察互动。"),
        FurnitureDefinition(id: "radiator_sun", name: "窗边阳光暖垫", category: .rest, priceFish: 130, priceHairballs: 0, width: 108, height: 30, perchHeight: 4, hasForegroundMask: false, tags: ["warm", "sleep"], description: "一束暖金阳光斜射，触发慵懒翻肚皮与晒太阳。"),
        FurnitureDefinition(id: "litter_box", name: "封闭猫砂盆", category: .hygiene, priceFish: 0, priceHairballs: 0, width: 86, height: 54, perchHeight: 0, hasForegroundMask: true, tags: ["hygiene"], description: "维持猫窝整洁，记得定期点击铲屎哦。"),
        FurnitureDefinition(id: "auto_litter", name: "智能自动猫砂盆", category: .autoFacility, priceFish: 320, priceHairballs: 3, width: 92, height: 74, perchHeight: 0, hasForegroundMask: true, tags: ["hygiene", "auto"], description: "自动清理排泄物并持续维护全猫清洁度，多猫家庭必备！"),
        FurnitureDefinition(id: "typing_desk", name: "微型电竞书桌", category: .work, priceFish: 150, priceHairballs: 0, width: 102, height: 64, perchHeight: 22, hasForegroundMask: true, tags: ["work", "social"], description: "致敬 KuroCat！开启工作模式后趴桌同步敲键盘，小鱼干产出 ×1.5。")
    ]

    static func furnitureDef(_ id: String) -> FurnitureDefinition? {
        furniture.first { $0.id == id }
    }

    // MARK: - Food & Care
    static let foods: [FoodDef] = [
        FoodDef(id: "kibble",       name: "日常全价猫粮", priceFish: 10, hungerRestore: 32, moodRestore: 5,  bondGain: 4,  curesSickness: false, desc: "经济实惠，填满食盆好选择"),
        FoodDef(id: "freeze_dried", name: "鸡肉冻干粒",   priceFish: 25, hungerRestore: 48, moodRestore: 16, bondGain: 10, curesSickness: false, desc: "酥脆喷香，挑食猫也爱吃"),
        FoodDef(id: "cat_strip",    name: "鲜肉猫条",     priceFish: 35, hungerRestore: 28, moodRestore: 32, bondGain: 18, curesSickness: false, desc: "心情暴涨 + 亲密加速，流浪猫最爱"),
        FoodDef(id: "gourmet_can",  name: "金枪鱼主食罐", priceFish: 55, hungerRestore: 75, moodRestore: 28, bondGain: 16, curesSickness: false, desc: "豪华大餐，一次满血复活"),
        FoodDef(id: "medicine",     name: "温柔小药片",   priceFish: 30, hungerRestore: 5,  moodRestore: 12, bondGain: 8,  curesSickness: true,  desc: "治愈轻微感冒，恢复活蹦乱跳")
    ]

    static func foodDef(_ id: String) -> FoodDef? {
        foods.first { $0.id == id }
    }

    // MARK: - Wearable Accessories
    static let accessories: [AccessoryDef] = [
        AccessoryDef(id: "bell_collar",   name: "金铃铛项圈",   slot: "neck", priceFish: 0,   priceHairballs: 0, accentHex: 0xF5B942),
        AccessoryDef(id: "bowtie",        name: "红丝绒领结",   slot: "neck", priceFish: 60,  priceHairballs: 0, accentHex: 0xE04658),
        AccessoryDef(id: "scarf",         name: "冬日针织围巾", slot: "neck", priceFish: 90,  priceHairballs: 0, accentHex: 0x3F8CE8),
        AccessoryDef(id: "sunglasses",    name: "像素墨镜",     slot: "eyes", priceFish: 110, priceHairballs: 0, accentHex: 0x1A1E28),
        AccessoryDef(id: "detective_hat", name: "侦探小礼帽",   slot: "head", priceFish: 120, priceHairballs: 1, accentHex: 0x7A573B),
        AccessoryDef(id: "orange_hat",    name: "大橘头套",     slot: "head", priceFish: 95,  priceHairballs: 0, accentHex: 0xF28D35),
        AccessoryDef(id: "gold_crown",    name: "迷你小皇冠",   slot: "head", priceFish: 180, priceHairballs: 2, accentHex: 0xFFD24D),
        AccessoryDef(id: "ribbon_bow",    name: "樱花粉蝴蝶结", slot: "head", priceFish: 75,  priceHairballs: 0, accentHex: 0xF584A8),
        AccessoryDef(id: "hero_cape",     name: "小小英雄披风", slot: "back", priceFish: 140, priceHairballs: 1, accentHex: 0xD93B3B),
        AccessoryDef(id: "cyber_crown",   name: "全息金字塔冠", slot: "head", priceFish: 0,   priceHairballs: 0, accentHex: 0x29F2E8)
    ]

    // MARK: - 40 Steam-Style Achievements (PRD Module 7)
    static let achievements: [AchievementDef] = [
        AchievementDef(id: "first_adopt",     title: "初次相遇",       desc: "领养你的第一只桌面猫咪",             rewardFish: 30,  rewardHairballs: 1, icon: "🐾"),
        AchievementDef(id: "first_feed",      title: "开饭啦",         desc: "首次在桌面给猫咪投喂食物",           rewardFish: 20,  rewardHairballs: 0, icon: "🐟"),
        AchievementDef(id: "first_pet",       title: "呼噜开关",       desc: "抚摸猫咪直到它发出满足呼噜",         rewardFish: 20,  rewardHairballs: 0, icon: "💛"),
        AchievementDef(id: "first_mouse",     title: "桌面猎手",       desc: "成功捕获第 1 只桌面突袭老鼠",        rewardFish: 50,  rewardHairballs: 1, icon: "🐭"),
        AchievementDef(id: "mouse_hunter_10", title: "百鼠斩新星",     desc: "累计捕获 10 只桌面老鼠",             rewardFish: 120, rewardHairballs: 2, icon: "🏆"),
        AchievementDef(id: "mouse_miss",      title: "装作无事发生",   desc: "见证猫咪扑空老鼠后舔爪掩饰尴尬",     rewardFish: 25,  rewardHairballs: 0, icon: "😅"),
        AchievementDef(id: "box_philosopher", title: "纸箱哲学家",     desc: "猫咪钻进纸箱并探头张望",             rewardFish: 30,  rewardHairballs: 0, icon: "📦"),
        AchievementDef(id: "vacuum_king",     title: "扫地机之王",     desc: "猫咪坐上扫地机器人兜风巡游",         rewardFish: 60,  rewardHairballs: 1, icon: "🤖"),
        AchievementDef(id: "belly_trust",     title: "绝对信任",       desc: "解锁并触发猫咪四脚朝天翻肚皮",       rewardFish: 50,  rewardHairballs: 1, icon: "✨"),
        AchievementDef(id: "typing_partner",  title: "打工人共生体",   desc: "开启趴桌敲键盘工作陪伴模式",         rewardFish: 40,  rewardHairballs: 0, icon: "⌨️"),
        AchievementDef(id: "keystrokes_500",  title: "并肩码字",       desc: "工作陪伴模式下累计共同敲击 500 次",  rewardFish: 80,  rewardHairballs: 1, icon: "💻"),
        AchievementDef(id: "pomodoro_1",      title: "25分钟心流",     desc: "与猫咪共同完成 1 轮番茄专注",        rewardFish: 60,  rewardHairballs: 1, icon: "🍅"),
        AchievementDef(id: "pomodoro_10",     title: "自律铲屎官",     desc: "累计完成 10 轮番茄专注",             rewardFish: 160, rewardHairballs: 3, icon: "⏱️"),
        AchievementDef(id: "cyber_style",     title: "赛博霓虹喵",     desc: "为猫咪换上赛博埃及猫皮肤",           rewardFish: 35,  rewardHairballs: 1, icon: "🔺"),
        AchievementDef(id: "custom_skin",     title: "工坊设计师",     desc: "成功导入 1 款 .oystercat 自定义皮肤", rewardFish: 80,  rewardHairballs: 2, icon: "🎨"),
        AchievementDef(id: "multi_cat_2",     title: "双猫家庭",       desc: "猫窝拥有至少 2 只猫咪",              rewardFish: 70,  rewardHairballs: 1, icon: "🐱"),
        AchievementDef(id: "multi_cat_5",     title: "猫猫大满贯",     desc: "集齐 5 只猫咪同屏生活",              rewardFish: 250, rewardHairballs: 5, icon: "👑"),
        AchievementDef(id: "brave_shield",    title: "有我罩着你",     desc: "多猫遇鼠时触发勇敢猫壮胆加成",       rewardFish: 70,  rewardHairballs: 1, icon: "🛡️"),
        AchievementDef(id: "stray_adopt",     title: "缘分收编",       desc: "成功感化并收编 1 只流浪猫访客",      rewardFish: 120, rewardHairballs: 2, icon: "💌"),
        AchievementDef(id: "auto_care",       title: "科技养猫",       desc: "购置任意自动化护肝猫窝设施",         rewardFish: 90,  rewardHairballs: 1, icon: "⚙️"),
        AchievementDef(id: "furniture_5",     title: "温馨猫窝",       desc: "拥有 5 件以上家具",                  rewardFish: 60,  rewardHairballs: 1, icon: "🛋️"),
        AchievementDef(id: "furniture_all",   title: "全家具大师",     desc: "解锁全部 13 件交互家具",             rewardFish: 300, rewardHairballs: 5, icon: "🏠"),
        AchievementDef(id: "bond_lv5",        title: "形影不离",       desc: "任意猫咪亲密度达到 Lv.5",            rewardFish: 90,  rewardHairballs: 1, icon: "💞"),
        AchievementDef(id: "bond_lv10",       title: "灵魂伴侣",       desc: "任意猫咪亲密度满级 Lv.10",           rewardFish: 240, rewardHairballs: 4, icon: "💖"),
        AchievementDef(id: "agility_50",      title: "飞檐走壁",       desc: "任意猫咪敏捷达到 50",                rewardFish: 80,  rewardHairballs: 1, icon: "⚡"),
        AchievementDef(id: "courage_50",      title: "狮心猫胆",       desc: "任意猫咪胆量达到 50",                rewardFish: 80,  rewardHairballs: 1, icon: "🦁"),
        AchievementDef(id: "curiosity_50",    title: "十万个为什么",   desc: "任意猫咪好奇心达到 50",              rewardFish: 80,  rewardHairballs: 1, icon: "🔍"),
        AchievementDef(id: "feather_hit",     title: "空中截杀",       desc: "使用羽毛逗猫棒成功逗猫扑拍",         rewardFish: 30,  rewardHairballs: 0, icon: "🪶"),
        AchievementDef(id: "throw_treat",     title: "天降小鱼干",     desc: "在桌面随手抛出一枚小鱼干",           rewardFish: 25,  rewardHairballs: 0, icon: "🎯"),
        AchievementDef(id: "brush_spa",       title: "五星级顺毛",     desc: "使用顺毛梳为猫咪做一次 SPA",         rewardFish: 30,  rewardHairballs: 0, icon: "🪮"),
        AchievementDef(id: "window_perch",    title: "高处风景好",     desc: "猫咪爬上活跃应用窗口顶边打盹",       rewardFish: 50,  rewardHairballs: 1, icon: "🪟"),
        AchievementDef(id: "rain_comfort",    title: "雨天守护者",     desc: "雷雨天气安抚受惊的猫咪",             rewardFish: 45,  rewardHairballs: 1, icon: "🌧️"),
        AchievementDef(id: "mystery_open",    title: "拆箱快乐",       desc: "打开 1 个空降神秘快递盒",            rewardFish: 40,  rewardHairballs: 1, icon: "🎁"),
        AchievementDef(id: "zoomies_witness", title: "凌晨三点跑酷",   desc: "目睹猫咪触发极速跑酷事件",           rewardFish: 35,  rewardHairballs: 0, icon: "💨"),
        AchievementDef(id: "postcard_home",   title: "浪子回头",       desc: "收到探险猫咪带回的幽默明信片",       rewardFish: 60,  rewardHairballs: 1, icon: "📮"),
        AchievementDef(id: "cure_cold",       title: "贴心兽医",       desc: "喂小药片治愈生病的猫咪",             rewardFish: 45,  rewardHairballs: 1, icon: "💊"),
        AchievementDef(id: "rich_1000",       title: "小鱼干大户",     desc: "持有小鱼干达到 1,000 枚",            rewardFish: 100, rewardHairballs: 2, icon: "💰"),
        AchievementDef(id: "skin_collector",  title: "花色图鉴家",     desc: "解锁 8 种以上猫咪皮肤",              rewardFish: 120, rewardHairballs: 2, icon: "🌈"),
        AchievementDef(id: "fashion_cat",     title: "桌面时尚Icon",   desc: "给猫咪同时佩戴 2 件配饰",            rewardFish: 55,  rewardHairballs: 1, icon: "🕶️"),
        AchievementDef(id: "night_owl",       title: "深夜陪伴",       desc: "在夜间 21:00–05:00 与猫咪共处桌面",  rewardFish: 40,  rewardHairballs: 1, icon: "🌙")
    ]
}

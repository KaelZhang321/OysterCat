import Foundation
import CoreGraphics

// MARK: - Tamagotchi Needs & Growth Stats

struct CatNeeds: Codable, Equatable {
    var hunger: Double = 85.0    // 0...100
    var mood: Double = 85.0      // 0...100
    var energy: Double = 90.0    // 0...100
    var hygiene: Double = 90.0   // 0...100

    mutating func clamp() {
        hunger = max(0, min(100, hunger))
        mood = max(0, min(100, mood))
        energy = max(0, min(100, energy))
        hygiene = max(0, min(100, hygiene))
    }

    var lowestNeed: Double { min(min(hunger, mood), min(energy, hygiene)) }
}

struct CatGrowthStats: Codable, Equatable {
    var agility: Double = 15.0    // 0...100
    var courage: Double = 15.0    // 0...100
    var curiosity: Double = 15.0  // 0...100
    var bondXP: Double = 20.0     // 0...1000 -> Lv.1..10

    var bondLevel: Int {
        max(1, min(10, 1 + Int(bondXP / 100.0)))
    }

    mutating func clamp() {
        agility = max(0, min(100, agility))
        courage = max(0, min(100, courage))
        curiosity = max(0, min(100, curiosity))
        bondXP = max(0, min(1000, bondXP))
    }
}

/// Feline Five 5D Personality (`-50 ... +50` per axis)
struct FelineFivePersonality: Codable, Equatable {
    var courage: Double = 0      // -50 胆小敏感 .. +50 勇敢霸气
    var social: Double = 10      // -50 高冷独立 .. +50 粘人撒娇
    var activity: Double = 5     // -50 慵懒嗜睡 .. +50 多动好奇
    var curiosity: Double = 10   // -50 谨慎保守 .. +50 鬼马捣蛋
    var appetite: Double = 5     // -50 挑食精致 .. +50 贪吃干饭

    mutating func shift(courage dc: Double = 0, social ds: Double = 0, activity da: Double = 0, curiosity dcu: Double = 0, appetite dap: Double = 0) {
        courage = max(-50, min(50, courage + dc))
        social = max(-50, min(50, social + ds))
        activity = max(-50, min(50, activity + da))
        curiosity = max(-50, min(50, curiosity + dcu))
        appetite = max(-50, min(50, appetite + dap))
    }

    var dominantTags: [String] {
        var pairs: [(Double, String)] = []
        if courage <= -18 { pairs.append((abs(courage), "胆小鬼")) }
        else if courage >= 18 { pairs.append((courage, "勇敢霸气")) }
        if social <= -18 { pairs.append((abs(social), "高冷傲娇")) }
        else if social >= 18 { pairs.append((social, "粘人精")) }
        if activity <= -18 { pairs.append((abs(activity), "慵懒睡神")) }
        else if activity >= 18 { pairs.append((activity, "午夜跑酷王")) }
        if curiosity <= -18 { pairs.append((abs(curiosity), "谨慎观察家")) }
        else if curiosity >= 18 { pairs.append((curiosity, "拆箱狂魔")) }
        if appetite <= -18 { pairs.append((abs(appetite), "挑食美食家")) }
        else if appetite >= 18 { pairs.append((appetite, "干饭狂魔")) }
        pairs.sort { $0.0 > $1.0 }
        let tags = pairs.prefix(2).map { $0.1 }
        return tags.isEmpty ? ["温顺平衡"] : tags
    }

    static func random(seed: inout UInt64) -> FelineFivePersonality {
        func nextRange() -> Double {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            let u = Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)
            return ((u * 84.0) - 42.0).rounded()
        }
        return FelineFivePersonality(
            courage: nextRange(),
            social: nextRange(),
            activity: nextRange(),
            curiosity: nextRange(),
            appetite: nextRange()
        )
    }
}

enum CatAgeStage: String, Codable {
    case kitten  // 0..3 days
    case youth   // 3..10 days
    case adult   // 10+ days

    var displayName: String {
        switch self {
        case .kitten: return "幼猫"
        case .youth: return "青年猫"
        case .adult: return "成年猫"
        }
    }

    var visualScale: Double {
        switch self {
        case .kitten: return 0.84
        case .youth: return 0.94
        case .adult: return 1.04
        }
    }
}

enum CatBehaviorState: String, Codable, CaseIterable {
    case idle
    case walk
    case trot
    case run
    case zoomies
    case sit
    case loaf
    case sleep
    case bellyUp
    case stretch
    case wash
    case knead
    case eatAtBowl
    case scratchPost
    case playBox
    case climbTree
    case rideVacuum
    case watchFish
    case baskSun
    case useLitter
    case perchWindow
    case typingDesk
    case stalkEvent
    case chaseEvent
    case celebrateCatch
    case embarrassedMiss
    case scaredHide
    case pickedUp
    case falling
    case pet
    case swat
    case roll
    case sick
    case awayAdventure

    var chineseLabel: String {
        switch self {
        case .idle: return "发呆中"
        case .walk: return "漫步巡逻"
        case .trot: return "轻快小跑"
        case .run: return "飞奔中"
        case .zoomies: return "午夜跑酷!"
        case .sit: return "端坐卖萌"
        case .loaf: return "揣手母鸡蹲"
        case .sleep: return "蜷缩熟睡"
        case .bellyUp: return "翻肚皮撒娇"
        case .stretch: return "猫式伸懒腰"
        case .wash: return "舔爪洗脸"
        case .knead: return "软垫踩奶"
        case .eatAtBowl: return "干饭中"
        case .scratchPost: return "磨爪子"
        case .playBox: return "钻纸箱探头"
        case .climbTree: return "登猫爬架"
        case .rideVacuum: return "骑扫地机兜风"
        case .watchFish: return "盯鱼缸发呆"
        case .baskSun: return "暖洋洋晒太阳"
        case .useLitter: return "上猫砂盆"
        case .perchWindow: return "趴窗口顶栏"
        case .typingDesk: return "趴桌敲键盘"
        case .stalkEvent: return "潜行盯猎物"
        case .chaseEvent: return "全速扑鼠!"
        case .celebrateCatch: return "叼鼠炫耀!"
        case .embarrassedMiss: return "扑空舔爪掩饰"
        case .scaredHide: return "炸毛躲起来了"
        case .pickedUp: return "被提溜起来"
        case .falling: return "轻盈落地"
        case .pet: return "呼噜求摸"
        case .swat: return "出爪拍拍"
        case .roll: return "打滚卖萌"
        case .sick: return "轻微感冒(需喂药)"
        case .awayAdventure: return "出门街区探险"
        }
    }

    var isResting: Bool {
        switch self {
        case .sit, .loaf, .sleep, .bellyUp, .baskSun, .playBox, .climbTree, .perchWindow, .typingDesk, .sick:
            return true
        default:
            return false
        }
    }
}

// MARK: - Cat Entity

struct CatModel: Codable, Identifiable {
    var id: String
    var name: String
    var skinId: String
    var needs = CatNeeds()
    var stats = CatGrowthStats()
    var personality = FelineFivePersonality()
    var adoptedUnix: Double
    var careMistakes: Int = 0
    var lowNeedsSeconds: Double = 0
    var isSick: Bool = false
    var isAway: Bool = false
    var awayReturnUnix: Double = 0
    var accessories: [String] = []
    var activeOnDesktop: Bool = true

    // Lifetime stats
    var totalMiceCaught: Int = 0
    var totalMiceMissed: Int = 0
    var totalPets: Int = 0
    var totalFeedings: Int = 0
    var totalKeystrokes: Int = 0
    var totalSleepSeconds: Double = 0
    var totalMouseChases: Int = 0

    // Runtime state (not necessarily persisted across reloads, or soft-restored)
    var x: Double = 420
    var y: Double = 0 // 0 = floor (Home Strip above Dock), >0 = height above floor
    var vx: Double = 0
    var vy: Double = 0
    var facingRight: Bool = true
    var state: CatBehaviorState = .sit
    var stateTimer: Double = 0
    var stateDuration: Double = 4.0
    var targetX: Double = 420
    var targetY: Double = 0
    var targetFurnitureId: String? = nil
    var bubbleText: String = ""
    var bubbleTimer: Double = 0
    var isWorkMode: Bool = false
    var perchWindowTitle: String? = nil
    var actionCooldowns: [String: Double] = [:]

    func ageStage(nowUnix: Double) -> CatAgeStage {
        let days = max(0, (nowUnix - adoptedUnix) / 86400.0)
        if days < 3.0 { return .kitten }
        if days < 10.0 { return .youth }
        return .adult
    }

    mutating func showBubble(_ text: String, duration: Double = 3.2) {
        bubbleText = text
        bubbleTimer = duration
    }
}

// MARK: - Custom .oystercat JSON Skin Spec

struct CustomSkinSpec: Codable, Equatable, Identifiable {
    var schemaVersion: Int = 1
    var id: String
    var name: String
    var patternType: String // solid, tabby, tuxedo, calico, siamese, cyber
    var baseHex: String
    var markHex: String
    var irisHex: String
    var rimHex: String
    var earHex: String
    var pawHex: String
    var hasCyberCrown: Bool = false

    static func parseHex(_ hex: String) -> UInt32? {
        let clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard clean.count == 6, let val = UInt32(clean, radix: 16) else { return nil }
        return val
    }

    func validate() -> String? {
        guard schemaVersion == 1 else { return "不支持的皮肤 Schema 版本（仅支持 v1）" }
        guard !id.trimmingCharacters(in: .whitespaces).isEmpty else { return "皮肤 id 不能为空" }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return "皮肤 name 不能为空" }
        let validPatterns = ["solid", "tabby", "tuxedo", "calico", "siamese", "cyber"]
        guard validPatterns.contains(patternType) else { return "未知花纹类型: \(patternType)" }
        for (label, hex) in [("baseHex", baseHex), ("markHex", markHex), ("irisHex", irisHex), ("rimHex", rimHex), ("earHex", earHex), ("pawHex", pawHex)] {
            if CustomSkinSpec.parseHex(hex) == nil {
                return "颜色格式错误 \(label): \(hex)（需要 #RRGGBB）"
            }
        }
        return nil
    }
}

// MARK: - Furniture, Events, Diary, Achievements & Save State

enum FurnitureCategory: String, Codable {
    case feed
    case rest
    case play
    case hygiene
    case autoFacility
    case work
}

struct FurnitureDefinition: Codable, Identifiable {
    let id: String
    let name: String
    let category: FurnitureCategory
    let priceFish: Int
    let priceHairballs: Int
    let width: Double
    let height: Double
    let perchHeight: Double      // e.g. Cat Tree top platform
    let hasForegroundMask: Bool  // e.g. Cardboard Box front wall occludes lower body
    let tags: [String]           // warm, high, hidden, active, food, work
    let description: String
}

struct PlacedFurniture: Codable, Identifiable {
    var id: String
    var kindId: String
    var x: Double                // Normalized or logical screen X along Home Strip
    var fillLevel: Double = 100  // For bowls/feeders (0..100)
    var cleanLevel: Double = 100 // For litter box (0..100)
    var vacuumDir: Double = 1.0  // For robot vacuum patrol
}

enum DesktopEventKind: String, Codable, CaseIterable {
    case mouseRaid
    case mothSpot
    case mysteryBox
    case zoomiesWave
    case rainStorm
    case strayVisitor
    case focusGift

    var title: String {
        switch self {
        case .mouseRaid: return "桌面老鼠突袭"
        case .mothSpot: return "神秘光斑/飞蛾"
        case .mysteryBox: return "神秘快递盒空降"
        case .zoomiesWave: return "午夜跑酷潮"
        case .rainStorm: return "窗外雷雨"
        case .strayVisitor: return "流浪猫来访"
        case .focusGift: return "专注惊喜赠礼"
        }
    }
}

struct ActiveDesktopEvent: Codable {
    var kind: DesktopEventKind
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var elapsed: Double = 0
    var duration: Double = 20.0
    var resolved: Bool = false
    var playerAssisted: Bool = false
    var straySkinId: String = "calico"
    var strayName: String = "小花"
    var strayBond: Double = 0
    var assignedCatId: String? = nil
    var allyBoostActive: Bool = false
}

struct ThrownTreat: Codable, Identifiable {
    var id: String
    var x: Double
    var y: Double
    var vx: Double
    var vy: Double
    var eaten: Bool = false
    var kind: String = "fish" // fish, strip, kibble
}

struct DiaryEntry: Codable, Identifiable {
    var id: String
    var timestampUnix: Double
    var timeString: String
    var catName: String
    var text: String
    var badge: String
}

struct PostcardItem: Codable, Identifiable {
    var id: String
    var catName: String
    var title: String
    var body: String
    var dateString: String
}

struct AchievementDef: Identifiable {
    let id: String
    let title: String
    let desc: String
    let rewardFish: Int
    let rewardHairballs: Int
    let icon: String
}

enum DesktopPlayTool: String, Codable, CaseIterable {
    case none
    case featherWand
    case laserPointer
    case throwFish
    case brush

    var label: String {
        switch self {
        case .none: return "普通指针"
        case .featherWand: return "羽毛逗猫棒"
        case .laserPointer: return "激光红点"
        case .throwFish: return "随手抛小鱼干"
        case .brush: return "顺毛梳"
        }
    }
}

enum EventFrequency: String, Codable, CaseIterable {
    case low
    case standard
    case lively
    case paused

    var label: String {
        switch self {
        case .low: return "低频"
        case .standard: return "标准"
        case .lively: return "热闹"
        case .paused: return "专注暂停"
        }
    }

    var intervalRange: ClosedRange<Double> {
        switch self {
        case .low: return 1800...2700
        case .standard: return 1200...2100
        case .lively: return 480...900
        case .paused: return 999999...999999
        }
    }
}

enum AmbientSoundMode: String, Codable, CaseIterable {
    case off
    case purr
    case rain
    case fireplace

    var label: String {
        switch self {
        case .off: return "关闭"
        case .purr: return "猫咪呼噜"
        case .rain: return "窗外雨声"
        case .fireplace: return "壁炉暖火"
        }
    }
}

struct GameSettings: Codable {
    var ghostMode: Bool = false
    var ghostOpacity: Double = 0.58
    var hideFromCapture: Bool = false
    var allowWindowPerch: Bool = true
    var eventFrequency: EventFrequency = .standard
    var volume: Int = 50               // 0...100
    var muted: Bool = false
    var ambientMode: AmbientSoundMode = .off
    var lowPower30FPS: Bool = false
    var maxVisibleCats: Int = 5
    var stripHeight: Double = 175.0
    var activeTool: DesktopPlayTool = .none
}

struct GameSaveData: Codable {
    var version: Int = 2
    var fishCoins: Int = 180
    var miracleHairballs: Int = 3
    var cats: [CatModel] = []
    var selectedCatId: String = ""
    var ownedFurnitureIds: [String] = ["food_bowl", "cozy_bed", "cardboard_box", "litter_box"]
    var placedFurniture: [PlacedFurniture] = []
    var ownedSkinIds: [String] = ["black_cat", "orange_tabby", "calico", "siamese", "cyber_egyptian"]
    var customSkins: [CustomSkinSpec] = []
    var ownedAccessoryIds: [String] = ["bell_collar", "cyber_crown"]
    var foodInventory: [String: Int] = ["kibble": 12, "freeze_dried": 4, "cat_strip": 3, "gourmet_can": 1, "medicine": 2]
    var unlockedAchievements: [String] = []
    var unlockedTrophies: [String] = []
    var strayAffection: [String: Double] = [:]
    var diary: [DiaryEntry] = []
    var postcards: [PostcardItem] = []
    var totalFocusSessions: Int = 0
    var totalKeystrokes: Int = 0
    var lastSavedUnix: Double = Date().timeIntervalSince1970
    var settings = GameSettings()
}

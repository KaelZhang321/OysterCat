import Foundation
import CoreGraphics

// MARK: - Deterministic Simulation RNG

enum SimulationRNG {
    /// Linear Congruential Generator matching FelineFivePersonality.random(seed:).
    static func nextUnit(_ seed: inout UInt64) -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double((seed >> 33) & 0x7FFFFFFF) / Double(0x7FFFFFFF)
    }

    static func nextRange(_ range: ClosedRange<Double>, seed: inout UInt64) -> Double {
        let u = nextUnit(&seed)
        return range.lowerBound + u * (range.upperBound - range.lowerBound)
    }

    static func nextInt(_ range: ClosedRange<Int>, seed: inout UInt64) -> Int {
        guard range.upperBound > range.lowerBound else { return range.lowerBound }
        let span = range.upperBound - range.lowerBound + 1
        let idx = Int(nextUnit(&seed) * Double(span))
        return min(range.upperBound, range.lowerBound + idx)
    }
}

// MARK: - Utility AI Context & Decision Output

struct UtilityDecision {
    let state: CatBehaviorState
    let duration: Double
    let targetX: Double
    let targetY: Double
    let targetFurnitureId: String?
    let perchWindowTitle: String?
    let bubble: String?
    let unlockedAchievementId: String?
}

struct UtilityActionScore {
    let state: CatBehaviorState
    let score: Double
    let furniture: PlacedFurniture?
}

struct UtilitySideEffects {
    var diaryEntries: [(catName: String, text: String, badge: String)] = []
    var postcards: [PostcardItem] = []
    var achievements: [String] = []
    var soundCues: [String] = []
}

// MARK: - Feline Five Utility AI & Tamagotchi Needs Engine

enum UtilityAI {
    /// PRD Softmax sampling temperature
    static let softmaxTemperature: Double = 0.65
    /// PRD repeat-action cooldown window & penalty
    static let repeatCooldownSeconds: Double = 60.0
    static let repeatCooldownMultiplier: Double = 0.20

    // PRD base hourly need decay rates
    static let hungerDecayPerHour: Double = 6.0
    static let moodDecayPerHour: Double = 4.0
    static let hygieneDecayPerHour: Double = 3.0

    // PRD gentle care mistake thresholds (non-permadeath)
    static let sickThresholdSeconds: Double = 6.0 * 3600.0   // > 6h lowestNeed < 15 -> mild cold
    static let awayThresholdSeconds: Double = 24.0 * 3600.0  // > 24h extreme neglect -> neighborhood adventure
    static let awayReturnDelaySeconds: Double = 10.0 * 60.0  // returns within 10 min after player feeds/returns

    private static let humorousPostcards: [(title: String, body: String)] = [
        ("街角便利店奇遇", "在隔壁便利店蹭到了热腾腾的关东煮，老板还夸我毛色发亮，但还是最想念你的桌面！"),
        ("天台橘猫圆桌会", "去顶楼天台跟橘猫帮开了个晒太阳峰会，顺便帮你打听了哪里的小鱼干最香。"),
        ("巷口鱼摊打工日记", "在巷口鱼摊帮忙瞪退了两只偷吃海鸥，老板塞给我一张VIP返程车票，我回来啦！"),
        ("咖啡馆橱窗模特", "在街角咖啡馆晒了会儿太阳，被路人夸了十遍可爱，现在满电回归继续陪你办公！"),
        ("快递驿站巡检报告", "把附近驿站的空纸箱挨个钻了一遍，确认没有比家里更舒服的窝，立刻回家报到！")
    ]

    // MARK: - Core Utility Scoring Formula
    // Score(A) = BaseWeight(A) * f_Need(A) * f_Personality(A) * f_Environment(A) * f_Cooldown(A)

    static func evaluateCandidates(
        cat: CatModel,
        placedFurniture: [PlacedFurniture],
        settings: GameSettings,
        nowUnix: Double,
        frontmostWindowTop: CGRect?,
        cursorPos: CGPoint,
        screenBounds: CGRect
    ) -> [UtilityActionScore] {
        var results: [UtilityActionScore] = []

        func nearestFurniture(_ kindIds: [String]) -> PlacedFurniture? {
            placedFurniture
                .filter { kindIds.contains($0.kindId) }
                .min { abs($0.x - cat.x) < abs($1.x - cat.x) }
        }

        let foodFurniture = nearestFurniture(["food_bowl", "auto_feeder"])
        let bedFurniture = nearestFurniture(["cozy_bed", "radiator_sun"])
        let boxFurniture = nearestFurniture(["cardboard_box"])
        let scratchFurniture = nearestFurniture(["scratch_post"])
        let treeFurniture = nearestFurniture(["cat_tree"])
        let vacuumFurniture = nearestFurniture(["robot_vacuum"])
        let fishTankFurniture = nearestFurniture(["fish_tank"])
        let sunFurniture = nearestFurniture(["radiator_sun"])
        let litterFurniture = nearestFurniture(["auto_litter", "litter_box"])

        let hasWindowPerch = settings.allowWindowPerch && (frontmostWindowTop != nil) && ((frontmostWindowTop?.width ?? 0) >= 120)

        var candidates: [(CatBehaviorState, PlacedFurniture?)] = [
            (.sleep, bedFurniture),
            (.loaf, bedFurniture),
            (.sit, nil),
            (.idle, nil),
            (.stretch, nil),
            (.wash, nil),
            (.knead, bedFurniture),
            (.roll, nil),
            (.walk, nil),
            (.trot, nil),
            (.run, nil),
            (.zoomies, nil)
        ]

        if cat.stats.bondLevel >= 2 || cat.personality.social >= 10 {
            candidates.append((.bellyUp, sunFurniture ?? bedFurniture))
        }
        if let f = foodFurniture {
            candidates.append((.eatAtBowl, f))
        }
        if let f = boxFurniture {
            candidates.append((.playBox, f))
        }
        if let f = scratchFurniture {
            candidates.append((.scratchPost, f))
        }
        if let f = treeFurniture {
            candidates.append((.climbTree, f))
        }
        if let f = vacuumFurniture {
            candidates.append((.rideVacuum, f))
        }
        if let f = fishTankFurniture {
            candidates.append((.watchFish, f))
        }
        if let f = sunFurniture {
            candidates.append((.baskSun, f))
        }
        if let f = litterFurniture {
            candidates.append((.useLitter, f))
        }
        if hasWindowPerch {
            candidates.append((.perchWindow, nil))
        }

        let cursorNear = cursorPos.x >= screenBounds.minX && cursorPos.x <= screenBounds.maxX &&
            abs(Double(cursorPos.x) - cat.x) < 260.0

        for (action, furn) in candidates {
            let base = baseWeight(for: action)
            let fNeed = needFactor(for: action, cat: cat)
            let fPers = personalityFactor(for: action, personality: cat.personality)
            let fEnv = environmentFactor(
                for: action,
                cat: cat,
                furniture: furn,
                placedFurniture: placedFurniture,
                hasWindowPerch: hasWindowPerch,
                cursorNear: cursorNear
            )
            let fCool = cooldownFactor(for: action, cat: cat, nowUnix: nowUnix)
            let score = base * fNeed * fPers * fEnv * fCool
            if score > 0.001 {
                results.append(UtilityActionScore(state: action, score: score, furniture: furn))
            }
        }

        return results
    }

    static func baseWeight(for action: CatBehaviorState) -> Double {
        switch action {
        case .sleep:       return 1.55
        case .loaf:        return 1.15
        case .sit:         return 1.10
        case .idle:        return 0.75
        case .stretch:     return 0.65
        case .wash:        return 0.90
        case .knead:       return 0.72
        case .bellyUp:     return 0.70
        case .roll:        return 0.65
        case .walk:        return 1.35
        case .trot:        return 1.05
        case .run:         return 0.75
        case .zoomies:     return 0.42
        case .eatAtBowl:   return 1.05
        case .playBox:     return 1.15
        case .scratchPost: return 0.95
        case .climbTree:   return 1.10
        case .rideVacuum:  return 0.88
        case .watchFish:   return 1.05
        case .baskSun:     return 1.15
        case .useLitter:   return 0.65
        case .perchWindow: return 0.95
        default:           return 0.50
        }
    }

    static func needFactor(for action: CatBehaviorState, cat: CatModel) -> Double {
        let hunger = cat.needs.hunger
        let mood = cat.needs.mood
        let energy = cat.needs.energy
        let hygiene = cat.needs.hygiene

        switch action {
        case .eatAtBowl:
            if hunger < 25 { return 4.2 }
            if hunger < 45 { return 2.4 }
            if hunger < 65 { return 1.25 }
            return 0.25
        case .sleep:
            if energy < 25 { return 3.6 }
            if energy < 50 { return 2.0 }
            if energy < 75 { return 1.15 }
            return 0.72
        case .loaf, .baskSun:
            return energy < 60 ? 1.55 : 0.95
        case .wash, .useLitter:
            if hygiene < 35 { return 3.0 }
            if hygiene < 65 { return 1.6 }
            return 0.65
        case .walk, .trot:
            return energy > 30 ? 1.15 : 0.45
        case .run, .zoomies, .climbTree, .scratchPost:
            if energy < 30 { return 0.20 }
            let energyBonus = energy > 70 ? 1.45 : 0.95
            let moodNeed = mood < 60 ? 1.25 : 1.0
            return energyBonus * moodNeed
        case .playBox, .watchFish, .rideVacuum, .roll, .knead, .bellyUp:
            let moodNeed = mood < 55 ? 1.45 : 1.0
            return energy > 25 ? moodNeed : 0.55
        case .perchWindow:
            return energy > 35 ? 1.1 : 0.55
        default:
            return 1.0
        }
    }

    static func personalityFactor(for action: CatBehaviorState, personality p: FelineFivePersonality) -> Double {
        // Normalize -50...50 to -1...1
        let c = p.courage / 50.0
        let s = p.social / 50.0
        let a = p.activity / 50.0
        let q = p.curiosity / 50.0
        let ap = p.appetite / 50.0

        switch action {
        case .sleep:
            // Lazy (activity < -18) sleeps >= 25% more than Hyper (activity > 18)
            var mult = exp(-a * 1.15)
            if p.activity < -18 { mult *= 1.30 }
            if p.activity > 18 { mult *= 0.68 }
            return mult
        case .loaf:
            return exp(-a * 0.55) * exp(-s * 0.25)
        case .baskSun:
            return exp(-a * 0.55) * exp(-s * 0.15)
        case .walk:
            return exp(a * 0.75) * exp(c * 0.45) * exp(q * 0.25)
        case .trot:
            var mult = exp(a * 0.90) * exp(c * 0.30)
            if p.activity > 18 { mult *= 1.22 }
            return mult
        case .run:
            var mult = exp(a * 1.10) * exp(c * 0.35)
            if p.activity > 18 { mult *= 1.35 }
            return mult
        case .zoomies:
            var mult = exp(a * 1.30) * exp(q * 0.35)
            if p.activity > 18 { mult *= 1.45 }
            if p.activity < -18 { mult *= 0.45 }
            return mult
        case .climbTree:
            // High perches favored by Aloof (social < -18) and Hyper (activity > 18)
            var mult = exp(-s * 0.75) * exp(a * 0.65) * exp(c * 0.25)
            if p.social < -18 { mult *= 1.35 }
            if p.activity > 18 { mult *= 1.20 }
            return mult
        case .perchWindow:
            // Aloof & Curious & Courageous enjoy window top bars
            var mult = exp(-s * 0.80) * exp(q * 0.40) * exp(c * 0.30)
            if p.social < -18 { mult *= 1.35 }
            return mult
        case .playBox:
            // Timid (courage < -18) safe haven & Curious (curiosity > 18) box explorer
            var mult = exp(-c * 0.75) * exp(q * 0.65)
            if p.courage < -18 { mult *= 1.35 }
            if p.curiosity > 18 { mult *= 1.25 }
            return mult
        case .watchFish:
            var mult = exp(q * 0.95)
            if p.curiosity > 18 { mult *= 1.35 }
            return mult
        case .rideVacuum:
            return exp(c * 0.65) * exp(q * 0.55) * exp(a * 0.45)
        case .scratchPost:
            return exp(a * 0.75) * exp(c * 0.30)
        case .eatAtBowl:
            var mult = exp(ap * 0.90)
            if p.appetite > 18 { mult *= 1.35 }
            return mult
        case .bellyUp, .knead, .roll:
            var mult = exp(s * 0.85)
            if p.social > 18 { mult *= 1.30 }
            return mult
        case .sit:
            return exp(s * 0.35)
        case .wash:
            return exp(-a * 0.20) * exp(-ap * 0.15)
        case .stretch:
            return exp(-a * 0.25)
        default:
            return 1.0
        }
    }

    static func environmentFactor(
        for action: CatBehaviorState,
        cat: CatModel,
        furniture: PlacedFurniture?,
        placedFurniture: [PlacedFurniture],
        hasWindowPerch: Bool,
        cursorNear: Bool
    ) -> Double {
        switch action {
        case .sleep:
            let hasWarmBed = placedFurniture.contains { $0.kindId == "cozy_bed" || $0.kindId == "radiator_sun" }
            return hasWarmBed ? 1.22 : 1.0
        case .eatAtBowl:
            guard let f = furniture else { return 0.0 }
            if f.kindId == "auto_feeder" { return 1.35 }
            return f.fillLevel > 5.0 ? 1.35 : 0.0
        case .useLitter:
            guard let f = furniture else { return 0.0 }
            return f.cleanLevel > 25 ? 1.15 : 0.35
        case .perchWindow:
            return hasWindowPerch ? 1.18 : 0.0
        case .sit, .bellyUp, .roll, .knead:
            if cursorNear && cat.personality.social > 18 {
                return 1.45
            }
            return 1.0
        case .walk, .trot:
            if cursorNear && cat.personality.social > 18 {
                return 1.25
            }
            return 1.0
        default:
            return furniture != nil ? 1.15 : 1.0
        }
    }

    static func cooldownFactor(for action: CatBehaviorState, cat: CatModel, nowUnix: Double) -> Double {
        if let expiry = cat.actionCooldowns[action.rawValue], nowUnix < expiry {
            return repeatCooldownMultiplier
        }
        return 1.0
    }

    // MARK: - Softmax Sampling (T = 0.65)

    static func sampleSoftmax(
        candidates: [UtilityActionScore],
        temperature: Double = softmaxTemperature,
        seed: inout UInt64
    ) -> UtilityActionScore? {
        guard !candidates.isEmpty else { return nil }
        let temp = max(0.05, temperature)
        let maxScore = candidates.map(\.score).max() ?? 0
        var weights: [Double] = []
        weights.reserveCapacity(candidates.count)
        var sum = 0.0
        for item in candidates {
            let w = exp((item.score - maxScore) / temp)
            weights.append(w)
            sum += w
        }
        guard sum > 0 else { return candidates[0] }
        let pick = SimulationRNG.nextUnit(&seed) * sum
        var acc = 0.0
        for (idx, w) in weights.enumerated() {
            acc += w
            if pick <= acc {
                return candidates[idx]
            }
        }
        return candidates.last
    }

    // MARK: - Decision Selection

    static func chooseNextDecision(
        cat: CatModel,
        placedFurniture: [PlacedFurniture],
        settings: GameSettings,
        nowUnix: Double,
        screenBounds: CGRect,
        cursorPos: CGPoint,
        frontmostWindowTop: CGRect?,
        seed: inout UInt64
    ) -> UtilityDecision {
        let candidates = evaluateCandidates(
            cat: cat,
            placedFurniture: placedFurniture,
            settings: settings,
            nowUnix: nowUnix,
            frontmostWindowTop: frontmostWindowTop,
            cursorPos: cursorPos,
            screenBounds: screenBounds
        )

        let chosen = sampleSoftmax(candidates: candidates, seed: &seed)
            ?? UtilityActionScore(state: .sit, score: 1.0, furniture: nil)

        let minX = screenBounds.minX + 54.0
        let maxX = max(minX + 120.0, screenBounds.maxX - 54.0)

        var targetX = cat.x
        var targetY = min(34.0, max(0.0, cat.y))
        var furnId: String? = chosen.furniture?.id
        var perchTitle: String? = nil
        var bubble: String? = nil
        var achievement: String? = nil
        var duration = SimulationRNG.nextRange(4.5...9.0, seed: &seed)

        switch chosen.state {
        case .sleep:
            let lazyBonus = cat.personality.activity < -18 ? 1.35 : (cat.personality.activity > 18 ? 0.72 : 1.0)
            duration = SimulationRNG.nextRange(16.0...28.0, seed: &seed) * lazyBonus
            if let bed = chosen.furniture {
                targetX = bed.x
                targetY = Catalog.furnitureDef(bed.kindId)?.perchHeight ?? 6.0
                furnId = bed.id
            }
            if SimulationRNG.nextUnit(&seed) < 0.25 { bubble = "呼呼大睡中 zZz" }
        case .loaf:
            duration = SimulationRNG.nextRange(7.0...13.0, seed: &seed)
            if let bed = chosen.furniture, abs(bed.x - cat.x) < 160 {
                targetX = bed.x
                targetY = Catalog.furnitureDef(bed.kindId)?.perchHeight ?? 4.0
            }
        case .baskSun:
            duration = SimulationRNG.nextRange(10.0...18.0, seed: &seed)
            if let sun = chosen.furniture {
                targetX = sun.x
                targetY = Catalog.furnitureDef(sun.kindId)?.perchHeight ?? 4.0
            }
            if SimulationRNG.nextUnit(&seed) < 0.35 { bubble = "暖洋洋晒太阳 ☀️" }
        case .eatAtBowl:
            duration = 4.5
            if let bowl = chosen.furniture {
                targetX = bowl.x
                furnId = bowl.id
            }
            bubble = "干饭时间到 🥣"
        case .playBox:
            duration = SimulationRNG.nextRange(7.0...14.0, seed: &seed)
            if let box = chosen.furniture {
                targetX = box.x
                targetY = Catalog.furnitureDef(box.kindId)?.perchHeight ?? 10.0
                furnId = box.id
            }
            achievement = "box_philosopher"
            if SimulationRNG.nextUnit(&seed) < 0.35 { bubble = "纸箱里真有安全感 📦" }
        case .scratchPost:
            duration = SimulationRNG.nextRange(5.0...9.0, seed: &seed)
            if let post = chosen.furniture {
                targetX = post.x
                furnId = post.id
            }
        case .climbTree:
            duration = SimulationRNG.nextRange(9.0...17.0, seed: &seed)
            if let tree = chosen.furniture {
                targetX = tree.x
                targetY = Catalog.furnitureDef(tree.kindId)?.perchHeight ?? 112.0
                furnId = tree.id
            }
            if SimulationRNG.nextUnit(&seed) < 0.30 { bubble = "俯视众生中 👑" }
        case .rideVacuum:
            duration = SimulationRNG.nextRange(8.0...16.0, seed: &seed)
            if let vac = chosen.furniture {
                targetX = vac.x
                targetY = Catalog.furnitureDef(vac.kindId)?.perchHeight ?? 20.0
                furnId = vac.id
            }
            achievement = "vacuum_king"
            bubble = "扫地机出发兜风 🤖"
        case .watchFish:
            duration = SimulationRNG.nextRange(7.0...13.0, seed: &seed)
            if let tank = chosen.furniture {
                targetX = max(minX, tank.x - 42.0)
                furnId = tank.id
            }
            if SimulationRNG.nextUnit(&seed) < 0.30 { bubble = "小金鱼游来游去 🐠" }
        case .useLitter:
            duration = SimulationRNG.nextRange(4.0...6.5, seed: &seed)
            if let lit = chosen.furniture {
                targetX = lit.x
                furnId = lit.id
            }
        case .perchWindow:
            duration = SimulationRNG.nextRange(10.0...18.0, seed: &seed)
            if let win = frontmostWindowTop {
                let winMinX = max(minX, Double(win.minX) + 46.0)
                let winMaxX = min(maxX, Double(win.maxX) - 46.0)
                if winMaxX > winMinX {
                    targetX = SimulationRNG.nextRange(winMinX...winMaxX, seed: &seed)
                } else {
                    targetX = max(minX, min(maxX, Double(win.midX)))
                }
                let relativeHeight = Double(win.minY - screenBounds.minY)
                let maxPerchH = max(80.0, Double(screenBounds.height) - 90.0)
                targetY = max(48.0, min(maxPerchH, relativeHeight))
                perchTitle = "Active Window"
                achievement = "window_perch"
                bubble = "趴窗口顶栏看风景 🪟"
            }
        case .bellyUp:
            duration = SimulationRNG.nextRange(6.0...11.0, seed: &seed)
            achievement = "belly_trust"
            if SimulationRNG.nextUnit(&seed) < 0.35 { bubble = "翻肚皮求摸摸 ✨" }
        case .walk, .trot, .run:
            duration = SimulationRNG.nextRange(4.0...9.0, seed: &seed)
            // Pure autonomous electronic-pet patrolling along the Dock Home Strip (left/right + subtle vertical band).
            targetX = SimulationRNG.nextRange(minX...maxX, seed: &seed)
            targetY = SimulationRNG.nextRange(0.0...34.0, seed: &seed)
        case .zoomies:
            duration = SimulationRNG.nextRange(5.0...8.5, seed: &seed)
            targetX = (cat.x > (minX + maxX) * 0.5) ? minX + 40 : maxX - 40
            targetY = SimulationRNG.nextRange(0.0...28.0, seed: &seed)
            achievement = "zoomies_witness"
            bubble = "突然开启跑酷模式 💨"
        case .wash:
            duration = SimulationRNG.nextRange(4.5...7.5, seed: &seed)
        case .stretch, .roll, .knead, .sit, .idle:
            duration = SimulationRNG.nextRange(4.0...8.5, seed: &seed)
        default:
            duration = 5.0
        }

        return UtilityDecision(
            state: chosen.state,
            duration: duration,
            targetX: max(minX, min(maxX, targetX)),
            targetY: max(0.0, targetY),
            targetFurnitureId: furnId,
            perchWindowTitle: perchTitle,
            bubble: bubble,
            unlockedAchievementId: achievement
        )
    }

    // MARK: - Needs Tick, Furniture Automation & Gentle Care Mistake Loop

    static func updateNeedsAndHealth(
        cat: inout CatModel,
        dt: Double,
        nowUnix: Double,
        placedFurniture: inout [PlacedFurniture],
        seed: inout UInt64,
        sideEffects: inout UtilitySideEffects
    ) {
        let dtHours = dt / 3600.0
        let hasWaterFountain = placedFurniture.contains { $0.kindId == "water_fountain" }
        let hasAutoLitter = placedFurniture.contains { $0.kindId == "auto_litter" }
        let decayShield = hasWaterFountain ? 0.75 : 1.0

        // 1. Handle away adventure state (NEVER permanently dies!)
        if cat.isAway {
            cat.state = .awayAdventure
            cat.needs.hunger = max(cat.needs.hunger, 20.0)
            cat.needs.mood = max(cat.needs.mood, 20.0)
            cat.needs.energy = max(cat.needs.energy, 25.0)
            cat.needs.hygiene = max(cat.needs.hygiene, 25.0)

            if cat.awayReturnUnix > 0 && nowUnix >= cat.awayReturnUnix {
                bringCatHome(cat: &cat, nowUnix: nowUnix, seed: &seed, sideEffects: &sideEffects)
            }
            return
        }

        // 2. Hunger decay (~6/hr)
        var hungerMultiplier = 1.0
        if cat.state == .sleep { hungerMultiplier = 0.75 }
        else if cat.state == .run || cat.state == .zoomies || cat.state == .chaseEvent { hungerMultiplier = 1.25 }
        cat.needs.hunger -= hungerDecayPerHour * hungerMultiplier * dtHours

        // Active eating at bowl restores hunger (only while bowl has food or via auto_feeder)
        if cat.state == .eatAtBowl {
            if let fid = cat.targetFurnitureId, let idx = placedFurniture.firstIndex(where: { $0.id == fid }) {
                if placedFurniture[idx].kindId == "auto_feeder" || placedFurniture[idx].fillLevel > 0 {
                    cat.needs.hunger += 6.5 * dt
                    if placedFurniture[idx].kindId != "auto_feeder" {
                        placedFurniture[idx].fillLevel = max(0, placedFurniture[idx].fillLevel - 6.0 * dt)
                    }
                }
            } else {
                cat.needs.hunger += 6.5 * dt
            }
        }

        // 3. Mood decay (~4/hr) + state bonuses
        var moodDeltaPerHour = -moodDecayPerHour
        if cat.needs.hunger < 20 { moodDeltaPerHour -= 2.5 }
        if cat.needs.hygiene < 25 { moodDeltaPerHour -= 1.8 }
        if !hasAutoLitter, let dirtyLitter = placedFurniture.first(where: { $0.kindId == "litter_box" && $0.cleanLevel < 25 }) {
            _ = dirtyLitter
            moodDeltaPerHour -= 1.5
        }
        switch cat.state {
        case .playBox, .watchFish, .baskSun, .rideVacuum, .bellyUp, .knead, .roll, .pet:
            moodDeltaPerHour += 9.0
        case .scratchPost, .climbTree, .perchWindow:
            moodDeltaPerHour += 5.5
        case .sick:
            moodDeltaPerHour -= 2.0
        default:
            break
        }
        cat.needs.mood += moodDeltaPerHour * dtHours

        // 4. Hygiene decay (~3/hr), slowed 25% by water_fountain, auto-maintained by auto_litter
        cat.needs.hygiene -= hygieneDecayPerHour * decayShield * dtHours
        if hasAutoLitter {
            cat.needs.hygiene += 5.5 * dtHours
        }
        if cat.state == .wash {
            cat.needs.hygiene += 2.0 * dt
        } else if cat.state == .useLitter {
            cat.needs.hygiene += 1.4 * dt
            if !hasAutoLitter, let fid = cat.targetFurnitureId, let idx = placedFurniture.firstIndex(where: { $0.id == fid }) {
                placedFurniture[idx].cleanLevel = max(0, placedFurniture[idx].cleanLevel - 2.8 * dt)
            }
        }

        // 5. Energy drain & recovery (+35% on cozy_bed or radiator_sun)
        let onWarmBed: Bool = {
            if let fid = cat.targetFurnitureId,
               let f = placedFurniture.first(where: { $0.id == fid }),
               (f.kindId == "cozy_bed" || f.kindId == "radiator_sun") {
                return abs(cat.x - f.x) < 70.0
            }
            return placedFurniture.contains {
                ($0.kindId == "cozy_bed" || $0.kindId == "radiator_sun") && abs(cat.x - $0.x) < 60.0
            }
        }()

        switch cat.state {
        case .sleep:
            let baseSleepRecovery = 24.0
            let warmMult = onWarmBed ? 1.35 : 1.0
            cat.needs.energy += baseSleepRecovery * warmMult * dtHours
            cat.totalSleepSeconds += dt
        case .baskSun:
            cat.needs.energy += 12.0 * dtHours
        case .sit, .loaf, .idle, .bellyUp, .perchWindow, .playBox, .watchFish, .sick:
            cat.needs.energy += 4.5 * dtHours
        case .run, .zoomies, .chaseEvent, .scratchPost, .climbTree:
            cat.needs.energy -= 14.0 * decayShield * dtHours
        default:
            cat.needs.energy -= 6.0 * decayShield * dtHours
        }

        // Subtle growth while interacting with enriching furniture
        if cat.state == .scratchPost || cat.state == .climbTree {
            cat.stats.agility += 0.08 * dt
        } else if cat.state == .watchFish || cat.state == .playBox {
            cat.stats.curiosity += 0.07 * dt
        }

        // 6. Auto-feeder protection (auto-feeds when hunger < 40)
        if cat.needs.hunger < 40.0,
           let feederIdx = placedFurniture.firstIndex(where: { $0.kindId == "auto_feeder" }) {
            placedFurniture[feederIdx].fillLevel = 100.0
            cat.needs.hunger = min(100.0, cat.needs.hunger + 42.0)
            cat.needs.mood = min(100.0, cat.needs.mood + 4.0)
            cat.targetFurnitureId = placedFurniture[feederIdx].id
            cat.targetX = placedFurniture[feederIdx].x
            if !cat.isWorkMode && cat.state != .pickedUp && cat.state != .falling && cat.state != .chaseEvent {
                cat.state = .eatAtBowl
                cat.stateTimer = 0
                cat.stateDuration = 4.5
                cat.showBubble("自动喂食器贴心补粮 🥣", duration: 3.5)
            }
            sideEffects.soundCues.append("auto_feed")
        }

        // Auto-litter continuously cleans all litter boxes
        if hasAutoLitter {
            for idx in placedFurniture.indices where placedFurniture[idx].kindId == "litter_box" || placedFurniture[idx].kindId == "auto_litter" {
                placedFurniture[idx].cleanLevel = 100.0
            }
        }

        cat.needs.clamp()
        cat.stats.clamp()

        // 7. Gentle Care Mistake & Non-Permadeath loop
        if cat.needs.lowestNeed < 15.0 {
            cat.lowNeedsSeconds += dt
        } else if cat.needs.lowestNeed >= 25.0 {
            cat.lowNeedsSeconds = max(0, cat.lowNeedsSeconds - dt * 2.0)
        }

        if cat.lowNeedsSeconds >= sickThresholdSeconds && !cat.isSick {
            cat.isSick = true
            cat.careMistakes += 1
            if cat.state != .pickedUp && cat.state != .falling {
                cat.state = .sick
                cat.stateTimer = 0
                cat.stateDuration = 30.0
            }
            cat.showBubble("阿嚏…有点着凉，需要小药片 🤧", duration: 6.0)
            sideEffects.diaryEntries.append((cat.name, "\(cat.name) 因为太久没被照顾有点轻微感冒，喂一颗温柔小药片就能恢复！", "🤧"))
            sideEffects.soundCues.append("sneeze")
        }

        if cat.lowNeedsSeconds >= awayThresholdSeconds && !cat.isAway {
            cat.isAway = true
            cat.careMistakes += 1
            cat.state = .awayAdventure
            cat.awayReturnUnix = 0 // Returns within 10 min once player feeds/calls back
            cat.showBubble("留了张纸条：出门散步啦，投喂我就回来 📝", duration: 8.0)
            sideEffects.diaryEntries.append((cat.name, "\(cat.name) 在桌上留了张小纸条出门街区探险啦，只要放上猫粮很快就会带着明信片回家！", "📝"))
        }
    }

    static func bringCatHome(
        cat: inout CatModel,
        nowUnix: Double,
        seed: inout UInt64,
        sideEffects: inout UtilitySideEffects
    ) {
        cat.isAway = false
        cat.isSick = false
        cat.lowNeedsSeconds = 0
        cat.awayReturnUnix = 0
        cat.needs.hunger = max(cat.needs.hunger, 68.0)
        cat.needs.mood = max(cat.needs.mood, 72.0)
        cat.needs.energy = max(cat.needs.energy, 70.0)
        cat.needs.hygiene = max(cat.needs.hygiene, 68.0)
        cat.state = .sit
        cat.stateTimer = 0
        cat.stateDuration = 5.0

        let template = humorousPostcards[SimulationRNG.nextInt(0...(humorousPostcards.count - 1), seed: &seed)]
        let dateStr = formatDate(nowUnix)
        let postcard = PostcardItem(
            id: UUID().uuidString,
            catName: cat.name,
            title: template.title,
            body: template.body,
            dateString: dateStr
        )
        cat.showBubble("我探险回来啦！带回一张明信片 📮", duration: 5.5)
        sideEffects.postcards.append(postcard)
        sideEffects.achievements.append("postcard_home")
        sideEffects.diaryEntries.append((cat.name, "\(cat.name) 结束街区探险回家了，并寄回明信片《\(template.title)》：\(template.body)", "📮"))
        sideEffects.soundCues.append("meow_happy")
    }

    // MARK: - Multi-Cat Social Chemistry

    static func updateMultiCatChemistry(
        cats: inout [CatModel],
        placedFurniture: [PlacedFurniture],
        seed: inout UInt64,
        sideEffects: inout UtilitySideEffects
    ) {
        let activeIndices = cats.indices.filter {
            cats[$0].activeOnDesktop &&
            !cats[$0].isAway &&
            !cats[$0].isSick &&
            !cats[$0].isWorkMode &&
            cats[$0].y <= 24.0 &&
            cats[$0].state != .pickedUp &&
            cats[$0].state != .falling &&
            cats[$0].state != .chaseEvent &&
            cats[$0].state != .scaredHide
        }
        guard activeIndices.count >= 2 else { return }

        // Check nearby pairs
        for iPos in 0..<(activeIndices.count - 1) {
            for jPos in (iPos + 1)..<activeIndices.count {
                let i = activeIndices[iPos]
                let j = activeIndices[jPos]
                let dist = abs(cats[i].x - cats[j].x)
                guard dist < 115.0 else { continue }

                // 1. Box Sharing / Play
                if (cats[i].state == .playBox || cats[j].state == .playBox),
                   let box = placedFurniture.first(where: { $0.kindId == "cardboard_box" }) {
                    let other = cats[i].state == .playBox ? j : i
                    if cats[other].state != .playBox && SimulationRNG.nextUnit(&seed) < 0.35 {
                        cats[other].state = .playBox
                        cats[other].targetX = box.x + (cats[other].x >= box.x ? 16.0 : -16.0)
                        cats[other].targetFurnitureId = box.id
                        cats[other].stateTimer = 0
                        cats[other].stateDuration = 7.0
                        cats[i].needs.mood = min(100, cats[i].needs.mood + 6)
                        cats[j].needs.mood = min(100, cats[j].needs.mood + 6)
                        cats[other].showBubble("挤一挤一起钻纸箱 📦💕", duration: 3.5)
                        sideEffects.achievements.append("box_philosopher")
                        return
                    }
                }

                // 2. Stacked Nap
                if (cats[i].state == .sleep || cats[j].state == .sleep) && SimulationRNG.nextUnit(&seed) < 0.30 {
                    let awake = cats[i].state == .sleep ? j : i
                    let sleeper = cats[i].state == .sleep ? i : j
                    if cats[awake].state != .sleep && cats[awake].needs.energy < 80 {
                        cats[awake].state = .sleep
                        cats[awake].targetX = cats[sleeper].x + (cats[awake].x >= cats[sleeper].x ? 24.0 : -24.0)
                        cats[awake].stateTimer = 0
                        cats[awake].stateDuration = 14.0
                        cats[awake].needs.mood = min(100, cats[awake].needs.mood + 8)
                        cats[sleeper].needs.mood = min(100, cats[sleeper].needs.mood + 8)
                        cats[awake].showBubble("贴贴叠叠乐午睡 zZz 💕", duration: 3.5)
                        return
                    }
                }

                // 3. Mutual Grooming
                if cats[i].state.isResting && cats[j].state.isResting && SimulationRNG.nextUnit(&seed) < 0.30 {
                    cats[i].state = .wash
                    cats[i].stateTimer = 0
                    cats[i].stateDuration = 5.0
                    cats[j].state = .sit
                    cats[j].stateTimer = 0
                    cats[j].stateDuration = 5.0
                    cats[i].facingRight = cats[j].x >= cats[i].x
                    cats[j].facingRight = cats[i].x >= cats[j].x
                    cats[i].needs.mood = min(100, cats[i].needs.mood + 5)
                    cats[i].needs.hygiene = min(100, cats[i].needs.hygiene + 6)
                    cats[j].needs.mood = min(100, cats[j].needs.mood + 6)
                    cats[j].needs.hygiene = min(100, cats[j].needs.hygiene + 6)
                    cats[i].stats.bondXP = min(1000, cats[i].stats.bondXP + 3)
                    cats[j].stats.bondXP = min(1000, cats[j].stats.bondXP + 3)
                    cats[i].showBubble("互相舔毛毛 ✨", duration: 3.2)
                    cats[j].showBubble("好舒服呼噜噜 💕", duration: 3.2)
                    return
                }
            }
        }
    }

    // MARK: - Formatting Helper

    static func formatDate(_ unix: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: Date(timeIntervalSince1970: unix))
    }

    static func formatTime(_ unix: Double) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: Date(timeIntervalSince1970: unix))
    }
}

import Foundation
import CoreGraphics

// MARK: - Event Side Effects

struct EventSideEffects {
    var achievements: [String] = []
    var trophies: [String] = []
    var diaryEntries: [(catName: String, text: String, badge: String)] = []
    var soundCues: [String] = []
    var scaredCatIds: [String] = []
    var adoptedStray: (name: String, skinId: String)? = nil
}

// MARK: - 7 Dynamic Desktop Events Engine

enum EventEngine {
    private static let strayPool: [(name: String, skinId: String)] = [
        ("小花", "calico"),
        ("阿橘", "orange_tabby"),
        ("黑警长", "tuxedo"),
        ("雪球", "white_heart"),
        ("大狸", "lihua"),
        ("小蓝", "british_blue")
    ]

    // MARK: - Exact PRD Probability Formulas

    /// Stage 1 Courage Check:
    /// P_chase = clamp(0.55 + 0.008 * personality.courage + 0.004 * stats.courage + B_ally, 0.10, 0.98)
    static func computeMouseChaseProbability(cat: CatModel, allyBoost: Bool) -> Double {
        let bAlly = allyBoost ? 0.20 : 0.0
        let raw = 0.55 + 0.008 * cat.personality.courage + 0.004 * cat.stats.courage + bAlly
        return max(0.10, min(0.98, raw))
    }

    /// Stage 2 Catch Check:
    /// P_catch = clamp(0.35 + 0.0045 * stats.agility + 0.002 * needs.energy + B_player + B_toy, 0.15, 0.95)
    static func computeMouseCatchProbability(
        cat: CatModel,
        playerAssisted: Bool,
        placedFurniture: [PlacedFurniture]
    ) -> Double {
        let bPlayer = playerAssisted ? 0.18 : 0.0
        let hasToy = placedFurniture.contains { $0.kindId == "scratch_post" || $0.kindId == "cat_tree" }
        let bToy = hasToy ? 0.10 : 0.0
        let raw = 0.35 + 0.0045 * cat.stats.agility + 0.002 * cat.needs.energy + bPlayer + bToy
        return max(0.15, min(0.95, raw))
    }

    // MARK: - Trigger Event (On-Demand or Scheduled)

    static func triggerEvent(
        _ kind: DesktopEventKind,
        save: inout GameSaveData,
        screenBounds: CGRect,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) -> ActiveDesktopEvent {
        let minX = Double(screenBounds.minX) + 60.0
        let maxX = max(minX + 200.0, Double(screenBounds.maxX) - 60.0)
        let midX = (minX + maxX) * 0.5

        switch kind {
        case .mouseRaid:
            let fromLeft = SimulationRNG.nextUnit(&seed) < 0.5
            let startX = fromLeft ? minX : maxX
            let speed = SimulationRNG.nextRange(165.0...215.0, seed: &seed)
            let duration = SimulationRNG.nextRange(15.0...25.0, seed: &seed)
            var event = ActiveDesktopEvent(
                kind: .mouseRaid,
                x: startX,
                y: 0,
                vx: fromLeft ? speed : -speed,
                vy: 0,
                elapsed: 0,
                duration: duration,
                resolved: false,
                playerAssisted: false
            )
            evaluateMouseRaidStage1(event: &event, save: &save, seed: &seed, sideEffects: &sideEffects)
            sideEffects.soundCues.append("mouse_squeak")
            return event

        case .mothSpot:
            let startX = SimulationRNG.nextRange(minX...maxX, seed: &seed)
            let startY = SimulationRNG.nextRange(82.0...148.0, seed: &seed)
            let vx = (SimulationRNG.nextUnit(&seed) < 0.5 ? 1.0 : -1.0) * SimulationRNG.nextRange(55.0...95.0, seed: &seed)
            let event = ActiveDesktopEvent(
                kind: .mothSpot,
                x: startX,
                y: startY,
                vx: vx,
                vy: 24.0,
                elapsed: 0,
                duration: SimulationRNG.nextRange(18.0...24.0, seed: &seed),
                resolved: false
            )
            // Curious / active cats stalk the light spot
            for idx in save.cats.indices where isCatAvailableForEvent(save.cats[idx]) {
                if save.cats[idx].personality.curiosity >= -10 || save.cats[idx].personality.activity >= 0 {
                    save.cats[idx].state = .stalkEvent
                    save.cats[idx].targetX = startX
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 6.0
                    save.cats[idx].showBubble("那是什么发光的小虫子！✨", duration: 3.5)
                }
            }
            sideEffects.soundCues.append("chime_soft")
            return event

        case .mysteryBox:
            let dropX = SimulationRNG.nextRange((minX + 120.0)...max(minX + 160.0, maxX - 120.0), seed: &seed)
            let event = ActiveDesktopEvent(
                kind: .mysteryBox,
                x: dropX,
                y: 120.0, // Slides/drops onto Home Strip
                vx: 0,
                vy: -220.0,
                elapsed: 0,
                duration: 32.0,
                resolved: false
            )
            // Curious cats walk over to inspect the mystery parcel
            for idx in save.cats.indices where isCatAvailableForEvent(save.cats[idx]) {
                if save.cats[idx].personality.curiosity > 12 {
                    save.cats[idx].state = .trot
                    save.cats[idx].targetX = dropX
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 8.0
                    save.cats[idx].showBubble("有新快递盒！我要拆箱 📦", duration: 4.0)
                }
            }
            sideEffects.soundCues.append("box_drop")
            return event

        case .zoomiesWave:
            let duration = SimulationRNG.nextRange(10.0...14.0, seed: &seed)
            let event = ActiveDesktopEvent(
                kind: .zoomiesWave,
                x: midX,
                y: 0,
                vx: 0,
                vy: 0,
                elapsed: 0,
                duration: duration,
                resolved: false
            )
            var triggeredAny = false
            for idx in save.cats.indices where isCatAvailableForEvent(save.cats[idx]) {
                if save.cats[idx].needs.energy >= 20 || !triggeredAny {
                    triggeredAny = true
                    save.cats[idx].state = .zoomies
                    save.cats[idx].y = 0
                    save.cats[idx].targetX = save.cats[idx].x > midX ? minX : maxX
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = duration
                    save.cats[idx].stats.agility = min(100, save.cats[idx].stats.agility + 3.0)
                    save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 10.0)
                    save.cats[idx].needs.energy = max(0, save.cats[idx].needs.energy - 8.0)
                    save.cats[idx].showBubble("午夜跑酷潮爆发！咻——💨", duration: 4.5)
                    sideEffects.diaryEntries.append((save.cats[idx].name, "\(save.cats[idx].name) 突然开启午夜跑酷潮，在桌面高速冲刺了好几圈！", "💨"))
                }
            }
            if triggeredAny {
                sideEffects.achievements.append("zoomies_witness")
            }
            sideEffects.soundCues.append("zoomies")
            return event

        case .rainStorm:
            let duration = SimulationRNG.nextRange(25.0...35.0, seed: &seed)
            let event = ActiveDesktopEvent(
                kind: .rainStorm,
                x: midX,
                y: 160.0,
                vx: 0,
                vy: 0,
                elapsed: 0,
                duration: duration,
                resolved: false
            )
            let boxX = save.placedFurniture.first(where: { $0.kindId == "cardboard_box" })?.x
            for idx in save.cats.indices where isCatAvailableForEvent(save.cats[idx]) {
                if save.cats[idx].personality.courage < 0 {
                    save.cats[idx].state = .scaredHide
                    if let bx = boxX {
                        save.cats[idx].targetX = bx
                    }
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = min(duration, 24.0)
                    save.cats[idx].needs.mood = max(0, save.cats[idx].needs.mood - 6.0)
                    save.cats[idx].showBubble("外面打雷下雨了…求摸摸安抚 🌧️", duration: 5.5)
                    sideEffects.scaredCatIds.append(save.cats[idx].id)
                } else {
                    save.cats[idx].state = .loaf
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 12.0
                    save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 4.0)
                    save.cats[idx].showBubble("听窗外落雨真舒服 ☔️", duration: 4.5)
                }
            }
            sideEffects.soundCues.append("rain_thunder")
            return event

        case .strayVisitor:
            let existingNames = Set(save.cats.map(\.name))
            let pool = strayPool.filter { !existingNames.contains($0.name) }
            let chosen = pool.isEmpty
                ? strayPool[SimulationRNG.nextInt(0...(strayPool.count - 1), seed: &seed)]
                : pool[SimulationRNG.nextInt(0...(pool.count - 1), seed: &seed)]
            let key = "\(chosen.skinId)_\(chosen.name)"
            let currentAffection = save.strayAffection[key, default: 0.0]
            let fromLeft = SimulationRNG.nextUnit(&seed) < 0.5
            let visitX = fromLeft ? min(midX - 80, minX + 180) : max(midX + 80, maxX - 180)
            let event = ActiveDesktopEvent(
                kind: .strayVisitor,
                x: visitX,
                y: 0,
                vx: 0,
                vy: 0,
                elapsed: 0,
                duration: 45.0,
                resolved: false,
                straySkinId: chosen.skinId,
                strayName: chosen.name,
                strayBond: currentAffection
            )
            sideEffects.diaryEntries.append((chosen.name, "流浪猫「\(chosen.name)」悄悄来到桌面边缘探望，点击投喂可提升好感度！", "💌"))
            sideEffects.soundCues.append("meow_soft")
            return event

        case .focusGift:
            let giftX: Double
            let giverName: String
            if let activeCat = save.cats.first(where: { $0.activeOnDesktop && !$0.isAway }) {
                giftX = max(minX, min(maxX, activeCat.x + (activeCat.facingRight ? 36.0 : -36.0)))
                giverName = activeCat.name
            } else {
                giftX = midX
                giverName = "桌面猫咪"
            }
            var event = ActiveDesktopEvent(
                kind: .focusGift,
                x: giftX,
                y: 0,
                vx: 0,
                vy: 0,
                elapsed: 0,
                duration: 28.0,
                resolved: false
            )
            if let idx = save.cats.firstIndex(where: { $0.activeOnDesktop && !$0.isAway }) {
                event.assignedCatId = save.cats[idx].id
                save.cats[idx].showBubble("给你叼来闪亮四叶草和瓶盖！🍀", duration: 5.0)
            }
            sideEffects.diaryEntries.append((giverName, "\(giverName) 感谢你的专注陪伴，叼来了一份闪闪发光的桌面小礼物！", "🍀"))
            sideEffects.soundCues.append("gift_chime")
            return event
        }
    }

    // MARK: - Stage 1 Mouse Raid Courage Evaluation

    private static func evaluateMouseRaidStage1(
        event: inout ActiveDesktopEvent,
        save: inout GameSaveData,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) {
        // Sort brave cats first so a brave chaser provides B_ally = 0.20 to timid companions!
        let eligibleIndices = save.cats.indices
            .filter { isCatAvailableForEvent(save.cats[$0]) }
            .sorted { save.cats[$0].personality.courage > save.cats[$1].personality.courage }

        var braveAllyChasing = false
        let boxX = save.placedFurniture.first(where: { $0.kindId == "cardboard_box" })?.x

        for idx in eligibleIndices {
            let pChase = computeMouseChaseProbability(cat: save.cats[idx], allyBoost: braveAllyChasing)
            let roll = SimulationRNG.nextUnit(&seed)
            if roll <= pChase {
                let benefitedFromAlly = braveAllyChasing
                if save.cats[idx].personality.courage >= 10 || !braveAllyChasing {
                    braveAllyChasing = true
                }
                save.cats[idx].state = .chaseEvent
                save.cats[idx].y = 0
                save.cats[idx].targetX = event.x
                save.cats[idx].stateTimer = 0
                save.cats[idx].stateDuration = event.duration
                save.cats[idx].totalMouseChases += 1
                if event.assignedCatId == nil {
                    event.assignedCatId = save.cats[idx].id
                }
                if benefitedFromAlly {
                    event.allyBoostActive = true
                    save.cats[idx].showBubble("有伙伴撑腰，我也冲！🛡️", duration: 4.0)
                    sideEffects.achievements.append("brave_shield")
                } else {
                    save.cats[idx].showBubble("站住！桌面老鼠别跑 🐭⚡", duration: 4.0)
                }
            } else {
                // Stage 3 Timid Hide
                save.cats[idx].state = .scaredHide
                save.cats[idx].y = 0
                if let bx = boxX {
                    save.cats[idx].targetX = bx
                }
                save.cats[idx].stateTimer = 0
                save.cats[idx].stateDuration = min(event.duration + 6.0, 26.0)
                save.cats[idx].needs.mood = max(0, save.cats[idx].needs.mood - 8.0)
                save.cats[idx].showBubble("哇！是老鼠！先躲起来…🙀", duration: 4.5)
                sideEffects.scaredCatIds.append(save.cats[idx].id)
            }
        }
    }

    // MARK: - Per-Tick Event Update

    static func update(
        event: inout ActiveDesktopEvent,
        dt: Double,
        save: inout GameSaveData,
        screenBounds: CGRect,
        cursorPos: CGPoint,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) {
        event.elapsed += dt
        let minX = Double(screenBounds.minX) + 42.0
        let maxX = max(minX + 160.0, Double(screenBounds.maxX) - 42.0)

        switch event.kind {
        case .mouseRaid:
            updateMouseRaid(
                event: &event,
                dt: dt,
                save: &save,
                minX: minX,
                maxX: maxX,
                screenBounds: screenBounds,
                cursorPos: cursorPos,
                seed: &seed,
                sideEffects: &sideEffects
            )

        case .mothSpot:
            event.x += event.vx * dt
            if event.x < minX { event.x = minX; event.vx = abs(event.vx) }
            if event.x > maxX { event.x = maxX; event.vx = -abs(event.vx) }
            event.y = 108.0 + sin(event.elapsed * 3.1) * 32.0

            // Cats stalking the moth occasionally leap/swat it
            for idx in save.cats.indices where save.cats[idx].state == .stalkEvent {
                save.cats[idx].targetX = event.x
                if abs(save.cats[idx].x - event.x) < 55.0 && event.elapsed > 3.5 && !event.resolved {
                    if SimulationRNG.nextUnit(&seed) < min(0.85, 0.25 * dt) {
                        resolveMothSwat(event: &event, catIndex: idx, save: &save, sideEffects: &sideEffects)
                        break
                    }
                }
            }

        case .mysteryBox:
            if event.y > 0 {
                event.vy -= 540.0 * dt
                event.y = max(0, event.y + event.vy * dt)
                if event.y == 0 { event.vy = 0 }
            }
            // Curious cat walks right up to the box and opens it automatically
            if !event.resolved && event.y <= 1.0 {
                for idx in save.cats.indices where isCatAvailableForEvent(save.cats[idx]) || save.cats[idx].state == .trot {
                    if abs(save.cats[idx].x - event.x) < 42.0 && (save.cats[idx].personality.curiosity > 10 || event.elapsed > 14.0) {
                        openMysteryBox(event: &event, openerIndex: idx, save: &save, seed: &seed, sideEffects: &sideEffects)
                        break
                    }
                }
            }

        case .zoomiesWave:
            // Keep zooming cats bouncing swiftly across screen
            for idx in save.cats.indices where save.cats[idx].state == .zoomies {
                if abs(save.cats[idx].x - save.cats[idx].targetX) < 35.0 {
                    save.cats[idx].targetX = (save.cats[idx].x > (minX + maxX) * 0.5) ? minX : maxX
                }
            }

        case .rainStorm:
            // Pure ambient / comfort window; expires naturally at duration
            break

        case .strayVisitor:
            // Gentle idle sway near Home Strip
            break

        case .focusGift:
            // Auto-collect near expiry so players never miss their earned focus gift
            if !event.resolved && event.elapsed >= event.duration - 0.5 {
                collectFocusGift(event: &event, save: &save, seed: &seed, sideEffects: &sideEffects)
            }
        }
    }

    private static func updateMouseRaid(
        event: inout ActiveDesktopEvent,
        dt: Double,
        save: inout GameSaveData,
        minX: Double,
        maxX: Double,
        screenBounds: CGRect,
        cursorPos: CGPoint,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) {
        guard !event.resolved else { return }

        // Scurrying mouse motion
        event.x += event.vx * dt
        if event.x <= minX {
            event.x = minX
            event.vx = abs(event.vx)
        } else if event.x >= maxX {
            event.x = maxX
            event.vx = -abs(event.vx)
        }

        // Player assist: moving cursor near the mouse deflects it (+0.18 catch bonus)
        let floorY = Double(screenBounds.minY)
        let cursorDist = hypot(Double(cursorPos.x) - event.x, Double(cursorPos.y) - floorY)
        if cursorDist < 115.0 || (abs(Double(cursorPos.x) - event.x) < 75.0 && abs(Double(cursorPos.y) - floorY) < 160.0) {
            if !event.playerAssisted {
                event.playerAssisted = true
                // Slight deflection reversal toward pursuing cat
                event.vx = -event.vx * 0.85
            }
        }

        // Update pursuing cats' target and check for Stage 2 catch resolution
        let chasers = save.cats.indices.filter { save.cats[$0].state == .chaseEvent }
        for idx in chasers {
            save.cats[idx].targetX = event.x
        }

        // Resolve when a chasing cat closes in (after brief exciting chase) or near timeout
        let closestChaser = chasers.min { abs(save.cats[$0].x - event.x) < abs(save.cats[$1].x - event.x) }
        if let idx = closestChaser {
            let dist = abs(save.cats[idx].x - event.x)
            if (dist < 46.0 && event.elapsed >= 2.2) || event.elapsed >= event.duration - 0.5 {
                resolveMouseRaidOutcome(event: &event, chaserIndex: idx, save: &save, seed: &seed, sideEffects: &sideEffects)
            }
        } else if event.elapsed >= event.duration - 0.5 {
            // All cats hid; mouse escapes safely
            event.resolved = true
        }
    }

    private static func resolveMouseRaidOutcome(
        event: inout ActiveDesktopEvent,
        chaserIndex idx: Int,
        save: inout GameSaveData,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) {
        event.resolved = true
        let pCatch = computeMouseCatchProbability(
            cat: save.cats[idx],
            playerAssisted: event.playerAssisted,
            placedFurniture: save.placedFurniture
        )
        let caught = SimulationRNG.nextUnit(&seed) <= pCatch

        // Stop other chasing cats smoothly
        for other in save.cats.indices where other != idx && save.cats[other].state == .chaseEvent {
            save.cats[other].state = .sit
            save.cats[other].stateTimer = 0
            save.cats[other].stateDuration = 3.0
        }

        if caught {
            // Stage 3: Catch Outcome
            let fishReward = SimulationRNG.nextInt(35...60, seed: &seed)
            save.fishCoins += fishReward
            save.cats[idx].stats.agility = min(100, save.cats[idx].stats.agility + 3.0)
            save.cats[idx].stats.courage = min(100, save.cats[idx].stats.courage + 2.0)
            save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 10.0)
            save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 18.0)
            save.cats[idx].needs.energy = max(0, save.cats[idx].needs.energy - 12.0)
            save.cats[idx].personality.shift(courage: 1.5, activity: 0.6)
            save.cats[idx].totalMiceCaught += 1
            save.cats[idx].state = .celebrateCatch
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 5.0
            save.cats[idx].showBubble("抓到啦！战利品 +🐟\(fishReward) 🏆", duration: 5.0)

            sideEffects.trophies.append("mouse_trophy")
            sideEffects.achievements.append("first_mouse")
            let totalCaught = save.cats.reduce(0) { $0 + $1.totalMiceCaught }
            if totalCaught >= 10 {
                sideEffects.achievements.append("mouse_hunter_10")
            }
            let assistNote = event.playerAssisted ? "（在你的光标神助攻下）" : ""
            sideEffects.diaryEntries.append((
                save.cats[idx].name,
                "\(save.cats[idx].name) \(assistNote)成功捕获桌面突袭老鼠！赢得 \(fishReward) 枚小鱼干并收获捕鼠奖杯。",
                "🐭"
            ))
            sideEffects.soundCues.append("catch_fanfare")
        } else {
            // Stage 3: Miss Outcome
            save.fishCoins += 10
            save.cats[idx].stats.agility = min(100, save.cats[idx].stats.agility + 1.0)
            save.cats[idx].needs.mood = max(0, save.cats[idx].needs.mood - 5.0)
            save.cats[idx].needs.energy = max(0, save.cats[idx].needs.energy - 10.0)
            save.cats[idx].totalMiceMissed += 1
            save.cats[idx].state = .embarrassedMiss
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 4.5
            save.cats[idx].showBubble("咳…其实我只是在舔爪子 😅", duration: 4.5)

            sideEffects.achievements.append("mouse_miss")
            sideEffects.diaryEntries.append((
                save.cats[idx].name,
                "\(save.cats[idx].name) 全速扑鼠扑空了，淡定地原地舔爪装作无事发生（安慰奖 +10 小鱼干）。",
                "😅"
            ))
            sideEffects.soundCues.append("miss_whoosh")
        }
    }

    // MARK: - Player Click Handling on Active Events

    static func handleClick(
        event: inout ActiveDesktopEvent,
        at point: CGPoint,
        floorY: Double,
        save: inout GameSaveData,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) -> Bool {
        guard !event.resolved else { return false }
        let eventScreenY = floorY + event.y
        let hitDist = hypot(Double(point.x) - event.x, Double(point.y) - eventScreenY)
        let horizontalHit = abs(Double(point.x) - event.x) < 88.0 && abs(Double(point.y) - eventScreenY) < 110.0
        guard hitDist < 95.0 || horizontalHit else { return false }

        switch event.kind {
        case .mysteryBox:
            let catIdx = save.cats.firstIndex(where: { $0.id == save.selectedCatId }) ?? save.cats.indices.first
            openMysteryBox(event: &event, openerIndex: catIdx, save: &save, seed: &seed, sideEffects: &sideEffects)
            return true

        case .strayVisitor:
            interactWithStray(event: &event, save: &save, sideEffects: &sideEffects)
            return true

        case .focusGift:
            collectFocusGift(event: &event, save: &save, seed: &seed, sideEffects: &sideEffects)
            return true

        case .mothSpot:
            let catIdx = save.cats.indices.first(where: { save.cats[$0].state == .stalkEvent })
                ?? save.cats.firstIndex(where: { $0.id == save.selectedCatId })
                ?? save.cats.indices.first
            if let idx = catIdx {
                resolveMothSwat(event: &event, catIndex: idx, save: &save, sideEffects: &sideEffects)
            } else {
                event.resolved = true
                save.fishCoins += 15
            }
            return true

        case .mouseRaid:
            event.playerAssisted = true
            event.vx = -event.vx
            sideEffects.soundCues.append("mouse_squeak")
            return true

        case .zoomiesWave, .rainStorm:
            return false
        }
    }

    // MARK: - Individual Event Resolutions

    private static func resolveMothSwat(
        event: inout ActiveDesktopEvent,
        catIndex idx: Int,
        save: inout GameSaveData,
        sideEffects: inout EventSideEffects
    ) {
        event.resolved = true
        save.fishCoins += 18
        save.cats[idx].state = .swat
        save.cats[idx].stateTimer = 0
        save.cats[idx].stateDuration = 2.5
        save.cats[idx].stats.agility = min(100, save.cats[idx].stats.agility + 2.5)
        save.cats[idx].stats.curiosity = min(100, save.cats[idx].stats.curiosity + 1.5)
        save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 12.0)
        save.cats[idx].showBubble("啪！拍到神秘光斑啦 ✨", duration: 3.5)
        sideEffects.diaryEntries.append((save.cats[idx].name, "\(save.cats[idx].name) 灵巧跃起拍中了空中神秘光斑，敏捷与心情大增！", "✨"))
        sideEffects.soundCues.append("swat")
    }

    private static func openMysteryBox(
        event: inout ActiveDesktopEvent,
        openerIndex: Int?,
        save: inout GameSaveData,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) {
        event.resolved = true
        let roll = SimulationRNG.nextUnit(&seed)
        let lootText: String
        if roll < 0.35 {
            save.foodInventory["cat_strip", default: 0] += 1
            save.fishCoins += 20
            lootText = "鲜肉猫条 ×1 + 20 小鱼干"
        } else if roll < 0.72 {
            let bonus = SimulationRNG.nextInt(30...55, seed: &seed)
            save.fishCoins += bonus
            lootText = "\(bonus) 枚小鱼干"
        } else {
            save.miracleHairballs += 1
            save.fishCoins += 15
            lootText = "奇迹毛球 ×1 + 15 小鱼干"
        }

        let catName: String
        if let idx = openerIndex, save.cats.indices.contains(idx) {
            save.cats[idx].stats.curiosity = min(100, save.cats[idx].stats.curiosity + 2.0)
            save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 12.0)
            save.cats[idx].personality.shift(curiosity: 1.0)
            save.cats[idx].state = .playBox
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 4.5
            save.cats[idx].showBubble("拆出宝藏：\(lootText) 🎁", duration: 4.5)
            catName = save.cats[idx].name
        } else {
            catName = "猫窝"
        }

        sideEffects.achievements.append("mystery_open")
        sideEffects.diaryEntries.append((catName, "拆开空降神秘快递盒，惊喜获得：\(lootText)！", "🎁"))
        sideEffects.soundCues.append("box_open")
    }

    private static func interactWithStray(
        event: inout ActiveDesktopEvent,
        save: inout GameSaveData,
        sideEffects: inout EventSideEffects
    ) {
        let key = "\(event.straySkinId)_\(event.strayName)"
        var gain = 35.0
        if save.foodInventory["cat_strip", default: 0] > 0 {
            save.foodInventory["cat_strip", default: 0] -= 1
            gain = 50.0
        }
        let nextBond = min(100.0, save.strayAffection[key, default: event.strayBond] + gain)
        save.strayAffection[key] = nextBond
        event.strayBond = nextBond
        sideEffects.soundCues.append("meow_happy")

        if nextBond >= 100.0 {
            event.resolved = true
            if save.cats.count < 5 {
                sideEffects.adoptedStray = (event.strayName, event.straySkinId)
                sideEffects.achievements.append("stray_adopt")
                sideEffects.diaryEntries.append((
                    event.strayName,
                    "流浪猫「\(event.strayName)」好感度达到 100%，正式被收编加入你的桌面大家庭！",
                    "💌"
                ))
            } else {
                save.fishCoins += 60
                save.miracleHairballs += 1
                sideEffects.diaryEntries.append((
                    event.strayName,
                    "流浪猫「\(event.strayName)」满心欢喜地留下 60 小鱼干与 1 个奇迹毛球作为谢礼！",
                    "💌"
                ))
            }
        }
    }

    private static func collectFocusGift(
        event: inout ActiveDesktopEvent,
        save: inout GameSaveData,
        seed: inout UInt64,
        sideEffects: inout EventSideEffects
    ) {
        event.resolved = true
        let fishBonus = SimulationRNG.nextInt(45...75, seed: &seed)
        save.fishCoins += fishBonus
        save.miracleHairballs += 1
        let catName: String
        if let cid = event.assignedCatId, let idx = save.cats.firstIndex(where: { $0.id == cid }) {
            save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 15.0)
            save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 12.0)
            save.cats[idx].showBubble("收到礼物开心吗？+🐟\(fishBonus) 🍀", duration: 4.0)
            catName = save.cats[idx].name
        } else {
            catName = "桌面猫咪"
        }
        sideEffects.trophies.append("focus_clover")
        sideEffects.diaryEntries.append((catName, "收下\(catName)叼来的幸运四叶草与亮晶晶瓶盖：+\(fishBonus) 小鱼干、+1 奇迹毛球！", "🍀"))
        sideEffects.soundCues.append("gift_chime")
    }

    private static func isCatAvailableForEvent(_ cat: CatModel) -> Bool {
        cat.activeOnDesktop &&
        !cat.isAway &&
        !cat.isSick &&
        !cat.isWorkMode &&
        cat.state != .pickedUp &&
        cat.state != .falling
    }
}

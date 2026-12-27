import Foundation
import CoreGraphics

// MARK: - Custom Skin Import Error

enum CustomSkinImportError: LocalizedError {
    case validationFailed(String)

    var errorDescription: String? {
        switch self {
        case .validationFailed(let message):
            return message
        }
    }
}

// MARK: - Master GameEngine for OysterCat 2.0

final class GameEngine {
    // MARK: - Published / Observable State
    var save: GameSaveData
    var activeEvent: ActiveDesktopEvent?
    var thrownTreats: [ThrownTreat] = []
    var pomodoroRemaining: Double = 1500.0
    var pomodoroActive: Bool = false
    var pomodoroDuration: Double = 1500.0
    var rngSeed: UInt64

    // MARK: - Event Callbacks
    var onSoundCue: ((String) -> Void)?
    var onAchievementUnlocked: ((AchievementDef) -> Void)?
    var onStateChanged: (() -> Void)?

    // MARK: - Internal Runtime State
    private let headless: Bool
    private var lastStepUnix: Double
    private var nextEventTimer: Double = 900.0
    private var socialCheckTimer: Double = 8.0
    private var achievementCheckTimer: Double = 0.0
    private var autoSaveTimer: Double = 0.0
    private var scaredTimestamps: [String: Double] = [:]
    private var pendingBowlEatCatIds: Set<String> = []
    private var keystrokesSinceGift: Int = 0

    // MARK: - Initialization

    init(headless: Bool = false) {
        self.headless = headless
        let now = Date().timeIntervalSince1970
        self.lastStepUnix = now
        self.rngSeed = headless ? 0x057E_CA72_0260_5191 : (UInt64(now * 1000.0) ^ 0xA5A5_5A5A_1357_9BDF)
        self.save = GameSaveData()

        if !headless {
            loadFromDisk()
        }

        if save.cats.isEmpty {
            setupStarterSave(nowUnix: now)
        }

        scheduleNextEventTimer()
    }

    private func setupStarterSave(nowUnix: Double) {
        save = GameSaveData()
        save.lastSavedUnix = nowUnix

        let starterCat = CatModel(
            id: "cat_starter",
            name: "煤球",
            skinId: "black_cat",
            needs: CatNeeds(hunger: 88, mood: 88, energy: 92, hygiene: 92),
            stats: CatGrowthStats(agility: 18, courage: 18, curiosity: 20, bondXP: 25),
            personality: FelineFivePersonality(courage: 12, social: 18, activity: 8, curiosity: 16, appetite: 10),
            adoptedUnix: nowUnix,
            accessories: ["bell_collar"],
            x: 420,
            y: 0,
            facingRight: true,
            state: .sit,
            stateTimer: 0,
            stateDuration: 5.0,
            targetX: 420,
            targetY: 0,
            bubbleText: "喵~ 初次见面，我是煤球！🐾",
            bubbleTimer: 5.0
        )

        save.cats = [starterCat]
        save.selectedCatId = starterCat.id
        save.placedFurniture = [
            PlacedFurniture(id: "furn_food_bowl", kindId: "food_bowl", x: 200, fillLevel: 100, cleanLevel: 100),
            PlacedFurniture(id: "furn_cozy_bed", kindId: "cozy_bed", x: 380, fillLevel: 100, cleanLevel: 100),
            PlacedFurniture(id: "furn_cardboard_box", kindId: "cardboard_box", x: 560, fillLevel: 100, cleanLevel: 100),
            PlacedFurniture(id: "furn_litter_box", kindId: "litter_box", x: 740, fillLevel: 100, cleanLevel: 100)
        ]

        unlockAchievement("first_adopt")
        appendDiary(catName: starterCat.name, text: "领养了第一只桌面玄猫「煤球」，温馨桌面猫窝正式开张！", badge: "🐾", nowUnix: nowUnix)
    }

    // MARK: - Core Simulation Tick

    func step(
        dt: Double,
        nowUnix: Double,
        screenBounds: CGRect,
        cursorPos: CGPoint,
        frontmostWindowTop: CGRect?
    ) {
        guard dt > 0 else { return }

        // Sub-step large dt values (e.g. 60s in simulateHours) so 4.5s bowl eating,
        // 60s repeat cooldowns, and 15-25s desktop events remain faithful to real-time play.
        let maxSubStep = 5.0
        var remaining = dt
        var currentNow = nowUnix - dt

        while remaining > 0.0001 {
            let subDt = min(remaining, maxSubStep)
            currentNow += subDt
            stepSingle(
                dt: subDt,
                nowUnix: currentNow,
                screenBounds: screenBounds,
                cursorPos: cursorPos,
                frontmostWindowTop: frontmostWindowTop
            )
            remaining -= subDt
        }

        lastStepUnix = nowUnix
        onStateChanged?()
    }

    private func stepSingle(
        dt: Double,
        nowUnix: Double,
        screenBounds: CGRect,
        cursorPos: CGPoint,
        frontmostWindowTop: CGRect?
    ) {
        let minX = Double(screenBounds.minX) + 46.0
        let maxX = max(minX + 160.0, Double(screenBounds.maxX) - 46.0)

        // 1. Update patrolling robot vacuum furniture
        for idx in save.placedFurniture.indices where save.placedFurniture[idx].kindId == "robot_vacuum" {
            let speed = 52.0
            save.placedFurniture[idx].x += save.placedFurniture[idx].vacuumDir * speed * dt
            if save.placedFurniture[idx].x <= minX + 24.0 {
                save.placedFurniture[idx].x = minX + 24.0
                save.placedFurniture[idx].vacuumDir = 1.0
            } else if save.placedFurniture[idx].x >= maxX - 24.0 {
                save.placedFurniture[idx].x = maxX - 24.0
                save.placedFurniture[idx].vacuumDir = -1.0
            }
        }

        // 2. Update thrown treats physics & feeding
        updateThrownTreats(dt: dt, minX: minX, maxX: maxX)

        // 3. Update Pomodoro focus timer
        if pomodoroActive {
            pomodoroRemaining -= dt
            if pomodoroRemaining <= 0 {
                pomodoroActive = false
                pomodoroRemaining = pomodoroDuration
                save.totalFocusSessions += 1
                save.fishCoins += 60
                save.miracleHairballs += 1
                unlockAchievement("pomodoro_1")
                if save.totalFocusSessions >= 10 {
                    unlockAchievement("pomodoro_10")
                }
                appendDiary(catName: selectedCat?.name ?? "猫窝", text: "完成 1 轮番茄专注！获得 60 小鱼干与 1 个奇迹毛球，猫咪叼来惊喜礼物！", badge: "🍅", nowUnix: nowUnix)
                emitSound("pomodoro_done")
                triggerRandomOrSpecificEvent(.focusGift, screenBounds: screenBounds)
            }
        }

        // 4. Update active desktop event or schedule next random event
        if var event = activeEvent {
            var eventEffects = EventSideEffects()
            EventEngine.update(
                event: &event,
                dt: dt,
                save: &save,
                screenBounds: screenBounds,
                cursorPos: cursorPos,
                seed: &rngSeed,
                sideEffects: &eventEffects
            )
            applyEventSideEffects(eventEffects, nowUnix: nowUnix)

            if event.resolved || event.elapsed >= event.duration {
                finishActiveEvent(event)
                activeEvent = nil
                scheduleNextEventTimer()
            } else {
                activeEvent = event
            }
        } else if save.settings.eventFrequency != .paused {
            nextEventTimer -= dt
            if nextEventTimer <= 0 {
                triggerRandomOrSpecificEvent(nil, screenBounds: screenBounds)
                scheduleNextEventTimer()
            }
        }

        // 5. Update every cat: needs, health, physics, window perching, and Utility AI decisions
        var utilityEffects = UtilitySideEffects()

        for idx in save.cats.indices {
            // Decrement bubble timer
            if save.cats[idx].bubbleTimer > 0 {
                save.cats[idx].bubbleTimer = max(0, save.cats[idx].bubbleTimer - dt)
                if save.cats[idx].bubbleTimer == 0 {
                    save.cats[idx].bubbleText = ""
                }
            }

            // Needs, furniture automation, gentle care mistake & non-permadeath loop
            var catCopy = save.cats[idx]
            UtilityAI.updateNeedsAndHealth(
                cat: &catCopy,
                dt: dt,
                nowUnix: nowUnix,
                placedFurniture: &save.placedFurniture,
                seed: &rngSeed,
                sideEffects: &utilityEffects
            )
            save.cats[idx] = catCopy

            guard save.cats[idx].activeOnDesktop, !save.cats[idx].isAway else { continue }

            // Window perch validity check: smoothly drop if window disappears or setting disabled
            if save.cats[idx].state == .perchWindow {
                if !save.settings.allowWindowPerch || frontmostWindowTop == nil {
                    save.cats[idx].state = .falling
                    save.cats[idx].vy = 0
                    save.cats[idx].targetY = 0
                    save.cats[idx].perchWindowTitle = nil
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 3.0
                } else if let win = frontmostWindowTop {
                    let relativeH = Double(win.minY - screenBounds.minY)
                    let maxPerchH = max(80.0, Double(screenBounds.height) - 90.0)
                    save.cats[idx].targetY = max(48.0, min(maxPerchH, relativeH))
                    let wMinX = max(minX, Double(win.minX) + 40.0)
                    let wMaxX = min(maxX, Double(win.maxX) - 40.0)
                    if wMaxX > wMinX {
                        save.cats[idx].x = max(wMinX, min(wMaxX, save.cats[idx].x))
                        save.cats[idx].targetX = max(wMinX, min(wMaxX, save.cats[idx].targetX))
                    }
                }
            }

            // Movement & vertical physics
            var locoCat = save.cats[idx]
            updateCatLocomotion(cat: &locoCat, dt: dt, minX: minX, maxX: maxX)
            save.cats[idx] = locoCat

            // Transition to visible eating at bowl upon arrival
            let catId = save.cats[idx].id
            if pendingBowlEatCatIds.contains(catId),
               abs(save.cats[idx].x - save.cats[idx].targetX) <= 22.0 {
                pendingBowlEatCatIds.remove(catId)
                save.cats[idx].state = .eatAtBowl
                save.cats[idx].vx = 0
                save.cats[idx].stateTimer = 0
                save.cats[idx].stateDuration = 4.5
                save.cats[idx].actionCooldowns[CatBehaviorState.eatAtBowl.rawValue] = nowUnix + UtilityAI.repeatCooldownSeconds
            }

            // State timer & Utility AI decision selection
            if shouldRunUtilityAI(for: save.cats[idx]) {
                save.cats[idx].stateTimer += dt
                if save.cats[idx].stateTimer >= save.cats[idx].stateDuration {
                    let decision = UtilityAI.chooseNextDecision(
                        cat: save.cats[idx],
                        placedFurniture: save.placedFurniture,
                        settings: save.settings,
                        nowUnix: nowUnix,
                        screenBounds: screenBounds,
                        cursorPos: cursorPos,
                        frontmostWindowTop: frontmostWindowTop,
                        seed: &rngSeed
                    )
                    applyDecision(decision, toCatAt: idx, nowUnix: nowUnix)
                }
            }
        }

        // 6. Multi-cat social chemistry
        socialCheckTimer -= dt
        if socialCheckTimer <= 0 {
            socialCheckTimer = 9.0
            let furnitureSnapshot = save.placedFurniture
            UtilityAI.updateMultiCatChemistry(
                cats: &save.cats,
                placedFurniture: furnitureSnapshot,
                seed: &rngSeed,
                sideEffects: &utilityEffects
            )
        }

        applyUtilitySideEffects(utilityEffects, nowUnix: nowUnix)

        // 7. Periodic stat/currency/night-owl achievement checks
        achievementCheckTimer += dt
        if achievementCheckTimer >= 30.0 {
            achievementCheckTimer = 0
            checkPassiveAchievements(nowUnix: nowUnix)
        }

        // 8. Periodic auto-save (non-headless only)
        if !headless {
            autoSaveTimer += dt
            if autoSaveTimer >= 45.0 {
                autoSaveTimer = 0
                saveToDisk()
            }
        }
    }

    private func shouldRunUtilityAI(for cat: CatModel) -> Bool {
        switch cat.state {
        case .pickedUp, .falling, .typingDesk, .chaseEvent, .scaredHide, .awayAdventure, .sick:
            return false
        default:
            return !cat.isWorkMode
        }
    }

    private func applyDecision(_ decision: UtilityDecision, toCatAt idx: Int, nowUnix: Double) {
        let catId = save.cats[idx].id
        pendingBowlEatCatIds.remove(catId)

        // Prune stale cooldown entries occasionally
        if save.cats[idx].actionCooldowns.count > 16 {
            save.cats[idx].actionCooldowns = save.cats[idx].actionCooldowns.filter { $0.value > nowUnix }
        }

        save.cats[idx].targetX = decision.targetX
        save.cats[idx].targetY = decision.targetY
        save.cats[idx].targetFurnitureId = decision.targetFurnitureId
        save.cats[idx].perchWindowTitle = decision.perchWindowTitle
        save.cats[idx].stateTimer = 0

        // If eating at bowl and currently away from the bowl, walk/sprint there first!
        if decision.state == .eatAtBowl && abs(save.cats[idx].x - decision.targetX) > 28.0 {
            pendingBowlEatCatIds.insert(catId)
            save.cats[idx].state = save.cats[idx].personality.appetite > 18 ? .run : .trot
            save.cats[idx].stateDuration = 12.0
        } else {
            save.cats[idx].state = decision.state
            save.cats[idx].stateDuration = decision.duration
            save.cats[idx].actionCooldowns[decision.state.rawValue] = nowUnix + UtilityAI.repeatCooldownSeconds
        }

        if let b = decision.bubble {
            save.cats[idx].showBubble(b, duration: 3.5)
        }
        if let ach = decision.unlockedAchievementId {
            unlockAchievement(ach)
        }
    }

    private func updateCatLocomotion(cat: inout CatModel, dt: Double, minX: Double, maxX: Double) {
        // Picked up by user
        if cat.state == .pickedUp {
            cat.vx = 0
            cat.vy = 0
            return
        }

        // Realistic gravity fall & safe 4-paw landing
        if cat.state == .falling {
            cat.vy -= 1150.0 * dt
            cat.y = max(0, cat.y + cat.vy * dt)
            if cat.y <= 0.0 {
                cat.y = 0
                cat.vy = 0
                cat.state = .sit
                cat.stateTimer = 0
                cat.stateDuration = 2.6
                cat.showBubble("稳稳四爪落地 ✨", duration: 2.2)
                emitSound("land_soft")
            }
            return
        }

        // Riding the patrolling robot vacuum
        if cat.state == .rideVacuum,
           let vac = save.placedFurniture.first(where: { $0.id == cat.targetFurnitureId || $0.kindId == "robot_vacuum" }) {
            let prevX = cat.x
            cat.x = vac.x
            cat.y = Catalog.furnitureDef("robot_vacuum")?.perchHeight ?? 20.0
            cat.facingRight = vac.vacuumDir >= 0
            cat.vx = (cat.x - prevX) / max(0.001, dt)
            return
        }

        // Work mode pinned at typing desk if placed
        if cat.isWorkMode || cat.state == .typingDesk {
            if let desk = save.placedFurniture.first(where: { $0.kindId == "typing_desk" }) {
                let dx = desk.x - cat.x
                if abs(dx) > 6.0 {
                    let stepX = min(abs(dx), 140.0 * dt) * (dx >= 0 ? 1.0 : -1.0)
                    cat.x += stepX
                    cat.facingRight = dx >= 0
                } else {
                    cat.x = desk.x
                    cat.y = Catalog.furnitureDef("typing_desk")?.perchHeight ?? 22.0
                }
            }
            cat.vx = 0
            return
        }

        // Horizontal speed per behavior state
        let moveSpeed: Double
        switch cat.state {
        case .walk, .stalkEvent: moveSpeed = 72.0
        case .trot:              moveSpeed = 132.0
        case .run:               moveSpeed = cat.personality.appetite > 18 ? 245.0 : 210.0
        case .chaseEvent:        moveSpeed = 240.0 + cat.stats.agility * 0.8
        case .zoomies:           moveSpeed = 350.0 + cat.stats.agility * 0.7
        case .scaredHide:        moveSpeed = 185.0
        case .climbTree, .playBox, .scratchPost, .watchFish, .baskSun, .useLitter, .eatAtBowl, .sleep, .perchWindow:
            moveSpeed = 115.0
        default:
            moveSpeed = 0.0
        }

        let dx = cat.targetX - cat.x
        if moveSpeed > 0 && abs(dx) > 3.0 {
            let dir = dx >= 0 ? 1.0 : -1.0
            let stepDist = min(abs(dx), moveSpeed * dt)
            cat.x = max(minX, min(maxX, cat.x + dir * stepDist))
            cat.vx = dir * (stepDist / max(0.001, dt))
            cat.facingRight = dir >= 0
        } else {
            cat.vx = 0
        }

        // Smooth vertical transition: Dock Home Strip limited vertical patrol (0...34pt) + furniture/window perches
        let desiredY: Double
        let vSpeed: Double
        switch cat.state {
        case .climbTree, .playBox, .baskSun, .sleep, .loaf, .perchWindow:
            desiredY = abs(cat.targetX - cat.x) < 42.0 ? cat.targetY : min(34.0, cat.y)
            vSpeed = 320.0
        case .walk, .trot, .run, .zoomies:
            desiredY = min(34.0, max(0.0, cat.targetY))
            vSpeed = 68.0
        case .idle, .sit, .wash, .roll, .bellyUp, .knead, .stretch:
            desiredY = min(34.0, max(0.0, cat.targetY))
            vSpeed = 90.0
        default:
            desiredY = 0.0
            vSpeed = 240.0
        }

        let dy = desiredY - cat.y
        if abs(dy) > 1.0 {
            let vStep = min(abs(dy), vSpeed * dt) * (dy >= 0 ? 1.0 : -1.0)
            cat.y = max(0, cat.y + vStep)
        } else {
            cat.y = max(0, desiredY)
        }
    }

    private func updateThrownTreats(dt: Double, minX: Double, maxX: Double) {
        guard !thrownTreats.isEmpty else { return }

        for tIdx in thrownTreats.indices where !thrownTreats[tIdx].eaten {
            thrownTreats[tIdx].vy -= 820.0 * dt
            thrownTreats[tIdx].x += thrownTreats[tIdx].vx * dt
            thrownTreats[tIdx].y += thrownTreats[tIdx].vy * dt

            if thrownTreats[tIdx].x < minX {
                thrownTreats[tIdx].x = minX
                thrownTreats[tIdx].vx = abs(thrownTreats[tIdx].vx) * 0.5
            } else if thrownTreats[tIdx].x > maxX {
                thrownTreats[tIdx].x = maxX
                thrownTreats[tIdx].vx = -abs(thrownTreats[tIdx].vx) * 0.5
            }

            if thrownTreats[tIdx].y <= 0 {
                thrownTreats[tIdx].y = 0
                if abs(thrownTreats[tIdx].vy) > 70.0 {
                    thrownTreats[tIdx].vy = -thrownTreats[tIdx].vy * 0.36
                } else {
                    thrownTreats[tIdx].vy = 0
                }
                thrownTreats[tIdx].vx *= pow(0.06, dt)
            }

            // Attract nearby or glutton cats to sprint for the treat
            let treatX = thrownTreats[tIdx].x
            let treatY = thrownTreats[tIdx].y
            for cIdx in save.cats.indices {
                guard save.cats[cIdx].activeOnDesktop,
                      !save.cats[cIdx].isAway,
                      !save.cats[cIdx].isSick,
                      !save.cats[cIdx].isWorkMode,
                      save.cats[cIdx].state != .pickedUp,
                      save.cats[cIdx].state != .falling,
                      save.cats[cIdx].state != .chaseEvent else { continue }

                let dist = abs(save.cats[cIdx].x - treatX)
                let isGlutton = save.cats[cIdx].personality.appetite > 18
                if dist < 34.0 && treatY < 38.0 {
                    thrownTreats[tIdx].eaten = true
                    save.cats[cIdx].needs.hunger = min(100, save.cats[cIdx].needs.hunger + 12.0)
                    save.cats[cIdx].needs.mood = min(100, save.cats[cIdx].needs.mood + 9.0)
                    save.cats[cIdx].stats.bondXP = min(1000, save.cats[cIdx].stats.bondXP + 5.0)
                    save.cats[cIdx].personality.shift(appetite: 0.4)
                    save.cats[cIdx].state = .eatAtBowl
                    save.cats[cIdx].stateTimer = 0
                    save.cats[cIdx].stateDuration = 2.0
                    save.cats[cIdx].showBubble("咔嚓！香喷喷小鱼干 🐟", duration: 2.8)
                    emitSound("eat")
                    break
                } else if (isGlutton || dist < 340.0) && save.cats[cIdx].state != .run {
                    save.cats[cIdx].state = .run
                    save.cats[cIdx].targetX = treatX
                    save.cats[cIdx].stateTimer = 0
                    save.cats[cIdx].stateDuration = 6.0
                } else if save.cats[cIdx].state == .run {
                    save.cats[cIdx].targetX = treatX
                }
            }
        }

        thrownTreats.removeAll { $0.eaten }
    }

    private func finishActiveEvent(_ event: ActiveDesktopEvent) {
        for idx in save.cats.indices {
            if save.cats[idx].state == .chaseEvent || save.cats[idx].state == .stalkEvent {
                save.cats[idx].state = .sit
                save.cats[idx].stateTimer = 0
                save.cats[idx].stateDuration = 3.0
            }
        }
    }

    // MARK: - Direct Player Interactions

    func petCat(id: String, zone: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == id }) else { return }
        guard !save.cats[idx].isAway else { return }

        let now = lastStepUnix
        save.cats[idx].totalPets += 1
        save.cats[idx].personality.shift(social: 0.4)

        // Check if curing timid fear / rain comfort (within 30s of getting scared)
        let recentlyScared: Bool = {
            if save.cats[idx].state == .scaredHide { return true }
            if let scaredAt = scaredTimestamps[id], (now - scaredAt) <= 30.0 { return true }
            return false
        }()

        if recentlyScared {
            scaredTimestamps[id] = nil
            save.cats[idx].state = .pet
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 4.0
            save.cats[idx].stats.courage = min(100, save.cats[idx].stats.courage + 2.0)
            save.cats[idx].personality.shift(courage: 1.5, social: 0.8)

            if activeEvent?.kind == .rainStorm {
                save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 50.0)
                save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 18.0)
                save.cats[idx].showBubble("有你在就不怕雷雨了 🌧️💛", duration: 4.5)
                unlockAchievement("rain_comfort")
                appendDiary(catName: save.cats[idx].name, text: "在雷雨天温柔安抚了受惊的\(save.cats[idx].name)，亲密度暴涨 +50！", badge: "🌧️", nowUnix: now)
            } else {
                save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 30.0)
                save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 15.0)
                save.cats[idx].showBubble("抱抱安慰后勇敢多了！🛡️💛", duration: 4.0)
            }
        } else {
            let normalizedZone = zone.lowercased()
            switch normalizedZone {
            case "chin":
                save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 11.0)
                save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 8.0)
                if !save.cats[idx].isSick && !save.cats[idx].isWorkMode {
                    save.cats[idx].state = .pet
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 3.5
                }
                save.cats[idx].showBubble("下巴挠得太准啦呼噜噜~ 😻", duration: 3.2)

            case "belly":
                if save.cats[idx].stats.bondLevel >= 3 || save.cats[idx].personality.social >= 15 {
                    save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 14.0)
                    save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 12.0)
                    if !save.cats[idx].isSick && !save.cats[idx].isWorkMode {
                        save.cats[idx].state = .bellyUp
                        save.cats[idx].stateTimer = 0
                        save.cats[idx].stateDuration = 5.0
                    }
                    save.cats[idx].showBubble("翻肚皮给你随便摸！✨", duration: 3.8)
                    unlockAchievement("belly_trust")
                } else {
                    save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 4.0)
                    save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 4.0)
                    if !save.cats[idx].isSick && !save.cats[idx].isWorkMode {
                        save.cats[idx].state = .swat
                        save.cats[idx].stateTimer = 0
                        save.cats[idx].stateDuration = 2.0
                    }
                    save.cats[idx].showBubble("肚皮还要再熟一点才给摸哦 🐾", duration: 3.0)
                }

            case "tail":
                save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 3.0)
                save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 3.0)
                if !save.cats[idx].isSick && !save.cats[idx].isWorkMode {
                    save.cats[idx].state = .roll
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 2.4
                }
                save.cats[idx].showBubble("哎呀别揪尾巴尖 😾", duration: 2.8)

            default: // "head" or general pet
                save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 8.0)
                save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 6.0)
                if !save.cats[idx].isSick && !save.cats[idx].isWorkMode {
                    save.cats[idx].state = .pet
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 3.5
                }
                save.cats[idx].showBubble("呼噜噜…摸头最舒服 💛", duration: 3.2)
            }
        }

        save.cats[idx].needs.clamp()
        save.cats[idx].stats.clamp()
        unlockAchievement("first_pet")
        checkStatAchievements(for: save.cats[idx])
        emitSound("purr")
        onStateChanged?()
    }

    @discardableResult
    func feedCat(id: String, foodId: String) -> Bool {
        guard let food = Catalog.foodDef(foodId) else { return false }
        guard save.foodInventory[foodId, default: 0] > 0 else { return false }
        guard let idx = save.cats.firstIndex(where: { $0.id == id }) else { return false }

        save.foodInventory[foodId, default: 0] -= 1

        // If cat is away on neighborhood adventure, feeding calls it home within 10 minutes!
        if save.cats[idx].isAway {
            if save.cats[idx].awayReturnUnix <= 0 {
                save.cats[idx].awayReturnUnix = lastStepUnix + UtilityAI.awayReturnDelaySeconds
            }
            save.cats[idx].showBubble("闻到\(food.name)的香味啦，10分钟内回家！🐾", duration: 5.0)
            emitSound("eat")
            onStateChanged?()
            return true
        }

        save.cats[idx].needs.hunger = min(100, save.cats[idx].needs.hunger + food.hungerRestore)
        save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + food.moodRestore)
        save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + food.bondGain)
        save.cats[idx].totalFeedings += 1
        save.cats[idx].personality.shift(social: 0.3, appetite: 0.4)

        if food.curesSickness && save.cats[idx].isSick {
            save.cats[idx].isSick = false
            save.cats[idx].lowNeedsSeconds = 0
            save.cats[idx].state = .sit
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 4.0
            save.cats[idx].showBubble("吃下小药片好多了！活蹦乱跳 💊✨", duration: 4.5)
            unlockAchievement("cure_cold")
            appendDiary(catName: save.cats[idx].name, text: "喂了温柔小药片，\(save.cats[idx].name) 的小感冒彻底痊愈啦！", badge: "💊", nowUnix: lastStepUnix)
            emitSound("heal")
        } else {
            // Visible eating at food_bowl or auto_feeder for 4.5s
            let bowlIdx = save.placedFurniture.indices
                .filter { save.placedFurniture[$0].kindId == "food_bowl" || save.placedFurniture[$0].kindId == "auto_feeder" }
                .min { abs(save.placedFurniture[$0].x - save.cats[idx].x) < abs(save.placedFurniture[$1].x - save.cats[idx].x) }

            if let bIdx = bowlIdx {
                save.placedFurniture[bIdx].fillLevel = 100.0
                let bowlX = save.placedFurniture[bIdx].x
                save.cats[idx].targetX = bowlX
                save.cats[idx].targetY = 0
                save.cats[idx].targetFurnitureId = save.placedFurniture[bIdx].id
                save.cats[idx].isWorkMode = false

                if abs(save.cats[idx].x - bowlX) > 28.0 {
                    pendingBowlEatCatIds.insert(save.cats[idx].id)
                    save.cats[idx].state = save.cats[idx].personality.appetite > 18 ? .run : .trot
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 12.0
                } else {
                    save.cats[idx].state = .eatAtBowl
                    save.cats[idx].stateTimer = 0
                    save.cats[idx].stateDuration = 4.5
                }
            } else {
                save.cats[idx].state = .eatAtBowl
                save.cats[idx].stateTimer = 0
                save.cats[idx].stateDuration = 4.5
            }
            save.cats[idx].showBubble("开饭啦！最爱\(food.name) 🐟", duration: 3.8)
            unlockAchievement("first_feed")
            emitSound("eat")
        }

        save.cats[idx].needs.clamp()
        save.cats[idx].stats.clamp()
        checkStatAchievements(for: save.cats[idx])
        onStateChanged?()
        return true
    }

    func throwTreat(at point: CGPoint, floorY: Double) {
        guard save.fishCoins >= 5 else { return }
        save.fishCoins -= 5

        let vx = SimulationRNG.nextRange(-90.0...90.0, seed: &rngSeed)
        let vy = SimulationRNG.nextRange(180.0...280.0, seed: &rngSeed)
        let treat = ThrownTreat(
            id: UUID().uuidString,
            x: Double(point.x),
            y: max(18.0, Double(point.y) - floorY),
            vx: vx,
            vy: vy,
            eaten: false,
            kind: "fish"
        )
        thrownTreats.append(treat)

        // Nearby or glutton cats immediately sprint toward the thrown treat
        for idx in save.cats.indices {
            guard save.cats[idx].activeOnDesktop,
                  !save.cats[idx].isAway,
                  !save.cats[idx].isSick,
                  !save.cats[idx].isWorkMode,
                  save.cats[idx].state != .pickedUp,
                  save.cats[idx].state != .falling else { continue }
            let dist = abs(save.cats[idx].x - treat.x)
            if save.cats[idx].personality.appetite > 18 || dist < 360.0 {
                save.cats[idx].state = .run
                save.cats[idx].targetX = treat.x
                save.cats[idx].stateTimer = 0
                save.cats[idx].stateDuration = 6.0
                save.cats[idx].showBubble("天降小鱼干！冲鸭 🐟💨", duration: 2.5)
            }
        }

        unlockAchievement("throw_treat")
        emitSound("toss")
        onStateChanged?()
    }

    func onFeatherWandHit(catId: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == catId }) else { return }
        guard !save.cats[idx].isAway else { return }

        save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 10.0)
        save.cats[idx].needs.energy = max(0, save.cats[idx].needs.energy - 3.0)
        save.cats[idx].stats.agility = min(100, save.cats[idx].stats.agility + 2.5)
        save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 6.0)
        save.cats[idx].personality.shift(courage: 0.3, activity: 0.6)
        save.fishCoins += 8

        if !save.cats[idx].isSick && !save.cats[idx].isWorkMode {
            save.cats[idx].state = .swat
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 2.2
        }
        save.cats[idx].showBubble("空中截杀成功！+🐟8 🪶", duration: 2.8)
        unlockAchievement("feather_hit")
        checkStatAchievements(for: save.cats[idx])
        checkCurrencyAchievements()
        emitSound("swat")
        onStateChanged?()
    }

    func onBrushStroke(catId: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == catId }) else { return }
        guard !save.cats[idx].isAway else { return }

        save.cats[idx].needs.hygiene = min(100, save.cats[idx].needs.hygiene + 16.0)
        save.cats[idx].needs.mood = min(100, save.cats[idx].needs.mood + 12.0)
        save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 8.0)
        save.cats[idx].personality.shift(social: 0.4)

        if !save.cats[idx].isSick && !save.cats[idx].isWorkMode {
            save.cats[idx].state = .pet
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 3.2
        }
        save.cats[idx].showBubble("毛毛梳得蓬松发亮 ✨🪮", duration: 3.0)
        unlockAchievement("brush_spa")
        checkStatAchievements(for: save.cats[idx])
        emitSound("purr")
        onStateChanged?()
    }

    func onKeystrokeBeat() {
        save.totalKeystrokes += 1
        keystrokesSinceGift += 1

        var anyWorking = false
        for idx in save.cats.indices where save.cats[idx].isWorkMode || save.cats[idx].state == .typingDesk {
            anyWorking = true
            save.cats[idx].totalKeystrokes += 1
            save.cats[idx].stats.bondXP = min(1000, save.cats[idx].stats.bondXP + 0.15)
        }

        if anyWorking {
            unlockAchievement("typing_partner")
        }

        // Periodically award fish (x1.5 if typing_desk placed)
        if save.totalKeystrokes % 20 == 0 {
            let hasDesk = save.placedFurniture.contains { $0.kindId == "typing_desk" }
            let reward = hasDesk ? 6 : 4
            save.fishCoins += reward
            checkCurrencyAchievements()
        }

        if save.totalKeystrokes >= 500 {
            unlockAchievement("keystrokes_500")
        }

        // Typing milestone triggers Focus Gift
        if keystrokesSinceGift >= 250 && activeEvent == nil {
            keystrokesSinceGift = 0
            triggerRandomOrSpecificEvent(.focusGift, screenBounds: CGRect(x: 0, y: 0, width: 1440, height: 900))
        }

        onStateChanged?()
    }

    func toggleWorkMode(catId: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == catId }) else { return }
        guard !save.cats[idx].isAway else { return }

        save.cats[idx].isWorkMode.toggle()
        if save.cats[idx].isWorkMode {
            save.cats[idx].state = .typingDesk
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 9999.0
            if let desk = save.placedFurniture.first(where: { $0.kindId == "typing_desk" }) {
                save.cats[idx].targetX = desk.x
                save.cats[idx].targetY = Catalog.furnitureDef("typing_desk")?.perchHeight ?? 22.0
                save.cats[idx].targetFurnitureId = desk.id
            }
            save.cats[idx].showBubble("趴桌陪你敲键盘！⌨️", duration: 4.0)
            unlockAchievement("typing_partner")
        } else {
            save.cats[idx].state = .stretch
            save.cats[idx].y = 0
            save.cats[idx].targetY = 0
            save.cats[idx].targetFurnitureId = nil
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 3.5
            save.cats[idx].showBubble("下班伸个懒腰~ 🐾", duration: 3.0)
        }
        onStateChanged?()
    }

    func pickUpCat(id: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == id }) else { return }
        guard !save.cats[idx].isAway else { return }

        pendingBowlEatCatIds.remove(id)
        save.cats[idx].isWorkMode = false
        save.cats[idx].perchWindowTitle = nil
        save.cats[idx].targetFurnitureId = nil
        save.cats[idx].state = .pickedUp
        save.cats[idx].vx = 0
        save.cats[idx].vy = 0
        save.cats[idx].showBubble("喵呜~ 轻点提溜 🐾", duration: 2.5)
        emitSound("meow_soft")
        onStateChanged?()
    }

    func dragCat(id: String, x: Double, heightAboveFloor: Double) {
        guard let idx = save.cats.firstIndex(where: { $0.id == id }) else { return }
        save.cats[idx].x = x
        save.cats[idx].y = max(0, heightAboveFloor)
        save.cats[idx].targetX = x
        save.cats[idx].state = .pickedUp
    }

    func dropCat(id: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == id }) else { return }
        if save.cats[idx].y > 4.0 {
            save.cats[idx].state = .falling
            save.cats[idx].vy = 0
            save.cats[idx].targetY = 0
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 4.0
        } else {
            save.cats[idx].y = 0
            save.cats[idx].state = .sit
            save.cats[idx].stateTimer = 0
            save.cats[idx].stateDuration = 3.0
        }
        onStateChanged?()
    }

    @discardableResult
    func clickEvent(at point: CGPoint, floorY: Double) -> Bool {
        guard var event = activeEvent else { return false }
        var effects = EventSideEffects()
        let handled = EventEngine.handleClick(
            event: &event,
            at: point,
            floorY: floorY,
            save: &save,
            seed: &rngSeed,
            sideEffects: &effects
        )
        guard handled else { return false }

        applyEventSideEffects(effects, nowUnix: lastStepUnix)
        if event.resolved {
            finishActiveEvent(event)
            activeEvent = nil
            scheduleNextEventTimer()
        } else {
            activeEvent = event
        }
        checkCurrencyAchievements()
        onStateChanged?()
        return true
    }

    func cleanLitterBox(furnitureId: String) {
        guard let idx = save.placedFurniture.firstIndex(where: {
            $0.id == furnitureId || $0.kindId == furnitureId
        }) else { return }

        save.placedFurniture[idx].cleanLevel = 100.0
        save.fishCoins += 10
        for cIdx in save.cats.indices where !save.cats[cIdx].isAway {
            save.cats[cIdx].needs.hygiene = min(100, save.cats[cIdx].needs.hygiene + 8.0)
            save.cats[cIdx].needs.mood = min(100, save.cats[cIdx].needs.mood + 4.0)
        }
        checkCurrencyAchievements()
        emitSound("clean")
        onStateChanged?()
    }

    // MARK: - Shop, Furniture, Skins, Accessories & Adoption

    @discardableResult
    func buyFood(id: String) -> Bool {
        guard let def = Catalog.foodDef(id) else { return false }
        guard save.fishCoins >= def.priceFish else { return false }
        save.fishCoins -= def.priceFish
        save.foodInventory[id, default: 0] += 1
        emitSound("coin")
        onStateChanged?()
        return true
    }

    @discardableResult
    func buyFurniture(id: String) -> Bool {
        guard let def = Catalog.furnitureDef(id) else { return false }
        guard !save.ownedFurnitureIds.contains(id) else { return false }
        guard save.fishCoins >= def.priceFish, save.miracleHairballs >= def.priceHairballs else { return false }

        save.fishCoins -= def.priceFish
        save.miracleHairballs -= def.priceHairballs
        save.ownedFurnitureIds.append(id)

        if def.category == .autoFacility {
            unlockAchievement("auto_care")
        }
        if save.ownedFurnitureIds.count >= 5 {
            unlockAchievement("furniture_5")
        }
        if save.ownedFurnitureIds.count >= Catalog.furniture.count {
            unlockAchievement("furniture_all")
        }

        emitSound("coin")
        onStateChanged?()
        return true
    }

    func togglePlaceFurniture(id: String, screenWidth: Double) {
        if let existingIdx = save.placedFurniture.firstIndex(where: { $0.kindId == id || $0.id == id }) {
            save.placedFurniture.remove(at: existingIdx)
            onStateChanged?()
            return
        }

        guard save.ownedFurnitureIds.contains(id), Catalog.furnitureDef(id) != nil else { return }

        // Choose a well-spaced X along Home Strip
        let minX = 95.0
        let maxX = max(240.0, screenWidth - 95.0)
        let candidateSlots = stride(from: minX, through: maxX, by: 120.0).map { $0 }
        let bestX = candidateSlots.max { lhs, rhs in
            let minDistL = save.placedFurniture.map { abs($0.x - lhs) }.min() ?? 9999.0
            let minDistR = save.placedFurniture.map { abs($0.x - rhs) }.min() ?? 9999.0
            return minDistL < minDistR
        } ?? (minX + maxX) * 0.5

        let placed = PlacedFurniture(
            id: "furn_\(id)_\(UUID().uuidString.prefix(6))",
            kindId: id,
            x: bestX,
            fillLevel: 100.0,
            cleanLevel: 100.0,
            vacuumDir: 1.0
        )
        save.placedFurniture.append(placed)
        emitSound("place")
        onStateChanged?()
    }

    func moveFurniture(id: String, newX: Double) {
        guard let idx = save.placedFurniture.firstIndex(where: { $0.id == id || $0.kindId == id }) else { return }
        save.placedFurniture[idx].x = max(50.0, newX)
        onStateChanged?()
    }

    @discardableResult
    func buySkin(id: String) -> Bool {
        guard let def = Catalog.skins.first(where: { $0.id == id }) else { return false }
        guard !save.ownedSkinIds.contains(id) else { return false }
        guard save.fishCoins >= def.priceFish, save.miracleHairballs >= def.priceHairballs else { return false }

        save.fishCoins -= def.priceFish
        save.miracleHairballs -= def.priceHairballs
        save.ownedSkinIds.append(id)

        if save.ownedSkinIds.count >= 8 {
            unlockAchievement("skin_collector")
        }
        emitSound("coin")
        onStateChanged?()
        return true
    }

    func equipSkin(catId: String, skinId: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == catId }) else { return }
        let isOwned = save.ownedSkinIds.contains(skinId) || save.customSkins.contains { $0.id == skinId }
        guard isOwned else { return }

        save.cats[idx].skinId = skinId
        if skinId == "cyber_egyptian" {
            unlockAchievement("cyber_style")
        }
        emitSound("sparkle")
        onStateChanged?()
    }

    func importCustomSkin(jsonData: Data) -> Result<CustomSkinSpec, Error> {
        do {
            let spec = try JSONDecoder().decode(CustomSkinSpec.self, from: jsonData)
            if let validationError = spec.validate() {
                return .failure(CustomSkinImportError.validationFailed(validationError))
            }
            if let existingIdx = save.customSkins.firstIndex(where: { $0.id == spec.id }) {
                save.customSkins[existingIdx] = spec
            } else {
                save.customSkins.append(spec)
            }
            if !save.ownedSkinIds.contains(spec.id) {
                save.ownedSkinIds.append(spec.id)
            }
            unlockAchievement("custom_skin")
            if save.ownedSkinIds.count >= 8 {
                unlockAchievement("skin_collector")
            }
            emitSound("sparkle")
            onStateChanged?()
            return .success(spec)
        } catch {
            return .failure(error)
        }
    }

    @discardableResult
    func buyAccessory(id: String) -> Bool {
        guard let def = Catalog.accessories.first(where: { $0.id == id }) else { return false }
        guard !save.ownedAccessoryIds.contains(id) else { return false }
        guard save.fishCoins >= def.priceFish, save.miracleHairballs >= def.priceHairballs else { return false }

        save.fishCoins -= def.priceFish
        save.miracleHairballs -= def.priceHairballs
        save.ownedAccessoryIds.append(id)
        emitSound("coin")
        onStateChanged?()
        return true
    }

    func toggleAccessory(catId: String, accessoryId: String) {
        guard let idx = save.cats.firstIndex(where: { $0.id == catId }) else { return }
        guard save.ownedAccessoryIds.contains(accessoryId) else { return }
        guard let def = Catalog.accessories.first(where: { $0.id == accessoryId }) else { return }

        if let existingIdx = save.cats[idx].accessories.firstIndex(of: accessoryId) {
            save.cats[idx].accessories.remove(at: existingIdx)
        } else {
            // Replace any other accessory in the same slot so hats/collars never overlap awkwardly
            save.cats[idx].accessories.removeAll { wornId in
                Catalog.accessories.first(where: { $0.id == wornId })?.slot == def.slot
            }
            save.cats[idx].accessories.append(accessoryId)
        }

        if save.cats[idx].accessories.count >= 2 {
            unlockAchievement("fashion_cat")
        }
        emitSound("sparkle")
        onStateChanged?()
    }

    @discardableResult
    func adoptNewCat(name: String, skinId: String) -> Bool {
        guard save.cats.count < 5 else { return false }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmed.isEmpty ? "小喵\(save.cats.count + 1)" : trimmed
        let validSkinId = (save.ownedSkinIds.contains(skinId) || save.customSkins.contains { $0.id == skinId } || Catalog.skins.contains { $0.id == skinId })
            ? skinId : "black_cat"
        if !save.ownedSkinIds.contains(validSkinId) {
            save.ownedSkinIds.append(validSkinId)
        }

        let personality = FelineFivePersonality.random(seed: &rngSeed)
        let spawnX = 240.0 + Double(save.cats.count) * 140.0
        let cat = CatModel(
            id: "cat_\(UUID().uuidString.prefix(8))",
            name: finalName,
            skinId: validSkinId,
            needs: CatNeeds(),
            stats: CatGrowthStats(),
            personality: personality,
            adoptedUnix: lastStepUnix,
            x: spawnX,
            y: 0,
            facingRight: true,
            state: .sit,
            stateTimer: 0,
            stateDuration: 4.5,
            targetX: spawnX,
            targetY: 0,
            bubbleText: "你好呀！我是新成员\(finalName) 🐾",
            bubbleTimer: 5.0
        )

        save.cats.append(cat)
        save.selectedCatId = cat.id

        unlockAchievement("first_adopt")
        if save.cats.count >= 2 { unlockAchievement("multi_cat_2") }
        if save.cats.count >= 5 { unlockAchievement("multi_cat_5") }
        if validSkinId == "cyber_egyptian" { unlockAchievement("cyber_style") }
        if save.ownedSkinIds.count >= 8 { unlockAchievement("skin_collector") }

        appendDiary(catName: finalName, text: "欢迎新成员「\(finalName)」加入猫窝！性格标签：\(personality.dominantTags.joined(separator: " / "))", badge: "🐱", nowUnix: lastStepUnix)
        emitSound("meow_happy")
        onStateChanged?()
        return true
    }

    func startStopPomodoro() {
        pomodoroActive.toggle()
        if pomodoroActive && pomodoroRemaining <= 0 {
            pomodoroRemaining = pomodoroDuration
        }
        emitSound(pomodoroActive ? "chime_soft" : "click")
        onStateChanged?()
    }

    func triggerRandomOrSpecificEvent(_ kind: DesktopEventKind?, screenBounds: CGRect) {
        let chosenKind: DesktopEventKind
        if let explicit = kind {
            chosenKind = explicit
        } else {
            let pool: [DesktopEventKind] = [.mouseRaid, .mouseRaid, .mothSpot, .mysteryBox, .zoomiesWave, .rainStorm, .strayVisitor]
            chosenKind = pool[SimulationRNG.nextInt(0...(pool.count - 1), seed: &rngSeed)]
        }

        var effects = EventSideEffects()
        activeEvent = EventEngine.triggerEvent(
            chosenKind,
            save: &save,
            screenBounds: screenBounds,
            seed: &rngSeed,
            sideEffects: &effects
        )
        applyEventSideEffects(effects, nowUnix: lastStepUnix)
        onStateChanged?()
    }

    // MARK: - Persistence (JSON + Gentle Offline Catch-Up)

    static var saveFileURL: URL {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("OysterCat", isDirectory: true)
            .appendingPathComponent("save.json")
    }

    func saveToDisk() {
        guard !headless else { return }
        save.lastSavedUnix = Date().timeIntervalSince1970
        let url = Self.saveFileURL
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(save)
            try data.write(to: url, options: .atomic)
        } catch {
            // Silently ignore non-fatal disk errors so desktop pet never crashes
        }
    }

    func loadFromDisk() {
        let url = Self.saveFileURL
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(GameSaveData.self, from: data)
            save = decoded
            applyGentleOfflineCatchUp(nowUnix: Date().timeIntervalSince1970)
        } catch {
            // Preserve clean default state if save file is malformed
        }
    }

    private func applyGentleOfflineCatchUp(nowUnix: Double) {
        let elapsed = max(0, nowUnix - save.lastSavedUnix)
        guard elapsed > 60.0 else { return }

        // Cap offline catch-up impact & clamp needs >= 20 so players are never punished for closing the app!
        let cappedHours = min(elapsed / 3600.0, 12.0) * 0.5
        let hasAutoFeeder = save.placedFurniture.contains { $0.kindId == "auto_feeder" }
        let hasWaterFountain = save.placedFurniture.contains { $0.kindId == "water_fountain" }
        let hasAutoLitter = save.placedFurniture.contains { $0.kindId == "auto_litter" }
        let shield = hasWaterFountain ? 0.75 : 1.0

        var effects = UtilitySideEffects()
        for idx in save.cats.indices {
            if save.cats[idx].isAway {
                if save.cats[idx].awayReturnUnix > 0 && nowUnix >= save.cats[idx].awayReturnUnix {
                    UtilityAI.bringCatHome(cat: &save.cats[idx], nowUnix: nowUnix, seed: &rngSeed, sideEffects: &effects)
                }
                continue
            }

            if !hasAutoFeeder {
                save.cats[idx].needs.hunger = max(20.0, save.cats[idx].needs.hunger - UtilityAI.hungerDecayPerHour * cappedHours)
            } else {
                save.cats[idx].needs.hunger = max(55.0, save.cats[idx].needs.hunger)
            }
            save.cats[idx].needs.mood = max(20.0, save.cats[idx].needs.mood - UtilityAI.moodDecayPerHour * cappedHours)
            if !hasAutoLitter {
                save.cats[idx].needs.hygiene = max(20.0, save.cats[idx].needs.hygiene - UtilityAI.hygieneDecayPerHour * shield * cappedHours)
            } else {
                save.cats[idx].needs.hygiene = max(75.0, save.cats[idx].needs.hygiene)
            }
            // Resting while app was closed gently recovers energy
            save.cats[idx].needs.energy = min(100.0, max(20.0, save.cats[idx].needs.energy + 12.0 * cappedHours))
            save.cats[idx].needs.clamp()
        }
        applyUtilitySideEffects(effects, nowUnix: nowUnix)
        save.lastSavedUnix = nowUnix
    }

    // MARK: - Deterministic Simulation Helpers (for VerificationSuite)

    func simulateHours(_ hours: Double, stepSeconds: Double = 60.0, screenWidth: Double = 1440.0) {
        guard hours > 0, stepSeconds > 0 else { return }
        let totalSteps = Int((hours * 3600.0) / stepSeconds)
        let bounds = CGRect(x: 0, y: 0, width: screenWidth, height: 900.0)
        let offscreenCursor = CGPoint(x: -1000.0, y: -1000.0)
        var simUnix = lastStepUnix

        for _ in 0..<totalSteps {
            simUnix += stepSeconds
            step(
                dt: stepSeconds,
                nowUnix: simUnix,
                screenBounds: bounds,
                cursorPos: offscreenCursor,
                frontmostWindowTop: nil
            )
        }
    }

    func computeMouseChaseProbability(cat: CatModel, allyBoost: Bool) -> Double {
        EventEngine.computeMouseChaseProbability(cat: cat, allyBoost: allyBoost)
    }

    func computeMouseCatchProbability(cat: CatModel, playerAssisted: Bool) -> Double {
        EventEngine.computeMouseCatchProbability(
            cat: cat,
            playerAssisted: playerAssisted,
            placedFurniture: save.placedFurniture
        )
    }

    // MARK: - Private Helpers

    var selectedCat: CatModel? {
        save.cats.first(where: { $0.id == save.selectedCatId }) ?? save.cats.first
    }

    private func scheduleNextEventTimer() {
        let range = save.settings.eventFrequency.intervalRange
        nextEventTimer = SimulationRNG.nextRange(range, seed: &rngSeed)
    }

    private func applyUtilitySideEffects(_ effects: UtilitySideEffects, nowUnix: Double) {
        for entry in effects.diaryEntries {
            appendDiary(catName: entry.catName, text: entry.text, badge: entry.badge, nowUnix: nowUnix)
        }
        for postcard in effects.postcards {
            save.postcards.insert(postcard, at: 0)
            if save.postcards.count > 50 {
                save.postcards.removeLast(save.postcards.count - 50)
            }
        }
        for ach in effects.achievements {
            unlockAchievement(ach)
        }
        for cue in effects.soundCues {
            emitSound(cue)
        }
    }

    private func applyEventSideEffects(_ effects: EventSideEffects, nowUnix: Double) {
        for cid in effects.scaredCatIds {
            scaredTimestamps[cid] = nowUnix
        }
        for trophy in effects.trophies {
            if !save.unlockedTrophies.contains(trophy) {
                save.unlockedTrophies.append(trophy)
            }
        }
        for entry in effects.diaryEntries {
            appendDiary(catName: entry.catName, text: entry.text, badge: entry.badge, nowUnix: nowUnix)
        }
        if let adopted = effects.adoptedStray {
            adoptNewCat(name: adopted.name, skinId: adopted.skinId)
        }
        for ach in effects.achievements {
            unlockAchievement(ach)
        }
        for cue in effects.soundCues {
            emitSound(cue)
        }
        for cat in save.cats {
            checkStatAchievements(for: cat)
        }
        checkCurrencyAchievements()
    }

    private func unlockAchievement(_ id: String) {
        guard !save.unlockedAchievements.contains(id) else { return }
        guard let def = Catalog.achievements.first(where: { $0.id == id }) else { return }

        save.unlockedAchievements.append(id)
        save.fishCoins += def.rewardFish
        save.miracleHairballs += def.rewardHairballs
        onAchievementUnlocked?(def)
        emitSound("achievement")
    }

    private func checkStatAchievements(for cat: CatModel) {
        if cat.stats.bondLevel >= 5 { unlockAchievement("bond_lv5") }
        if cat.stats.bondLevel >= 10 { unlockAchievement("bond_lv10") }
        if cat.stats.agility >= 50 { unlockAchievement("agility_50") }
        if cat.stats.courage >= 50 { unlockAchievement("courage_50") }
        if cat.stats.curiosity >= 50 { unlockAchievement("curiosity_50") }
    }

    private func checkCurrencyAchievements() {
        if save.fishCoins >= 1000 {
            unlockAchievement("rich_1000")
        }
    }

    private func checkPassiveAchievements(nowUnix: Double) {
        for cat in save.cats {
            checkStatAchievements(for: cat)
        }
        checkCurrencyAchievements()

        if !save.unlockedAchievements.contains("night_owl") {
            let hour = Calendar.current.component(.hour, from: Date(timeIntervalSince1970: nowUnix))
            if hour >= 21 || hour < 5 {
                unlockAchievement("night_owl")
            }
        }
    }

    private func appendDiary(catName: String, text: String, badge: String, nowUnix: Double) {
        let entry = DiaryEntry(
            id: UUID().uuidString,
            timestampUnix: nowUnix,
            timeString: UtilityAI.formatTime(nowUnix),
            catName: catName,
            text: text,
            badge: badge
        )
        save.diary.insert(entry, at: 0)
        if save.diary.count > 200 {
            save.diary.removeLast(save.diary.count - 200)
        }
    }

    private func emitSound(_ cue: String) {
        onSoundCue?(cue)
    }
}

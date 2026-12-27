import Foundation
import CoreGraphics

// OysterCat 2.0 (《桌面猫语》) — Right Panel 6-Tab Pages:
// Tab 0: 猫窝 | Tab 1: 商店 | Tab 2: 家具 | Tab 3: 换装 | Tab 4: 图鉴 | Tab 5: 设置
extension DashboardWindow {

    // MARK: - Tab 0: 猫窝 (Multi-cat, 4 Needs, 4 Growth Stats, 5D Personality Radar, Quick Care)

    func pageHome(_ g: CGContext) {
        guard let eng = engine else { return }
        let cats = eng.save.cats
        let cat = eng.selectedCat ?? cats.first
        let x = Self.rx
        let w = Self.rw

        // 1. Multi-cat switcher pills (up to 5 cats + "+ 领养新猫")
        var px = x
        let pillH: CGFloat = 32
        for c in cats.prefix(5) {
            let selected = (c.id == cat?.id)
            let label = c.isWorkMode ? "⌨️ \(c.name)" : c.name
            let pillW = min(98, max(64, CGFloat(label.count * 13 + 22)))
            let rect = Self.r(px, 134, pillW, pillH)
            btn(g, rect, label, "selectCat", 0, key: c.id, on: selected, size: 12, radius: 16)
            px += pillW + 6
        }
        if cats.count < 5 {
            let addW: CGFloat = 96
            let addRect = Self.r(min(px, x + w - addW), 134, addW, pillH)
            let hover = isHover("openAdopt", 0)
            Self.fillRound(g, addRect, 16, hover ? peach : panel, hover ? accent : line, 1.0)
            write(g, "+ 领养新猫", addRect, 12, hover ? accentInk : accent, bold: true)
            addZone(addRect, "openAdopt", 0)
        }

        guard let cat else {
            write(g, "还没有猫咪，点击上方「+ 领养新猫」开始陪伴之旅！", Self.r(x, 260, w, 40), 14, muted)
            return
        }

        // 2. 4 Real-time Need Bars (2×2 compact card at y = 176..270)
        let needsCard = Self.r(x, 176, w, 96)
        Self.fillRound(g, needsCard, 14, soft, line, 1.0)
        let needsData: [(String, Double, ARGBColor)] = [
            ("🍽 饱食度", cat.needs.hunger, cat.needs.hunger < 30 ? warning : accent),
            ("💛 心情值", cat.needs.mood,   cat.needs.mood < 30 ? warning : gold),
            ("⚡ 精力值", cat.needs.energy, cat.needs.energy < 30 ? warning : blue),
            ("✨ 清洁度", cat.needs.hygiene, cat.needs.hygiene < 30 ? warning : green)
        ]
        let cellW = (w - 36) * 0.5
        for i in 0..<4 {
            let col = i % 2
            let row = i / 2
            let nx = x + 14 + CGFloat(col) * (cellW + 8)
            let ny = needsCard.minY + 11 + CGFloat(row) * 41
            let item = needsData[i]
            write(g, item.0, Self.r(nx, ny, 96, 18), 12, ink, bold: true, left: true)
            write(g, "\(Int(item.1.rounded()))%", Self.r(nx + cellW - 48, ny, 48, 18), 12, item.2, bold: true, right: true)
            progressBar(g, Self.r(nx, ny + 22, cellW, 9), value: item.1, fillColor: item.2)
        }

        // 3. 4 Growth Stat Badges (y = 282..340)
        let statsData: [(String, String, String, ARGBColor)] = [
            ("敏捷", "\(Int(cat.stats.agility.rounded()))", "捕鼠扑击", accent),
            ("胆量", "\(Int(cat.stats.courage.rounded()))", "遇险镇定", gold),
            ("好奇", "\(Int(cat.stats.curiosity.rounded()))", "探索互动", blue),
            ("亲密", "Lv.\(cat.stats.bondLevel)", "XP \(Int(cat.stats.bondXP))", green)
        ]
        let badgeGap: CGFloat = 8
        let badgeW = (w - badgeGap * 3) / 4.0
        for i in 0..<4 {
            let bx = x + CGFloat(i) * (badgeW + badgeGap)
            let rect = Self.r(bx, 282, badgeW, 56)
            Self.fillRound(g, rect, 12, soft, line, 1.0)
            let item = statsData[i]
            write(g, item.0, Self.r(bx + 10, 287, badgeW - 20, 16), 11, muted, bold: true, left: true)
            write(g, item.1, Self.r(bx + 10, 303, badgeW - 20, 22), 16, item.3, bold: true, left: true)
            write(g, item.2, Self.r(bx + badgeW - 60, 287, 50, 16), 10, muted, right: true)
        }

        // 4. 5D Feline Five Personality Radar + Traits & Lifetime Card (y = 348..548)
        let radarCard = Self.r(x, 348, w, 198)
        Self.fillRound(g, radarCard, 14, soft, line, 1.0)
        write(g, "五维猫格雷达 · Feline Five", Self.r(x + 14, 356, 220, 20), 12.5, ink, bold: true, left: true)

        let radarCenter = CGPoint(x: x + 124, y: 460)
        personalityRadar(g, center: radarCenter, radius: 56, personality: cat.personality)

        // Right half of radar card: dominant tags + personality sliders summary + lifetime stats
        let infoX = x + 244
        let infoW = w - 258
        write(g, "性格标签", Self.r(infoX, 360, infoW, 18), 11.5, muted, bold: true, left: true)
        let tags = cat.personality.dominantTags
        var tx = infoX
        for tag in tags.prefix(2) {
            let tw: CGFloat = 94
            Self.fillRound(g, Self.r(tx, 382, tw, 24), 12, peach, accent.withAlpha(80), 1.0)
            write(g, tag, Self.r(tx, 382, tw, 24), 11.5, accentInk, bold: true)
            tx += tw + 8
        }

        let axisRows: [(String, Double)] = [
            ("胆量/勇敢", cat.personality.courage),
            ("社交/粘人", cat.personality.social),
            ("活力/好动", cat.personality.activity),
            ("好奇/捣蛋", cat.personality.curiosity),
            ("食欲/干饭", cat.personality.appetite)
        ]
        for (idx, row) in axisRows.enumerated() {
            let ry = 414 + CGFloat(idx) * 18
            write(g, row.0, Self.r(infoX, ry, 74, 16), 10.5, muted, left: true)
            let valStr = row.1 >= 0 ? "+\(Int(row.1))" : "\(Int(row.1))"
            write(g, valStr, Self.r(infoX + infoW - 34, ry, 34, 16), 10.5, row.1 >= 0 ? accentInk : blue, bold: true, right: true)
            progressBar(
                g,
                Self.r(infoX + 78, ry + 5, infoW - 118, 6),
                value: row.1 + 50.0,
                maxValue: 100.0,
                fillColor: row.1 >= 0 ? accent : blue
            )
        }

        // Mini lifetime stats footer inside radar card
        let statSummary = "🐭 捕鼠 \(cat.totalMiceCaught)   🤚 撸猫 \(cat.totalPets)   🍽 喂食 \(cat.totalFeedings)   ⌨️ 码字 \(cat.totalKeystrokes)"
        Self.fillRound(g, Self.r(infoX, 512, infoW, 24), 8, panel, .clear, 0)
        write(g, statSummary, Self.r(infoX + 6, 512, infoW - 12, 24), 10.5, muted, bold: true)

        // 5. Quick Care Action Buttons (y = 558..626)
        write(g, "快速照护", Self.r(x, 554, 120, 20), 12, muted, bold: true, left: true)
        let inv = eng.save.foodInventory
        let careButtons: [(String, String, String)] = [
            ("🍖 喂冻干 (\(inv["freeze_dried"] ?? 0))", "careFeed", "freeze_dried"),
            ("🍡 喂猫条 (\(inv["cat_strip"] ?? 0))", "careFeed", "cat_strip"),
            ("💊 喂药 (\(inv["medicine"] ?? 0))", "careFeed", "medicine"),
            ("⚡ 触发突发事件", "careEvent", "")
        ]
        let cbW = (w - 24) / 4.0
        for i in 0..<4 {
            let item = careButtons[i]
            let rect = Self.r(x + CGFloat(i) * (cbW + 8), 578, cbW, 44)
            let highlight = (item.2 == "medicine" && cat.isSick) || (item.1 == "careEvent")
            btn(g, rect, item.0, item.1, i, key: item.2, on: highlight, size: 12, radius: 11)
        }
        scrollMaxes[0] = 0
    }

    // MARK: - Tab 1: 商店 (Food & Medicine, Interactive Furniture, Auto Facilities)

    func pageShop(_ g: CGContext) {
        guard let eng = engine else { return }
        let x = Self.rx
        let w = Self.rw

        // Category switcher
        bar(g, Self.r(x, 134, w, 36), ["粮食药品", "交互家具", "护肝自动设施"], shopCategory, "shopCat", 12.5)

        let viewport = Self.r(x, 180, w, 450)
        _ = beginScrollArea(g, viewport: viewport, tabIndex: 1)

        var y = viewport.minY + 2
        let colGap: CGFloat = 10
        let cardW = (w - colGap - 8) * 0.5

        if shopCategory == 0 {
            let foods = Catalog.foods
            let cardH: CGFloat = 104
            for (idx, food) in foods.enumerated() {
                let col = idx % 2
                let row = idx / 2
                let cx = x + CGFloat(col) * (cardW + colGap)
                let cy = y + CGFloat(row) * (cardH + 10)
                let card = Self.r(cx, cy, cardW, cardH)
                Self.fillRound(g, card, 13, soft, line, 1.0)

                let stock = eng.save.foodInventory[food.id] ?? 0
                let icon = food.curesSickness ? "💊" : (food.id == "cat_strip" ? "🍡" : (food.id == "gourmet_can" ? "🥫" : (food.id == "freeze_dried" ? "🍖" : "🥣")))
                write(g, "\(icon) \(food.name)", Self.r(cx + 12, cy + 10, cardW - 84, 22), 13.5, ink, bold: true, left: true)
                Self.fillRound(g, Self.r(cx + cardW - 70, cy + 10, 58, 20), 10, panel, .clear, 0)
                write(g, "库存 \(stock)", Self.r(cx + cardW - 70, cy + 10, 58, 20), 10.5, muted, bold: true)

                writeWrapped(g, food.desc, Self.r(cx + 12, cy + 34, cardW - 24, 30), 11, muted)

                let statText = food.curesSickness
                    ? "治愈感冒 · 心情 +\(Int(food.moodRestore))"
                    : "饱食 +\(Int(food.hungerRestore)) · 心情 +\(Int(food.moodRestore))"
                write(g, statText, Self.r(cx + 12, cy + 68, cardW - 96, 24), 10.5, green, bold: true, left: true)

                let buyRect = Self.r(cx + cardW - 84, cy + 66, 72, 28)
                let canAfford = eng.save.fishCoins >= food.priceFish
                btn(g, buyRect, "🐟 \(food.priceFish)", "buyFood", idx, key: food.id, on: false, primary: canAfford, size: 11.5, radius: 9)
            }
            let rows = (foods.count + 1) / 2
            y += CGFloat(rows) * (cardH + 10) + 8
        } else {
            let items: [FurnitureDefinition] = Catalog.furniture.filter {
                shopCategory == 2 ? $0.category == .autoFacility : $0.category != .autoFacility
            }
            let cardH: CGFloat = 116
            for (idx, item) in items.enumerated() {
                let col = idx % 2
                let row = idx / 2
                let cx = x + CGFloat(col) * (cardW + colGap)
                let cy = y + CGFloat(row) * (cardH + 10)
                let card = Self.r(cx, cy, cardW, cardH)
                let owned = eng.save.ownedFurnitureIds.contains(item.id)
                Self.fillRound(g, card, 13, owned ? peach.withAlpha(dark ? 90 : 120) : soft, owned ? accent.withAlpha(110) : line, 1.0)

                write(g, "\(furnitureEmoji(item.id)) \(item.name)", Self.r(cx + 12, cy + 10, cardW - 78, 22), 13.5, ink, bold: true, left: true)
                if owned {
                    Self.fillRound(g, Self.r(cx + cardW - 64, cy + 10, 52, 20), 10, green.withAlpha(dark ? 55 : 30), .clear, 0)
                    write(g, "已拥有", Self.r(cx + cardW - 64, cy + 10, 52, 20), 10.5, green, bold: true)
                } else {
                    Self.fillRound(g, Self.r(cx + cardW - 64, cy + 10, 52, 20), 10, panel, .clear, 0)
                    write(g, categoryLabel(item.category), Self.r(cx + cardW - 64, cy + 10, 52, 20), 10, muted, bold: true)
                }

                writeWrapped(g, item.description, Self.r(cx + 12, cy + 35, cardW - 24, 38), 11, muted)

                let priceStr = item.priceHairballs > 0
                    ? "🐟 \(item.priceFish)  ✨ \(item.priceHairballs)"
                    : (item.priceFish == 0 ? "初始赠送" : "🐟 \(item.priceFish)")
                write(g, priceStr, Self.r(cx + 12, cy + 78, cardW - 96, 26), 11.5, accentInk, bold: true, left: true)

                if !owned {
                    let canAfford = eng.save.fishCoins >= item.priceFish && eng.save.miracleHairballs >= item.priceHairballs
                    let buyRect = Self.r(cx + cardW - 80, cy + 76, 68, 28)
                    btn(g, buyRect, "购买", "buyFurniture", idx, key: item.id, primary: canAfford, size: 12, radius: 9)
                } else {
                    let goRect = Self.r(cx + cardW - 80, cy + 76, 68, 28)
                    let placed = eng.save.placedFurniture.contains { $0.kindId == item.id }
                    btn(g, goRect, placed ? "已摆放" : "去摆放", "toggleFurn", idx, key: item.id, on: placed, size: 11.5, radius: 9)
                }
            }
            let rows = (items.count + 1) / 2
            y += CGFloat(rows) * (cardH + 10) + 8
        }

        endScrollArea(g, viewport: viewport, contentHeight: y - viewport.minY, tabIndex: 1)
    }

    // MARK: - Tab 2: 家具 (Owned Furniture, Place/Stow, Quick Refill & Scoop)

    func pageFurniture(_ g: CGContext) {
        guard let eng = engine else { return }
        let x = Self.rx
        let w = Self.rw

        // Top placement tip banner
        let tipCard = Self.r(x, 134, w, 44)
        Self.fillRound(g, tipCard, 12, peach, accent.withAlpha(75), 1.0)
        let ownedCount = eng.save.ownedFurnitureIds.count
        let placedCount = eng.save.placedFurniture.count
        write(
            g,
            "🏠 已摆放 \(placedCount) / \(ownedCount) 件家具 · 摆放后直接出现在桌面底部猫窝，可拖动调整位置",
            tipCard.insetBy(dx: 12, dy: 0),
            12,
            accentInk,
            bold: true,
            left: true
        )

        let viewport = Self.r(x, 188, w, 442)
        _ = beginScrollArea(g, viewport: viewport, tabIndex: 2)

        var y = viewport.minY + 2
        let ownedDefs = Catalog.furniture.filter { eng.save.ownedFurnitureIds.contains($0.id) }
        let rowH: CGFloat = 78

        for (idx, def) in ownedDefs.enumerated() {
            let placed = eng.save.placedFurniture.first { $0.kindId == def.id }
            let isPlaced = placed != nil
            let card = Self.r(x, y, w - 8, rowH)
            Self.fillRound(g, card, 13, soft, isPlaced ? accent.withAlpha(135) : line, isPlaced ? 1.4 : 1.0)

            // Icon circle
            Self.fillRound(g, Self.r(x + 12, y + 15, 48, 48), 12, isPlaced ? peach : panel, .clear, 0)
            write(g, furnitureEmoji(def.id), Self.r(x + 12, y + 15, 48, 48), 22, ink)

            // Title & Description
            write(g, def.name, Self.r(x + 70, y + 11, 180, 22), 14, ink, bold: true, left: true)
            if isPlaced {
                Self.fillRound(g, Self.r(x + 216, y + 12, 54, 19), 9.5, green.withAlpha(dark ? 50 : 28), .clear, 0)
                write(g, "已摆放", Self.r(x + 216, y + 12, 54, 19), 10.5, green, bold: true)
            }
            write(g, def.description, Self.r(x + 70, y + 34, 275, 18), 11, muted, left: true)

            // Status bar for bowls & litter boxes
            let needsFill = (def.id == "food_bowl" || def.id == "auto_feeder")
            let needsClean = (def.id == "litter_box" || def.id == "auto_litter")
            if let pf = placed, (needsFill || needsClean) {
                let val = needsFill ? pf.fillLevel : pf.cleanLevel
                let lbl = needsFill ? "余粮 \(Int(val))%" : "洁净 \(Int(val))%"
                write(g, lbl, Self.r(x + 70, y + 54, 68, 16), 10.5, val < 35 ? warning : green, bold: true, left: true)
                progressBar(g, Self.r(x + 140, y + 58, 128, 7), value: val, fillColor: val < 35 ? warning : green)
            } else {
                write(g, "分类：\(categoryLabel(def.category)) · 占地 \(Int(def.width))pt", Self.r(x + 70, y + 54, 220, 16), 10.5, muted, left: true)
            }

            // Quick action buttons on right
            if let pf = placed, needsFill {
                btn(g, Self.r(card.maxX - 166, y + 22, 74, 34), "🥣 补粮", "refillBowl", idx, key: pf.id, on: pf.fillLevel < 60, size: 12)
            } else if let pf = placed, needsClean {
                btn(g, Self.r(card.maxX - 166, y + 22, 74, 34), "🧹 铲屎", "cleanLitter", idx, key: pf.id, on: pf.cleanLevel < 65, size: 12)
            }

            let toggleRect = Self.r(card.maxX - 84, y + 22, 72, 34)
            btn(g, toggleRect, isPlaced ? "收起" : "摆放", "toggleFurn", idx, key: def.id, on: isPlaced, primary: !isPlaced, size: 12.5)

            y += rowH + 10
        }

        endScrollArea(g, viewport: viewport, contentHeight: y - viewport.minY + 6, tabIndex: 2)
    }

    // MARK: - Tab 3: 换装 (13 Built-In Skins incl. Cyber Egyptian + .oystercat Import + 10 Accessories)

    func pageWardrobe(_ g: CGContext) {
        guard let eng = engine else { return }
        let cat = eng.selectedCat
        let x = Self.rx
        let w = Self.rw

        // Top action row: Title + Import .oystercat JSON button
        write(g, "猫咪花色图鉴（13 款内置 + 自定义工坊）", Self.r(x, 134, 326, 32), 13.5, ink, bold: true, left: true)
        btn(g, Self.r(x + w - 196, 134, 196, 32), "📂 导入 .oystercat 皮肤", "importSkin", 0, on: false, primary: false, size: 12, radius: 10)

        let viewport = Self.r(x, 176, w, 454)
        _ = beginScrollArea(g, viewport: viewport, tabIndex: 3)

        var y = viewport.minY + 2
        let cols = 4
        let gap: CGFloat = 8
        let tileW = (w - 8 - CGFloat(cols - 1) * gap) / CGFloat(cols)
        let tileH: CGFloat = 112

        // Combine 13 built-in skins + any imported custom skins
        struct SkinEntry {
            let id: String
            let name: String
            let isCyber: Bool
            let owned: Bool
            let priceFish: Int
            let priceHairballs: Int
            let custom: CustomSkinSpec?
        }

        var entries: [SkinEntry] = Catalog.skins.map { s in
            SkinEntry(
                id: s.id,
                name: s.name,
                isCyber: s.isCyber,
                owned: eng.save.ownedSkinIds.contains(s.id),
                priceFish: s.priceFish,
                priceHairballs: s.priceHairballs,
                custom: nil
            )
        }
        for cs in eng.save.customSkins {
            entries.append(SkinEntry(
                id: cs.id,
                name: cs.name,
                isCyber: cs.hasCyberCrown,
                owned: true,
                priceFish: 0,
                priceHairballs: 0,
                custom: cs
            ))
        }

        for (i, entry) in entries.enumerated() {
            let col = i % cols
            let row = i / cols
            let tx = x + CGFloat(col) * (tileW + gap)
            let ty = y + CGFloat(row) * (tileH + gap)
            let tile = Self.r(tx, ty, tileW, tileH)

            let equipped = (cat?.skinId == entry.id)
            let hover = isHover("pickSkin", i, key: entry.id)

            let bg: ARGBColor
            let border: ARGBColor
            if entry.isCyber {
                bg = equipped || hover ? Self.c(0x162C38) : Self.c(dark ? 0x18212E : 0x1D2534)
                border = equipped ? Self.c(0x29F2E8) : Self.c(0xFFD24D, alpha: 185)
            } else {
                bg = (equipped || hover) ? peach : soft
                border = (equipped || hover) ? accent : line
            }

            Self.fillRound(g, tile, 13, bg, border, equipped ? 1.85 : 1.0)

            let portraitBox = Self.r(tile.midX - 31, ty + 6, 62, 62)
            drawSkinPortrait(g, skinId: entry.id, customSkin: entry.custom, box: portraitBox)

            // Special Cyber badge
            if entry.isCyber {
                let badge = Self.r(tx + 6, ty + 6, 42, 16)
                Self.fillRound(g, badge, 8, Self.c(0x29F2E8, alpha: 45), Self.c(0xFFD24D, alpha: 200), 0.9)
                write(g, "赛博", badge, 9.5, Self.c(0x29F2E8), bold: true)
            } else if entry.custom != nil {
                let badge = Self.r(tx + 6, ty + 6, 40, 16)
                Self.fillRound(g, badge, 8, blue.withAlpha(45), .clear, 0)
                write(g, "工坊", badge, 9.5, blue, bold: true)
            }

            // Skin name
            let nameColor = entry.isCyber ? Self.c(0xF0FDFA) : (equipped ? accentInk : ink)
            write(g, entry.name, Self.r(tx + 4, ty + 70, tileW - 8, 20), 11.5, nameColor, bold: equipped || entry.isCyber)

            // Status / Price subtitle
            if equipped {
                write(g, "穿戴中", Self.r(tx + 4, ty + 90, tileW - 8, 16), 10, entry.isCyber ? Self.c(0x29F2E8) : green, bold: true)
                check(g, tile.maxX - 13, tile.minY + 13, color: entry.isCyber ? Self.c(0x29F2E8) : accent)
            } else if entry.owned {
                write(g, "点击换装", Self.r(tx + 4, ty + 90, tileW - 8, 16), 10, entry.isCyber ? Self.c(0x94A3B8) : muted)
            } else {
                let pText = entry.priceHairballs > 0 ? "🐟\(entry.priceFish) ✨\(entry.priceHairballs)" : "🐟 \(entry.priceFish)"
                write(g, pText, Self.r(tx + 4, ty + 90, tileW - 8, 16), 10, accentInk, bold: true)
            }

            addZone(tile, "pickSkin", i, key: entry.id)
        }

        let skinRows = (entries.count + cols - 1) / cols
        y += CGFloat(skinRows) * (tileH + gap) + 12

        // Divider + 10 Wearable Accessories section
        divider(g, x, y, x + w - 8)
        y += 10
        write(g, "可穿戴配饰（点击解锁或穿脱，支持叠戴）", Self.r(x, y, w - 8, 22), 13, ink, bold: true, left: true)
        y += 28

        let accCols = 2
        let accW = (w - 8 - gap) * 0.5
        let accH: CGFloat = 42
        for (idx, acc) in Catalog.accessories.enumerated() {
            let col = idx % accCols
            let row = idx / accCols
            let ax = x + CGFloat(col) * (accW + gap)
            let ay = y + CGFloat(row) * (accH + 8)
            let chip = Self.r(ax, ay, accW, accH)

            let owned = eng.save.ownedAccessoryIds.contains(acc.id)
            let worn = cat?.accessories.contains(acc.id) ?? false
            let hover = isHover("pickAcc", idx, key: acc.id)

            Self.fillRound(g, chip, 11, (worn || hover) ? peach : soft, worn ? accent : (hover ? accent : line), worn ? 1.55 : 1.0)
            Self.dot(g, ax + 16, chip.midY, 5.5, Self.c(acc.accentHex))
            write(g, acc.name, Self.r(ax + 28, ay, 130, accH), 12.5, worn ? accentInk : ink, bold: worn, left: true)

            let rightText: String
            let rightColor: ARGBColor
            if worn {
                rightText = "已佩戴 ✓"
                rightColor = green
            } else if owned {
                rightText = "已拥有"
                rightColor = muted
            } else {
                rightText = acc.priceHairballs > 0 ? "🐟\(acc.priceFish) ✨\(acc.priceHairballs)" : "🐟\(acc.priceFish)"
                rightColor = accentInk
            }
            write(g, rightText, Self.r(ax + accW - 92, ay, 82, accH), 11, rightColor, bold: worn || !owned, right: true)
            addZone(chip, "pickAcc", idx, key: acc.id)
        }

        let accRows = (Catalog.accessories.count + accCols - 1) / accCols
        y += CGFloat(accRows) * (accH + 8) + 10

        endScrollArea(g, viewport: viewport, contentHeight: y - viewport.minY, tabIndex: 3)
    }

    // MARK: - Tab 4: 图鉴 (猫咪日记 / 成就 X/40 / 明信片与战利品)

    func pageCodex(_ g: CGContext) {
        guard let eng = engine else { return }
        let x = Self.rx
        let w = Self.rw
        let unlockedCount = eng.save.unlockedAchievements.count
        let totalAch = Catalog.achievements.count

        bar(
            g,
            Self.r(x, 134, w, 36),
            ["猫咪日记", "成就 (\(unlockedCount)/\(totalAch))", "明信片与战利品"],
            codexSubTab,
            "codexSub",
            12.5
        )

        let viewport = Self.r(x, 180, w, 450)
        _ = beginScrollArea(g, viewport: viewport, tabIndex: 4)
        var y = viewport.minY + 2

        switch codexSubTab {
        case 0:
            // 猫咪日记
            let entries = eng.save.diary
            if entries.isEmpty {
                let emptyCard = Self.r(x, y + 20, w - 8, 92)
                Self.fillRound(g, emptyCard, 14, soft, line, 1.0)
                write(g, "📖 还没有日记记录哦", Self.r(x, y + 36, w - 8, 24), 14, ink, bold: true)
                write(g, "投喂、撸猫、抓老鼠或完成番茄钟后，猫咪会自动写下今日趣事！", Self.r(x + 20, y + 66, w - 48, 24), 12, muted)
                y += 130
            } else {
                for entry in entries.prefix(40) {
                    let card = Self.r(x, y, w - 8, 66)
                    Self.fillRound(g, card, 12, soft, line, 1.0)
                    Self.fillRound(g, Self.r(x + 12, y + 12, 34, 34), 10, peach, .clear, 0)
                    write(g, entry.badge.isEmpty ? "🐾" : entry.badge, Self.r(x + 12, y + 12, 34, 34), 17, ink)
                    write(g, entry.catName, Self.r(x + 56, y + 10, 140, 18), 12.5, accentInk, bold: true, left: true)
                    write(g, entry.timeString, Self.r(card.maxX - 110, y + 10, 98, 18), 11, muted, right: true)
                    writeWrapped(g, entry.text, Self.r(x + 56, y + 30, card.width - 70, 30), 11.5, ink)
                    y += 74
                }
            }

        case 1:
            // 成就 (X/40)
            let progCard = Self.r(x, y, w - 8, 44)
            Self.fillRound(g, progCard, 12, peach, accent.withAlpha(70), 1.0)
            write(g, "🏆 成就收集进度：\(unlockedCount) / \(totalAch)", Self.r(x + 14, y + 6, 220, 18), 12.5, accentInk, bold: true, left: true)
            progressBar(g, Self.r(x + 14, y + 28, progCard.width - 28, 7), value: Double(unlockedCount), maxValue: Double(max(1, totalAch)), fillColor: accent, trackColor: soft)
            y += 54

            let colGap: CGFloat = 8
            let cardW = (w - 8 - colGap) * 0.5
            let cardH: CGFloat = 68
            let unlockedSet = Set(eng.save.unlockedAchievements)
            for (idx, ach) in Catalog.achievements.enumerated() {
                let col = idx % 2
                let row = idx / 2
                let ax = x + CGFloat(col) * (cardW + colGap)
                let ay = y + CGFloat(row) * (cardH + 8)
                let card = Self.r(ax, ay, cardW, cardH)
                let done = unlockedSet.contains(ach.id)

                Self.fillRound(g, card, 12, done ? soft : panel.withAlpha(dark ? 160 : 185), done ? green.withAlpha(155) : line, done ? 1.3 : 1.0)
                Self.fillRound(g, Self.r(ax + 10, ay + 14, 38, 38), 10, done ? green.withAlpha(dark ? 45 : 28) : panel, .clear, 0)
                write(g, ach.icon, Self.r(ax + 10, ay + 14, 38, 38), 18, done ? ink : muted)

                write(g, ach.title, Self.r(ax + 56, ay + 9, cardW - 112, 18), 12.5, done ? ink : muted, bold: true, left: true)
                let rewardStr = ach.rewardHairballs > 0 ? "🐟\(ach.rewardFish) ✨\(ach.rewardHairballs)" : "🐟\(ach.rewardFish)"
                write(g, done ? "已达成" : rewardStr, Self.r(ax + cardW - 64, ay + 9, 54, 18), 10, done ? green : accentInk, bold: true, right: true)
                writeWrapped(g, ach.desc, Self.r(ax + 56, ay + 29, cardW - 66, 32), 10.5, muted)
            }
            let rows = (Catalog.achievements.count + 1) / 2
            y += CGFloat(rows) * (cardH + 8) + 8

        default:
            // 明信片与战利品
            let totalMice = eng.save.cats.reduce(0) { $0 + $1.totalMiceCaught }
            let trophyCard = Self.r(x, y, w - 8, 92)
            Self.fillRound(g, trophyCard, 13, soft, line, 1.0)
            write(g, "🏅 桌面战利品与生涯统计", Self.r(x + 14, y + 10, 260, 20), 13, ink, bold: true, left: true)
            let metrics: [(String, String)] = [
                ("🐭 累计捕鼠", "\(totalMice) 只"),
                ("🍅 番茄专注", "\(eng.save.totalFocusSessions) 轮"),
                ("⌨️ 共同敲击", "\(eng.save.totalKeystrokes) 次"),
                ("🏆 收藏勋章", "\(eng.save.unlockedTrophies.count) 件")
            ]
            let mw = (trophyCard.width - 28) / 4.0
            for (i, m) in metrics.enumerated() {
                let mx = x + 14 + CGFloat(i) * mw
                write(g, m.0, Self.r(mx, y + 36, mw, 18), 11, muted, left: true)
                write(g, m.1, Self.r(mx, y + 56, mw, 22), 14.5, accentInk, bold: true, left: true)
            }
            y += 104

            if !eng.save.unlockedTrophies.isEmpty {
                write(g, "稀有战利品陈列架", Self.r(x, y, w - 8, 22), 12.5, ink, bold: true, left: true)
                y += 26
                var tx = x
                for trophy in eng.save.unlockedTrophies.prefix(12) {
                    let tw: CGFloat = 126
                    if tx + tw > x + w - 8 {
                        tx = x
                        y += 34
                    }
                    Self.fillRound(g, Self.r(tx, y, tw, 28), 10, peach, accent.withAlpha(80), 1.0)
                    write(g, "🏅 \(trophy)", Self.r(tx + 6, y, tw - 12, 28), 11, accentInk, bold: true)
                    tx += tw + 8
                }
                y += 40
            }

            write(g, "📮 街区探险明信片（\(eng.save.postcards.count) 张）", Self.r(x, y, w - 8, 22), 13, ink, bold: true, left: true)
            y += 28

            if eng.save.postcards.isEmpty {
                let emptyPost = Self.r(x, y, w - 8, 80)
                Self.fillRound(g, emptyPost, 13, soft, line, 1.0)
                write(g, "还没有收到探险明信片", Self.r(x, y + 18, w - 8, 22), 13, ink, bold: true)
                write(g, "偶尔出门散步的猫咪会带着幽默手绘明信片和小鱼干礼物回来哦！", Self.r(x + 18, y + 44, w - 44, 24), 11.5, muted)
                y += 92
            } else {
                for pc in eng.save.postcards {
                    let card = Self.r(x, y, w - 8, 86)
                    Self.fillRound(g, card, 13, peach.withAlpha(dark ? 85 : 155), accent.withAlpha(90), 1.0)
                    write(g, "📮 \(pc.title)  ·  来自 \(pc.catName)", Self.r(x + 14, y + 10, card.width - 120, 20), 13, accentInk, bold: true, left: true)
                    write(g, pc.dateString, Self.r(card.maxX - 102, y + 10, 88, 20), 11, muted, right: true)
                    writeWrapped(g, pc.body, Self.r(x + 14, y + 34, card.width - 28, 44), 11.5, ink)
                    y += 96
                }
            }
        }

        endScrollArea(g, viewport: viewport, contentHeight: y - viewport.minY + 6, tabIndex: 4)
    }

    // MARK: - Tab 5: 设置 (Pomodoro, ASMR, Play Tools, Event Freq, Toggles, Volume, Quit)

    func pageSettings(_ g: CGContext) {
        guard let eng = engine else { return }
        let s = eng.save.settings
        let x = Self.rx
        let w = Self.rw

        let viewport = Self.r(x, 134, w, 496)
        _ = beginScrollArea(g, viewport: viewport, tabIndex: 5)
        var y = viewport.minY + 2
        let cw = w - 8

        // 1. 25-Minute Pomodoro Focus Timer Card
        let pomoCard = Self.r(x, y, cw, 88)
        Self.fillRound(g, pomoCard, 14, eng.pomodoroActive ? peach : soft, eng.pomodoroActive ? accent : line, eng.pomodoroActive ? 1.5 : 1.0)
        let rem = eng.pomodoroActive ? eng.pomodoroRemaining : eng.pomodoroDuration
        let mins = Int(max(0, rem)) / 60
        let secs = Int(max(0, rem)) % 60
        write(g, "🍅 番茄钟专注陪伴", Self.r(x + 16, y + 12, 180, 20), 13.5, ink, bold: true, left: true)
        write(g, "已完成 \(eng.save.totalFocusSessions) 轮 · 专注完成奖励 🐟 +60 ✨ +1", Self.r(x + 16, y + 34, 250, 18), 11, muted, left: true)
        let elapsedRatio = eng.pomodoroActive ? (1.0 - max(0, min(1, eng.pomodoroRemaining / max(1, eng.pomodoroDuration)))) : 0.0
        progressBar(g, Self.r(x + 16, y + 60, 250, 8), value: elapsedRatio * 100.0, fillColor: eng.pomodoroActive ? green : accent)

        write(g, String(format: "%02d:%02d", mins, secs), Self.r(x + cw - 230, y + 16, 100, 56), 26, eng.pomodoroActive ? accentInk : ink, bold: true)
        btn(
            g,
            Self.r(x + cw - 118, y + 24, 102, 40),
            eng.pomodoroActive ? "停止专注" : "开始专注",
            "pomodoro",
            0,
            on: eng.pomodoroActive,
            primary: !eng.pomodoroActive,
            size: 13,
            radius: 11
        )
        y += 98

        // 2. Ambient ASMR Bar
        write(g, "环境白噪音 ASMR", Self.r(x, y, cw, 20), 12.5, ink, bold: true, left: true)
        y += 24
        let ambientLabels = AmbientSoundMode.allCases.map { $0.label }
        let ambientIdx = AmbientSoundMode.allCases.firstIndex(of: s.ambientMode) ?? 0
        bar(g, Self.r(x, y, cw, 38), ambientLabels, ambientIdx, "ambient", 12)
        y += 48

        // 3. Desktop Play Tool Selector
        write(g, "桌面逗猫互动工具", Self.r(x, y, cw, 20), 12.5, ink, bold: true, left: true)
        y += 24
        let tools = DesktopPlayTool.allCases
        let toolLabels = tools.map { tool in
            switch tool {
            case .none: return "普通指针"
            case .featherWand: return "羽毛逗猫棒"
            case .laserPointer: return "激光红点"
            case .throwFish: return "抛小鱼干"
            case .brush: return "顺毛梳"
            }
        }
        let toolIdx = tools.firstIndex(of: s.activeTool) ?? 0
        bar(g, Self.r(x, y, cw, 38), toolLabels, toolIdx, "playTool", 11.5)
        y += 48

        // 4. Event Frequency Selector
        write(g, "桌面突发事件频率（老鼠 / 飞蛾 / 快递盒 / 访客）", Self.r(x, y, cw, 20), 12.5, ink, bold: true, left: true)
        y += 24
        let freqs = EventFrequency.allCases
        let freqIdx = freqs.firstIndex(of: s.eventFrequency) ?? 1
        bar(g, Self.r(x, y, cw, 38), freqs.map { $0.label }, freqIdx, "eventFreq", 12)
        y += 48

        // 5. Feature Toggles (2×2 grid)
        write(g, "桌面行为与隐私开关", Self.r(x, y, cw, 20), 12.5, ink, bold: true, left: true)
        y += 24
        let tw = (cw - 8) * 0.5
        toggleRow(g, Self.r(x, y, tw, 42), "穿透模式 (Ghost)", "ghost", s.ghostMode)
        toggleRow(g, Self.r(x + tw + 8, y, tw, 42), "录屏与截屏隐身", "toggleCapture", s.hideFromCapture)
        y += 50
        toggleRow(g, Self.r(x, y, tw, 42), "允许爬窗口顶栏", "togglePerch", s.allowWindowPerch)
        toggleRow(g, Self.r(x + tw + 8, y, tw, 42), "30fps 省电模式", "toggleLowPower", s.lowPower30FPS)
        y += 54

        // 6. Volume Bar & Quit Button
        write(g, "音效音量", Self.r(x, y, 80, 38), 12.5, ink, bold: true, left: true)
        let curVolIdx = s.muted ? 0 : Self.volSteps.enumerated().min(by: { abs($0.element - s.volume) < abs($1.element - s.volume) })?.offset ?? 2
        bar(g, Self.r(x + 74, y, cw - 208, 38), ["静音", "25%", "50%", "75%", "100%"], curVolIdx, "volStep", 11.5)

        let quitRect = Self.r(x + cw - 124, y, 124, 38)
        let quitHover = isHover("quit", 0)
        Self.fillRound(g, quitRect, 10, quitHover ? warning : warning.withAlpha(dark ? 45 : 24), warning.withAlpha(160), 1.0)
        write(g, "退出桌面猫语", quitRect, 12.5, quitHover ? .white : warning, bold: true)
        addZone(quitRect, "quit", 0)
        y += 48

        endScrollArea(g, viewport: viewport, contentHeight: y - viewport.minY, tabIndex: 5)
    }

    // MARK: - Inline Adopt-New-Cat Modal Overlay

    func drawAdoptOverlay(_ g: CGContext) {
        guard let eng = engine else { return }
        // Dimmed backdrop covering right panel
        let scrim = Self.r(Self.rx - 6, 74, Self.rw + 12, 562)
        Self.fillRound(g, scrim, 16, ARGBColor(a: dark ? 175 : 120, r: 16, g: 18, b: 24), .clear, 0)
        addZone(scrim, "modalBg", 0)

        let card = Self.r(Self.rx + 28, 126, Self.rw - 56, 444)
        Self.fillRound(g, card.offsetBy(dx: 0, dy: 4), 18, ARGBColor(a: 42, r: 0, g: 0, b: 0), .clear, 0)
        Self.fillRound(g, card, 18, paper, line, 1.2)

        write(g, "🐾 领养新猫咪伙伴", Self.r(card.minX + 20, card.minY + 16, 260, 28), 17, ink, bold: true, left: true)
        write(g, "最多 5 只同屏生活 · 每只都有独立五维猫格", Self.r(card.minX + 20, card.minY + 44, card.width - 40, 20), 12, muted, left: true)

        // Name picker chips
        write(g, "1. 选择猫咪名字", Self.r(card.minX + 20, card.minY + 76, 200, 20), 12.5, ink, bold: true, left: true)
        let names = Self.presetAdoptNames
        let nCols = 6
        let nGap: CGFloat = 6
        let nW = (card.width - 40 - CGFloat(nCols - 1) * nGap) / CGFloat(nCols)
        for i in 0..<names.count {
            let col = i % nCols
            let row = i / nCols
            let rect = Self.r(card.minX + 20 + CGFloat(col) * (nW + nGap), card.minY + 102 + CGFloat(row) * 34, nW, 28)
            btn(g, rect, names[i], "adoptPickName", i, on: adoptNameIndex == i, size: 11.5, radius: 8)
        }

        // Skin picker (owned skins, up to 8 shown)
        write(g, "2. 选择初始花色", Self.r(card.minX + 20, card.minY + 180, 200, 20), 12.5, ink, bold: true, left: true)
        let ownedSkins = eng.save.ownedSkinIds.prefix(8)
        let sCols = 4
        let sGap: CGFloat = 8
        let sW = (card.width - 40 - CGFloat(sCols - 1) * sGap) / CGFloat(sCols)
        let sH: CGFloat = 80
        for (idx, sid) in ownedSkins.enumerated() {
            let col = idx % sCols
            let row = idx / sCols
            let sx = card.minX + 20 + CGFloat(col) * (sW + sGap)
            let sy = card.minY + 206 + CGFloat(row) * (sH + 8)
            let tile = Self.r(sx, sy, sW, sH)
            let on = (adoptSkinId == sid)
            let hover = isHover("adoptPickSkin", idx, key: sid)
            Self.fillRound(g, tile, 11, (on || hover) ? peach : soft, (on || hover) ? accent : line, on ? 1.6 : 1.0)
            drawSkinPortrait(g, skinId: sid, customSkin: nil, box: Self.r(tile.midX - 24, sy + 4, 48, 48))
            write(g, Catalog.skin(id: sid).name, Self.r(sx + 4, sy + 54, sW - 8, 20), 10.5, on ? accentInk : ink, bold: on)
            addZone(tile, "adoptPickSkin", idx, key: sid)
        }

        // Confirm / Cancel footer
        let cancelRect = Self.r(card.minX + 20, card.maxY - 56, 130, 38)
        let confirmRect = Self.r(card.maxX - 180, card.maxY - 56, 160, 38)
        btn(g, cancelRect, "取消", "adoptCancel", 0, size: 13)
        let chosenName = names[adoptNameIndex % names.count]
        btn(g, confirmRect, "确认领养【\(chosenName)】", "adoptConfirm", 0, primary: true, size: 13)
    }

    // MARK: - Display Helpers

    private func furnitureEmoji(_ id: String) -> String {
        switch id {
        case "food_bowl": return "🥣"
        case "auto_feeder": return "🤖"
        case "water_fountain": return "💧"
        case "cozy_bed": return "☁️"
        case "cardboard_box": return "📦"
        case "scratch_post": return "🪵"
        case "cat_tree": return "🌴"
        case "robot_vacuum": return "🛸"
        case "fish_tank": return "🐠"
        case "radiator_sun": return "☀️"
        case "litter_box": return "🪣"
        case "auto_litter": return "✨"
        case "typing_desk": return "⌨️"
        default: return "🏠"
        }
    }

    private func categoryLabel(_ cat: FurnitureCategory) -> String {
        switch cat {
        case .feed: return "食盆"
        case .rest: return "休憩"
        case .play: return "玩乐"
        case .hygiene: return "卫生"
        case .autoFacility: return "自动"
        case .work: return "工作"
        }
    }
}

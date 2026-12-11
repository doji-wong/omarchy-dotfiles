.pragma library

var PRESET_ORDER = ["2x2", "3x2", "4x2", "3x3"]

var PRESETS = {
    "2x2": { id: "2x2", label: "2×2", cols: 2, rows: 2, width: 560, height: 332 },
    "3x2": { id: "3x2", label: "3×2", cols: 3, rows: 2, width: 720, height: 332 },
    "4x2": { id: "4x2", label: "4×2", cols: 4, rows: 2, width: 860, height: 332 },
    "3x3": { id: "3x3", label: "3×3", cols: 3, rows: 3, width: 740, height: 436 }
}

var CARDS = [
    { id: "system",        title: "System",          iconGlyph: "\uE322", supportsWide: true, supportsTall: true, description: "CPU, GPU, RAM & Temp rings" },
    { id: "ai",            title: "AI Agent Usage",  iconGlyph: "\uE6E1", supportsWide: true, supportsTall: true, description: "Session & weekly quota usage" },
    { id: "notification",  title: "Notification",    iconGlyph: "\uE7F4", supportsWide: true, supportsTall: true, description: "Unread alerts & DND state" },
    { id: "music",         title: "Now playing",     iconGlyph: "\uE405", supportsWide: true, supportsTall: true, description: "MPRIS track & transport" },
    { id: "bluetooth",     title: "Bluetooth",       iconGlyph: "\uE1A7", supportsWide: true, supportsTall: true, description: "Radio & connected devices" },
    { id: "network",       title: "Network",         iconGlyph: "\uF065", supportsWide: true, supportsTall: true, description: "Wi-Fi / LAN & live rates" },
    { id: "focus",         title: "Flight Focus",    iconGlyph: "flight", supportsWide: true, supportsTall: true, description: "Flight-route focus timer" },
    { id: "clock_calendar",title: "Clock & Calendar",iconGlyph: "schedule", supportsWide: true, supportsTall: true, description: "Analog/dot clock, week & agenda" },
    { id: "weather",       title: "Weather",         iconGlyph: "cloud",  supportsWide: true, supportsTall: true, description: "Current conditions & temp" },
    { id: "audio",         title: "Audio & Display", iconGlyph: "graphic_eq", supportsWide: true, supportsTall: true, description: "Volume, mute & brightness" },
    { id: "akko",          title: "Akko 5075B",      iconGlyph: "keyboard",   supportsWide: true, supportsTall: true, description: "Keyboard battery & RGB" },
    { id: "soundcore",     title: "Soundcore Q20i",  iconGlyph: "headphones", supportsWide: true, supportsTall: true, description: "Headset battery & ANC mode" },
    { id: "plugins_strip", title: "Quick Plugins",   iconGlyph: "apps",   supportsWide: true, supportsTall: true, description: "Bar plugin quick capsules" }
]

function presetInfo(presetId) {
    return PRESETS[presetId] || PRESETS["3x2"]
}

function presetWidth(presetId) {
    return presetInfo(presetId).width
}

function presetHeight(presetId) {
    return presetInfo(presetId).height
}

function cardMeta(cardId) {
    for (var i = 0; i < CARDS.length; i++) {
        if (CARDS[i].id === cardId) return CARDS[i]
    }
    return null
}

function defaultLayout() {
    return {
        version: 1,
        preset: "3x2",
        items: [
            { id: "system",       col: 0, row: 0, colSpan: 1, rowSpan: 1 },
            { id: "ai",           col: 1, row: 0, colSpan: 1, rowSpan: 1 },
            { id: "network",      col: 2, row: 0, colSpan: 1, rowSpan: 1 },
            { id: "focus",        col: 0, row: 1, colSpan: 1, rowSpan: 1 },
            { id: "music",        col: 1, row: 1, colSpan: 1, rowSpan: 1 },
            { id: "bluetooth",    col: 2, row: 1, colSpan: 1, rowSpan: 1 }
        ]
    }
}

function cloneLayout(layout) {
    var base = layout || defaultLayout()
    var p = PRESETS[base.preset] ? base.preset : "3x2"
    var items = []
    var src = Array.isArray(base.items) ? base.items : []
    for (var i = 0; i < src.length; i++) {
        var it = src[i]
        items.push({
            id: String(it.id),
            col: Number(it.col) | 0,
            row: Number(it.row) | 0,
            colSpan: Math.max(1, Math.min(2, Number(it.colSpan) || 1)),
            rowSpan: Math.max(1, Math.min(2, Number(it.rowSpan) || 1))
        })
    }
    return {
        version: 1,
        preset: p,
        items: items
    }
}

function rectsOverlap(ax, ay, aw, ah, bx, by, bw, bh) {
    return ax < bx + bw && ax + aw > bx && ay < by + bh && ay + ah > by
}

function canPlace(items, cols, rows, col, row, colSpan, rowSpan, ignoreIds) {
    if (col < 0 || row < 0 || colSpan < 1 || rowSpan < 1) return false
    if (col + colSpan > cols || row + rowSpan > rows) return false
    var ignore = ignoreIds || []
    for (var i = 0; i < items.length; i++) {
        var it = items[i]
        if (ignore.indexOf(it.id) >= 0) continue
        if (rectsOverlap(col, row, colSpan, rowSpan, it.col, it.row, it.colSpan, it.rowSpan))
            return false
    }
    return true
}

function firstFreeCell(items, cols, rows) {
    for (var r = 0; r < rows; r++) {
        for (var c = 0; c < cols; c++) {
            if (canPlace(items, cols, rows, c, r, 1, 1, null))
                return { col: c, row: r }
        }
    }
    return null
}

function sanitizeLayout(raw) {
    if (!raw || typeof raw !== "object") return defaultLayout()
    var presetId = (typeof raw.preset === "string" && PRESETS[raw.preset]) ? raw.preset : "3x2"
    var p = presetInfo(presetId)
    var src = Array.isArray(raw.items) ? raw.items : null
    if (!src) return defaultLayout()

    var placed = []
    var seen = {}
    for (var i = 0; i < src.length; i++) {
        var entry = src[i]
        if (!entry || typeof entry !== "object") continue
        var id = String(entry.id || "")
        if (!cardMeta(id) || seen[id]) continue

        var col = Math.floor(Number(entry.col))
        var row = Math.floor(Number(entry.row))
        var cs = Math.max(1, Math.min(2, Math.floor(Number(entry.colSpan) || 1)))
        var rs = Math.max(1, Math.min(2, Math.floor(Number(entry.rowSpan) || 1)))

        if (!isFinite(col) || !isFinite(row)) continue

        if (canPlace(placed, p.cols, p.rows, col, row, cs, rs, null)) {
            placed.push({ id: id, col: col, row: row, colSpan: cs, rowSpan: rs })
            seen[id] = true
        } else if (canPlace(placed, p.cols, p.rows, col, row, 1, 1, null)) {
            placed.push({ id: id, col: col, row: row, colSpan: 1, rowSpan: 1 })
            seen[id] = true
        } else {
            var free = firstFreeCell(placed, p.cols, p.rows)
            if (free) {
                placed.push({ id: id, col: free.col, row: free.row, colSpan: 1, rowSpan: 1 })
                seen[id] = true
            }
        }
    }

    if (placed.length === 0 && src.length > 0) return defaultLayout()

    return {
        version: 1,
        preset: presetId,
        items: placed
    }
}

function buildCellMap(layout) {
    var clean = sanitizeLayout(layout)
    var p = presetInfo(clean.preset)
    var grid = []
    for (var r = 0; r < p.rows; r++) {
        var rowArr = []
        for (var c = 0; c < p.cols; c++) {
            rowArr.push({ col: c, row: r, occupied: false, ownerId: "", isAnchor: false })
        }
        grid.push(rowArr)
    }

    for (var i = 0; i < clean.items.length; i++) {
        var it = clean.items[i]
        for (var rr = it.row; rr < it.row + it.rowSpan; rr++) {
            for (var cc = it.col; cc < it.col + it.colSpan; cc++) {
                if (rr >= 0 && rr < p.rows && cc >= 0 && cc < p.cols) {
                    grid[rr][cc].occupied = true
                    grid[rr][cc].ownerId = it.id
                    grid[rr][cc].isAnchor = (rr === it.row && cc === it.col)
                }
            }
        }
    }

    var emptyCells = []
    for (var er = 0; er < p.rows; er++) {
        for (var ec = 0; ec < p.cols; ec++) {
            if (!grid[er][ec].occupied)
                emptyCells.push({ col: ec, row: er })
        }
    }

    return {
        preset: p,
        items: clean.items,
        grid: grid,
        emptyCells: emptyCells
    }
}

function unplacedCards(layout) {
    var clean = sanitizeLayout(layout)
    var placedIds = {}
    for (var i = 0; i < clean.items.length; i++) placedIds[clean.items[i].id] = true
    var out = []
    for (var j = 0; j < CARDS.length; j++) {
        if (!placedIds[CARDS[j].id]) out.push(CARDS[j])
    }
    return out
}

function findItemIndex(items, cardId) {
    for (var i = 0; i < items.length; i++) {
        if (items[i].id === cardId) return i
    }
    return -1
}

function bestFitSpan(items, cols, rows, col, row, wantCs, wantRs, forbiddenCol, forbiddenRow) {
    var candidates = [
        [wantCs, wantRs],
        [wantCs, 1],
        [1, wantRs],
        [1, 1]
    ]
    for (var i = 0; i < candidates.length; i++) {
        var cs = candidates[i][0]
        var rs = candidates[i][1]
        if (!canPlace(items, cols, rows, col, row, cs, rs, null)) continue
        if (forbiddenCol !== undefined && forbiddenRow !== undefined && forbiddenCol >= 0 && forbiddenRow >= 0) {
            if (rectsOverlap(col, row, cs, rs, forbiddenCol, forbiddenRow, 1, 1))
                continue
        }
        return [cs, rs]
    }
    return null
}

function moveOrSwap(layout, sourceId, targetCol, targetRow) {
    if (!cardMeta(sourceId)) return sanitizeLayout(layout)
    var next = cloneLayout(layout)
    var p = presetInfo(next.preset)
    if (targetCol < 0 || targetCol >= p.cols || targetRow < 0 || targetRow >= p.rows)
        return next

    var map = buildCellMap(next)
    var targetCell = map.grid[targetRow][targetCol]
    var srcIdx = findItemIndex(next.items, sourceId)

    // Dragging an unplaced catalog card onto the grid
    if (srcIdx < 0) {
        if (!targetCell.occupied) {
            next.items.push({ id: sourceId, col: targetCol, row: targetRow, colSpan: 1, rowSpan: 1 })
            return sanitizeLayout(next)
        }
        // Replace target card with catalog card at target's anchor
        var replIdx = findItemIndex(next.items, targetCell.ownerId)
        if (replIdx >= 0) {
            var oldItem = next.items[replIdx]
            next.items[replIdx] = {
                id: sourceId,
                col: oldItem.col,
                row: oldItem.row,
                colSpan: oldItem.colSpan,
                rowSpan: oldItem.rowSpan
            }
        }
        return sanitizeLayout(next)
    }

    var src = next.items[srcIdx]

    // Target cell is empty: move source card there, clamping span only if needed
    if (!targetCell.occupied) {
        var othersForEmpty = []
        for (var i = 0; i < next.items.length; i++) {
            if (i !== srcIdx) othersForEmpty.push(next.items[i])
        }
        var fitEmpty = bestFitSpan(othersForEmpty, p.cols, p.rows, targetCol, targetRow, src.colSpan, src.rowSpan)
        if (fitEmpty) {
            src.col = targetCol
            src.row = targetRow
            src.colSpan = fitEmpty[0]
            src.rowSpan = fitEmpty[1]
        }
        return sanitizeLayout(next)
    }

    var targetId = targetCell.ownerId
    if (targetId === sourceId) return next

    var tgtIdx = findItemIndex(next.items, targetId)
    if (tgtIdx < 0) return next
    var tgt = next.items[tgtIdx]

    var sCol = src.col, sRow = src.row, sCS = src.colSpan, sRS = src.rowSpan
    var tCol = tgt.col, tRow = tgt.row, tCS = tgt.colSpan, tRS = tgt.rowSpan

    var others = []
    for (var j = 0; j < next.items.length; j++) {
        if (j !== srcIdx && j !== tgtIdx) others.push(next.items[j])
    }

    // Place source at target's anchor while keeping (sCol, sRow) open for target
    var srcFit = bestFitSpan(others, p.cols, p.rows, tCol, tRow, sCS, sRS, sCol, sRow)
    if (!srcFit) return next

    var placedSrc = { id: src.id, col: tCol, row: tRow, colSpan: srcFit[0], rowSpan: srcFit[1] }
    var tgtFit = bestFitSpan(others.concat([placedSrc]), p.cols, p.rows, sCol, sRow, tCS, tRS)
    if (!tgtFit) return next

    src.col = placedSrc.col
    src.row = placedSrc.row
    src.colSpan = placedSrc.colSpan
    src.rowSpan = placedSrc.rowSpan

    tgt.col = sCol
    tgt.row = sRow
    tgt.colSpan = tgtFit[0]
    tgt.rowSpan = tgtFit[1]

    return sanitizeLayout(next)
}

function canSetItemSpan(layout, cardId, colSpan, rowSpan) {
    var next = cloneLayout(layout)
    var p = presetInfo(next.preset)
    var idx = findItemIndex(next.items, cardId)
    if (idx < 0) return false
    var it = next.items[idx]
    var cs = Math.max(1, Math.min(2, colSpan))
    var rs = Math.max(1, Math.min(2, rowSpan))
    return canPlace(next.items, p.cols, p.rows, it.col, it.row, cs, rs, [cardId])
}

function setItemSpan(layout, cardId, colSpan, rowSpan) {
    var next = cloneLayout(layout)
    var p = presetInfo(next.preset)
    var idx = findItemIndex(next.items, cardId)
    if (idx < 0) return next
    var it = next.items[idx]
    var cs = Math.max(1, Math.min(2, colSpan))
    var rs = Math.max(1, Math.min(2, rowSpan))
    if (canPlace(next.items, p.cols, p.rows, it.col, it.row, cs, rs, [cardId])) {
        it.colSpan = cs
        it.rowSpan = rs
    }
    return sanitizeLayout(next)
}

function addItem(layout, cardId, col, row) {
    if (!cardMeta(cardId)) return sanitizeLayout(layout)
    var next = cloneLayout(layout)
    if (findItemIndex(next.items, cardId) >= 0) return next
    var p = presetInfo(next.preset)

    if (col !== undefined && row !== undefined && col >= 0 && row >= 0) {
        if (canPlace(next.items, p.cols, p.rows, col, row, 1, 1, null)) {
            next.items.push({ id: cardId, col: col, row: row, colSpan: 1, rowSpan: 1 })
            return sanitizeLayout(next)
        }
    }

    var free = firstFreeCell(next.items, p.cols, p.rows)
    if (!free) return next
    next.items.push({ id: cardId, col: free.col, row: free.row, colSpan: 1, rowSpan: 1 })
    return sanitizeLayout(next)
}

function removeItem(layout, cardId) {
    var next = cloneLayout(layout)
    var filtered = []
    for (var i = 0; i < next.items.length; i++) {
        if (next.items[i].id !== cardId) filtered.push(next.items[i])
    }
    next.items = filtered
    return sanitizeLayout(next)
}

function changePreset(layout, newPresetId) {
    if (!PRESETS[newPresetId]) return sanitizeLayout(layout)
    var cur = cloneLayout(layout)
    if (cur.preset === newPresetId) return cur

    var p = presetInfo(newPresetId)
    // Sort existing items in reading order (row, then col) before packing into new grid
    var ordered = cur.items.slice().sort(function(a, b) {
        if (a.row !== b.row) return a.row - b.row
        return a.col - b.col
    })

    var placed = []
    for (var i = 0; i < ordered.length; i++) {
        var it = ordered[i]
        // Keep exact coords & span if they fit cleanly in the new grid
        if (canPlace(placed, p.cols, p.rows, it.col, it.row, it.colSpan, it.rowSpan, null)) {
            placed.push({ id: it.id, col: it.col, row: it.row, colSpan: it.colSpan, rowSpan: it.rowSpan })
        } else if (canPlace(placed, p.cols, p.rows, it.col, it.row, 1, 1, null)) {
            placed.push({ id: it.id, col: it.col, row: it.row, colSpan: 1, rowSpan: 1 })
        } else {
            var free = firstFreeCell(placed, p.cols, p.rows)
            if (free) {
                placed.push({ id: it.id, col: free.col, row: free.row, colSpan: 1, rowSpan: 1 })
            }
        }
    }

    return sanitizeLayout({
        version: 1,
        preset: newPresetId,
        items: placed
    })
}

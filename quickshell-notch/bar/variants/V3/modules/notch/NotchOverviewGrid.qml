import QtQuick
import QtQuick.Layouts
import ".."
import "NotchOverviewCatalog.js" as NotchCatalog

Item {
    id: overviewGrid

    required property var root
    required property var drawer

    readonly property var layoutData: root.notchOverviewLayout
    readonly property var cellMap: NotchCatalog.buildCellMap(layoutData)
    readonly property var presetInfo: cellMap.preset
    readonly property var placedItems: cellMap.items
    readonly property var emptyCells: cellMap.emptyCells
    readonly property var unplacedList: NotchCatalog.unplacedCards(layoutData)
    readonly property bool editMode: root.notchOverviewEditMode

    readonly property int gridCols: presetInfo.cols
    readonly property int gridRows: presetInfo.rows
    readonly property int gridGap: 10

    readonly property real cellW: gridCols > 0
        ? Math.max(40, (gridArea.width - (gridCols - 1) * gridGap) / gridCols)
        : 100
    readonly property real cellH: gridRows > 0
        ? Math.max(40, (gridArea.height - (gridRows - 1) * gridGap) / gridRows)
        : 100

    // Drag-and-drop state
    property bool dragging: false
    property bool dragFromCatalog: false
    property string dragCardId: ""
    property int dragColSpan: 1
    property int dragRowSpan: 1
    property real dragOffsetX: 0
    property real dragOffsetY: 0
    property real ghostX: 0
    property real ghostY: 0
    property real ghostW: 160
    property real ghostH: 110
    property int dropCol: -1
    property int dropRow: -1
    property string dropTargetId: ""

    // Optional targeted empty cell when clicking "+" on an empty slot
    property int selectedEmptyCol: -1
    property int selectedEmptyRow: -1

    ListModel { id: placedModel }

    function syncPlacedModel() {
        var items = overviewGrid.placedItems
        var byId = {}
        for (var i = 0; i < items.length; i++) byId[items[i].id] = items[i]

        for (var j = placedModel.count - 1; j >= 0; j--) {
            if (!byId[placedModel.get(j).cardId])
                placedModel.remove(j, 1)
        }

        var present = {}
        for (var k = 0; k < placedModel.count; k++) {
            var id = placedModel.get(k).cardId
            present[id] = true
            var next = byId[id]
            if (placedModel.get(k).col !== next.col) placedModel.setProperty(k, "col", next.col)
            if (placedModel.get(k).row !== next.row) placedModel.setProperty(k, "row", next.row)
            if (placedModel.get(k).colSpan !== next.colSpan) placedModel.setProperty(k, "colSpan", next.colSpan)
            if (placedModel.get(k).rowSpan !== next.rowSpan) placedModel.setProperty(k, "rowSpan", next.rowSpan)
        }

        for (var m = 0; m < items.length; m++) {
            var it = items[m]
            if (!present[it.id]) {
                placedModel.append({
                    cardId: it.id,
                    col: it.col,
                    row: it.row,
                    colSpan: it.colSpan,
                    rowSpan: it.rowSpan
                })
            }
        }
    }

    onPlacedItemsChanged: syncPlacedModel()
    onEditModeChanged: {
        if (!editMode) {
            cancelDrag()
            selectedEmptyCol = -1
            selectedEmptyRow = -1
        }
    }
    Component.onCompleted: syncPlacedModel()

    function cellAt(gx, gy) {
        if (gx < 0 || gy < 0 || gx > gridArea.width || gy > gridArea.height)
            return null
        var stepX = cellW + gridGap
        var stepY = cellH + gridGap
        var c = Math.floor(gx / stepX)
        var r = Math.floor(gy / stepY)
        if (c < 0 || c >= gridCols || r < 0 || r >= gridRows) return null
        return { col: c, row: r }
    }

    function beginDrag(sourceItem, localX, localY, cardId, fromCatalog) {
        var topLeft = sourceItem.mapToItem(overviewGrid, 0, 0)
        var ptr = sourceItem.mapToItem(overviewGrid, localX, localY)
        dragFromCatalog = !!fromCatalog
        dragCardId = cardId
        dragColSpan = (!dragFromCatalog && sourceItem.colSpan) ? sourceItem.colSpan : 1
        dragRowSpan = (!dragFromCatalog && sourceItem.rowSpan) ? sourceItem.rowSpan : 1
        ghostW = dragFromCatalog ? Math.round(cellW) : Math.round(sourceItem.width)
        ghostH = dragFromCatalog ? Math.round(cellH) : Math.round(sourceItem.height)
        dragOffsetX = dragFromCatalog ? Math.round(ghostW / 2) : (ptr.x - topLeft.x)
        dragOffsetY = dragFromCatalog ? Math.round(ghostH / 2) : (ptr.y - topLeft.y)
        ghostX = ptr.x - dragOffsetX
        ghostY = ptr.y - dragOffsetY
        dropCol = -1
        dropRow = -1
        dropTargetId = ""
        dragging = true
    }

    function moveDrag(sourceItem, localX, localY) {
        if (!dragging) return
        var ptr = sourceItem.mapToItem(overviewGrid, localX, localY)
        ghostX = ptr.x - dragOffsetX
        ghostY = ptr.y - dragOffsetY

        var gp = overviewGrid.mapToItem(gridArea, ptr.x, ptr.y)
        var hit = cellAt(gp.x, gp.y)
        if (!hit) {
            dropCol = -1
            dropRow = -1
            dropTargetId = ""
            return
        }
        dropCol = hit.col
        dropRow = hit.row
        var cell = cellMap.grid[hit.row][hit.col]
        dropTargetId = cell ? cell.ownerId : ""
    }

    function endDrag() {
        if (!dragging) return
        if (dropCol >= 0 && dropRow >= 0 && dragCardId !== "") {
            root.moveOrSwapOverviewCard(dragCardId, dropCol, dropRow)
            selectedEmptyCol = -1
            selectedEmptyRow = -1
        }
        cancelDrag()
    }

    function cancelDrag() {
        dragging = false
        dragFromCatalog = false
        dragCardId = ""
        dropCol = -1
        dropRow = -1
        dropTargetId = ""
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 10

        // ── BENTO GRID CANVAS ──
        Item {
            id: gridArea
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Empty Slot Drop Targets (visible in Edit Mode; act as visual spacers otherwise)
            Repeater {
                model: overviewGrid.emptyCells
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool isTarget: overviewGrid.dragging
                        && overviewGrid.dropCol === modelData.col
                        && overviewGrid.dropRow === modelData.row
                    readonly property bool isSelected: overviewGrid.selectedEmptyCol === modelData.col
                        && overviewGrid.selectedEmptyRow === modelData.row

                    visible: overviewGrid.editMode
                    x: Math.round(modelData.col * (overviewGrid.cellW + overviewGrid.gridGap))
                    y: Math.round(modelData.row * (overviewGrid.cellH + overviewGrid.gridGap))
                    width: Math.round(overviewGrid.cellW)
                    height: Math.round(overviewGrid.cellH)
                    radius: 15
                    color: isTarget
                        ? Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, 0.16)
                        : (isSelected
                            ? Qt.rgba(drawer.accent.r, drawer.accent.g, drawer.accent.b, 0.10)
                            : (emptyMa.containsMouse
                                ? Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, 0.05)
                                : "transparent"))
                    border.width: isTarget || isSelected ? 2 : 1
                    border.color: (isTarget || isSelected)
                        ? drawer.accent
                        : Qt.rgba(drawer.ink.r, drawer.ink.g, drawer.ink.b, emptyMa.containsMouse ? 0.28 : 0.14)

                    Behavior on color { ColorAnimation { duration: 120 } }
                    Behavior on border.color { ColorAnimation { duration: 120 } }

                    Column {
                        anchors.centerIn: parent
                        spacing: 3
                        opacity: emptyMa.containsMouse || isSelected || isTarget ? 0.95 : 0.65

                        IconText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: "add"
                            font.pixelSize: 18
                            color: (isTarget || isSelected) ? drawer.accent : drawer.muted
                        }

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            textFormat: Text.PlainText
                            text: isSelected ? "Pick below" : "Empty slot"
                            color: (isTarget || isSelected) ? drawer.accent : drawer.subMuted
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }
                    }

                    MouseArea {
                        id: emptyMa
                        anchors.fill: parent
                        enabled: overviewGrid.editMode && !overviewGrid.dragging
                        hoverEnabled: enabled
                        cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            if (overviewGrid.selectedEmptyCol === modelData.col
                                    && overviewGrid.selectedEmptyRow === modelData.row) {
                                overviewGrid.selectedEmptyCol = -1
                                overviewGrid.selectedEmptyRow = -1
                            } else {
                                overviewGrid.selectedEmptyCol = modelData.col
                                overviewGrid.selectedEmptyRow = modelData.row
                            }
                        }
                    }
                }
            }

            // Placed Overview Cards (stable delegates for smooth position/span animations)
            Repeater {
                model: placedModel
                delegate: Item {
                    id: cardSlot
                    required property string cardId
                    required property int col
                    required property int row
                    required property int colSpan
                    required property int rowSpan

                    x: Math.round(cardSlot.col * (overviewGrid.cellW + overviewGrid.gridGap))
                    y: Math.round(cardSlot.row * (overviewGrid.cellH + overviewGrid.gridGap))
                    width: Math.round(cardSlot.colSpan * overviewGrid.cellW + (cardSlot.colSpan - 1) * overviewGrid.gridGap)
                    height: Math.round(cardSlot.rowSpan * overviewGrid.cellH + (cardSlot.rowSpan - 1) * overviewGrid.gridGap)

                    Behavior on x { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                    Behavior on y { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                    Behavior on width { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }
                    Behavior on height { NumberAnimation { duration: 190; easing.type: Easing.OutCubic } }

                    NotchOverviewCard {
                        id: cardDelegate
                        anchors.fill: parent
                        root: overviewGrid.root
                        drawer: overviewGrid.drawer
                        cardId: cardSlot.cardId
                        gridCol: cardSlot.col
                        gridRow: cardSlot.row
                        colSpan: cardSlot.colSpan
                        rowSpan: cardSlot.rowSpan
                        editMode: overviewGrid.editMode
                        isDragSource: overviewGrid.dragging && overviewGrid.dragCardId === cardSlot.cardId
                        isDropTarget: overviewGrid.dragging
                            && overviewGrid.dropTargetId === cardSlot.cardId
                            && overviewGrid.dragCardId !== cardSlot.cardId
                        canExpandW: {
                            void(overviewGrid.layoutData)
                            return NotchCatalog.canSetItemSpan(overviewGrid.layoutData, cardSlot.cardId, 2, cardSlot.rowSpan)
                        }
                        canExpandH: {
                            void(overviewGrid.layoutData)
                            return NotchCatalog.canSetItemSpan(overviewGrid.layoutData, cardSlot.cardId, cardSlot.colSpan, 2)
                        }

                        onDragStarted: function(src, lx, ly, cid) {
                            overviewGrid.beginDrag(src, lx, ly, cid, false)
                        }
                        onDragMoved: function(lx, ly) {
                            overviewGrid.moveDrag(cardDelegate, lx, ly)
                        }
                        onDragEnded: overviewGrid.endDrag()
                        onDragCanceled: overviewGrid.cancelDrag()

                        onToggleWidthSpanRequested: function(cid) {
                            var nextW = cardSlot.colSpan > 1 ? 1 : 2
                            overviewGrid.root.setOverviewCardSpan(cid, nextW, cardSlot.rowSpan)
                        }
                        onToggleHeightSpanRequested: function(cid) {
                            var nextH = cardSlot.rowSpan > 1 ? 1 : 2
                            overviewGrid.root.setOverviewCardSpan(cid, cardSlot.colSpan, nextH)
                        }
                        onRemoveRequested: function(cid) {
                            overviewGrid.root.removeOverviewCard(cid)
                        }
                    }
                }
            }
        }

        // ── EDIT MODE BOTTOM DOCK (Presets, Unplaced Catalog, Reset, Done) ──
        Rectangle {
            visible: overviewGrid.editMode
            Layout.fillWidth: true
            Layout.preferredHeight: 84
            radius: 14
            color: drawer.cardBg
            border.width: 1
            border.color: drawer.cardBorder

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 8

                // Row 1: Grid Preset Selector + Reset / Done
                RowLayout {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    spacing: 6

                    Text {
                        textFormat: Text.PlainText
                        text: "Grid"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                        font.weight: Font.DemiBold
                    }

                    Row {
                        spacing: 4
                        Repeater {
                            model: NotchCatalog.PRESET_ORDER
                            delegate: Rectangle {
                                required property string modelData
                                readonly property var pInfo: NotchCatalog.presetInfo(modelData)
                                readonly property bool active: overviewGrid.presetInfo.id === modelData
                                height: 24
                                width: presetLbl.implicitWidth + 14
                                radius: 8
                                color: active
                                    ? drawer.segmentThumbBg
                                    : (pmMa.containsMouse ? drawer.pillHover : drawer.pillBg)
                                border.width: 1
                                border.color: active ? Qt.rgba(1, 1, 1, drawer.pitchBlack ? 0.14 : 0.0) : drawer.pillRim

                                Text {
                                    id: presetLbl
                                    anchors.centerIn: parent
                                    textFormat: Text.PlainText
                                    text: parent.pInfo.label
                                    color: active ? drawer.segmentThumbText : drawer.ink
                                    font.family: "Adwaita Sans"
                                    font.pixelSize: 10
                                    font.weight: active ? Font.DemiBold : Font.Medium
                                }

                                MouseArea {
                                    id: pmMa
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: overviewGrid.root.setOverviewGridPreset(modelData)
                                }
                            }
                        }
                    }

                    Item { Layout.fillWidth: true; Layout.preferredHeight: 1 }

                    Text {
                        visible: overviewGrid.emptyCells.length === 0 && overviewGrid.unplacedList.length > 0
                        textFormat: Text.PlainText
                        text: "Drag onto a card to replace"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 10
                    }

                    Rectangle {
                        height: 24
                        width: resetLbl.implicitWidth + 16
                        radius: 8
                        color: resetDockMa.containsMouse ? drawer.pillHover : drawer.pillBg
                        border.width: 1
                        border.color: drawer.pillRim

                        Text {
                            id: resetLbl
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Reset"
                            color: drawer.ink
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Medium
                        }

                        MouseArea {
                            id: resetDockMa
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: overviewGrid.root.resetOverviewLayout()
                        }
                    }

                    Rectangle {
                        height: 24
                        width: doneLbl.implicitWidth + 18
                        radius: 8
                        color: drawer.accent

                        Text {
                            id: doneLbl
                            anchors.centerIn: parent
                            textFormat: Text.PlainText
                            text: "Done"
                            color: drawer.onAccent
                            font.family: "Adwaita Sans"
                            font.pixelSize: 10
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: overviewGrid.root.setNotchOverviewEditMode(false)
                        }
                    }
                }

                // Row 2: Unplaced Cards Strip (click to add or drag onto grid)
                Item {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 28

                    Text {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: overviewGrid.unplacedList.length === 0
                        textFormat: Text.PlainText
                        text: "All overview cards are placed on the grid"
                        color: drawer.subMuted
                        font.family: "Adwaita Sans"
                        font.pixelSize: 11
                    }

                    Flickable {
                        anchors.fill: parent
                        visible: overviewGrid.unplacedList.length > 0
                        contentWidth: catalogRow.implicitWidth
                        contentHeight: height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Row {
                            id: catalogRow
                            height: parent.height
                            spacing: 6

                            Repeater {
                                model: overviewGrid.unplacedList
                                delegate: Rectangle {
                                    id: catChip
                                    required property var modelData
                                    readonly property bool canClickAdd: overviewGrid.emptyCells.length > 0

                                    height: 26
                                    width: chipInner.implicitWidth + 14
                                    radius: 9
                                    color: chipMa.containsMouse ? drawer.pillHover : drawer.pillBg
                                    border.width: 1
                                    border.color: (overviewGrid.selectedEmptyCol >= 0 && canClickAdd)
                                        ? drawer.accent
                                        : drawer.pillRim

                                    Row {
                                        id: chipInner
                                        anchors.centerIn: parent
                                        spacing: 5

                                        IconText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: catChip.modelData.iconGlyph
                                            font.pixelSize: 13
                                            color: drawer.ink
                                        }

                                        Text {
                                            anchors.verticalCenter: parent.verticalCenter
                                            textFormat: Text.PlainText
                                            text: catChip.modelData.title
                                            color: drawer.ink
                                            font.family: "Adwaita Sans"
                                            font.pixelSize: 10
                                            font.weight: Font.Medium
                                        }

                                        IconText {
                                            visible: catChip.canClickAdd
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "add"
                                            font.pixelSize: 12
                                            color: drawer.accent
                                        }
                                    }

                                    MouseArea {
                                        id: chipMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        preventStealing: true
                                        cursorShape: Qt.OpenHandCursor
                                        property real pressX: 0
                                        property real pressY: 0
                                        property bool movedFar: false

                                        onPressed: function(mouse) {
                                            pressX = mouse.x
                                            pressY = mouse.y
                                            movedFar = false
                                        }
                                        onPositionChanged: function(mouse) {
                                            if (!pressed) return
                                            if (!movedFar && (Math.abs(mouse.x - pressX) > 6 || Math.abs(mouse.y - pressY) > 6)) {
                                                movedFar = true
                                                overviewGrid.beginDrag(catChip, mouse.x, mouse.y, catChip.modelData.id, true)
                                            }
                                            if (movedFar) {
                                                overviewGrid.moveDrag(catChip, mouse.x, mouse.y)
                                            }
                                        }
                                        onReleased: {
                                            var grid = overviewGrid
                                            var cid = catChip.modelData.id
                                            var canAdd = catChip.canClickAdd
                                            var wasMoved = movedFar
                                            movedFar = false
                                            if (wasMoved) {
                                                grid.endDrag()
                                            } else if (canAdd) {
                                                var targetCol = grid.selectedEmptyCol
                                                var targetRow = grid.selectedEmptyRow
                                                grid.selectedEmptyCol = -1
                                                grid.selectedEmptyRow = -1
                                                if (targetCol >= 0 && targetRow >= 0) {
                                                    grid.root.addOverviewCard(cid, targetCol, targetRow)
                                                } else {
                                                    grid.root.addOverviewCard(cid)
                                                }
                                            }
                                        }
                                        onCanceled: {
                                            if (movedFar) overviewGrid.cancelDrag()
                                            movedFar = false
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // ── FLOATING DRAG GHOST ──
    Loader {
        id: ghostLoader
        active: overviewGrid.dragging && overviewGrid.dragCardId !== ""
        x: Math.round(overviewGrid.ghostX)
        y: Math.round(overviewGrid.ghostY)
        width: Math.round(overviewGrid.ghostW)
        height: Math.round(overviewGrid.ghostH)
        z: 60
        scale: 1.03
        opacity: 0.9

        sourceComponent: NotchOverviewCard {
            root: overviewGrid.root
            drawer: overviewGrid.drawer
            cardId: overviewGrid.dragCardId
            colSpan: overviewGrid.dragColSpan
            rowSpan: overviewGrid.dragRowSpan
            editMode: false
            isGhost: true
            border.width: 2
            border.color: overviewGrid.drawer.accent
        }
    }
}

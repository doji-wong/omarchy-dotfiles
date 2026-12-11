import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "MenuModel.js" as MenuModel
import "Calc.js" as Calc
import "../io.github.claudsondouglas.arcdock" as ArcDock

Item {
  id: root

  // Injected by omarchy-shell when this plugin is summoned.
  property string omarchyPath: Quickshell.env("OMARCHY_PATH")
  property var shell: null
  property var manifest: null

  // Plugin lifecycle hooks. The host calls open(payloadJson) after
  // `omarchy-shell shell summon omarchy.menu ...` and close() when hidden.
  property string pendingInitialMenu: "root"

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }

    if (payload.fontFamily) root.fontFamily = payload.fontFamily

    if (payload.mode === "select" || payload.mode === "input") {
      root.openDmenu(payload)
    } else {
      root.openRoute(payload.initialMenu || payload.menu || "root")
    }
  }

  function close() {
    root.cancel()
  }

  function refresh() {
    defaultMenuFile.reload()
    userMenuFile.reload()
    return "ok"
  }

  function ping() { return "ok" }

  property string fontFamily: Style.font.menuFamily
  // JSONC menu definitions. The shell parses both at startup and merges
  // the user file on top of the defaults, so the keybind → IPC → visible
  // path doesn't have to shell out to bash + jq on every open.
  property string defaultMenuPath: omarchyPath + "/default/omarchy/omarchy-menu.jsonc"
  property string userMenuPath: Quickshell.env("HOME") + "/.config/omarchy/extensions/omarchy-menu.jsonc"
  property var defaultMenuItems: []
  property var userMenuItems: []
  property bool opened: false
  property string mode: "menu"
  readonly property bool dmenuActive: mode === "select" || mode === "input"
  property string dmenuPrompt: ""
  property var dmenuOptions: []
  property string selectionFile: ""
  property string doneFile: ""
  property int dmenuWidth: 300
  property int dmenuMaxHeight: 0
  property bool requestActive: false
  property bool rowsLoaded: false
  property string activeMenu: "root"
  property string filterText: ""
  property int selectedIndex: 0
  property bool cursorActive: false
  property int requestSerial: 0
  property int applySerial: 0
  property var items: ({})
  property var itemOrder: []
  property var navStack: []
  property var providersLoaded: ({})
  property var providerQueue: []
  property int providerRevision: 0

  // Shared application engine (entries, hidden filters, icons, launch,
  // removal), owned by the shell and also used by the standalone launcher.
  readonly property var appLibrary: root.shell ? root.shell.appLibrary : null
  property bool deleteConfirmOpen: false
  property var deleteTarget: null
  property var currentCalcResult: null
  property string calcCopiedValue: ""
  // Web fallback: the last row of every search opens the query in the
  // default browser (a new tab when it's already running).
  readonly property string webSearchUrl: "https://www.google.com/search?q="

  function webUrlFor(query) {
    var q = String(query || "").trim()
    if (/^[a-z][a-z0-9+.-]*:\/\/\S+$/i.test(q)) return q
    if (/^localhost(:\d+)?(\/\S*)?$/i.test(q)) return "http://" + q
    if (/^(localhost|[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,})(:\d+)?(\/\S*)?$/i.test(q)) return "https://" + q
    return ""
  }

  function openWeb(query) {
    var url = root.webUrlFor(query) || (root.webSearchUrl + encodeURIComponent(String(query || "").trim()))
    applySerial = requestSerial
    opened = false
    filterText = ""
    Util.execDetached("omarchy-launch-browser " + Util.shellQuote(url))
  }
  onOpenedChanged: if (!opened) { deleteConfirmOpen = false; deleteTarget = null; calcCopiedValue = ""; currentCalcResult = null }
  // macOS Tahoe Spotlight glass that follows the desktop's appearance. The
  // Rise bar's dark-mode toggle switches the Omarchy theme (rise-dark /
  // rise-light), so the theme is the source of truth: its background decides
  // light vs dark, and its accent paints the selection. Everything rebinds
  // live when the theme changes, no restart needed. The neutrals stay Apple's
  // own so the menu keeps reading as macOS on any theme.
  ArcDock.ArcConfig { id: dockAppearance }

  function luminance(c) {
    function ch(v) { return v <= 0.03928 ? v / 12.92 : Math.pow((v + 0.055) / 1.055, 2.4) }
    return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b)
  }

  readonly property bool darkMode: luminance(Color.background) < 0.5
  // The Rise bar's "liquid glass" style also drives the dock's glass flag;
  // with it off the menu goes solid like the rest of the desktop.
  readonly property bool glassEnabled: dockAppearance.glass

  readonly property color glassBase: darkMode ? "#1e1e22" : "#ffffff"
  readonly property color glassSheen: "#ffffff"
  readonly property color glassShade: darkMode ? "#0e0e12" : "#eef3fb"
  readonly property real sheenStrength: darkMode ? 0.28 : 1.0
  property color background: Util.alpha(glassBase, glassEnabled ? (darkMode ? 0.95 : 0.92) : 1.0)
  property color foreground: darkMode ? "#f5f5f7" : "#1d1d1f"
  property color border: Util.alpha(glassSheen, darkMode ? 0.22 : 0.78)
  property var borderSpec: ({
    color: border,
    widths: Border.flat(glassSheen, 1).widths,
    gradient: {
      colors: darkMode ? [
        Util.alpha(glassSheen, 0.30),
        Util.alpha(glassSheen, 0.14),
        Util.alpha(glassSheen, 0.05),
        Util.alpha(glassSheen, 0.02),
        Util.alpha(glassSheen, 0.12)
      ] : [
        Util.alpha(glassSheen, 0.88),
        Util.alpha(glassSheen, 0.45),
        Util.alpha(glassSheen, 0.16),
        Util.alpha(glassSheen, 0.06),
        Util.alpha(glassSheen, 0.38)
      ],
      angle: 45,
      enabled: true
    }
  })
  // Nothing dims the desktop, and all text is a proportional sans (the Nerd
  // font stays for glyph icons only).
  property color scrim: "transparent"
  readonly property string textFamily: "Adwaita Sans"
  // Theme accent, with the label on it picked for contrast so a pale accent
  // (some themes use a light grey) still gets readable text.
  readonly property color accent: Color.accent
  readonly property bool accentIsLight: luminance(accent) > 0.45
  readonly property color accentInk: darkMode ? Qt.lighter(accent, 1.35) : accent
  readonly property color secondary: Util.alpha(foreground, darkMode ? 0.55 : 0.50)
  readonly property color placeholder: Util.alpha(foreground, darkMode ? 0.42 : 0.40)
  property color selectedBackground: accent
  property color selectedText: accentIsLight ? "#1d1d1f" : "#ffffff"
  readonly property color selectedDetail: Util.alpha(selectedText, 0.78)
  readonly property color shadowTone: Util.alpha("#000000", darkMode ? 0.36 : 0.16)
  readonly property color dialogBackground: darkMode ? "#2a2a2e" : "#f7f7f9"
  readonly property int shadowExtent: Style.space(22)
  readonly property int shadowDrop: Style.space(8)
  readonly property int cornerRadius: dockAppearance.dockRadius
  // Pill-shaped search bar, then a separate glass panel for results.
  property int barHeight: Style.space(54)
  property int panelGap: Style.space(10)
  property int panelPadding: Style.space(8)
  property int panelRadius: Style.space(22)
  property int rowRadius: Style.space(10)
  property int iconBox: Style.space(30)
  property int baseRowHeight: Style.space(40)
  property int detailRowHeight: Style.space(50)
  property int sectionHeaderHeight: Style.space(26)
  // How much of the first hidden row stays visible at the fold — enough to
  // read as a cut-off row rather than a bottom border.
  property int rowPeek: Math.round(baseRowHeight * 0.55)
  property int rowSpacing: Style.space(2)
  property int layoutSerial: 0
  readonly property bool spotlightIdle: !root.dmenuActive && root.activeMenu === "root" && !root.filterText.trim()
  readonly property bool resultsVisible: !root.spotlightIdle && root.mode !== "input"
  readonly property string scopeTitle: {
    if (root.dmenuActive || root.activeMenu === "root") return ""
    var entry = root.item(root.activeMenu)
    return entry ? String(entry.title || entry.label || "") : ""
  }
  property int cardWidth: Math.min(root.dmenuActive ? Style.space(root.dmenuWidth) : Style.space(680), panel.width - Style.gapsOut * 2)
  property int visibleRowsHeight: root.spotlightIdle ? 0 : (root.dmenuActive ? dmenuRowListHeight(layoutSerial, displayModel.count, filterText) : rowListHeight(layoutSerial, displayModel.count, filterText))
  property int cardHeight: Math.min(barHeight + (resultsVisible ? panelGap + panelPadding * 2 + visibleRowsHeight : 0), panel.height - Style.gapsOut * 2)

  function finishRequest(selection) {
    if (!root.requestActive || !root.doneFile) {
      root.opened = false
      return
    }

    var activeSelectionFile = root.selectionFile
    var activeDoneFile = root.doneFile
    root.requestActive = false
    root.selectionFile = ""
    root.doneFile = ""

    if (selection === null || selection === undefined) {
      resultProc.command = ["bash", "-c", ": > " + Util.shellQuote(activeDoneFile)]
    } else {
      resultProc.command = ["bash", "-c", "printf '%s\\n' " + Util.shellQuote(selection) + " > " + Util.shellQuote(activeSelectionFile) + "; : > " + Util.shellQuote(activeDoneFile)]
    }
    resultProc.running = true
  }

  function runAction(action) {
    var command = String(action || "")
    if (!command) return

    Util.execDetached(command)
  }

  // Menu rows show their detail on the right, so they keep one line. The
  // calc row and dmenu rows with caller-supplied subtext stack it under the
  // label and need the taller row.
  function rowHeightFor(kind, detail) {
    if (kind === "calc") return root.detailRowHeight
    return root.dmenuActive && detail ? root.detailRowHeight : root.baseRowHeight
  }

  // Height the card can devote to rows before running off the screen — or
  // past the frozen top edge once a search has pinned the card in place.
  // Uses panel.cardTop rather than effectiveCardTop: the centered top is
  // derived from the card height, which this value feeds.
  function availableRowsHeight() {
    var top = panel.cardTop >= 0 ? panel.cardTop : Style.gapsOut
    var available = panel.height - top - Style.gapsOut - root.barHeight - root.panelGap - root.panelPadding * 2
    // The starting menu sets the ceiling along with the offset: drilling into
    // a longer submenu scrolls behind the fold instead of growing the card.
    if (panel.maxRowsHeight >= 0) available = Math.min(available, panel.maxRowsHeight)
    // A card that swallows the whole screen reads as a page, not a menu.
    return Math.min(available, Math.round(panel.height * 0.7))
  }

  // When every row fits, the list gets its full height. When they don't,
  // the card must end mid-row: a clipped row is what tells the eye there is
  // more below the fold, so never come out even on a row boundary.
  function foldedListHeight(totals, available) {
    var count = totals.length
    if (count === 0) return root.baseRowHeight
    if (totals[count - 1] <= available) return totals[count - 1]

    var peek = root.rowPeek
    var full = 0
    while (full < count && totals[full] <= available) full++
    while (full > 1 && totals[full - 1] + root.rowSpacing + peek > available) full--
    if (full < 1) return Math.max(available, root.baseRowHeight)

    return totals[full - 1] + root.rowSpacing + peek
  }

  function rowListHeight(_serial, _count, _filter) {
    if (displayModel.count === 0) return root.baseRowHeight

    var totals = []
    var total = 0
    var previousSection = ""

    for (var i = 0; i < displayModel.count; i++) {
      var row = displayModel.get(i)
      if (i > 0) total += root.rowSpacing
      if (row.section && row.section !== previousSection) total += root.sectionHeaderHeight
      total += root.rowHeightFor(row.kind, row.detail)
      previousSection = row.section
      totals.push(total)
    }

    return foldedListHeight(totals, availableRowsHeight())
  }

  function dmenuRowListHeight(_serial, _count, _filter) {
    if (root.mode === "input") return 0
    if (displayModel.count === 0) return root.baseRowHeight

    var available = availableRowsHeight()
    if (root.dmenuMaxHeight > 0) available = Math.min(available, Style.space(root.dmenuMaxHeight))

    var totals = []
    var total = 0
    for (var i = 0; i < displayModel.count; i++) {
      if (i > 0) total += root.rowSpacing
      total += root.rowHeightFor("dmenu", displayModel.get(i).detail)
      totals.push(total)
    }

    return foldedListHeight(totals, available)
  }

  function item(id) {
    return root.items[id] || null
  }

  // ------------------------------------------------------------------
  // JSONC → normalized item array. Mirrors the bash bin's jq pipeline so
  // the on-disk authoring format stays untouched.
  // ------------------------------------------------------------------

  function stripJsonc(raw) {
    return MenuModel.stripJsonc(raw)
  }

  function normalizeAliases(value) {
    return MenuModel.normalizeAliases(value)
  }

  function normalizeItem(id, raw) {
    return MenuModel.normalizeItem(id, raw)
  }

  function parseMenuJsonc(raw) {
    return MenuModel.parseMenuJsonc(raw)
  }

  // Merge defaults + user extension. Later entries override earlier ones
  // on a per-key basis (so the user can tweak label/icon/action without
  // re-declaring the whole row).
  function rebuildItemsFromSources() {
    var mergedMenu = MenuModel.mergeMenuSources(root.defaultMenuItems, root.userMenuItems)
    root.providerRevision += 1
    root.providersLoaded = ({})
    root.providerQueue = []
    root.items = mergedMenu.items
    root.itemOrder = mergedMenu.itemOrder
    root.rowsLoaded = true
    root.evaluateGuards()
    if (root.opened) {
      root.rebuildDisplay()
      if (!root.dmenuActive) {
        if (root.filterText.trim()) root.loadProvidersForSearch()
        else root.loadProviderForMenu(root.activeMenu)
      }
    }
  }

  // Each known provider is a tiny bash one-liner that enumerates a list and
  // emits one tab-delimited row per item: `label\tvalue\tcurrent`. The shell
  // turns those into menu items children of `menuId`. A `volatile` provider
  // re-runs every time its submenu is entered, so a font installed since the
  // shell started shows up without restarting it.
  readonly property var providers: ({
    "fonts": {
      script: "current=$(omarchy-font-current 2>/dev/null); omarchy-font-list 2>/dev/null | while read -r f; do [[ -z $f ]] && continue; printf '%s\\t%s\\t%s\\n' \"$f\" \"$f\" \"$current\"; done",
      icon: "",
      volatile: true,
      actionFor: function(value) { return "omarchy-font-set " + Util.shellQuote(value) }
    },
    "power-profiles": {
      script: "current=$(powerprofilesctl get 2>/dev/null); omarchy-powerprofiles-list 2>/dev/null | while read -r p; do [[ -z $p ]] && continue; printf '%s\\t%s\\t%s\\n' \"$p\" \"$p\" \"$current\"; done",
      icon: "\udb81\udc0b",
      actionFor: function(value) { return "omarchy-powerprofiles-set autodetect " + Util.shellQuote(value) }
    }
  })

  function slugify(value) {
    return MenuModel.slugify(value)
  }

  // The apps provider is QML-native: rows come from the shared AppLibrary
  // (DesktopEntries) instead of a bash enumeration, so they carry image
  // icons, launch feedback, and uninstall support like the launcher.
  function mergeAppRows() {
    if (!root.appLibrary) return

    var rows = root.appLibrary.sortedEntries("")
    var appRows = []
    for (var j = 0; j < rows.length; j++) {
      var entry = rows[j].entry
      var appId = String(entry.id || "")
      if (!appId) continue
      var subtext = root.appLibrary.entrySubtext(entry)
      var aliases = subtext ? [subtext] : []
      try {
        if (entry.keywords && typeof entry.keywords.join === "function") aliases = aliases.concat(entry.keywords)
      } catch (e) { }
      appRows.push({
        id: "apps." + appId,
        parent: "apps",
        kind: "app",
        icon: "",
        appIcon: String(entry.icon || ""),
        appId: appId,
        label: root.appLibrary.entryName(entry),
        title: "",
        target: "",
        description: subtext,
        action: "",
        provider: "",
        aliases: aliases,
        when: "",
        checked: "",
        order: 0
      })
    }

    var merged = MenuModel.mergeAppRows(root.items, root.itemOrder, appRows)
    root.items = merged.items
    root.itemOrder = merged.itemOrder
    if (root.opened) root.rebuildDisplay()
  }

  function startProviderForMenu(id) {
    var entry = root.item(id)
    if (!entry || !entry.provider || root.providersLoaded[id]) return
    if (entry.provider === "apps") {
      root.providersLoaded[id] = true
      root.mergeAppRows()
      return
    }
    var spec = root.providers[entry.provider]
    if (!spec) return

    root.providersLoaded[id] = true
    providerProc.menuId = id
    providerProc.providerKey = entry.provider
    providerProc.revision = root.providerRevision
    providerProc.collected = ""
    providerProc.command = ["bash", "-lc", spec.script]
    providerProc.running = true
  }

  function mergeProviderRows(rows, menuId, providerKey) {
    var spec = root.providers[providerKey]
    if (!spec) return
    var lines = String(rows || "").split("\n")
    var providerRows = []
    var takenIds = ({})
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i].trim()
      if (!line) continue
      var parts = line.split("\t")
      var label = parts[0] || ""
      var value = parts[1] || parts[0] || ""
      var current = parts[2] || ""
      if (!label) continue
      // Distinct values can slugify alike — Fira Code and Fira-Code both give
      // fira-code — and a repeated id is dropped, which would silently lose a
      // row from the list. Nudge it until it is the row's own.
      var rowId = menuId + "." + root.slugify(value)
      while (takenIds[rowId]) rowId += "-"
      takenIds[rowId] = true

      providerRows.push({
        id: rowId,
        parent: menuId,
        kind: "action",
        icon: (value === current) ? "✓" : (spec.icon || ""),
        label: label,
        title: "",
        target: "",
        description: "",
        action: spec.actionFor(value),
        provider: "",
        aliases: [],
        when: "",
        checked: "",
        order: 0
      })
    }
    var merged = MenuModel.swapProviderRows(root.items, root.itemOrder, menuId, providerRows)
    root.items = merged.items
    root.itemOrder = merged.itemOrder
    if (root.opened) root.rebuildDisplay()
  }

  function startNextProvider() {
    if (providerProc.running) return

    while (root.providerQueue.length > 0) {
      var id = root.providerQueue.shift()
      var entry = root.item(id)
      if (!entry || !entry.provider || root.providersLoaded[id]) continue

      root.startProviderForMenu(id)
      return
    }
  }

  // Entering a submenu is the one moment a volatile list is worth paying for
  // again: it may have been reshaped by the last pick from it. Search doesn't
  // invalidate, or every keystroke would restart the same enumeration.
  function invalidateVolatileProvider(id) {
    var entry = root.item(id)
    var spec = entry && entry.provider ? root.providers[entry.provider] : null
    if (spec && spec.volatile) root.providersLoaded[id] = false
  }

  function loadProviderForMenu(id) {
    var entry = root.item(id)
    if (!entry || !entry.provider || root.providersLoaded[id]) return

    // Native providers don't touch providerProc, so they never need to queue.
    if (entry.provider === "apps") {
      root.startProviderForMenu(id)
      return
    }

    if (providerProc.running) {
      if (root.providerQueue.indexOf(id) < 0) root.providerQueue = root.providerQueue.concat([id])
      return
    }

    root.startProviderForMenu(id)
  }

  function loadProvidersForSearch() {
    var active = root.item(root.activeMenu) ? root.activeMenu : "root"

    for (var i = 0; i < root.itemOrder.length; i++) {
      var entry = root.item(root.itemOrder[i])
      if (!entry || !entry.provider || root.providersLoaded[entry.id]) continue
      if (active !== "root" && entry.id !== active && !root.isDescendantOf(entry.id, active)) continue

      root.loadProviderForMenu(entry.id)
    }
  }

  function depthFor(id) {
    return MenuModel.depthFor(root.items, id)
  }

  function pathFor(id) {
    return MenuModel.pathFor(root.items, id)
  }

  function parentPathFor(id) {
    return MenuModel.parentPathFor(root.items, id)
  }

  function isDescendantOf(id, ancestorId) {
    return MenuModel.isDescendantOf(root.items, id, ancestorId)
  }

  function childCount(id) {
    return MenuModel.childCount(root.items, root.itemOrder, id)
  }

  // Guarded items are hidden when their `when:` evaluates false. Static
  // submenus are also hidden when none of their descendants are visible;
  // provider-backed menus stay visible because their rows load on demand.
  function isVisible(entry) {
    return MenuModel.isVisible(root.items, root.itemOrder, root.whenResults, entry)
  }

  // Label with the ✓ marker baked in when `checked:` evaluated truthy.
  function labelFor(entry) {
    return MenuModel.labelFor(entry, root.checkedResults)
  }

  function searchableToken(value) {
    return MenuModel.searchableToken(value)
  }

  function leafIdFor(id) {
    return MenuModel.leafIdFor(id)
  }

  function nameSearchText(entry) {
    return MenuModel.nameSearchText(entry)
  }

  function termInSearchWords(term, text) {
    return MenuModel.termInSearchWords(term, text)
  }

  function descriptionTextMatches(query, text) {
    return MenuModel.descriptionTextMatches(query, text)
  }

  function matchesQuery(entry, query) {
    return MenuModel.matchesQuery(entry, query, root.isVisible(entry))
  }

  function searchScore(entry, query) {
    return MenuModel.searchScore(root.items, entry, query)
  }

  function displayRow(entry, detail, score, section) {
    return MenuModel.displayRow(root.items, root.itemOrder, root.checkedResults, entry, detail, score, section)
  }

  function rebuildDmenuDisplay() {
    displayModel.clear()

    if (root.mode === "input") {
      layoutSerial += 1
      return
    }

    var query = root.filterText.trim().toLowerCase()
    for (var i = 0; i < root.dmenuOptions.length; i++) {
      // An option is "<label>", "<glyph>\t<label>", or
      // "<glyph>\t<label>\t<subtext>". The glyph never comes back with the
      // selection; the subtext renders under the label, filters alongside it,
      // and returns with the selection as a stable key for same-named rows.
      var parts = String(root.dmenuOptions[i] || "").split("\t")
      var icon = parts.length > 1 ? parts.shift() : ""
      var label = parts.shift() || ""
      var detail = parts.join("\t")
      if (query && label.toLowerCase().indexOf(query) < 0
          && detail.toLowerCase().indexOf(query) < 0) continue
      displayModel.append({
        itemId: "dmenu." + i,
        kind: "dmenu",
        icon: icon,
        iconFont: "",
        appIcon: "",
        appId: "",
        label: label,
        target: "",
        detail: detail,
        path: "",
        childCount: 0,
        action: "",
        provider: "",
        score: i,
        section: ""
      })
    }

    layoutSerial += 1

    if (displayModel.count === 0) selectedIndex = 0
    else if (selectedIndex >= displayModel.count) selectedIndex = displayModel.count - 1
    else if (selectedIndex < 0) selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count > 0) root.revealCursor()
    })
  }

  function rebuildDisplay() {
    if (root.dmenuActive) {
      root.rebuildDmenuDisplay()
      return
    }

    displayModel.clear()

    if (!root.rowsLoaded) return

    var active = root.item(root.activeMenu) ? root.activeMenu : "root"
    root.activeMenu = active
    var rows = []
    var query = root.filterText.trim()
    root.currentCalcResult = null

    if (query) {
      var calc = Calc.evaluate(query)
      if (calc) {
        root.currentCalcResult = calc
        rows.push({
          itemId: "__calc__",
          kind: "calc",
          icon: "󰪚",
          iconFont: "",
          appIcon: "",
          appId: "",
          label: "= " + calc.value,
          target: "",
          detail: calc.expression + "  ·  Enter or Ctrl+C to copy",
          path: "",
          childCount: 0,
          action: calc.rawValue,
          provider: "",
          score: -1000,
          section: ""
        })
      }

      var currentRows = []
      var drilldownRows = []

      for (var i = 0; i < root.itemOrder.length; i++) {
        var entry = root.item(root.itemOrder[i])
        if (!entry || entry.id === "root") continue
        if (!root.isDescendantOf(entry.id, active)) continue
        if (!root.matchesQuery(entry, query)) continue

        var detail = root.parentPathFor(entry.id)
        var row = root.displayRow(entry, detail, root.searchScore(entry, query))
        if (entry.parent === active) currentRows.push(row)
        else drilldownRows.push(row)
      }

      var searchSort = function(a, b) {
        if (a.score !== b.score) return a.score - b.score
        return a.path.localeCompare(b.path)
      }

      currentRows.sort(searchSort)
      drilldownRows.sort(searchSort)

      // Spotlight groups results: the best match as Top Hit, then apps,
      // then everything else, each group keeping its search order.
      var ranked = currentRows.concat(drilldownRows)
      var appRows = []
      var actionRows = []
      for (var r = 1; r < ranked.length; r++) {
        if (ranked[r].kind === "app") {
          ranked[r].section = "Applications"
          appRows.push(ranked[r])
        } else {
          ranked[r].section = "Actions"
          actionRows.push(ranked[r])
        }
      }
      if (rows.length > 0) rows[0].section = "Calculator"
      if (ranked.length > 0) {
        ranked[0].section = "Top Hit"
        rows.push(ranked[0])
      }
      rows = rows.concat(appRows, actionRows)

      var webUrl = root.webUrlFor(query)
      rows.push({
        itemId: "__web__",
        kind: "web",
        icon: "󰖟",
        iconFont: "",
        appIcon: "",
        appId: "",
        label: webUrl ? "Open " + query : "Search the web for “" + query + "”",
        target: "",
        detail: webUrl ? "Browser" : "Google",
        path: "",
        childCount: 0,
        action: query,
        provider: "",
        score: 1000000,
        section: "Web"
      })
    } else if (active !== "root") {
      for (var j = 0; j < root.itemOrder.length; j++) {
        var child = root.item(root.itemOrder[j])
        if (!child || child.parent !== active) continue
        if (!root.isVisible(child)) continue
        rows.push(root.displayRow(child, child.description, child.order))
      }

      // DesktopEntries can reorder its values when an application starts.
      // Keep the Apps menu alphabetical independently of provider refreshes.
      if (active === "apps") {
        rows.sort(function(a, b) {
          var aLabel = String(a.label || "").toLowerCase()
          var bLabel = String(b.label || "").toLowerCase()
          if (aLabel < bLabel) return -1
          if (aLabel > bLabel) return 1
          var aId = String(a.itemId || "")
          var bId = String(b.itemId || "")
          if (aId < bId) return -1
          if (aId > bId) return 1
          return 0
        })
      }
    }

    for (var k = 0; k < rows.length; k++) displayModel.append(rows[k])
    layoutSerial += 1

    if (displayModel.count === 0) selectedIndex = 0
    else if (selectedIndex >= displayModel.count) selectedIndex = displayModel.count - 1
    else if (selectedIndex < 0) selectedIndex = 0

    Qt.callLater(function() {
      if (displayModel.count > 0) root.revealCursor()
    })
  }

  // Contain alone parks the cursor row flush with the viewport edge, hiding
  // the neighbor entirely and losing the fold affordance. Keep the next
  // hidden row peeking past the cursor in the direction of travel.
  function revealCursor() {
    if (displayModel.count === 0) return
    resultList.positionViewAtIndex(root.selectedIndex, ListView.Contain)

    var item = resultList.itemAtIndex(root.selectedIndex)
    if (!item) return

    var reach = root.rowPeek + root.rowSpacing
    if (root.selectedIndex < displayModel.count - 1) {
      var maxY = Math.max(resultList.originY, resultList.originY + resultList.contentHeight - resultList.height)
      var overhang = item.y + item.height + reach - (resultList.contentY + resultList.height)
      if (overhang > 0) resultList.contentY = Math.min(resultList.contentY + overhang, maxY)
    }
    if (root.selectedIndex > 0) {
      var underhang = resultList.contentY - (item.y - reach)
      if (underhang > 0) resultList.contentY = Math.max(resultList.contentY - underhang, resultList.originY)
    }
  }

  function select(delta) {
    if (displayModel.count === 0) return

    root.disarmPointer()
    if (!cursorActive) {
      cursorActive = true
      selectedIndex = delta < 0 ? displayModel.count - 1 : 0
    } else {
      selectedIndex = (selectedIndex + delta + displayModel.count) % displayModel.count
    }
    revealCursor()
  }

  function setFilter(nextFilter) {
    panel.freezeCardTop()
    root.filterText = nextFilter
    root.calcCopiedValue = ""
    root.selectedIndex = 0
    root.cursorActive = root.mode !== "input"
    root.disarmPointer()
    if (!root.dmenuActive && root.filterText.trim()) root.loadProvidersForSearch()
    root.rebuildDisplay()
  }

  function setActiveMenu(id, pushHistory, fromPointer) {
    panel.freezeCardTop()
    if (!root.item(id)) id = "root"
    if (pushHistory && id !== root.activeMenu) root.navStack = root.navStack.concat([root.activeMenu])
    root.activeMenu = id
    root.filterText = ""
    root.selectedIndex = 0
    root.cursorActive = true
    if (fromPointer) pointerGate.allowInitialSample()
    else root.disarmPointer()
    root.rebuildDisplay()
    root.invalidateVolatileProvider(id)
    root.loadProviderForMenu(id)
  }

  function goBack() {
    if (root.activeMenu === "root") return false

    if (root.navStack.length > 0) {
      var previous = root.navStack[root.navStack.length - 1]
      root.navStack = root.navStack.slice(0, root.navStack.length - 1)
      root.setActiveMenu(previous, false)
      return true
    }

    var active = root.item(root.activeMenu)
    root.setActiveMenu((active && active.parent) ? active.parent : "root", false)
    return true
  }

  function copyCalcResult(rawValue, closeAfter) {
    var value = String(rawValue || "")
    if (!value) return
    Util.execArgv(["wl-copy", "--", value])
    root.calcCopiedValue = value
    if (closeAfter) {
      root.applySerial = root.requestSerial
      root.opened = false
      root.filterText = ""
    }
  }

  function activateIndex(index, fromPointer) {
    if (root.deleteConfirmOpen) return
    if (root.dmenuActive) {
      if (root.mode === "input") {
        root.applyDmenuSelection(root.filterText)
        return
      }
      if (index < 0 || index >= displayModel.count) return
      var picked = displayModel.get(index)
      root.applyDmenuSelection(picked.detail ? picked.label + "\t" + picked.detail : picked.label)
      return
    }

    if (index < 0 || index >= displayModel.count) return

    var row = displayModel.get(index)
    if (row.kind === "calc") {
      root.copyCalcResult(row.action, true)
    } else if (row.kind === "web") {
      root.openWeb(row.action)
    } else if (row.kind === "menu" || row.kind === "link") {
      root.setActiveMenu(row.target || row.itemId, true, fromPointer)
    } else if (row.kind === "app") {
      var appId = row.appId
      var label = row.label
      applySerial = requestSerial
      opened = false
      filterText = ""
      if (root.appLibrary) root.appLibrary.launch(appId, label)
    } else {
      root.applySelected(row.itemId, row.action)
    }
  }

  function requestDeleteSelected() {
    if (!root.cursorActive || root.selectedIndex < 0 || root.selectedIndex >= displayModel.count) return
    var row = displayModel.get(root.selectedIndex)
    if (!row || row.kind !== "app") return
    root.deleteTarget = { appId: row.appId, label: row.label }
    deleteConfirm.selectedIndex = 1
    root.deleteConfirmOpen = true
  }

  function cancelDelete() {
    root.deleteConfirmOpen = false
    root.deleteTarget = null
    deleteConfirm.selectedIndex = 1
    root.disarmPointer()
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function confirmDelete() {
    var target = root.deleteTarget
    root.deleteConfirmOpen = false
    root.deleteTarget = null
    if (!target) return
    root.cancel()
    if (root.appLibrary) root.appLibrary.remove(target.appId, target.label)
  }

  function applyDmenuSelection(value) {
    applySerial = requestSerial
    opened = false
    filterText = ""
    root.finishRequest(value)
  }

  function applySelected(id, action) {
    if (!id) { cancel(); return }

    applySerial = requestSerial
    opened = false
    filterText = ""
    root.runAction(action)
  }

  function cancel() {
    if (root.dmenuActive) root.finishRequest(null)
    opened = false
    filterText = ""
  }

  function openExistingMenu(initialMenu) {
    requestSerial += 1
    mode = "menu"
    requestActive = false
    selectionFile = ""
    doneFile = ""
    activeMenu = root.item(initialMenu) ? initialMenu : "root"
    navStack = []
    filterText = ""
    selectedIndex = 0
    cursorActive = true
    root.disarmPointer()
    root.evaluateGuards()
    opened = true
    rebuildDisplay()
    invalidateVolatileProvider(activeMenu)
    loadProviderForMenu(activeMenu)
    // The shell may start before first-install packages have finished placing
    // their icons. Refresh here even when the desktop entry list did not change.
    if (root.appLibrary) root.appLibrary.refreshIcons()

    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function openDmenu(payload) {
    requestSerial += 1
    mode = payload.mode === "input" ? "input" : "select"
    dmenuPrompt = String(payload.prompt || (mode === "input" ? "Input" : "Select"))
    dmenuOptions = Array.isArray(payload.options) ? payload.options : []
    selectionFile = String(payload.selectionFile || "")
    doneFile = String(payload.doneFile || "")
    requestActive = !!doneFile
    dmenuWidth = Math.max(1, Number(payload.width || 300))
    dmenuMaxHeight = Math.max(0, Number(payload.maxHeight || 0))
    activeMenu = "root"
    navStack = []
    filterText = ""
    selectedIndex = 0
    cursorActive = mode !== "input"
    root.disarmPointer()
    opened = true
    rebuildDisplay()

    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }
  ListModel { id: displayModel }

  // ----------------------------------------------------------- route surface
  //
  // The menu is opened through the standard plugin lifecycle:
  // `omarchy-shell shell summon omarchy.menu '{"menu":"system"}'`.
  // Callers may pass a real id (`system`, `setup.power`) or an alias declared
  // in JSONC (`power`, `reminder-set`). Unknown strings fall through to the
  // id-as-route behavior so misspellings still attempt to open the literal id.
  function resolveRoute(input) {
    return MenuModel.resolveRoute(root.items, root.itemOrder, input)
  }

  function openRoute(initialMenu) {
    var id = root.resolveRoute(initialMenu)
    var entry = root.items[id]
    // If the resolved id is an action (i.e. the user invoked an alias for
    // a leaf, e.g. `omarchy menu summon screenrecord-stop`), run it directly
    // instead of opening an action with no children.
    if (entry && entry.kind === "action" && entry.action) {
      root.cancel()
      root.runAction(entry.action)
      return "ok"
    }
    // If it's a link (a redirect to another menu), follow the link.
    if (entry && entry.kind === "link" && entry.target) id = entry.target
    root.pendingInitialMenu = id
    root.openExistingMenu(id)
    return "ok"
  }

  function disarmPointer() {
    pointerGate.reset()
  }

  function selectFromPointer(index, item, mouse) {
    if (!pointerGate.moved(item, mouse)) return
    root.cursorActive = true
    root.selectedIndex = index
  }

  Process {
    id: providerProc
    property string menuId: ""
    property string providerKey: ""
    property string collected: ""
    property int revision: 0
    stdout: SplitParser {
      onRead: function(data) { providerProc.collected += data + "\n" }
    }
    onExited: {
      if (providerProc.revision === root.providerRevision) {
        root.mergeProviderRows(providerProc.collected, providerProc.menuId, providerProc.providerKey)
        if (root.filterText.trim()) root.loadProvidersForSearch()
      }
      root.startNextProvider()
    }
  }

  Process {
    id: resultProc
    onExited: {
      if (root.applySerial === root.requestSerial)
        root.opened = false
    }
  }

  PointerMoveGate {
    id: pointerGate
    referenceItem: card
  }

  Connections {
    target: root.appLibrary
    function onAppsChanged() {
      if (root.providersLoaded["apps"]) root.mergeAppRows()
    }
  }

  // The JSONC sources are watched so live edits to the default file (or the
  // user extension at ~/.config/omarchy/extensions/omarchy-menu.jsonc) take
  // effect without restarting the shell.
  FileView {
    id: defaultMenuFile
    path: root.defaultMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.defaultMenuItems = root.parseMenuJsonc(text()); root.rebuildItemsFromSources() }
    onFileChanged: reload()
  }

  FileView {
    id: userMenuFile
    path: root.userMenuPath
    watchChanges: true
    printErrors: false
    onLoaded: { root.userMenuItems = root.parseMenuJsonc(text()); root.rebuildItemsFromSources() }
    onLoadFailed: { root.userMenuItems = []; root.rebuildItemsFromSources() }
    onFileChanged: reload()
  }

  // ---------------------------------------------------------------- guards
  //
  // `when:` (visibility) and `checked:` (✓ marker) are bash expressions the
  // shell wasn't allowed to evaluate before the perf rewrite. Now the shell
  // batches them into one bash subprocess per (re)load so the open path
  // never has to wait on them.

  property var whenResults: ({})       // id → true|false (allow visibility)
  property var checkedResults: ({})    // id → true|false (show ✓)
  property bool guardsPending: false

  function evaluateGuards() {
    // Process ignores a command change while it is running, and `collected`
    // belongs to the run in flight, so a second evaluation cannot overwrite
    // the first: it would throw away the lines already read and never start.
    // The surviving tail then lands as the whole answer, and every id lost
    // with it goes back to showing, since a `when:` only hides on an explicit
    // false. Wait for the run in flight and evaluate once it lands instead.
    if (guardProc.running) {
      root.guardsPending = true
      return
    }
    root.guardsPending = false

    var script = MenuModel.guardScript(root.items)
    if (!script) {
      root.whenResults = ({})
      root.checkedResults = ({})
      return
    }
    guardProc.collected = ""
    guardProc.command = ["bash", "-lc", script]
    guardProc.running = true
  }

  Process {
    id: guardProc
    property string collected: ""
    stdout: SplitParser {
      onRead: function(data) { guardProc.collected += data + "\n" }
    }
    onExited: function(exitCode, exitStatus) {
      // A batch that was killed rather than finished has only told us about
      // the rows it reached, and a row whose `when:` went unanswered shows.
      // Keep the last complete set rather than let a half-read one through.
      // A signal leaves the exit code at 0, so the status is what tells us.
      if (exitCode !== 0 || exitStatus !== 0) {
        if (root.guardsPending) Qt.callLater(function() { root.evaluateGuards() })
        return
      }

      var nextWhen = ({})
      var nextChecked = ({})
      var lines = guardProc.collected.split("\n")
      for (var i = 0; i < lines.length; i++) {
        var line = lines[i].trim()
        if (!line) continue
        var colon = line.lastIndexOf(":")
        if (colon < 0) continue
        var value = line.substring(colon + 1) === "1"
        var rest = line.substring(0, colon)
        var tagAt = rest.lastIndexOf(":")
        if (tagAt < 0) continue
        var id = rest.substring(0, tagAt)
        var tag = rest.substring(tagAt + 1)
        if (tag === "w") nextWhen[id] = value
        else if (tag === "c") nextChecked[id] = value
      }
      root.whenResults = nextWhen
      root.checkedResults = nextChecked
      if (root.opened) root.rebuildDisplay()
      // Run the evaluation that had to stand aside. Deferred by a turn so the
      // process is settled before its command is set again.
      if (root.guardsPending) Qt.callLater(function() { root.evaluateGuards() })
    }
  }
  PanelWindow {
    id: panel
    visible: root.opened && root.rowsLoaded
    anchors { top: true; bottom: true; left: true; right: true }
    color: "transparent"
    WlrLayershell.namespace: "omarchy-menu"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    exclusionMode: ExclusionMode.Ignore

    // The card opens centered exactly as always. The first search keystroke
    // or submenu move freezes the top line where it currently sits — from
    // then on the card grows and shrinks downward instead of re-centering
    // on every resize, which made the menu jump around. The rows height is
    // frozen at the same moment, so the starting menu also caps how tall the
    // card may grow from there. Closing unfreezes both.
    property int cardTop: -1
    property int maxRowsHeight: -1
    readonly property int centeredTop: root.dmenuActive
      ? Math.max(Style.gapsOut, Math.round((height - root.cardHeight) / 2))
      : Math.max(Style.gapsOut, Math.round(height * 0.21))
    readonly property int effectiveCardTop: cardTop >= 0 ? cardTop : centeredTop
    function freezeCardTop() {
      if (visible && cardTop < 0) {
        cardTop = effectiveCardTop
        maxRowsHeight = root.spotlightIdle ? Math.round(height * 0.55) : root.visibleRowsHeight
      }
    }
    onVisibleChanged: {
      if (!visible) { cardTop = -1; maxRowsHeight = -1 }
      else openAnim.restart()
    }

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.cancel()
    }

    // The card is two pieces of glass, as in macOS Tahoe: a floating pill
    // for the query, and a results panel that drops in under it.
    Item {
      id: card
      width: root.cardWidth
      height: Math.min(root.cardHeight, panel.height - Style.gapsOut - panel.effectiveCardTop)
      anchors.horizontalCenter: parent.horizontalCenter
      y: panel.effectiveCardTop
      transformOrigin: Item.Top

      ParallelAnimation {
        id: openAnim
        NumberAnimation { target: card; property: "opacity"; from: 0; to: 1; duration: 160; easing.type: Easing.OutCubic }
        NumberAnimation { target: card; property: "scale"; from: 0.97; to: 1; duration: 180; easing.type: Easing.OutCubic }
      }

      MouseArea { anchors.fill: parent; onClicked: {} }

      // ------------------------------------------------------- search pill
      BorderSurface {
        id: searchBar
        width: parent.width
        height: root.barHeight
        radius: height / 2
        color: root.background
        borderSpec: root.borderSpec

        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          radius: Math.max(0, searchBar.radius - 1)
          gradient: Gradient {
            GradientStop { position: 0.0; color: Util.alpha(root.glassSheen, 0.36 * root.sheenStrength) }
            GradientStop { position: 0.45; color: Util.alpha(root.glassSheen, 0.04 * root.sheenStrength) }
            GradientStop { position: 1.0; color: Util.alpha(root.glassShade, 0.16) }
          }
        }

        Item {
          id: barContent
          anchors.fill: parent
          anchors.leftMargin: Style.space(18)
          anchors.rightMargin: Style.space(22)

          Text {
            id: searchIcon
            visible: root.mode !== "input"
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            text: "󰍉"
            color: root.secondary
            font.family: root.fontFamily
            font.pixelSize: Style.space(22)
          }

          // Scope token: the submenu being searched, the way Spotlight shows
          // a category it has narrowed to. Backspace on an empty query leaves.
          Rectangle {
            id: scopeChip
            visible: root.scopeTitle.length > 0
            anchors.left: searchIcon.visible ? searchIcon.right : parent.left
            anchors.leftMargin: searchIcon.visible ? Style.space(12) : 0
            anchors.verticalCenter: parent.verticalCenter
            height: Style.space(28)
            width: visible ? Math.min(scopeMetrics.advanceWidth + Style.space(24), barContent.width * 0.4) : 0
            radius: height / 2
            color: Util.alpha(root.accent, root.darkMode ? 0.24 : 0.12)

            // Measured apart from the label so the chip's width never feeds
            // back into the text it sizes itself from.
            TextMetrics {
              id: scopeMetrics
              text: root.scopeTitle
              font: scopeText.font
            }

            Text {
              id: scopeText
              anchors.fill: parent
              anchors.leftMargin: Style.space(12)
              anchors.rightMargin: Style.space(12)
              textFormat: Text.PlainText
              text: root.scopeTitle
              color: root.accentInk
              font.family: root.textFamily
              font.pixelSize: Style.font.subtitle
              font.weight: Font.DemiBold
              verticalAlignment: Text.AlignVCenter
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }
          }

          Text {
            id: queryText
            readonly property real startX: scopeChip.visible
              ? scopeChip.x + scopeChip.width + Style.space(10)
              : (searchIcon.visible ? searchIcon.x + searchIcon.width + Style.space(12) : 0)
            x: startX
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(0, barContent.width - startX - Style.space(4)))
            textFormat: Text.PlainText
            text: root.filterText || (root.dmenuActive ? root.dmenuPrompt : (root.scopeTitle ? "Search" : "Spotlight Search"))
            color: root.filterText ? root.foreground : root.placeholder
            font.family: root.textFamily
            font.pixelSize: Style.space(22)
            font.weight: Font.Normal
            elide: Text.ElideLeft
          }

          // A caret after the typed text (before the placeholder when empty).
          Rectangle {
            id: caret
            x: root.filterText ? queryText.x + queryText.width + Style.space(1) : queryText.x - Style.space(1)
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(2, Style.space(2))
            height: Style.space(24)
            radius: width / 2
            color: root.accentInk

            SequentialAnimation on opacity {
              id: caretBlink
              running: panel.visible
              loops: Animation.Infinite
              PropertyAction { value: 1 }
              PauseAnimation { duration: 520 }
              NumberAnimation { to: 0; duration: 120 }
              PauseAnimation { duration: 380 }
              NumberAnimation { to: 1; duration: 120 }
            }

            Connections {
              target: root
              function onFilterTextChanged() { if (caretBlink.running) caretBlink.restart() }
            }
          }
        }
      }

      // ------------------------------------------------------ results panel
      ArcDock.ArcShadow {
        x: resultsPanel.x
        y: resultsPanel.y
        width: resultsPanel.width
        height: resultsPanel.height
        radius: resultsPanel.radius
        extent: root.shadowExtent
        drop: root.shadowDrop
        tone: root.shadowTone
        visible: resultsPanel.visible && resultsPanel.height > 0
        opacity: resultsPanel.opacity
      }

      BorderSurface {
        id: resultsPanel
        y: searchBar.height + root.panelGap
        width: parent.width
        height: root.resultsVisible ? Math.max(0, card.height - y) : 0
        radius: Math.min(root.panelRadius, height / 2)
        color: root.background
        borderSpec: root.borderSpec
        opacity: root.resultsVisible ? 1 : 0
        visible: opacity > 0

        Behavior on height { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

        Rectangle {
          anchors.fill: parent
          anchors.margins: 1
          radius: Math.max(0, resultsPanel.radius - 1)
          gradient: Gradient {
            GradientStop { position: 0.0; color: Util.alpha(root.glassSheen, 0.30 * root.sheenStrength) }
            GradientStop { position: 0.35; color: Util.alpha(root.glassSheen, 0.04 * root.sheenStrength) }
            GradientStop { position: 1.0; color: Util.alpha(root.glassShade, 0.16) }
          }
        }

        // The list keeps its full height while the panel grows over it, so
        // the cursor reveal never measures a half-open viewport.
        Item {
          id: rowsClip
          x: root.panelPadding
          y: root.panelPadding
          width: parent.width - root.panelPadding * 2
          height: Math.max(0, resultsPanel.height - root.panelPadding * 2)
          clip: true

          Item {
            id: rowsArea
            width: parent.width
            height: root.visibleRowsHeight

            ListView {
              id: resultList
              anchors.fill: parent
              model: displayModel
              clip: true
              spacing: root.rowSpacing
              boundsBehavior: Flickable.StopAtBounds

              section.property: "section"
              section.criteria: ViewSection.FullString
              section.delegate: Item {
                required property string section

                width: ListView.view.width
                height: section ? root.sectionHeaderHeight : 0
                visible: section !== ""

                Text {
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(10)
                  anchors.right: parent.right
                  anchors.bottom: parent.bottom
                  anchors.bottomMargin: Style.space(5)
                  textFormat: Text.PlainText
                  text: parent.section
                  color: root.secondary
                  font.family: root.textFamily
                  font.pixelSize: Style.font.bodySmall
                  font.weight: Font.DemiBold
                  elide: Text.ElideRight
                }
              }

              delegate: Rectangle {
                id: row
                required property int index
                required property string itemId
                required property string kind
                required property string icon
                required property string iconFont
                required property string appIcon
                required property string appId
                required property string label
                required property string target
                required property string detail
                required property string path
                required property string action
                required property int childCount

                readonly property bool hasCursor: root.cursorActive && row.index === root.selectedIndex
                readonly property bool isApp: row.kind === "app"
                readonly property bool isCalc: row.kind === "calc"
                readonly property bool isMenu: row.kind === "menu" || row.kind === "link"
                readonly property bool isCalcCopied: row.isCalc && root.calcCopiedValue === row.action
                readonly property bool hasIcon: row.icon.length > 0 || row.isApp
                readonly property bool showDetail: (root.filterText || row.kind === "dmenu") && row.detail.length > 0
                // Calc and dmenu subtext sit under the label; menu paths sit
                // on the right, where macOS puts a result's kind or location.
                readonly property bool detailBelow: row.isCalc || row.kind === "dmenu"
                readonly property color textColor: row.hasCursor ? root.selectedText : root.foreground
                readonly property color detailColor: row.hasCursor ? root.selectedDetail : root.secondary

                width: ListView.view.width
                height: root.rowHeightFor(row.kind, row.detail)
                radius: root.rowRadius
                color: row.hasCursor ? root.selectedBackground : "transparent"

                Text {
                  id: iconText
                  textFormat: Text.PlainText
                  visible: row.hasIcon && !row.isApp
                  text: row.icon
                  color: row.hasCursor ? root.selectedText : Util.alpha(root.foreground, 0.78)
                  font.family: row.iconFont.length > 0 ? row.iconFont : root.fontFamily
                  font.pixelSize: Style.font.iconLarge
                  width: root.iconBox
                  horizontalAlignment: Text.AlignHCenter
                  verticalAlignment: Text.AlignVCenter
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(6)
                  y: contentColumn.y + labelText.y + (labelText.height - height) / 2
                }

                Image {
                  id: appIconImage
                  visible: row.isApp
                  width: Style.space(28)
                  height: Style.space(28)
                  fillMode: Image.PreserveAspectFit
                  // Decode at physical pixels — a logical-size decode leaves
                  // PNG icons upscaled and blurry on HiDPI displays.
                  sourceSize.width: width * Screen.devicePixelRatio
                  sourceSize.height: height * Screen.devicePixelRatio
                  source: row.isApp && root.appLibrary ? root.appLibrary.iconSource(row.appIcon) : ""
                  asynchronous: true
                  anchors.left: parent.left
                  anchors.leftMargin: Style.space(6) + (root.iconBox - width) / 2
                  anchors.verticalCenter: parent.verticalCenter
                }

                Column {
                  id: contentColumn
                  anchors.left: row.hasIcon ? iconText.right : parent.left
                  anchors.leftMargin: row.hasIcon ? Style.space(10) : Style.space(14)
                  anchors.right: trail.left
                  anchors.rightMargin: Style.space(10)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(2)

                  Text {
                    id: labelText
                    textFormat: Text.PlainText
                    width: parent.width
                    text: row.label
                    color: row.textColor
                    font.family: root.textFamily
                    font.pixelSize: row.isCalc ? Style.space(22) : Style.font.heading
                    font.weight: row.isCalc ? Font.DemiBold : Font.Normal
                    elide: Text.ElideRight
                  }

                  Text {
                    textFormat: Text.PlainText
                    width: parent.width
                    text: row.isCalcCopied ? ("Copied " + row.action + " to clipboard") : row.detail
                    visible: row.detailBelow && row.showDetail
                    color: row.detailColor
                    font.family: root.textFamily
                    font.pixelSize: Style.font.bodySmall
                    elide: Text.ElideRight
                  }
                }

                Row {
                  id: trail
                  anchors.right: parent.right
                  anchors.rightMargin: Style.space(12)
                  anchors.verticalCenter: parent.verticalCenter
                  spacing: Style.space(8)

                  Text {
                    visible: !row.detailBelow && row.showDetail
                    width: Math.min(implicitWidth, row.width * 0.42)
                    anchors.verticalCenter: parent.verticalCenter
                    textFormat: Text.PlainText
                    text: row.detail
                    color: row.detailColor
                    font.family: root.textFamily
                    font.pixelSize: Style.font.subtitle
                    elide: Text.ElideLeft
                  }

                  Rectangle {
                    id: calcCopyPill
                    visible: row.isCalc
                    height: Style.space(26)
                    width: calcCopyText.implicitWidth + Style.space(18)
                    radius: height / 2
                    color: row.hasCursor
                      ? Util.alpha(root.selectedText, row.isCalcCopied ? 0.32 : 0.22)
                      : Util.alpha(root.foreground, row.isCalcCopied ? 0.16 : 0.08)
                    border.width: 1
                    border.color: row.hasCursor ? Util.alpha(root.selectedText, 0.30) : Util.alpha(root.foreground, 0.10)
                    anchors.verticalCenter: parent.verticalCenter

                    Text {
                      id: calcCopyText
                      anchors.centerIn: parent
                      textFormat: Text.PlainText
                      text: row.isCalcCopied ? "Copied ✓" : "Copy"
                      color: row.textColor
                      font.family: root.textFamily
                      font.pixelSize: Style.font.bodySmall
                      font.weight: Font.DemiBold
                    }
                  }

                  Text {
                    visible: row.isMenu
                    textFormat: Text.PlainText
                    text: "›"
                    color: row.hasCursor ? root.selectedText : root.secondary
                    font.family: root.textFamily
                    font.pixelSize: Style.font.heading
                    anchors.verticalCenter: parent.verticalCenter
                  }
                }

                MouseArea {
                  id: mouseArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onEntered: root.selectFromPointer(row.index, row, {
                    x: mouseArea.mouseX,
                    y: mouseArea.mouseY
                  })
                  onPositionChanged: function(mouse) {
                    root.selectFromPointer(row.index, row, mouse)
                  }
                  onClicked: {
                    root.cursorActive = true
                    root.selectedIndex = row.index
                    root.activateIndex(row.index, true)
                  }
                }
              }
            }

            // Scroll scrims. The clipped row already marks the fold at rest;
            // these keep both edges honest once the list has been scrolled,
            // when content hides above the card top as well as below. Strength
            // tracks the distance still hidden past each edge rather than
            // animating on a clock, so a programmatic jump — wrapping from the
            // last row back to the first — lands with the fade already applied.
            Rectangle {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.top: parent.top
              height: Math.min(Style.space(28), parent.height / 2)
              visible: opacity > 0
              opacity: resultList.contentHeight > resultList.height
                ? Math.max(0, Math.min(1, (resultList.contentY - resultList.originY) / height))
                : 0
              gradient: Gradient {
                GradientStop { position: 0; color: root.background }
                GradientStop { position: 1; color: Util.alpha(root.background, 0) }
              }
            }

            Rectangle {
              anchors.left: parent.left
              anchors.right: parent.right
              anchors.bottom: parent.bottom
              height: Math.min(Style.space(28), parent.height / 2)
              visible: opacity > 0
              opacity: resultList.contentHeight > resultList.height
                ? Math.max(0, Math.min(1, (resultList.originY + resultList.contentHeight - resultList.height - resultList.contentY) / height))
                : 0
              gradient: Gradient {
                GradientStop { position: 0; color: Util.alpha(root.background, 0) }
                GradientStop { position: 1; color: root.background }
              }
            }

            Text {
              anchors.centerIn: parent
              width: parent.width - Style.space(24)
              visible: displayModel.count === 0 && root.mode !== "input"
              textFormat: Text.PlainText
              text: root.filterText ? "No results for “" + root.filterText + "”" : "No Results"
              color: root.secondary
              font.family: root.textFamily
              font.pixelSize: Style.font.heading
              horizontalAlignment: Text.AlignHCenter
              elide: Text.ElideRight
            }
          }
        }
      }

      // Keyboard focus lives on the whole card so it survives the panel
      // appearing and disappearing under the pill.
      Item {
        id: keyCatcher
        anchors.fill: parent
        z: root.deleteConfirmOpen ? 20 : -1
        focus: true

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: function(event) {
          if (root.deleteConfirmOpen) {
            if (deleteConfirm.handleKey(event)) event.accepted = true
            return
          }

          if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_C && root.currentCalcResult && !root.dmenuActive) {
            root.copyCalcResult(root.currentCalcResult.rawValue, false)
            event.accepted = true
          } else if (event.key === Qt.Key_Delete) {
            root.requestDeleteSelected()
            event.accepted = true
          } else if (event.key === Qt.Key_Escape) {
            if (root.filterText) root.setFilter("")
            else root.cancel()
            event.accepted = true
          } else if (Util.editsFilter(event, root.filterText)) {
            root.setFilter(Util.editedFilter(event, root.filterText))
            event.accepted = true
          } else if ((event.key === Qt.Key_Backspace || event.key === Qt.Key_Left) && !root.filterText) {
            root.goBack()
            event.accepted = true
          } else if (event.key === Qt.Key_Up) {
            root.select(-1)
            event.accepted = true
          } else if (event.key === Qt.Key_Down) {
            root.select(1)
            event.accepted = true
          } else if (event.key === Qt.Key_PageUp) {
            root.select(-6)
            event.accepted = true
          } else if (event.key === Qt.Key_PageDown) {
            root.select(6)
            event.accepted = true
          } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Right) {
            if (root.dmenuActive) {
              if (root.mode === "input") root.applyDmenuSelection(root.filterText)
              else if (displayModel.count > 0) root.activateIndex(root.cursorActive ? root.selectedIndex : 0)
            } else if (root.cursorActive) root.activateIndex(root.selectedIndex)
            else if (displayModel.count > 0) root.cursorActive = true
            event.accepted = true
          } else if (event.text && event.text.length === 1 && event.text.charCodeAt(0) >= 32 && event.text.charCodeAt(0) !== 127 && (event.modifiers === Qt.NoModifier || event.modifiers === Qt.ShiftModifier)) {
            root.setFilter(root.filterText + event.text)
            event.accepted = true
          }
        }

        ConfirmDialog {
          id: deleteConfirm

          anchors.fill: parent
          opened: root.deleteConfirmOpen
          z: 10
          message: "Do you want to uninstall " + ((root.deleteTarget && root.deleteTarget.label) || "") + "?"
          confirmText: "Uninstall"
          background: root.dialogBackground
          foreground: root.foreground
          scrim: Util.alpha("#000000", 0.25)
          selectedBackground: root.selectedBackground
          selectedText: root.selectedText
          fontFamily: root.textFamily
          cornerRadius: root.panelRadius
          onCanceled: root.cancelDelete()
          onConfirmed: root.confirmDelete()
        }
      }
    }
  }
}

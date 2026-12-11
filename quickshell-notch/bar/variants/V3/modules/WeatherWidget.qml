import QtQuick
import Quickshell
import Quickshell.Io

Item {
    id: rootMod
    required property var root

    property string weatherIcon: "·"
    property string weatherPlace: ""
    property string weatherTemp: ""
    property string weatherFeels: ""
    property string weatherHumidity: ""
    property string weatherWind: ""
    property string weatherWindDir: ""
    property real   weatherWindDeg: 0
    property string weatherDesc: ""
    property string weatherCode: ""
    property bool   weatherIsNight: false
    property string weatherSunrise: ""
    property string weatherSunset: ""
    property string weatherMinC: ""
    property string weatherMaxC: ""
    property int    weatherRainChance: 0
    property var    weatherForecast: []
    property bool weatherLoaded: false
    property bool weatherUnavailable: false
    readonly property color contentColor: root.widgetContentColor("G8", root.ink)

    function tNum(c) {
        const n = parseFloat(c)
        if (isNaN(n)) return "--"
        return root.weatherImperial ? String(Math.round(n * 9 / 5 + 32)) : String(Math.round(n))
    }
    function tUnit() { return root.weatherImperial ? "°F" : "°C" }
    function wStr(kmh) {
        const n = parseFloat(kmh)
        if (isNaN(n)) return "--"
        return root.weatherImperial ? (Math.round(n * 0.621371) + " mph") : (Math.round(n) + " km/h")
    }
    function formatSunClock(s) {
        const mins = minutesForClock(s)
        if (mins < 0) return String(s || "")
        const h24 = Math.floor(mins / 60)
        const m = mins % 60
        const mStr = m < 10 ? ("0" + m) : String(m)
        if (root.clock12h) {
            const ap = h24 >= 12 ? "PM" : "AM"
            const h12 = h24 % 12 === 0 ? 12 : (h24 % 12)
            return h12 + ":" + mStr + " " + ap
        }
        return (h24 < 10 ? "0" + h24 : String(h24)) + ":" + mStr
    }
    function conditionTheme(code, night) {
        const n = parseInt(code) || 0
        if (n === 113) {
            return night
                ? { bg: "#1E2238", fg: "#FFFFFF", sub: "#C7D2FE", accent: "#E9B8FF" }
                : { bg: "#FFE01B", fg: "#09090B", sub: "#3F3A05", accent: "#FFE01B" }
        }
        if (n === 116) {
            return night
                ? { bg: "#1E3A5F", fg: "#FFFFFF", sub: "#BAE6FD", accent: "#5BC0FF" }
                : { bg: "#5BC0FF", fg: "#09090B", sub: "#0B2942", accent: "#5BC0FF" }
        }
        if (n === 119 || n === 122 || n === 143 || n === 248 || n === 260) {
            return { bg: "#B8CEDB", fg: "#09090B", sub: "#263845", accent: "#B8CEDB" }
        }
        if (n >= 176) {
            return { bg: "#2B59FF", fg: "#FFFFFF", sub: "#DBEAFE", accent: "#7DD3FC" }
        }
        return { bg: "#5BC0FF", fg: "#09090B", sub: "#0B2942", accent: "#5BC0FF" }
    }
    function feelAdjective(tempC) {
        const t = parseFloat(tempC)
        if (isNaN(t)) return ""
        if (t <= 10) return "cold"
        if (t <= 18) return "cool"
        if (t <= 25) return "mild"
        if (t <= 31) return "warm"
        return "hot"
    }
    function escHtml(s) {
        return String(s || "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
    }

    // honor the global imperial toggle in the widget tooltip too (the panel already converts);
    // the fetch stores temp in °C, so convert here when imperial is set
    readonly property string weatherTempStr: root.weatherImperial
        ? (Math.round((parseFloat(weatherTemp) || 0) * 9 / 5 + 32) + "°F")
        : (weatherTemp + "°C")
    readonly property string tooltipText: weatherUnavailable
        ? (weatherLoaded
            ? "Weather stale · " + ((weatherPlace ? weatherPlace + " · " : "") + weatherTempStr + (weatherDesc ? " / " + weatherDesc : ""))
            : "Weather offline")
        : (weatherLoaded
            ? (weatherPlace ? weatherPlace + " · " : "") + weatherTempStr + (weatherDesc ? " / " + weatherDesc : "")
            : "Weather…")

    implicitWidth: root.modWeather ? ico.implicitWidth : 0
    implicitHeight: 28

    function refresh(force) {
        if (weatherProc.running) {
            if (!force) return
            weatherProc.running = false
        }
        weatherProc.running = true
    }

    Process {
        id: weatherProc
        running: false
        command: ["curl", "-fs", "--max-time", "3", "https://wttr.in?format=j1"]
        stdout: StdioCollector {
            waitForEnd: true
            onStreamFinished: {
                const txt = String(this.text || "").trim()
                if (txt === "") {
                    rootMod.weatherUnavailable = true
                    return
                }
                try {
                    const d = JSON.parse(txt)
                    const current = d.current_condition && d.current_condition[0] ? d.current_condition[0] : null
                    const area = d.nearest_area && d.nearest_area[0] ? d.nearest_area[0] : null
                    const astronomy = d.weather && d.weather[0] && d.weather[0].astronomy
                        ? d.weather[0].astronomy[0]
                        : null
                    if (!current) {
                        rootMod.weatherUnavailable = true
                        return
                    }

                    const nightNow = rootMod.isNight(astronomy ? astronomy.sunrise : "", astronomy ? astronomy.sunset : "")
                    rootMod.weatherIsNight = nightNow
                    rootMod.weatherCode = String(current.weatherCode || "")
                    rootMod.weatherIcon = rootMod.glyphForCode(current.weatherCode, nightNow)
                    rootMod.weatherTemp = current.temp_C || ""
                    rootMod.weatherFeels = current.FeelsLikeC || ""
                    rootMod.weatherHumidity = current.humidity || ""
                    rootMod.weatherWind = current.windspeedKmph || ""
                    rootMod.weatherWindDir = current.winddir16Point || ""
                    rootMod.weatherWindDeg = parseFloat(current.winddirDegree) || 0
                    rootMod.weatherDesc = current.weatherDesc && current.weatherDesc[0]
                        ? current.weatherDesc[0].value || ""
                        : ""
                    rootMod.weatherPlace = area && area.areaName && area.areaName[0]
                        ? area.areaName[0].value || ""
                        : ""
                    rootMod.weatherSunrise = astronomy && astronomy.sunrise ? String(astronomy.sunrise) : ""
                    rootMod.weatherSunset = astronomy && astronomy.sunset ? String(astronomy.sunset) : ""

                    const daysRaw = d.weather || []
                    if (daysRaw.length > 0) {
                        rootMod.weatherMinC = daysRaw[0].mintempC || ""
                        rootMod.weatherMaxC = daysRaw[0].maxtempC || ""
                    }
                    const parsedDays = []
                    for (let i = 0; i < daysRaw.length && i < 3; i++) {
                        const day = daysRaw[i]
                        const hourly = day && day.hourly ? day.hourly : []
                        let maxRain = 0
                        for (let h = 0; h < hourly.length; h++) {
                            const rv = parseFloat(hourly[h].chanceofrain)
                            if (!isNaN(rv) && rv > maxRain) maxRain = rv
                        }
                        const noon = hourly.length > 4 ? hourly[4] : (hourly.length > 0 ? hourly[0] : null)
                        const dCode = noon ? (noon.weatherCode || "") : ""
                        const dDesc = (noon && noon.weatherDesc && noon.weatherDesc[0]) ? (noon.weatherDesc[0].value || "") : ""
                        if (i === 0) rootMod.weatherRainChance = Math.round(maxRain)
                        parsedDays.push({
                            date: day.date || "",
                            minC: day.mintempC || "",
                            maxC: day.maxtempC || "",
                            code: dCode,
                            desc: dDesc,
                            rain: Math.round(maxRain)
                        })
                    }
                    rootMod.weatherForecast = parsedDays
                    rootMod.weatherLoaded = true
                    rootMod.weatherUnavailable = false
                } catch (e) {
                    rootMod.weatherUnavailable = true
                }
            }
        }
    }

    Timer {
        interval: 60000
        running: root.modWeather || root.weatherVisible
        repeat: true
        triggeredOnStart: true
        onTriggered: rootMod.refresh(false)
    }

    function minutesForClock(s) {
        const m = String(s || "").match(/^(\d{1,2}):(\d{2})\s*([AP]M)$/i)
        if (!m) return -1
        let h = parseInt(m[1]) || 0
        const min = parseInt(m[2]) || 0
        const ap = m[3].toUpperCase()
        if (ap === "PM" && h !== 12) h += 12
        if (ap === "AM" && h === 12) h = 0
        return h * 60 + min
    }

    function isNight(sunrise, sunset) {
        const rise = minutesForClock(sunrise)
        const set = minutesForClock(sunset)
        if (rise < 0 || set < 0) return false
        const now = new Date()
        const mins = now.getHours() * 60 + now.getMinutes()
        return mins < rise || mins >= set
    }

    function glyphForCode(code, night) {
        const n = parseInt(code) || 0
        if (n === 113) return night ? String.fromCodePoint(0xe32b) : String.fromCodePoint(0xe30d)
        if (n === 116) return night ? String.fromCodePoint(0xe32e) : String.fromCodePoint(0xe302)
        if (n === 119 || n === 122) return String.fromCodePoint(0xe33d)
        if (n === 143 || n === 248 || n === 260) return String.fromCodePoint(0xe313)
        if (n === 176 || n === 263 || n === 266 || n === 293 || n === 296 || n === 353) return night ? String.fromCodePoint(0xe333) : String.fromCodePoint(0xe308)
        if (n === 179 || n === 227 || n === 230 || n === 323 || n === 326 || n === 368) return night ? String.fromCodePoint(0xe327) : String.fromCodePoint(0xe30a)
        if (n === 182 || n === 185 || n === 281 || n === 284 || n === 311 || n === 314 || n === 317 || n === 320 || n === 350 || n === 362 || n === 365 || n === 374 || n === 377) return String.fromCodePoint(0xe3ad)
        if (n === 200 || n === 386 || n === 389 || n === 392 || n === 395) return String.fromCodePoint(0xe31d)
        if (n === 299 || n === 302 || n === 305 || n === 308 || n === 356 || n === 359) return String.fromCodePoint(0xe318)
        if (n === 329 || n === 332 || n === 335 || n === 338 || n === 371) return String.fromCodePoint(0xe31a)
        return String.fromCodePoint(0xe33d)
    }

    Text {
        id: ico
        anchors.centerIn: parent
        text: rootMod.weatherLoaded ? rootMod.weatherIcon
              : (rootMod.weatherUnavailable ? "?" : "·")
        color: rootMod.weatherUnavailable && !rootMod.weatherLoaded
               ? Qt.rgba(rootMod.contentColor.r, rootMod.contentColor.g, rootMod.contentColor.b, 0.4)
               : rootMod.contentColor
        font.family: root.mono
        font.pixelSize: 14
    }

    Process {
        id: clickRunner
        command: ["bash", "-c", "notify-send -u low \"$(omarchy-weather-status)\""]
    }

    TooltipMixin { id: tip; root: rootMod.root; owner: rootMod; text: rootMod.tooltipText }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        onEntered: { if (rootMod.tooltipText) tip.show(); }
        onExited: { tip.hide(); }
        onClicked: (e) => {
            tip.hide();
            if (e.button === Qt.RightButton) {
                rootMod.refresh(true);
            } else {
                root.weatherVisible = !root.weatherVisible;
            }
        }
    }
}

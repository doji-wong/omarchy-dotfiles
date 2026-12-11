.pragma library

// Curated global airport directory with coordinates for Haversine distance -> focus duration.
var AIRPORTS = [
    { code: "SIN", city: "Singapore",     country: "SG", lat:  1.3644, lon:  103.9915, region: "APAC" },
    { code: "KUL", city: "Kuala Lumpur",  country: "MY", lat:  2.7456, lon:  101.7072, region: "APAC" },
    { code: "CGK", city: "Jakarta",       country: "ID", lat: -6.1256, lon:  106.6559, region: "APAC" },
    { code: "BKK", city: "Bangkok",       country: "TH", lat: 13.6900, lon:  100.7501, region: "APAC" },
    { code: "MNL", city: "Manila",        country: "PH", lat: 14.5086, lon:  121.0194, region: "APAC" },
    { code: "HKG", city: "Hong Kong",     country: "HK", lat: 22.3080, lon:  113.9185, region: "APAC" },
    { code: "TPE", city: "Taipei",        country: "TW", lat: 25.0797, lon:  121.2342, region: "APAC" },
    { code: "ICN", city: "Seoul",         country: "KR", lat: 37.4602, lon:  126.4407, region: "APAC" },
    { code: "NRT", city: "Tokyo",         country: "JP", lat: 35.7720, lon:  140.3929, region: "APAC" },
    { code: "KIX", city: "Osaka",         country: "JP", lat: 34.4320, lon:  135.2304, region: "APAC" },
    { code: "DEL", city: "Delhi",         country: "IN", lat: 28.5562, lon:   77.1000, region: "APAC" },
    { code: "SYD", city: "Sydney",        country: "AU", lat: -33.9399, lon: 151.1753, region: "APAC" },

    { code: "DXB", city: "Dubai",         country: "AE", lat: 25.2532, lon:   55.3657, region: "EMEA" },
    { code: "DOH", city: "Doha",          country: "QA", lat: 25.2731, lon:   51.6081, region: "EMEA" },
    { code: "IST", city: "Istanbul",      country: "TR", lat: 41.2753, lon:   28.7519, region: "EMEA" },
    { code: "FRA", city: "Frankfurt",     country: "DE", lat: 50.0379, lon:    8.5622, region: "EMEA" },
    { code: "LHR", city: "London",        country: "GB", lat: 51.4700, lon:   -0.4543, region: "EMEA" },
    { code: "CDG", city: "Paris",         country: "FR", lat: 49.0097, lon:    2.5479, region: "EMEA" },
    { code: "AMS", city: "Amsterdam",     country: "NL", lat: 52.3105, lon:    4.7683, region: "EMEA" },
    { code: "ZRH", city: "Zurich",        country: "CH", lat: 47.4582, lon:    8.5555, region: "EMEA" },
    { code: "MAD", city: "Madrid",        country: "ES", lat: 40.4983, lon:   -3.5676, region: "EMEA" },
    { code: "FCO", city: "Rome",          country: "IT", lat: 41.8003, lon:   12.2389, region: "EMEA" },

    { code: "JFK", city: "New York",      country: "US", lat: 40.6413, lon:  -73.7781, region: "AMER" },
    { code: "BOS", city: "Boston",        country: "US", lat: 42.3656, lon:  -71.0096, region: "AMER" },
    { code: "ORD", city: "Chicago",       country: "US", lat: 41.9742, lon:  -87.9073, region: "AMER" },
    { code: "LAX", city: "Los Angeles",   country: "US", lat: 33.9416, lon: -118.4085, region: "AMER" },
    { code: "SFO", city: "San Francisco", country: "US", lat: 37.6213, lon: -122.3790, region: "AMER" },
    { code: "YYZ", city: "Toronto",       country: "CA", lat: 43.6777, lon:  -79.6248, region: "AMER" },
    { code: "GRU", city: "São Paulo",     country: "BR", lat: -23.4356, lon: -46.4731, region: "AMER" }
]

function findAirport(code) {
    var upper = String(code || "").trim().toUpperCase()
    for (var i = 0; i < AIRPORTS.length; i++) {
        if (AIRPORTS[i].code === upper) return AIRPORTS[i]
    }
    return AIRPORTS[0]
}

function haversineKm(a, b) {
    if (!a || !b || a.code === b.code) return 0
    var R = 6371
    var dLat = (b.lat - a.lat) * Math.PI / 180
    var dLon = (b.lon - a.lon) * Math.PI / 180
    var lat1 = a.lat * Math.PI / 180
    var lat2 = b.lat * Math.PI / 180
    var h = Math.sin(dLat / 2) * Math.sin(dLat / 2)
        + Math.cos(lat1) * Math.cos(lat2) * Math.sin(dLon / 2) * Math.sin(dLon / 2)
    return Math.round(2 * R * Math.atan2(Math.sqrt(h), Math.sqrt(1 - h)))
}

function durationMinutesForDistance(distKm) {
    if (distKm <= 0) return 5
    var raw = 1 + Math.pow(distKm / 100, 0.72) * 2.6
    var snapped = Math.round(raw / 5) * 5
    return Math.max(5, Math.min(120, snapped))
}

function haulTypeForMinutes(mins) {
    if (mins <= 15) return "short"
    if (mins <= 45) return "medium"
    return "long"
}

function aircraftForLeg(originCode, destCode, distKm) {
    if (originCode === "SIN" && destCode === "LHR") return "A350F"
    if (distKm < 700) return "ATR 72"
    if (distKm < 2200) return "A320neo"
    if (distKm < 4500) return "A321XLR"
    if (distKm < 8500) return "B787-9"
    return "A350-900"
}

function flightCodeForLeg(originCode, destCode, distKm) {
    if (originCode === "SIN" && destCode === "LHR") return "FL 288"
    if (originCode === "FRA" && destCode === "DXB") return "FL 412"
    var hash = 0
    var key = originCode + destCode
    for (var i = 0; i < key.length; i++) {
        hash = ((hash * 31) + key.charCodeAt(i)) % 900
    }
    var num = 100 + ((hash + (distKm % 97)) % 899)
    return "FL " + num
}

function computeFlightPlan(originCode, destCode) {
    var origin = findAirport(originCode)
    var dest = findAirport(destCode)
    if (origin.code === dest.code) {
        dest = (origin.code === "SIN") ? findAirport("MNL") : findAirport("SIN")
    }
    var distKm = haversineKm(origin, dest)
    var mins = durationMinutesForDistance(distKm)
    return {
        origin: origin,
        dest: dest,
        distanceKm: distKm,
        durationMin: mins,
        durationSec: mins * 60,
        haulType: haulTypeForMinutes(mins),
        aircraft: aircraftForLeg(origin.code, dest.code, distKm),
        flightCode: flightCodeForLeg(origin.code, dest.code, distKm)
    }
}

function formatLandingEta(sec) {
    if (typeof sec !== "number" || !isFinite(sec) || sec <= 0) return "0s"
    var total = Math.ceil(sec)
    var h = Math.floor(total / 3600)
    var m = Math.floor((total % 3600) / 60)
    var s = total % 60
    if (h > 0) return h + "h " + m + "m"
    if (m > 0) return m + "m " + (s < 10 ? "0" + s : s) + "s"
    return s + "s"
}

function formatDistanceKm(km) {
    var n = Math.max(0, Math.round(Number(km) || 0))
    return n.toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",") + " km"
}

function searchAirports(query, regionFilter) {
    var q = String(query || "").trim().toLowerCase()
    var reg = String(regionFilter || "ALL").toUpperCase()
    var out = []
    for (var i = 0; i < AIRPORTS.length; i++) {
        var ap = AIRPORTS[i]
        if (reg !== "ALL" && ap.region !== reg) continue
        if (q !== "") {
            var hay = (ap.code + " " + ap.city + " " + ap.country).toLowerCase()
            if (hay.indexOf(q) < 0) continue
        }
        out.push(ap)
    }
    return out
}

// Curated destination suggestions relative to any chosen origin (short hop, focus, deep work, long haul).
function curatedDestinationsForOrigin(originCode) {
    var origin = findAirport(originCode)
    var scored = []
    for (var i = 0; i < AIRPORTS.length; i++) {
        var ap = AIRPORTS[i]
        if (ap.code === origin.code) continue
        var dist = haversineKm(origin, ap)
        var mins = durationMinutesForDistance(dist)
        scored.push({
            airport: ap,
            distanceKm: dist,
            durationMin: mins,
            haulType: haulTypeForMinutes(mins),
            aircraft: aircraftForLeg(origin.code, ap.code, dist)
        })
    }
    scored.sort(function(a, b) { return a.distanceKm - b.distanceKm })
    return scored
}

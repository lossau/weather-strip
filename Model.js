// Weather Strip (lossau.weather-strip): Open-Meteo / MET Norway hourly strip.

var PLUGIN_ID = "lossau.weather-strip"
var PLUGIN_REPO_URL = "https://github.com/lossau/weather-strip"

var BAR_CATEGORIES = [
  "clear",
  "partlyCloudy",
  "cloudy",
  "scatteredRain",
  "rain",
  "scatteredSnow",
  "snow"
]

// Fixed absolute °C bands for the temperature strip (same band → same color).
var TEMP_BANDS = [
  "freezing",
  "veryCold",
  "cold",
  "chilly",
  "cool",
  "mild",
  "warm",
  "hot",
  "scorching"
]
var OPEN_METEO_FETCH_HOURS_MAX = 384
var MET_NORWAY_FETCH_TAG = "full"
var CHART_STRIP_VERSION = 7

function countryCode(value) {
  var code = String(value || "").replace(/^\s+|\s+$/g, "").toUpperCase()
  return /^[A-Z]{2}$/.test(code) ? code : ""
}

function parseLocationFile(raw) {
  var unset = { name: "", latitude: null, longitude: null, country: "" }
  try {
    var data = JSON.parse(String(raw || ""))
    if (!data || typeof data !== "object") return unset
    var latitude = parseFloat(data.latitude)
    var longitude = parseFloat(data.longitude)
    var hasCoordinates = Math.abs(latitude) <= 90 && Math.abs(longitude) <= 180
    return {
      name: typeof data.name === "string" ? data.name.replace(/^\s+|\s+$/g, "") : "",
      latitude: hasCoordinates ? latitude : null,
      longitude: hasCoordinates ? longitude : null,
      country: countryCode(data.country)
    }
  } catch (e) {
    return unset
  }
}

function isAutoLocation(state) {
  var s = state || {}
  return String(s.name || "") === "" && (s.latitude === null || s.latitude === undefined)
}

function effectiveLocation(configured, detected) {
  return isAutoLocation(configured) && detected ? detected : configured
}

function resolveLocation(locationMode, weatherConfigured, geoDetected, manualState) {
  if (String(locationMode || "auto") === "manual") {
    var manual = normalizeManualLocation(manualState)
    if (locationHasCoordinates(manual)) return manual
    return normalizeManualLocation({ name: manual.name, label: manual.label, country: manual.country })
  }
  return effectiveLocation(weatherConfigured, geoDetected)
}

function locationHasCoordinates(state) {
  var lat = parseFloat(String(state && state.latitude))
  var lon = parseFloat(String(state && state.longitude))
  return !isNaN(lat) && !isNaN(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
}

function trimPlacePart(value) {
  return String(value || "").replace(/^\s+|\s+$/g, "")
}

function formatGeocodePlaceLabel(parts) {
  var p = parts || {}
  var out = []
  var name = trimPlacePart(p.name)
  if (name) out.push(name)
  var admin1 = trimPlacePart(p.admin1)
  if (admin1) out.push(admin1)
  var country = trimPlacePart(p.countryName || p.country)
  if (country && country.length > 2) out.push(country)
  else {
    var code = countryCode(p.country)
    if (code) out.push(code)
  }
  return out.join(", ")
}

function locationSelectorText(place) {
  var p = normalizeManualLocation(place)
  return p.label || p.name || ""
}

function normalizeManualLocation(manual) {
  var m = manual || {}
  var name = trimPlacePart(m.name)
  var admin1 = trimPlacePart(m.admin1)
  var countryName = trimPlacePart(m.countryName)
  var fromParts = formatGeocodePlaceLabel({
    name: name,
    admin1: admin1,
    countryName: countryName,
    country: m.country
  })
  var label = trimPlacePart(m.label)
  if (admin1 || countryName) label = fromParts
  else if (!label) label = name
  var lat = parseFloat(String(m.latitude))
  var lon = parseFloat(String(m.longitude))
  var hasCoords = !isNaN(lat) && !isNaN(lon) && Math.abs(lat) <= 90 && Math.abs(lon) <= 180
  return {
    name: name,
    label: label || name,
    admin1: admin1,
    countryName: countryName,
    latitude: hasCoords ? lat : null,
    longitude: hasCoords ? lon : null,
    country: countryCode(m.country)
  }
}

function parseGeocodingResults(raw) {
  try {
    var data = JSON.parse(String(raw || "{}"))
    var results = data.results
    if (!results || !results.length) return []
    var out = []
    for (var i = 0; i < results.length; i++) {
      var r = results[i]
      if (!r || !r.name || r.latitude === undefined || r.longitude === undefined) continue
      var admin1 = r.admin1 ? String(r.admin1) : ""
      var countryName = r.country ? String(r.country) : ""
      var region = [admin1, countryName].filter(function(part) { return !!part }).join(", ")
      var name = String(r.name)
      out.push({
        name: name,
        admin1: admin1,
        countryName: countryName,
        label: formatGeocodePlaceLabel({ name: name, admin1: admin1, countryName: countryName, country: r.country_code }),
        description: region,
        latitude: r.latitude,
        longitude: r.longitude,
        country: countryCode(r.country_code)
      })
    }
    return out
  } catch (e) {
    return []
  }
}

function locationCommit(text, suggestions, selectedIndex) {
  var typed = trimPlacePart(text)
  if (typed === "") return normalizeManualLocation({ name: "", label: "" })
  var choices = suggestions || []
  var index = Math.max(0, Math.min(parseInt(selectedIndex, 10) || 0, choices.length - 1))
  var suggestion = choices[index]
  if (suggestion) return normalizeManualLocation(suggestion)
  return normalizeManualLocation({ name: typed, label: typed })
}

function parsePluginState(raw) {
  var defaults = {
    manualLocation: normalizeManualLocation({}),
    barColors: null
  }
  try {
    var data = JSON.parse(String(raw || "{}"))
    if (!data || typeof data !== "object") return defaults
    return {
      manualLocation: normalizeManualLocation(data.manualLocation),
      barColors: data.barColors && typeof data.barColors === "object" ? data.barColors : null
    }
  } catch (e) {
    return defaults
  }
}

function serializePluginState(state) {
  var s = state || {}
  var manual = normalizeManualLocation(s.manualLocation)
  return JSON.stringify({
    manualLocation: {
      name: manual.name,
      label: manual.label,
      admin1: manual.admin1,
      countryName: manual.countryName,
      latitude: manual.latitude,
      longitude: manual.longitude,
      country: manual.country
    },
    barColors: s.barColors && typeof s.barColors === "object" ? s.barColors : null
  })
}

function clampForecastHours(value, fallback) {
  var n = parseInt(String(value), 10)
  if (isNaN(n)) n = parseInt(String(fallback || 72), 10) || 72
  return Math.max(24, Math.min(168, n))
}

function fetchHoursForProvider(provider) {
  if (normalizeDataProvider(provider) === "metNorway") return MET_NORWAY_FETCH_TAG
  return OPEN_METEO_FETCH_HOURS_MAX
}

function fetchCacheKeySuffix(provider) {
  var fetch = fetchHoursForProvider(provider)
  return typeof fetch === "number" ? String(fetch) : String(fetch)
}

function defaultBarColors() {
  return {
    clear: "#D7BD55",
    partlyCloudy: "#D0D0CE",
    cloudy: "#919191",
    scatteredRain: "#77B8CF",
    rain: "#387EAD",
    scatteredSnow: "#C7B0D0",
    snow: "#8751A0"
  }
}

function mergeBarColors(overrides) {
  var base = defaultBarColors()
  var o = overrides || {}
  for (var i = 0; i < BAR_CATEGORIES.length; i++) {
    var key = BAR_CATEGORIES[i]
    if (typeof o[key] === "string" && o[key].replace(/^\s+|\s+$/g, "") !== "")
      base[key] = o[key].replace(/^\s+|\s+$/g, "")
  }
  return base
}

function defaultTempColors() {
  return {
    freezing: "#2F3C86",
    veryCold: "#5D409A",
    cold: "#2D81C7",
    chilly: "#38B3C3",
    cool: "#1A8374",
    mild: "#76A44C",
    warm: "#DEAF39",
    hot: "#DA7819",
    scorching: "#B33939",
    unknown: "#6B7280"
  }
}

// Sample patterns for Help screen strip preview (not live forecast data).
var HELP_STRIP_COLUMN_COUNT = 24
var HELP_STRIP_DAY_GAPS = [6, 12, 18]
var HELP_DEMO_WEATHER_PATTERN = [
  "clear",
  "clear",
  "clear",
  "partlyCloudy",
  "partlyCloudy",
  "cloudy",
  "cloudy",
  "scatteredRain",
  "rain",
  "rain",
  "scatteredRain",
  "partlyCloudy",
  "clear",
  "clear",
  "cloudy",
  "scatteredRain",
  "rain",
  "cloudy",
  "partlyCloudy",
  "clear",
  "scatteredSnow",
  "snow",
  "cloudy",
  "clear"
]
var HELP_DEMO_TEMP_PATTERN = [
  "freezing",
  "veryCold",
  "cold",
  "chilly",
  "cool",
  "mild",
  "warm",
  "hot",
  "scorching",
  "hot",
  "warm",
  "mild",
  "cool",
  "chilly",
  "cold",
  "veryCold",
  "mild",
  "warm",
  "hot",
  "warm",
  "mild",
  "cool",
  "chilly",
  "cold"
]

function helpDemoWeatherPattern() {
  return HELP_DEMO_WEATHER_PATTERN
}

function helpDemoTempPattern() {
  return HELP_DEMO_TEMP_PATTERN
}

function helpStripDayGaps() {
  return HELP_STRIP_DAY_GAPS
}

function mergeTempColors(overrides) {
  var base = defaultTempColors()
  var o = overrides || {}
  for (var i = 0; i < TEMP_BANDS.length; i++) {
    var key = TEMP_BANDS[i]
    if (typeof o[key] === "string" && o[key].replace(/^\s+|\s+$/g, "") !== "")
      base[key] = o[key].replace(/^\s+|\s+$/g, "")
  }
  if (typeof o.unknown === "string" && o.unknown.replace(/^\s+|\s+$/g, "") !== "")
    base.unknown = o.unknown.replace(/^\s+|\s+$/g, "")
  return base
}

var TEMPERATURE_UNITS = ["metric", "imperial"]

function normalizeTemperatureUnit(value) {
  var u = String(value || "metric").replace(/^\s+|\s+$/g, "").toLowerCase()
  return u === "imperial" ? "imperial" : "metric"
}

function celsiusToFahrenheit(tempC) {
  var t = parseFloat(String(tempC))
  if (isNaN(t)) return null
  return Math.round(t * 9 / 5 + 32)
}

function displayTemperature(tempC, unit) {
  var c = parseTempCelsius(tempC)
  if (c === null) return null
  if (normalizeTemperatureUnit(unit) === "imperial") return celsiusToFahrenheit(c)
  return c
}

function temperatureUnitSymbol(unit) {
  return normalizeTemperatureUnit(unit) === "imperial" ? "°F" : "°C"
}

function parseTempCelsius(value) {
  if (value === undefined || value === null || String(value) === "") return null
  var t = parseFloat(String(value))
  if (isNaN(t)) return null
  return Math.round(t)
}

function classifyTempBand(tempC) {
  var t = parseTempCelsius(tempC)
  if (t === null) return null
  if (t < 0) return "freezing"
  if (t < 4) return "veryCold"
  if (t < 8) return "cold"
  if (t < 12) return "chilly"
  if (t < 16) return "cool"
  if (t < 20) return "mild"
  if (t < 24) return "warm"
  if (t < 30) return "hot"
  return "scorching"
}

function temperatureDisplayRange(segments, startIndex, endIndex) {
  var start = Math.max(0, parseInt(String(startIndex), 10) || 0)
  var end = endIndex === undefined || endIndex === null
    ? (segments || []).length - 1
    : Math.min((segments || []).length - 1, parseInt(String(endIndex), 10) || 0)
  if (!segments || !segments.length || end < start) {
    return {
      displayTempMin: null,
      displayTempMax: null,
      tempMinIndex: -1,
      tempMaxIndex: -1
    }
  }
  var min = null
  var max = null
  for (var i = start; i <= end; i++) {
    var t = parseTempCelsius(segments[i].tempC)
    if (t === null) continue
    if (min === null || t < min) min = t
    if (max === null || t > max) max = t
  }
  var minIndex = -1
  var maxIndex = -1
  if (min !== null) {
    for (var j = start; j <= end; j++) {
      var tj = parseTempCelsius(segments[j].tempC)
      if (tj === null) continue
      if (tj === min && minIndex < 0) minIndex = j
      if (tj === max) maxIndex = j
    }
  }
  return {
    displayTempMin: min,
    displayTempMax: max,
    tempMinIndex: minIndex,
    tempMaxIndex: maxIndex
  }
}

function localTodayKey() {
  var d = new Date()
  var y = d.getFullYear()
  var m = d.getMonth() + 1
  var day = d.getDate()
  return y + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day
}

function segmentLocalDayKey(segment) {
  var t = String(segment && segment.time ? segment.time : "")
  if (/[zZ]$/.test(t) || /[+-]\d{2}:\d{2}$/.test(t))
    return metnoTimeLocalKey(t)
  return localDayKey(t)
}

function segmentIndexForLocalToday(segments) {
  var today = localTodayKey()
  for (var i = 0; i < (segments || []).length; i++) {
    if (segmentLocalDayKey(segments[i]) === today) return i
  }
  return 0
}

function finalizeHourlyChart(chart) {
  if (!chart) return null
  chart.stripVersion = CHART_STRIP_VERSION
  return chart
}

function hourlyChartStripCurrent(chart) {
  return !!(chart && parseInt(String(chart.stripVersion), 10) === CHART_STRIP_VERSION)
}

function classifyBarCategory(weatherCode, precipitation, snowfall, precipProb) {
  var code = parseInt(String(weatherCode || "0"), 10)
  var precip = parseFloat(String(precipitation))
  var snow = parseFloat(String(snowfall))
  var prob = parseFloat(String(precipProb))
  if (isNaN(precip)) precip = 0
  if (isNaN(snow)) snow = 0
  if (isNaN(prob)) prob = 0

  if (snow > 0.05 || code === 71 || code === 73 || code === 75 || code === 77 || code === 85 || code === 86) {
    if (snow >= 1 || code === 75 || code === 86 || code === 85) return "snow"
    return "scatteredSnow"
  }

  if (precip >= 2.5 || code === 65 || code === 67 || code === 82 || code === 95 || code === 96 || code === 99)
    return "rain"
  if (precip >= 0.15 || prob >= 55
      || code === 51 || code === 53 || code === 55 || code === 56 || code === 57
      || code === 61 || code === 63 || code === 66 || code === 80 || code === 81)
    return "scatteredRain"

  if (code === 0) return "clear"
  if (code === 1 || code === 2) return "partlyCloudy"
  return "cloudy"
}

var DATA_PROVIDERS = ["openMeteo", "openMeteoMetno", "metNorway"]

var OPEN_METEO_USER_AGENT = "omarchy-shell (+https://github.com/omacom/omarchy)"
var MET_NORWAY_USER_AGENT = PLUGIN_ID + "/1.0 (+" + PLUGIN_REPO_URL + ")"

function normalizeDataProvider(value) {
  var raw = String(value || "").replace(/^\s+|\s+$/g, "")
  if (raw === "metNorway" || raw === "met-norway" || raw === "metno" || raw === "yr") return "metNorway"
  if (raw === "openMeteoMetno" || raw === "open-meteo-metno" || raw === "metno_seamless") return "openMeteoMetno"
  return "openMeteo"
}

function userAgentForProvider(provider) {
  return normalizeDataProvider(provider) === "metNorway" ? MET_NORWAY_USER_AGENT : OPEN_METEO_USER_AGENT
}

function openMeteoHourlyUrl(latitude, longitude, forecastHours, models) {
  var hours = parseInt(String(forecastHours), 10)
  if (isNaN(hours) || hours <= 0) hours = OPEN_METEO_FETCH_HOURS_MAX
  hours = Math.min(OPEN_METEO_FETCH_HOURS_MAX, Math.max(1, hours))
  var url = "https://api.open-meteo.com/v1/forecast"
    + "?latitude=" + encodeURIComponent(String(latitude))
    + "&longitude=" + encodeURIComponent(String(longitude))
    + "&current=temperature_2m,weather_code,is_day"
    + "&hourly=weather_code,precipitation,snowfall,temperature_2m,precipitation_probability"
    + "&forecast_hours=" + encodeURIComponent(String(hours))
    + "&timezone=auto"
  if (models && String(models).replace(/^\s+|\s+$/g, "") !== "")
    url += "&models=" + encodeURIComponent(String(models))
  return url
}

function openMeteoForecastUrl(latitude, longitude, provider) {
  var p = normalizeDataProvider(provider)
  var models = p === "openMeteoMetno" ? "metno_seamless" : ""
  return openMeteoHourlyUrl(latitude, longitude, 1, models)
}

function metNorwayForecastUrl(latitude, longitude) {
  return "https://api.met.no/weatherapi/locationforecast/2.0/compact"
    + "?lat=" + encodeURIComponent(String(latitude))
    + "&lon=" + encodeURIComponent(String(longitude))
}

function forecastHttpRequest(provider, latitude, longitude, forecastHours) {
  var p = normalizeDataProvider(provider)
  var ua = userAgentForProvider(p)
  if (p === "metNorway") {
    return { provider: p, url: metNorwayForecastUrl(latitude, longitude), userAgent: ua }
  }
  var models = p === "openMeteoMetno" ? "metno_seamless" : ""
  var fetchHours = OPEN_METEO_FETCH_HOURS_MAX
  return {
    provider: p,
    url: openMeteoHourlyUrl(latitude, longitude, fetchHours, models),
    userAgent: ua
  }
}

function metnoSymbolToCategory(symbolCode, precipMm) {
  var s = String(symbolCode || "").toLowerCase()
  var precip = parseFloat(String(precipMm))
  if (isNaN(precip)) precip = 0

  if (s.indexOf("thunder") >= 0) return precip >= 2.5 ? "rain" : "scatteredRain"
  if (s.indexOf("heavysnow") >= 0) return "snow"
  if (s.indexOf("snow") >= 0) return precip >= 1 || s.indexOf("heavy") >= 0 ? "snow" : "scatteredSnow"
  if (s.indexOf("sleet") >= 0 || s.indexOf("freezing") >= 0) return "scatteredRain"
  if (s.indexOf("heavyrain") >= 0) return "rain"
  if (s.indexOf("rain") >= 0) return precip >= 2.5 ? "rain" : "scatteredRain"
  if (s.indexOf("clearsky") >= 0) return "clear"
  if (s.indexOf("fair") >= 0 || s.indexOf("partlycloudy") >= 0) return "partlyCloudy"
  if (s.indexOf("cloudy") >= 0 || s.indexOf("fog") >= 0) return "cloudy"
  if (precip >= 2.5) return "rain"
  if (precip >= 0.15) return "scatteredRain"
  return "cloudy"
}

function metnoSymbolFromData(data) {
  if (!data || typeof data !== "object") return ""
  if (data.next_1_hours && data.next_1_hours.summary && data.next_1_hours.summary.symbol_code)
    return String(data.next_1_hours.summary.symbol_code)
  if (data.next_6_hours && data.next_6_hours.summary && data.next_6_hours.summary.symbol_code)
    return String(data.next_6_hours.summary.symbol_code)
  if (data.next_12_hours && data.next_12_hours.summary && data.next_12_hours.summary.symbol_code)
    return String(data.next_12_hours.summary.symbol_code)
  return ""
}

function metnoPrecipFromData(data) {
  if (!data || typeof data !== "object") return 0
  if (data.next_1_hours && data.next_1_hours.details && data.next_1_hours.details.precipitation_amount != null)
    return parseFloat(data.next_1_hours.details.precipitation_amount)
  return 0
}

function metnoTimeLocalKey(isoUtc) {
  var d = new Date(String(isoUtc || ""))
  if (isNaN(d.getTime())) return String(isoUtc || "").slice(0, 10)
  var y = d.getFullYear()
  var m = d.getMonth() + 1
  var day = d.getDate()
  return y + "-" + (m < 10 ? "0" : "") + m + "-" + (day < 10 ? "0" : "") + day
}

function metnoLocalHour(isoUtc) {
  var d = new Date(String(isoUtc || ""))
  if (isNaN(d.getTime())) return null
  return d.getHours()
}

function buildDayMarkersFromSegments(segments, dayKeyFn) {
  var markers = []
  var lastDay = ""
  var keyFn = dayKeyFn || function(seg) { return localDayKey(seg.time) }
  for (var i = 0; i < (segments || []).length; i++) {
    var day = keyFn(segments[i])
    if (day && day !== lastDay) {
      markers.push({ index: i, day: day })
      lastDay = day
    }
  }
  return markers
}

function buildHourTicksFromSegments(segments, stepHours, hourFn) {
  var step = Math.max(1, parseInt(String(stepHours), 10) || 4)
  var ticks = []
  for (var i = 0; i < (segments || []).length; i++) {
    var hour = hourFn ? hourFn(segments[i]) : parseInt(String(segments[i].time || "").slice(11, 13), 10)
    if (hour === null || hour === undefined || isNaN(hour)) continue
    if (hour % step === 0) ticks.push({ index: i, hour: hour })
  }
  return ticks
}

function geocodeUrl(query, language) {
  var lang = String(language || "en").split(/[-._]/)[0] || "en"
  return "https://geocoding-api.open-meteo.com/v1/search?name="
    + encodeURIComponent(String(query || ""))
    + "&count=5&language=" + encodeURIComponent(lang)
    + "&format=json"
}

function localDayKey(isoString) {
  return String(isoString || "").slice(0, 10)
}

function buildDayMarkers(segments) {
  var markers = []
  var lastDay = ""
  for (var i = 0; i < (segments || []).length; i++) {
    var day = localDayKey(segments[i].time)
    if (day && day !== lastDay) {
      markers.push({ index: i, day: day })
      lastDay = day
    }
  }
  return markers
}

function buildHourTicks(segments, stepHours) {
  var step = Math.max(1, parseInt(String(stepHours), 10) || 4)
  var ticks = []
  for (var i = 0; i < (segments || []).length; i++) {
    var t = String(segments[i].time || "")
    var hour = parseInt(t.slice(11, 13), 10)
    if (isNaN(hour)) continue
    if (hour % step === 0) ticks.push({ index: i, hour: hour })
  }
  return ticks
}

function formatSegmentClock(timeIso) {
  var t = String(timeIso || "")
  if (t.length < 16) return ""
  return t.slice(11, 16)
}

function formatSegmentDayLine(timeIso, localeName) {
  var day = String(timeIso || "").slice(0, 10)
  if (!day) return ""
  var d = new Date(day + "T12:00:00")
  if (isNaN(d.getTime())) return day
  try {
    if (typeof Intl !== "undefined" && Intl.DateTimeFormat) {
      var loc = String(localeName || "en").replace("_", "-")
      var weekday = new Intl.DateTimeFormat(loc, { weekday: "short" }).format(d)
      var rest = new Intl.DateTimeFormat(loc, { month: "short", day: "numeric" }).format(d)
      return weekday + ", " + rest
    }
  } catch (e) {}
  return formatDayShort(day, localeName) + ", " + day.slice(5).replace("-", "/")
}

function formatDayShort(dayIso, localeName) {
  var d = new Date(String(dayIso || "") + "T12:00:00")
  if (isNaN(d.getTime())) return ""
  try {
    if (typeof Intl !== "undefined" && Intl.DateTimeFormat) {
      return new Intl.DateTimeFormat(String(localeName || "en").replace("_", "-"), { weekday: "short" }).format(d)
    }
  } catch (e) {}
  var names = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
  return names[d.getDay()]
}

function parseOpenMeteoHourlyChart(report, forecastHours, locationName, localeName) {
  var hourly = report && report.hourly ? report.hourly : null
  if (!hourly || !hourly.time || !hourly.time.length) return null

  var limit = hourly.time.length
  var segments = []
  for (var i = 0; i < limit; i++) {
    var tempC = parseTempCelsius(hourly.temperature_2m ? hourly.temperature_2m[i] : null)
    segments.push({
      time: hourly.time[i],
      category: classifyBarCategory(
        hourly.weather_code ? hourly.weather_code[i] : 0,
        hourly.precipitation ? hourly.precipitation[i] : 0,
        hourly.snowfall ? hourly.snowfall[i] : 0,
        hourly.precipitation_probability ? hourly.precipitation_probability[i] : 0
      ),
      tempC: tempC,
      tempBand: classifyTempBand(tempC)
    })
  }

  var current = report.current || {}
  var temp = current.temperature_2m
  return finalizeHourlyChart({
    locationName: String(locationName || ""),
    currentTempC: temp === undefined || temp === null ? null : Math.round(parseFloat(temp)),
    current: openMeteoCurrentCondition(report),
    segments: segments,
    dayMarkers: buildDayMarkers(segments),
    hourTicks: buildHourTicks(segments, 4)
  })
}

function parseMetNorwayHourlyChart(report, forecastHours, locationName, localeName) {
  var props = report && report.properties ? report.properties : null
  var series = props && props.timeseries ? props.timeseries : null
  if (!series || !series.length) return null

  var limit = series.length
  var segments = []
  for (var i = 0; i < limit; i++) {
    var entry = series[i]
    var data = entry && entry.data ? entry.data : null
    var symbol = metnoSymbolFromData(data)
    var precip = metnoPrecipFromData(data)
    var tempC = data && data.instant && data.instant.details
      ? parseTempCelsius(data.instant.details.air_temperature)
      : null
    segments.push({
      time: String(entry.time || ""),
      localHour: metnoLocalHour(entry.time),
      category: metnoSymbolToCategory(symbol, precip),
      tempC: tempC,
      tempBand: classifyTempBand(tempC)
    })
  }

  var first = series[0]
  var firstData = first && first.data ? first.data : null
  var temp = firstData && firstData.instant && firstData.instant.details
    ? firstData.instant.details.air_temperature
    : null
  var firstSymbol = metnoSymbolFromData(firstData)

  return finalizeHourlyChart({
    locationName: String(locationName || ""),
    currentTempC: temp === undefined || temp === null ? null : Math.round(parseFloat(temp)),
    current: firstSymbol ? { metnoSymbol: firstSymbol } : null,
    segments: segments,
    dayMarkers: buildDayMarkersFromSegments(segments, function(seg) { return metnoTimeLocalKey(seg.time) }),
    hourTicks: buildHourTicksFromSegments(segments, 4, function(seg) { return seg.localHour })
  })
}

function parseForecastChart(provider, report, forecastHours, locationName, localeName) {
  if (normalizeDataProvider(provider) === "metNorway")
    return parseMetNorwayHourlyChart(report, forecastHours, locationName, localeName)
  return parseOpenMeteoHourlyChart(report, forecastHours, locationName, localeName)
}

function openMeteoCurrentCondition(report) {
  var current = report && report.current ? report.current : null
  if (!current || current.temperature_2m === undefined || current.temperature_2m === null) return null
  return {
    openMeteoWeatherCode: current.weather_code,
    isDay: current.is_day
  }
}

function metNorwayCurrentCondition(report) {
  var props = report && report.properties ? report.properties : null
  var series = props && props.timeseries ? props.timeseries : null
  if (!series || !series.length) return null
  var data = series[0].data
  var symbol = metnoSymbolFromData(data)
  if (!symbol) return null
  return { metnoSymbol: symbol }
}

function currentConditionFromReport(provider, report) {
  if (normalizeDataProvider(provider) === "metNorway") return metNorwayCurrentCondition(report)
  return openMeteoCurrentCondition(report)
}

function iconForMetnoSymbol(symbolCode) {
  var s = String(symbolCode || "").toLowerCase()
  var night = s.indexOf("_night") >= 0 || s.indexOf("_polartwilight") >= 0
  var cat = metnoSymbolToCategory(symbolCode, 0)
  if (cat === "clear") return iconForCode(113, night)
  if (cat === "partlyCloudy") return iconForCode(116, night)
  if (cat === "scatteredRain") return iconForCode(266, night)
  if (cat === "rain") return iconForCode(308, night)
  if (cat === "scatteredSnow") return iconForCode(326, night)
  if (cat === "snow") return iconForCode(338, night)
  if (s.indexOf("thunder") >= 0) return iconForCode(389, night)
  return iconForCode(119, night)
}

function currentIcon(current, fallback) {
  if (!current) return fallback || ""
  if (current.metnoSymbol) return iconForMetnoSymbol(current.metnoSymbol)
  if (current.openMeteoWeatherCode !== undefined && current.openMeteoWeatherCode !== null)
    return iconForOpenMeteoCode(current.openMeteoWeatherCode, Number(current.isDay) === 0)
  return fallback || ""
}

function providerNeedsAttribution(provider) {
  return normalizeDataProvider(provider) === "metNorway"
}

function iconForOpenMeteoCode(code, night) {
  var c = parseInt(String(code || "0"), 10)
  if (c === 0) return iconForCode(113, night)
  if (c === 1 || c === 2) return iconForCode(116, night)
  if (c === 3) return iconForCode(119, night)
  if (c === 45 || c === 48) return iconForCode(143, night)
  if (c === 51 || c === 53 || c === 55 || c === 56 || c === 57 || c === 61) return iconForCode(266, night)
  if (c === 63 || c === 65 || c === 66 || c === 67 || c === 80 || c === 81 || c === 82) return iconForCode(308, night)
  if (c === 71 || c === 73 || c === 75 || c === 77 || c === 85 || c === 86) return iconForCode(338, night)
  if (c === 95 || c === 96 || c === 99) return iconForCode(389, night)
  return iconForCode(119, night)
}

function iconForCode(code, night) {
  var c = parseInt(String(code || "0"), 10)
  switch (c) {
    case 113: return night ? "\uE32B" : "\uE30D"
    case 116: return night ? "\uE32E" : "\uE302"
    case 119: case 122: return "\uE33D"
    case 143: case 248: case 260: return night ? "\ue346" : "\ue313"
    case 176: case 263: case 353: return night ? "\uE333" : "\uE308"
    case 179: case 227: case 230: case 323: case 326: case 368: return night ? "\uE327" : "\uE30A"
    case 182: case 185: case 281: case 284: case 311: case 314:
    case 317: case 320: case 350: case 362: case 365: case 374: case 377: return "\uE3AD"
    case 200: case 386: case 389: case 392: case 395: return "\uE31D"
    case 266: case 293: case 296: case 299: case 302: case 305: case 308: case 356: case 359: return "\uE318"
    case 329: case 332: case 335: case 338: case 371: return "\uE31A"
    default: return "\uE33D"
  }
}

var FORECAST_CACHE_VERSION = 2
var DEFAULT_FORECAST_CACHE_TTL_MS = 30 * 60 * 1000

function roundCoord(value) {
  var n = parseFloat(String(value))
  if (isNaN(n)) return "0"
  return String(Math.round(n * 1000) / 1000)
}

function forecastCacheKey(provider, latitude, longitude, forecastHours) {
  return normalizeDataProvider(provider) + "|"
    + roundCoord(latitude) + "|"
    + roundCoord(longitude) + "|"
    + fetchCacheKeySuffix(provider)
}

function pluginStateFilePath(home) {
  return String(home || "") + "/.local/state/omarchy/plugins/" + PLUGIN_ID + ".json"
}

function legacyPluginStateFilePath(home) {
  return String(home || "") + "/.local/state/omarchy/plugins/saulo.meteogram.json"
}

function forecastCacheDir(home) {
  return String(home || "") + "/.cache/omarchy/" + PLUGIN_ID
}

function forecastCacheFilePath(home) {
  return forecastCacheDir(home) + "/forecast.json"
}

function buildForecastCacheEnvelope(provider, latitude, longitude, forecastHours, placeName, report, fetchedAt) {
  return {
    version: FORECAST_CACHE_VERSION,
    key: forecastCacheKey(provider, latitude, longitude, forecastHours),
    fetchedAt: fetchedAt || Date.now(),
    provider: normalizeDataProvider(provider),
    latitude: parseFloat(roundCoord(latitude)),
    longitude: parseFloat(roundCoord(longitude)),
    forecastHours: fetchHoursForProvider(provider),
    placeName: String(placeName || ""),
    report: report
  }
}

function parseForecastCacheEnvelope(raw) {
  try {
    var data = JSON.parse(String(raw || ""))
    if (!data || typeof data !== "object") return null
    if (parseInt(String(data.version), 10) !== FORECAST_CACHE_VERSION) return null
    if (!data.key || !data.report) return null
    return data
  } catch (e) {
    return null
  }
}

function serializeForecastCacheEnvelope(envelope) {
  return JSON.stringify(envelope)
}

function forecastCacheMatches(envelope, provider, latitude, longitude, forecastHours) {
  if (!envelope) return false
  return envelope.key === forecastCacheKey(provider, latitude, longitude, forecastHours)
}

function forecastCacheExpired(envelope, ttlMs) {
  var ttl = ttlMs || DEFAULT_FORECAST_CACHE_TTL_MS
  var at = parseInt(String(envelope && envelope.fetchedAt), 10)
  if (isNaN(at)) return true
  return Date.now() - at > ttl
}

if (typeof module !== "undefined") {
  module.exports = {
    countryCode: countryCode,
    parseLocationFile: parseLocationFile,
    isAutoLocation: isAutoLocation,
    effectiveLocation: effectiveLocation,
    resolveLocation: resolveLocation,
    locationHasCoordinates: locationHasCoordinates,
    parseGeocodingResults: parseGeocodingResults,
    locationCommit: locationCommit,
    locationSelectorText: locationSelectorText,
    formatGeocodePlaceLabel: formatGeocodePlaceLabel,
    normalizeManualLocation: normalizeManualLocation,
    parsePluginState: parsePluginState,
    serializePluginState: serializePluginState,
    clampForecastHours: clampForecastHours,
    PLUGIN_ID: PLUGIN_ID,
    PLUGIN_REPO_URL: PLUGIN_REPO_URL,
    pluginStateFilePath: pluginStateFilePath,
    legacyPluginStateFilePath: legacyPluginStateFilePath,
    OPEN_METEO_FETCH_HOURS_MAX: OPEN_METEO_FETCH_HOURS_MAX,
    fetchHoursForProvider: fetchHoursForProvider,
    segmentLocalDayKey: segmentLocalDayKey,
    segmentIndexForLocalToday: segmentIndexForLocalToday,
    localTodayKey: localTodayKey,
    BAR_CATEGORIES: BAR_CATEGORIES,
    TEMP_BANDS: TEMP_BANDS,
    HELP_STRIP_COLUMN_COUNT: HELP_STRIP_COLUMN_COUNT,
    HELP_STRIP_DAY_GAPS: HELP_STRIP_DAY_GAPS,
    HELP_DEMO_WEATHER_PATTERN: HELP_DEMO_WEATHER_PATTERN,
    HELP_DEMO_TEMP_PATTERN: HELP_DEMO_TEMP_PATTERN,
    helpDemoWeatherPattern: helpDemoWeatherPattern,
    helpDemoTempPattern: helpDemoTempPattern,
    helpStripDayGaps: helpStripDayGaps,
    defaultBarColors: defaultBarColors,
    mergeBarColors: mergeBarColors,
    defaultTempColors: defaultTempColors,
    mergeTempColors: mergeTempColors,
    TEMPERATURE_UNITS: TEMPERATURE_UNITS,
    normalizeTemperatureUnit: normalizeTemperatureUnit,
    celsiusToFahrenheit: celsiusToFahrenheit,
    displayTemperature: displayTemperature,
    temperatureUnitSymbol: temperatureUnitSymbol,
    parseTempCelsius: parseTempCelsius,
    classifyTempBand: classifyTempBand,
    temperatureDisplayRange: temperatureDisplayRange,
    CHART_STRIP_VERSION: CHART_STRIP_VERSION,
    hourlyChartStripCurrent: hourlyChartStripCurrent,
    classifyBarCategory: classifyBarCategory,
    DATA_PROVIDERS: DATA_PROVIDERS,
    normalizeDataProvider: normalizeDataProvider,
    userAgentForProvider: userAgentForProvider,
    forecastHttpRequest: forecastHttpRequest,
    openMeteoHourlyUrl: openMeteoHourlyUrl,
    openMeteoForecastUrl: openMeteoForecastUrl,
    metNorwayForecastUrl: metNorwayForecastUrl,
    metnoSymbolToCategory: metnoSymbolToCategory,
    geocodeUrl: geocodeUrl,
    parseOpenMeteoHourlyChart: parseOpenMeteoHourlyChart,
    parseMetNorwayHourlyChart: parseMetNorwayHourlyChart,
    parseForecastChart: parseForecastChart,
    parseHourlyChart: parseOpenMeteoHourlyChart,
    currentConditionFromReport: currentConditionFromReport,
    providerNeedsAttribution: providerNeedsAttribution,
    buildDayMarkers: buildDayMarkers,
    buildHourTicks: buildHourTicks,
    formatDayShort: formatDayShort,
    formatSegmentClock: formatSegmentClock,
    formatSegmentDayLine: formatSegmentDayLine,
    openMeteoCurrentCondition: openMeteoCurrentCondition,
    currentIcon: currentIcon,
    iconForOpenMeteoCode: iconForOpenMeteoCode,
    FORECAST_CACHE_VERSION: FORECAST_CACHE_VERSION,
    DEFAULT_FORECAST_CACHE_TTL_MS: DEFAULT_FORECAST_CACHE_TTL_MS,
    forecastCacheKey: forecastCacheKey,
    forecastCacheDir: forecastCacheDir,
    forecastCacheFilePath: forecastCacheFilePath,
    buildForecastCacheEnvelope: buildForecastCacheEnvelope,
    parseForecastCacheEnvelope: parseForecastCacheEnvelope,
    serializeForecastCacheEnvelope: serializeForecastCacheEnvelope,
    forecastCacheMatches: forecastCacheMatches,
    forecastCacheExpired: forecastCacheExpired
  }
}
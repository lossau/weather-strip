const test = require("node:test")
const assert = require("node:assert")
const Model = require("../Model.js")

test("clampForecastHours bounds input", () => {
  assert.equal(Model.clampForecastHours(72, 48), 72)
  assert.equal(Model.clampForecastHours(12, 72), 24)
  assert.equal(Model.clampForecastHours(999, 72), 168)
  assert.equal(Model.clampForecastHours("bad", 80), 80)
})

test("classifyBarCategory maps clear and rain", () => {
  assert.equal(Model.classifyBarCategory(0, 0, 0, 0), "clear")
  assert.equal(Model.classifyBarCategory(1, 0, 0, 0), "partlyCloudy")
  assert.equal(Model.classifyBarCategory(3, 0, 0, 0), "cloudy")
  assert.equal(Model.classifyBarCategory(61, 0.5, 0, 40), "scatteredRain")
  assert.equal(Model.classifyBarCategory(65, 3, 0, 80), "rain")
  assert.equal(Model.classifyBarCategory(71, 0, 0.2, 0), "scatteredSnow")
})

test("formatSegmentClock and formatSegmentDayLine parse hourly time", () => {
  assert.equal(Model.formatSegmentClock("2024-06-15T14:00"), "14:00")
  assert.equal(Model.formatSegmentClock(""), "")
  var dayLine = Model.formatSegmentDayLine("2024-06-15T14:00", "en")
  assert.match(dayLine, /Jun|Jun\.|15/)
})

test("temperature unit helpers convert and normalize", () => {
  assert.equal(Model.normalizeTemperatureUnit("imperial"), "imperial")
  assert.equal(Model.normalizeTemperatureUnit("metric"), "metric")
  assert.equal(Model.normalizeTemperatureUnit("bad"), "metric")
  assert.equal(Model.displayTemperature(0, "metric"), 0)
  assert.equal(Model.displayTemperature(0, "imperial"), 32)
  assert.equal(Model.displayTemperature(20, "imperial"), 68)
  assert.equal(Model.temperatureUnitSymbol("imperial"), "°F")
  assert.equal(Model.temperatureUnitSymbol("metric"), "°C")
})

test("defaultBarColors includes yellow clear", () => {
  assert.match(Model.defaultBarColors().clear, /^#[0-9A-Fa-f]{6}$/)
})

test("classifyTempBand uses fixed absolute thresholds", () => {
  assert.equal(Model.classifyTempBand(-2), "freezing")
  assert.equal(Model.classifyTempBand(1), "veryCold")
  assert.equal(Model.classifyTempBand(6), "cold")
  assert.equal(Model.classifyTempBand(10), "chilly")
  assert.equal(Model.classifyTempBand(14), "cool")
  assert.equal(Model.classifyTempBand(18), "mild")
  assert.equal(Model.classifyTempBand(22), "warm")
  assert.equal(Model.classifyTempBand(28), "hot")
  assert.equal(Model.classifyTempBand(33), "scorching")
  assert.equal(Model.classifyTempBand(null), null)
})

test("parseOpenMeteoHourlyChart adds temp bands for full hourly series", () => {
  var report = {
    current: { temperature_2m: 22, weather_code: 0, is_day: 1 },
    hourly: {
      time: ["2026-12-10T10:00", "2026-12-10T11:00", "2026-12-10T12:00"],
      weather_code: [0, 1, 61],
      precipitation: [0, 0, 1.2],
      snowfall: [0, 0, 0],
      precipitation_probability: [0, 10, 60],
      temperature_2m: [14, 19, 27]
    }
  }
  var chart = Model.parseOpenMeteoHourlyChart(report, 72, "Test", "en")
  assert.equal(chart.segments.length, 3)
  assert.equal(chart.segments[0].tempBand, "cool")
  assert.equal(chart.segments[1].tempBand, "mild")
  assert.equal(chart.segments[2].tempBand, "hot")
  var range = Model.temperatureDisplayRange(chart.segments, 0, 2)
  assert.equal(range.displayTempMin, 14)
  assert.equal(range.displayTempMax, 27)
  assert.equal(range.tempMinIndex, 0)
  assert.equal(range.tempMaxIndex, 2)
  assert.equal(chart.stripVersion, Model.CHART_STRIP_VERSION)
})

test("temperatureDisplayRange respects viewport indices", () => {
  var segments = [
    { tempC: 10 },
    { tempC: 22 },
    { tempC: 30 }
  ]
  var range = Model.temperatureDisplayRange(segments, 1, 2)
  assert.equal(range.displayTempMin, 22)
  assert.equal(range.displayTempMax, 30)
  assert.equal(range.tempMinIndex, 1)
  assert.equal(range.tempMaxIndex, 2)
})

test("forecastCacheKey uses fetch max not visible hours", () => {
  var key = Model.forecastCacheKey("openMeteo", -21.429, -45.947, 72)
  assert.match(key, /\|384$/)
  var metKey = Model.forecastCacheKey("metNorway", -21, -46, 48)
  assert.match(metKey, /\|full$/)
})

test("locationSelectorText uses label for settings and name for chart", () => {
  var loc = Model.normalizeManualLocation({
    name: "Alfenas",
    admin1: "Minas Gerais",
    countryName: "Brazil",
    latitude: -21.4,
    longitude: -45.9,
    country: "BR"
  })
  assert.equal(loc.name, "Alfenas")
  assert.equal(Model.locationSelectorText(loc), "Alfenas, Minas Gerais, Brazil")
  assert.equal(Model.formatGeocodePlaceLabel({
    name: "Alfenas",
    admin1: "Minas Gerais",
    countryName: "Brazil"
  }), "Alfenas, Minas Gerais, Brazil")
})

test("resolveLocation manual vs auto", () => {
  var weather = { name: "Rio", latitude: -22.9, longitude: -43.2, country: "BR" }
  var geo = { name: "Detected", latitude: 1, longitude: 2, country: "US" }
  var manual = { name: "Alfenas", latitude: -21.4, longitude: -45.9, country: "BR" }
  assert.equal(Model.resolveLocation("manual", weather, geo, manual).name, "Alfenas")
  assert.equal(Model.resolveLocation("auto", weather, geo, manual).name, "Rio")
  assert.equal(Model.resolveLocation("auto", { name: "", latitude: null, longitude: null, country: "" }, geo, manual).name, "Detected")
})

test("parsePluginState ignores legacy api fields", () => {
  var raw = JSON.stringify({
    apiToken: "secret",
    customOptions: { foo: 1 },
    manualLocation: { name: "Test", latitude: 1, longitude: 2, country: "BR" }
  })
  var state = Model.parsePluginState(raw)
  assert.equal(state.manualLocation.name, "Test")
  assert.equal(state.barColors, null)
})

test("normalizeDataProvider accepts aliases", () => {
  assert.equal(Model.normalizeDataProvider("openMeteo"), "openMeteo")
  assert.equal(Model.normalizeDataProvider("metno_seamless"), "openMeteoMetno")
  assert.equal(Model.normalizeDataProvider("yr"), "metNorway")
})

test("metnoSymbolToCategory maps rain and clear", () => {
  assert.equal(Model.metnoSymbolToCategory("clearsky_day", 0), "clear")
  assert.equal(Model.metnoSymbolToCategory("heavyrain", 1), "rain")
  assert.equal(Model.metnoSymbolToCategory("lightrainshowers_day", 0.2), "scatteredRain")
})

test("parseMetNorwayHourlyChart builds segments", () => {
  var report = {
    properties: {
      timeseries: [
        {
          time: "2026-12-10T12:00:00Z",
          data: {
            instant: { details: { air_temperature: 17 } },
            next_1_hours: {
              summary: { symbol_code: "partlycloudy_day" },
              details: { precipitation_amount: 0 }
            }
          }
        },
        {
          time: "2026-12-10T13:00:00Z",
          data: {
            instant: { details: { air_temperature: 18 } },
            next_1_hours: {
              summary: { symbol_code: "rain" },
              details: { precipitation_amount: 2.8 }
            }
          }
        }
      ]
    }
  }
  var chart = Model.parseMetNorwayHourlyChart(report, 72, "Oslo", "en")
  assert.equal(chart.segments.length, 2)
  assert.equal(chart.segments[0].category, "partlyCloudy")
  assert.equal(chart.segments[1].category, "rain")
  assert.equal(chart.segments[0].tempC, 17)
  assert.equal(chart.segments[0].tempBand, "mild")
  assert.equal(chart.segments[1].tempBand, "mild")
  assert.equal(chart.segments[1].tempC, 18)
  assert.equal(chart.currentTempC, 17)
})

test("forecastHttpRequest uses MET Norway user agent", () => {
  var req = Model.forecastHttpRequest("metNorway", -21, -46, 72)
  assert.match(req.url, /api\.met\.no/)
  assert.match(req.userAgent, /lossau\.weather-strip/)
})

test("openMeteo forecastHttpRequest asks for max hours", () => {
  var req = Model.forecastHttpRequest("openMeteo", -21, -46, 72)
  assert.match(req.url, /forecast_hours=384/)
})

test("forecast cache key and envelope round-trip", () => {
  var key = Model.forecastCacheKey("openMeteo", -21.429, -45.947, 72)
  assert.match(key, /^openMeteo\|/)
  var env = Model.buildForecastCacheEnvelope("openMeteo", -21.429, -45.947, 72, "Alfenas", { hourly: { time: ["t"] } })
  assert.equal(env.key, key)
  assert.equal(env.placeName, "Alfenas")
  var parsed = Model.parseForecastCacheEnvelope(Model.serializeForecastCacheEnvelope(env))
  assert.equal(parsed.key, key)
  assert.ok(Model.forecastCacheMatches(parsed, "openMeteo", -21.429, -45.947, 72))
})
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "."
import "Model.js" as Model

Panel {
  id: root
  moduleName: "lossau.weather-strip"
  ipcTarget: "lossau.weather-strip"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  property bool openedFromHotkey: false

  readonly property var barIdentity: hostWidget || root
  readonly property string openMeteoUserAgent: "omarchy-shell (+https://github.com/omacom/omarchy)"
  readonly property string statePath: Model.pluginStateFilePath(Quickshell.env("HOME") || "")
  readonly property string legacyStatePath: Model.legacyPluginStateFilePath(Quickshell.env("HOME") || "")
  readonly property string forecastCachePath: Model.forecastCacheFilePath(Quickshell.env("HOME") || "")

  readonly property color contentForeground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color contentAccent: Commons.Color.accent
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.family

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property string view: "chart"
  property var pluginState: Model.parsePluginState("")
  property bool pluginStateFromPrimary: false
  property var dailyForecastReport: null
  property string barIcon: ""
  property var hourlyChart: null
  property string chartCacheKey: ""
  property bool chartNetworkPending: false

  property bool chartLoading: false
  property bool chartFailed: false
  property string chartErrorKey: ""

  property var locationSuggestions: []
  property int suggestionIndex: 0
  property string geocodePendingQuery: ""
  property string geocodeActiveQuery: ""
  property string settingsMessage: ""

  property string draftPlace: ""
  property int draftHours: 72
  property int chartScrollToken: 0
  readonly property var visibleHourPresets: [24, 48, 72, 120, 168]
  property string draftDataProvider: "openMeteo"
  property string draftTemperatureUnit: "metric"
  property bool settingsDropdownOpen: false
  property var draftPickedLocation: null
  property bool geocodeLoading: false
  property bool geocodeQuerySettled: false
  property var placeTypeaheadItem: null
  property bool placeTypeaheadActive: false

  readonly property string placeEmptyText: {
    if (!geocodeQuerySettled || geocodeLoading || locationSuggestions.length > 0) return ""
    var q = placeSearchQuery()
    if (q.length < 2) return ""
    return strings.t("settings.placeNoResults")
  }

  readonly property var dataProviderOptions: [
    { value: "openMeteo", label: strings.t("settings.providerOpenMeteo") },
    { value: "openMeteoMetno", label: strings.t("settings.providerOpenMeteoMetno") },
    { value: "metNorway", label: strings.t("settings.providerMetNorway") }
  ]

  readonly property var temperatureUnitOptions: [
    { value: "metric", label: strings.t("settings.unitsMetric") },
    { value: "imperial", label: strings.t("settings.unitsImperial") }
  ]

  function settingValue(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  readonly property int forecastHours: Model.clampForecastHours(settingValue("forecastHours", 72), 72)
  readonly property int iconRefreshMinutes: Math.max(5, parseInt(settingValue("iconRefreshMinutes", 20), 10) || 20)
  readonly property string dataProvider: Model.normalizeDataProvider(settingValue("dataProvider", "openMeteo"))
  readonly property string temperatureUnit: Model.normalizeTemperatureUnit(settingValue("temperatureUnit", "metric"))
  readonly property var barColors: Model.mergeBarColors(pluginState.barColors)
  readonly property var tempColors: Model.defaultTempColors()

  readonly property var locationState: Model.resolveLocation(
    "manual",
    null,
    null,
    pluginState.manualLocation
  )

  readonly property bool hasCoordinates: Model.locationHasCoordinates(locationState)

  function open() {
    openedFromHotkey = false
    root.controller.show()
    stateFile.reload()
    forecastCacheFile.reload()
    refreshChart(false)
    refreshBarIcon()
    view = "chart"
    chartScrollToken++
  }

  function forecastCacheKeyNow() {
    if (!hasCoordinates) return ""
    return Model.forecastCacheKey(
      dataProvider,
      locationState.latitude,
      locationState.longitude,
      Model.fetchHoursForProvider(dataProvider)
    )
  }

  function applyForecastReport(report, fromCache) {
    var place = locationState.name || ""
    var chart = Model.parseForecastChart(
      dataProvider,
      report,
      Model.fetchHoursForProvider(dataProvider),
      place,
      Commons.I18n.formatLocale
    )
    if (!chart || !chart.segments.length) {
      if (!hourlyChart) {
        chartFailed = true
        chartErrorKey = "chart.error"
      }
      chartLoading = false
      chartNetworkPending = false
      return
    }
    dailyForecastReport = report
    var current = Model.currentConditionFromReport(dataProvider, report)
    barIcon = Model.currentIcon(current, "")
    hourlyChart = chart
    chartCacheKey = forecastCacheKeyNow()
    chartFailed = false
    chartErrorKey = ""
    if (!fromCache) persistForecastCache(report)
    chartLoading = chartNetworkPending
  }

  function persistForecastCache(report) {
    if (!hasCoordinates) return
    var envelope = Model.buildForecastCacheEnvelope(
      dataProvider,
      locationState.latitude,
      locationState.longitude,
      Model.fetchHoursForProvider(dataProvider),
      locationState.name || "",
      report
    )
    var json = Model.serializeForecastCacheEnvelope(envelope)
    var cacheDir = Model.forecastCacheDir(Quickshell.env("HOME") || "")
    saveForecastCacheProc.command = ["bash", "-lc",
      "mkdir -p " + Util.shellQuote(cacheDir)
      + " && printf '%s' " + Util.shellQuote(json) + " > " + Util.shellQuote(forecastCachePath)]
    saveForecastCacheProc.running = true
  }

  function applyDiskForecastCache(raw) {
    var envelope = Model.parseForecastCacheEnvelope(raw)
    if (!envelope) return false
    if (!Model.forecastCacheMatches(
          envelope,
          dataProvider,
          locationState.latitude,
          locationState.longitude,
          Model.fetchHoursForProvider(dataProvider)))
      return false
    applyForecastReport(envelope.report, true)
    return true
  }

  function openFromHotkey() {
    openedFromHotkey = true
    open()
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.openFromHotkey()
  }

  function showChart() {
    view = "chart"
    settingsDropdownOpen = false
    chartScrollToken++
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function showHelp() {
    view = "help"
    settingsDropdownOpen = false
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function showSettings() {
    draftPlace = Model.locationSelectorText(pluginState.manualLocation)
    draftHours = forecastHours
    draftDataProvider = dataProvider
    draftTemperatureUnit = temperatureUnit
    draftPickedLocation = Model.locationHasCoordinates(pluginState.manualLocation) ? pluginState.manualLocation : null
    locationSuggestions = []
    suggestionIndex = 0
    geocodeQuerySettled = false
    geocodeLoading = false
    settingsMessage = ""
    settingsDropdownOpen = false
    placeTypeaheadActive = false
    placeTypeaheadItem = null
    view = "settings"
    Qt.callLater(function() {
      keyCatcher.forceActiveFocus()
      if (placeTypeaheadItem && placeTypeaheadItem.syncFieldText) placeTypeaheadItem.syncFieldText()
    })
  }

  function writeSetting(key, value) {
    var entry = { id: root.moduleName }
    for (var k in root.settings) if (k !== "id") entry[k] = root.settings[k]
    entry[key] = value
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
    if (root.hostWidget && "settings" in root.hostWidget) root.hostWidget.settings = entry
  }

  function persistPluginState() {
    var json = Model.serializePluginState(pluginState)
    saveStateProc.command = ["bash", "-lc",
      "mkdir -p " + Util.shellQuote((Quickshell.env("HOME") || "") + "/.local/state/omarchy/plugins")
      + " && printf '%s' " + Util.shellQuote(json) + " > " + Util.shellQuote(statePath)]
    saveStateProc.running = true
  }

  function applySettingsDraft() {
    var next = Model.parsePluginState(Model.serializePluginState(pluginState))
    if (draftPickedLocation && Model.locationHasCoordinates(draftPickedLocation))
      next.manualLocation = draftPickedLocation
    else
      next.manualLocation = Model.locationCommit(draftPlace, locationSuggestions, suggestionIndex)
    pluginState = next
    persistPluginState()
    writeSetting("forecastHours", Model.clampForecastHours(draftHours, 72))
    writeSetting("dataProvider", Model.normalizeDataProvider(draftDataProvider))
    writeSetting("temperatureUnit", Model.normalizeTemperatureUnit(draftTemperatureUnit))
    settingsMessage = strings.t("settings.saved")
    showChart()
    refreshChart(true)
    refreshBarIcon()
  }

  function placeSearchQuery() {
    if (placeTypeaheadItem && placeTypeaheadItem.fieldText !== undefined)
      return String(placeTypeaheadItem.fieldText || "").replace(/^\s+|\s+$/g, "")
    return String(draftPlace || "").replace(/^\s+|\s+$/g, "")
  }

  function onDraftPlaceEdited(value) {
    draftPlace = String(value || "")
    draftPickedLocation = null
    suggestionIndex = 0
    geocodeQuerySettled = false
    var q = placeSearchQuery()
    geocodeLoading = q.length >= 2
    if (q.length < 2) {
      locationSuggestions = []
      geocodeLoading = false
    }
    geocodeDebounce.restart()
  }

  function pickPlaceSuggestion(suggestion) {
    if (!suggestion) return
    draftPickedLocation = Model.normalizeManualLocation(suggestion)
    draftPlace = Model.locationSelectorText(draftPickedLocation)
    locationSuggestions = []
    suggestionIndex = 0
    geocodeQuerySettled = true
    if (placeTypeaheadItem && placeTypeaheadItem.blurInput) placeTypeaheadItem.blurInput()
  }

  function commitPlaceTypeahead() {
    if (locationSuggestions.length === 0) return
    var idx = Math.max(0, Math.min(suggestionIndex, locationSuggestions.length - 1))
    pickPlaceSuggestion(locationSuggestions[idx])
  }

  function shiftPlaceSuggestion(delta) {
    if (locationSuggestions.length === 0) return
    var next = suggestionIndex + delta
    if (next < 0) next = 0
    if (next > locationSuggestions.length - 1) next = locationSuggestions.length - 1
    suggestionIndex = next
  }

  function requestGeocode() {
    var query = placeSearchQuery()
    if (query.length < 2) {
      locationSuggestions = []
      geocodeQuerySettled = false
      geocodeLoading = false
      return
    }
    geocodePendingQuery = query
    if (!geocodeProc.running) startGeocode()
  }

  function startGeocode() {
    geocodeActiveQuery = geocodePendingQuery
    geocodeLoading = true
    geocodeQuerySettled = false
    geocodeProc.command = ["curl", "-fsS", "--max-time", "8", "-A", openMeteoUserAgent,
      Model.geocodeUrl(geocodeActiveQuery, Commons.I18n.formatLocale)]
    geocodeProc.running = true
  }

  function forecastCurlCommand(latitude, longitude, hours) {
    var req = Model.forecastHttpRequest(dataProvider, latitude, longitude, hours)
    return ["curl", "-fsS", "--max-time", "12", "-A", req.userAgent, req.url]
  }

  function refreshBarIcon() {
    if (!hasCoordinates) return
    iconProc.command = forecastCurlCommand(locationState.latitude, locationState.longitude, 1)
    iconProc.running = true
  }

  function refreshChart(force) {
    chartErrorKey = ""
    chartFailed = false
    if (!hasCoordinates) {
      hourlyChart = null
      chartCacheKey = ""
      chartNetworkPending = false
      chartLoading = false
      chartErrorKey = "chart.noLocation"
      return
    }
    var key = forecastCacheKeyNow()
    var haveMemoryCache = !force && hourlyChart && chartCacheKey === key
      && Model.hourlyChartStripCurrent(hourlyChart)
    if (!haveMemoryCache) {
      hourlyChart = null
      chartLoading = true
      forecastCacheFile.reload()
    } else {
      chartLoading = true
    }
    chartNetworkPending = true
    hourlyProc.command = forecastCurlCommand(
      locationState.latitude,
      locationState.longitude,
      Model.fetchHoursForProvider(dataProvider))
    hourlyProc.running = true
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onLoaded: {
      root.pluginStateFromPrimary = true
      root.pluginState = Model.parsePluginState(text())
    }
    onLoadFailed: {
      root.pluginStateFromPrimary = false
      legacyStateFile.reload()
    }
    onFileChanged: reload()
  }

  FileView {
    id: legacyStateFile
    path: root.legacyStatePath
    watchChanges: false
    printErrors: false
    onLoaded: {
      if (root.pluginStateFromPrimary)
        return
      root.pluginState = Model.parsePluginState(text())
    }
    onLoadFailed: {
      if (!root.pluginStateFromPrimary)
        root.pluginState = Model.parsePluginState("")
    }
  }

  FileView {
    id: forecastCacheFile
    path: root.forecastCachePath
    watchChanges: false
    printErrors: false
    onLoaded: {
      if (!root.opened || root.view !== "chart") return
      if (root.hourlyChart && root.chartCacheKey === root.forecastCacheKeyNow()
          && Model.hourlyChartStripCurrent(root.hourlyChart))
        return
      root.applyDiskForecastCache(text())
    }
    onLoadFailed: function() {}
  }

  Timer {
    id: geocodeDebounce
    interval: 350
    onTriggered: root.requestGeocode()
  }

  Timer {
    id: iconRefreshTimer
    interval: root.iconRefreshMinutes * 60 * 1000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refreshBarIcon()
  }

  onForecastHoursChanged: if (root.opened) refreshChart(false)
  onDataProviderChanged: if (root.opened) {
    refreshChart(false)
    refreshBarIcon()
  }

  Process {
    id: geocodeProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        if (root.geocodeActiveQuery !== root.geocodePendingQuery) {
          Qt.callLater(root.startGeocode)
          return
        }
        root.locationSuggestions = Model.parseGeocodingResults(String(text || ""))
        root.suggestionIndex = 0
        root.geocodeLoading = false
        root.geocodeQuerySettled = root.geocodeActiveQuery === root.placeSearchQuery()
      }
    }
    onRunningChanged: function() {
      if (!running && root.geocodePendingQuery !== root.geocodeActiveQuery) Qt.callLater(root.startGeocode)
    }
    onExited: function(code) {
      if (code !== 0) {
        root.geocodeLoading = false
        root.geocodeQuerySettled = true
        root.locationSuggestions = []
      }
    }
  }

  Process {
    id: iconProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var raw = String(text || "").trim()
        try {
          root.dailyForecastReport = JSON.parse(raw)
          var current = Model.currentConditionFromReport(root.dataProvider, root.dailyForecastReport)
          root.barIcon = Model.currentIcon(current, "")
        } catch (e) {
          root.barIcon = ""
        }
      }
    }
  }

  Process {
    id: hourlyProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.chartNetworkPending = false
        var raw = String(text || "").trim()
        try {
          root.applyForecastReport(JSON.parse(raw), false)
        } catch (e) {
          if (!root.hourlyChart) {
            root.chartFailed = true
            root.chartErrorKey = "chart.error"
          }
          root.chartLoading = false
        }
      }
    }
    onExited: function(code) {
      if (code !== 0) {
        root.chartNetworkPending = false
        root.chartLoading = false
        if (!root.hourlyChart) {
          root.chartFailed = true
          root.chartErrorKey = root.chartErrorKey || "chart.error"
        }
      }
    }
  }

  Process { id: saveStateProc }
  Process { id: saveForecastCacheProc }

  ShellIpc {
    target: root.ipcTarget
    function open(): void { root.openFromHotkey() }
    function close(): void { root.close() }
    function show(): void { root.openFromHotkey() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    centerOnBar: false
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(680))
    contentHeight: panel.fittedContentHeight(
      panelFlick.contentHeight,
      (root.view === "help" || root.view === "settings") ? Style.space(560) : undefined
    )

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.settingsDropdownOpen || root.placeTypeaheadActive
      onCloseRequested: {
        if (root.view === "settings" || root.view === "help") root.showChart()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (root.view !== "chart") return
        if (t === "r" || t === "R") root.refreshChart(true)
        else if (t === "s" || t === "S") root.showSettings()
        else if (t === "?" || t === "h" || t === "H") root.showHelp()
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: column.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height + 1

        ScrollBar.vertical: ScrollBar {
          policy: panelFlick.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
        }

        Column {
          id: column
          width: panelFlick.width
          spacing: Style.space(10)

          Text {
            width: parent.width
            visible: root.view === "settings" || root.view === "help"
            textFormat: Text.PlainText
            text: root.view === "help" ? strings.t("help.title") : strings.t("settings.title")
            color: root.contentForeground
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
          }

          Loader {
            id: bodyLoader
            width: parent.width
            height: item ? item.implicitHeight : 0
            sourceComponent: root.view === "settings"
              ? settingsView
              : (root.view === "help" ? helpView : chartView)
            onLoaded: {
              if (item && item.width !== width)
                item.width = width
            }
          }
        }
      }
    }
  }

  Component {
    id: chartView
    Column {
      width: parent.width
      spacing: Style.space(8)

      WeatherBarView {
        width: parent.width
        visible: root.hourlyChart && !root.chartFailed
        tr: function(key) { return strings.t(key) }
        chart: root.hourlyChart
        colors: root.barColors
        tempColors: root.tempColors
        foreground: root.contentForeground
        accent: root.contentAccent
        fontFamily: root.contentFontFamily
        visibleHours: root.forecastHours
        temperatureUnit: root.temperatureUnit
        scrollToTodayToken: root.chartScrollToken
        chartLoading: root.chartLoading
        refreshTooltip: strings.t("action.refresh")
        helpTooltip: strings.t("action.help")
        settingsTooltip: strings.t("action.settings")
        onRefreshClicked: root.refreshChart(true)
        onHelpClicked: root.showHelp()
        onSettingsClicked: root.showSettings()
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        visible: !root.chartLoading && (root.chartFailed || root.chartErrorKey !== "")
        text: root.chartErrorKey !== "" ? strings.t(root.chartErrorKey) : strings.t("chart.error")
        color: Commons.Color.urgent
        font.family: root.contentFontFamily
        font.pixelSize: Style.font.body
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        textFormat: Text.PlainText
        wrapMode: Text.WordWrap
        visible: Model.providerNeedsAttribution(root.dataProvider) && root.hourlyChart && !root.chartFailed
        text: strings.t("chart.attribution.metNorway")
        color: Qt.darker(root.contentForeground, 1.6)
        font.family: root.contentFontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  Component {
    id: settingsView
    Column {
      width: parent.width
      spacing: Style.space(10)

      PlaceTypeahead {
        id: placeTypeahead
        width: parent.width
        label: strings.t("settings.placeName")
        placeholderText: strings.t("settings.placeSearchHint")
        text: root.draftPlace
        suggestions: root.locationSuggestions
        selectedIndex: root.suggestionIndex
        loading: root.geocodeLoading
        emptyText: root.placeEmptyText
        foreground: root.contentForeground
        accent: root.contentAccent
        fontFamily: root.contentFontFamily
        onTextEdited: function(v) { root.onDraftPlaceEdited(v) }
        onSuggestionPicked: root.pickPlaceSuggestion
        onSelectionDelta: root.shiftPlaceSuggestion
        onHighlightIndex: function(i) { root.suggestionIndex = i }
        onCommitSelection: root.commitPlaceTypeahead
        Component.onCompleted: root.placeTypeaheadItem = placeTypeahead
        Component.onDestruction: {
          if (root.placeTypeaheadItem === placeTypeahead) root.placeTypeaheadItem = null
        }
      }

      Binding {
        target: root
        property: "placeTypeaheadActive"
        value: placeTypeahead.pickerActive
        when: root.view === "settings"
      }

      Text {
        width: parent.width
        textFormat: Text.PlainText
        text: strings.t("settings.visibleDays")
        color: Qt.darker(root.contentForeground, 1.4)
        font.family: root.contentFontFamily
        font.pixelSize: Style.font.bodySmall
      }

      Row {
        width: parent.width
        spacing: Style.space(6)
        layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
        Repeater {
          model: root.visibleHourPresets
          delegate: Button {
            required property int modelData
            text: String(modelData / 24) + "d"
            selected: root.draftHours === modelData
            onClicked: root.draftHours = modelData
          }
        }
      }

      Dropdown {
        id: providerDropdown
        width: parent.width
        label: strings.t("settings.dataProvider")
        value: root.draftDataProvider
        options: root.dataProviderOptions
        foreground: root.contentForeground
        accent: root.contentAccent
        fontFamily: root.contentFontFamily
        onChanged: function(v) { root.draftDataProvider = Model.normalizeDataProvider(v) }
      }

      Dropdown {
        id: unitsDropdown
        width: parent.width
        label: strings.t("settings.temperatureUnit")
        value: root.draftTemperatureUnit
        options: root.temperatureUnitOptions
        foreground: root.contentForeground
        accent: root.contentAccent
        fontFamily: root.contentFontFamily
        onChanged: function(v) { root.draftTemperatureUnit = Model.normalizeTemperatureUnit(v) }
      }

      Binding {
        target: root
        property: "settingsDropdownOpen"
        value: providerDropdown.popupOpen || unitsDropdown.popupOpen
        when: root.view === "settings"
      }

      Row {
        width: parent.width
        spacing: Style.space(8)
        Button {
          text: strings.t("settings.save")
          onClicked: root.applySettingsDraft()
        }
        Button {
          text: strings.t("action.back")
          onClicked: root.showChart()
        }
      }

      Text {
        width: parent.width
        wrapMode: Text.WordWrap
        textFormat: Text.PlainText
        visible: root.settingsMessage !== ""
        text: root.settingsMessage
        color: root.contentAccent
        font.family: root.contentFontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  Component {
    id: helpView
    HelpView {
      width: parent.width
      foreground: root.contentForeground
      accent: root.contentAccent
      fontFamily: root.contentFontFamily
      barColors: root.barColors
      tempColors: root.tempColors
      onBackClicked: root.showChart()
    }
  }
}
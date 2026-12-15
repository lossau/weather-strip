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
  moduleName: "saulo.meteogram"
  ipcTarget: "saulo.meteogram"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  property bool openedFromHotkey: false

  readonly property var barIdentity: hostWidget || root
  readonly property string openMeteoUserAgent: "omarchy-shell (+https://github.com/omacom/omarchy)"
  readonly property string statePath: (Quickshell.env("HOME") || "") + "/.local/state/omarchy/plugins/saulo.meteogram.json"
  readonly property string forecastCachePath: Model.forecastCacheFilePath(Quickshell.env("HOME") || "")

  readonly property color contentForeground: bar ? bar.foreground : Commons.Color.foreground
  readonly property color contentAccent: Commons.Color.accent
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.family

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  property string view: "chart"
  property var pluginState: Model.parsePluginState("")
  property var configuredWeatherState: ({ name: "", latitude: null, longitude: null, country: "" })
  property var detectedGeoState: ({ name: "", latitude: null, longitude: null, country: "" })
  property bool detectingGeo: false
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
  property string draftLocationMode: "auto"
  property string draftDataProvider: "openMeteo"
  property bool settingsDropdownOpen: false
  property var draftPickedLocation: null
  property bool geocodeLoading: false
  property bool geocodeQuerySettled: false
  property var placeTypeaheadItem: null
  property bool placeTypeaheadActive: false

  readonly property int panelContentHeightCap: root.view === "settings" ? Style.space(500) : Style.space(360)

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

  function settingValue(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  readonly property string locationMode: String(settingValue("locationMode", "auto"))
  readonly property int forecastHours: Model.clampForecastHours(settingValue("forecastHours", 72), 72)
  readonly property int iconRefreshMinutes: Math.max(5, parseInt(settingValue("iconRefreshMinutes", 20), 10) || 20)
  readonly property string dataProvider: Model.normalizeDataProvider(settingValue("dataProvider", "openMeteo"))
  readonly property var barColors: Model.mergeBarColors(pluginState.barColors)

  readonly property var locationState: Model.resolveLocation(
    locationMode,
    configuredWeatherState,
    detectedGeoState,
    pluginState.manualLocation
  )

  readonly property bool hasCoordinates: Model.locationHasCoordinates(locationState)

  function open() {
    openedFromHotkey = false
    root.controller.show()
    weatherFile.reload()
    stateFile.reload()
    forecastCacheFile.reload()
    refreshChart(false)
    refreshIcon()
    view = "chart"
  }

  function forecastCacheKeyNow() {
    if (!hasCoordinates) return ""
    return Model.forecastCacheKey(
      dataProvider,
      locationState.latitude,
      locationState.longitude,
      forecastHours
    )
  }

  function applyForecastReport(report, fromCache) {
    var place = locationState.name || ""
    var chart = Model.parseForecastChart(
      dataProvider,
      report,
      forecastHours,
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
      forecastHours,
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
          forecastHours))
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
    Qt.callLater(function() { keyCatcher.forceActiveFocus() })
  }

  function showSettings() {
    draftPlace = pluginState.manualLocation && pluginState.manualLocation.name ? pluginState.manualLocation.name : ""
    draftHours = forecastHours
    draftLocationMode = locationMode
    draftDataProvider = dataProvider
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
      panelFlick.contentY = 0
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
    if (draftLocationMode === "manual") {
      if (draftPickedLocation && Model.locationHasCoordinates(draftPickedLocation))
        next.manualLocation = draftPickedLocation
      else
        next.manualLocation = Model.locationCommit(draftPlace, locationSuggestions, suggestionIndex)
    }
    pluginState = next
    persistPluginState()
    writeSetting("forecastHours", Model.clampForecastHours(draftHours, 72))
    writeSetting("locationMode", draftLocationMode === "manual" ? "manual" : "auto")
    writeSetting("dataProvider", Model.normalizeDataProvider(draftDataProvider))
    settingsMessage = strings.t("settings.saved")
    showChart()
    refreshChart(true)
    refreshIcon()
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
    draftPickedLocation = {
      name: String(suggestion.name || ""),
      latitude: suggestion.latitude,
      longitude: suggestion.longitude,
      country: suggestion.country || ""
    }
    draftPlace = draftPickedLocation.name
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

  function detectGeo() {
    if (locationMode !== "auto") return
    if (geoProc.running) return
    detectingGeo = true
    geoProc.running = true
  }

  function forecastCurlCommand(latitude, longitude, hours) {
    var req = Model.forecastHttpRequest(dataProvider, latitude, longitude, hours)
    return ["curl", "-fsS", "--max-time", "12", "-A", req.userAgent, req.url]
  }

  function refreshIcon() {
    if (!hasCoordinates) {
      if (locationMode === "auto" && Model.isAutoLocation(configuredWeatherState)) detectGeo()
      return
    }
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
      if (locationMode === "auto" && Model.isAutoLocation(configuredWeatherState)) detectGeo()
      return
    }
    var key = forecastCacheKeyNow()
    var haveMemoryCache = !force && hourlyChart && chartCacheKey === key
    if (!haveMemoryCache) {
      hourlyChart = null
      chartLoading = true
      forecastCacheFile.reload()
    } else {
      chartLoading = true
    }
    chartNetworkPending = true
    hourlyProc.command = forecastCurlCommand(locationState.latitude, locationState.longitude, forecastHours)
    hourlyProc.running = true
  }

  FileView {
    id: stateFile
    path: root.statePath
    watchChanges: true
    printErrors: false
    onLoaded: root.pluginState = Model.parsePluginState(text())
    onLoadFailed: root.pluginState = Model.parsePluginState("")
    onFileChanged: reload()
  }

  FileView {
    id: forecastCacheFile
    path: root.forecastCachePath
    watchChanges: false
    printErrors: false
    onLoaded: {
      if (!root.opened || root.view !== "chart") return
      if (root.hourlyChart && root.chartCacheKey === root.forecastCacheKeyNow()) return
      root.applyDiskForecastCache(text())
    }
    onLoadFailed: function() {}
  }

  FileView {
    id: weatherFile
    path: Quickshell.env("HOME") + "/.local/state/omarchy/settings/weather.json"
    watchChanges: true
    printErrors: false
    onLoaded: root.configuredWeatherState = Model.parseLocationFile(text())
    onLoadFailed: root.configuredWeatherState = Model.parseLocationFile("")
    onFileChanged: reload()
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
    onTriggered: root.refreshIcon()
  }

  onLocationModeChanged: if (locationMode === "auto") detectGeo()
  onForecastHoursChanged: if (root.opened) refreshChart(false)
  onDataProviderChanged: if (root.opened) {
    refreshChart(false)
    refreshIcon()
  }

  Process {
    id: geoProc
    command: ["curl", "-fsS", "--max-time", "6", "https://geo.omarchy.org/"]
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        root.detectedGeoState = Model.parseLocationFile(text)
        root.detectingGeo = false
        root.refreshIcon()
        if (root.opened) root.refreshChart(false)
      }
    }
    onExited: function(code) { if (code !== 0) root.detectingGeo = false }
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
    contentHeight: panel.fittedContentHeight(column.implicitHeight, root.panelContentHeightCap)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: root.settingsDropdownOpen || root.placeTypeaheadActive
      onCloseRequested: {
        if (root.view === "settings") root.showChart()
        else root.close()
      }
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(t) {
        if (root.view !== "chart") return
        if (t === "r" || t === "R") root.refreshChart(true)
        else if (t === "s" || t === "S") root.showSettings()
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        readonly property int edgeInset: Math.max(Style.normalBorderWidth, Style.space(2))
        contentWidth: width
        contentHeight: column.implicitHeight + edgeInset * 2
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height && !root.placeTypeaheadActive
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: column
          x: panelFlick.edgeInset
          width: panelFlick.width - panelFlick.edgeInset * 2
          spacing: Style.space(12)

          Row {
            width: parent.width
            spacing: Style.space(8)
            layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight

            Item {
              implicitWidth: refreshBtn.implicitWidth
              implicitHeight: refreshBtn.implicitHeight

              PanelActionButton {
                id: refreshBtn
                anchors.fill: parent
                iconText: ""
                tooltipText: strings.t("action.refresh")
                foreground: root.contentForeground
                fontFamily: root.contentFontFamily
                enabled: !root.chartLoading
                onClicked: root.refreshChart(true)
              }

              Text {
                id: refreshIcon
                textFormat: Text.PlainText
                anchors.centerIn: parent
                text: "󰑐"
                color: refreshBtn.enabled
                  ? root.contentForeground
                  : Qt.darker(root.contentForeground, 2.0)
                font.family: root.contentFontFamily
                font.pixelSize: Style.font.icon

                RotationAnimator on rotation {
                  running: root.chartLoading && !Style.reduceMotion
                  from: 0
                  to: 360
                  duration: Style.duration(800)
                  loops: Animation.Infinite
                  onRunningChanged: if (!running) refreshIcon.rotation = 0
                }
              }
            }
            PanelActionButton {
              iconText: "󰒓"
              tooltipText: strings.t("action.settings")
              foreground: root.contentForeground
              fontFamily: root.contentFontFamily
              onClicked: root.showSettings()
            }
            Item { width: Style.space(8); height: 1 }

            Text {
              visible: root.view === "settings"
              anchors.verticalCenter: parent.verticalCenter
              textFormat: Text.PlainText
              text: strings.t("settings.title")
              color: root.contentForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
            }
          }

          Loader {
            width: parent.width
            sourceComponent: root.view === "settings" ? settingsView : chartView
            onLoaded: {
              if (root.view === "settings") panelFlick.contentY = 0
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
        chart: root.hourlyChart
        colors: root.barColors
        foreground: root.contentForeground
        accent: root.contentAccent
        fontFamily: root.contentFontFamily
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

      Binding {
        target: root
        property: "settingsDropdownOpen"
        value: providerDropdown.popupOpen
        when: root.view === "settings"
      }

      NumberField {
        width: parent.width
        label: strings.t("settings.hours")
        from: 24
        to: 168
        stepSize: 1
        value: root.draftHours
        foreground: root.contentForeground
        accent: root.contentAccent
        fontFamily: root.contentFontFamily
        onModified: function(v) { root.draftHours = v }
      }

      Row {
        spacing: Style.space(8)
        Button {
          text: strings.t("settings.locationAuto")
          selected: root.draftLocationMode !== "manual"
          onClicked: root.draftLocationMode = "auto"
        }
        Button {
          text: strings.t("settings.locationManual")
          selected: root.draftLocationMode === "manual"
          onClicked: root.draftLocationMode = "manual"
        }
      }

      PlaceTypeahead {
        id: placeTypeahead
        width: parent.width
        visible: root.draftLocationMode === "manual"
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
        value: placeTypeahead.visible && placeTypeahead.pickerActive
        when: root.view === "settings" && placeTypeahead.visible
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
}
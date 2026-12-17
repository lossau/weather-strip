import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Item {
  id: root

  property var chart: null
  property var colors: Model.defaultBarColors()
  property var tempColors: Model.defaultTempColors()
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property real borderWidth: 0.2
  property color borderColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.35)

  property bool chartLoading: false
  property bool showPanelActions: true
  property string refreshTooltip: ""
  property string helpTooltip: ""
  property string settingsTooltip: ""
  property int visibleHours: 72
  property string temperatureUnit: "metric"
  property int scrollToTodayToken: 0
  property int hoverSegmentIndex: -1
  property real hoverContentX: 0
  property bool stripHoverActive: false
  property var tr: function(key) { return String(key || "") }

  signal refreshClicked()
  signal helpClicked()
  signal settingsClicked()

  readonly property var segments: chart && chart.segments ? chart.segments : []
  readonly property int segmentCount: segments.length
  readonly property string barIcon: chart && chart.current
    ? Model.currentIcon(chart.current, "\uE33D")
    : "\uE33D"

  readonly property var hoverSegment: root.hoverSegmentIndex >= 0 && root.hoverSegmentIndex < segmentCount
    ? segments[root.hoverSegmentIndex]
    : null

  readonly property int safeVisibleHours: Math.max(1, visibleHours)
  readonly property real dayGapWidth: 2
  readonly property real stripCornerRadius: Style.space(4)
  readonly property real stripBorderWidth: Math.max(1, borderWidth * Style.space(4))
  readonly property int dayBlockCount: chart && chart.dayMarkers ? chart.dayMarkers.length : 0
  readonly property int dayGapCount: Math.max(0, dayBlockCount - 1)
  readonly property real hourWidth: segmentCount > 0 && barFlick.width > 0
    ? barFlick.width / safeVisibleHours
    : 0
  readonly property real stripContentWidth: segmentCount > 0
    ? segmentCount * hourWidth + dayGapCount * dayGapWidth
    : barFlick.width

  property var viewportTempMin: null
  property var viewportTempMax: null
  property int viewportTempMinIndex: -1
  property int viewportTempMaxIndex: -1

  implicitWidth: Style.space(640)
  readonly property real barStripHeight: Style.space(40)
  readonly property real stripRowHeight: (barStripHeight - 1) / 2

  readonly property real stripBlockHeight: Style.font.caption + Style.space(4) + Style.space(2)
    + barStripHeight + Style.space(4) + Style.font.caption + Style.space(2)

  implicitHeight: headerRow.height + Style.space(4) + stripBlockHeight + Style.space(4)

  function colorFor(category) {
    var key = String(category || "cloudy")
    return colors[key] || colors.cloudy || "#9E9E9E"
  }

  function colorForTemp(band) {
    var key = String(band || "unknown")
    return tempColors[key] || tempColors.unknown || "#6B7280"
  }

  function colorForTempSegment(tempBand, tempC) {
    if (tempBand === null || tempBand === undefined || tempC === null || tempC === undefined)
      return "transparent"
    return colorForTemp(tempBand)
  }

  function formatTemperatureLabel(tempC) {
    if (tempC === null || tempC === undefined) return ""
    var value = Model.displayTemperature(tempC, root.temperatureUnit)
    if (value === null) return ""
    return Commons.I18n.formatNumber(value) + Model.temperatureUnitSymbol(root.temperatureUnit)
  }

  function formatTempMinLabel() {
    return formatTemperatureLabel(viewportTempMin)
  }

  function formatTempMaxLabel() {
    return formatTemperatureLabel(viewportTempMax)
  }

  function formatHourLabel(hour) {
    var h = parseInt(String(hour), 10)
    if (isNaN(h)) return ""
    return (h < 10 ? "0" : "") + String(h)
  }

  function gapsBeforeSegment(segmentIndex) {
    var markers = chart && chart.dayMarkers ? chart.dayMarkers : []
    var gaps = 0
    for (var m = 0; m < markers.length; m++) {
      var markerIndex = parseInt(String(markers[m].index), 10)
      if (markerIndex > 0 && markerIndex <= segmentIndex) gaps++
    }
    return gaps
  }

  function segmentX(segmentIndex) {
    if (segmentIndex < 0 || hourWidth <= 0) return 0
    return segmentIndex * hourWidth + gapsBeforeSegment(segmentIndex) * dayGapWidth
  }

  function segmentCenterX(segmentIndex) {
    return segmentX(segmentIndex) + hourWidth / 2
  }

  function segmentIndexAtContentX(x) {
    if (segmentCount <= 0 || hourWidth <= 0) return -1
    for (var i = 0; i < segmentCount; i++) {
      var sx = segmentX(i)
      if (x >= sx && x < sx + hourWidth) return i
    }
    if (x < 0 || x > segmentX(segmentCount - 1) + hourWidth) return -1
    var nearest = 0
    var best = Infinity
    for (var j = 0; j < segmentCount; j++) {
      var dist = Math.abs(x - segmentCenterX(j))
      if (dist < best) {
        best = dist
        nearest = j
      }
    }
    return nearest
  }

  function weatherCategoryLabel(category) {
    var key = String(category || "cloudy")
    return root.tr("help.weather." + key)
  }

  function hoverTemperatureLabel(segment) {
    if (!segment || segment.tempC === null || segment.tempC === undefined)
      return root.tr("chart.hover.noTemp")
    return formatTemperatureLabel(segment.tempC)
  }

  function firstVisibleSegmentIndex() {
    if (segmentCount <= 0) return 0
    var viewStart = barFlick.contentX
    for (var i = 0; i < segmentCount; i++) {
      if (segmentX(i) + hourWidth > viewStart) return i
    }
    return segmentCount - 1
  }

  function lastVisibleSegmentIndex() {
    if (segmentCount <= 0) return 0
    var viewEnd = barFlick.contentX + barFlick.width
    var last = 0
    for (var i = 0; i < segmentCount; i++) {
      if (segmentX(i) < viewEnd) last = i
    }
    return last
  }

  function segmentLabelX(segmentIndex, containerWidth, textWidth) {
    if (segmentCount <= 0 || segmentIndex < 0 || hourWidth <= 0) return 0
    var x = segmentCenterX(segmentIndex) - textWidth / 2
    return Math.max(0, Math.min(containerWidth - textWidth, x))
  }

  function updateViewportTemps() {
    if (!segmentCount || hourWidth <= 0) {
      viewportTempMin = null
      viewportTempMax = null
      viewportTempMinIndex = -1
      viewportTempMaxIndex = -1
      return
    }
    var start = firstVisibleSegmentIndex()
    var end = lastVisibleSegmentIndex()
    start = Math.max(0, start)
    end = Math.min(segmentCount - 1, end)
    var range = Model.temperatureDisplayRange(segments, start, end)
    viewportTempMin = range.displayTempMin
    viewportTempMax = range.displayTempMax
    viewportTempMinIndex = range.tempMinIndex
    viewportTempMaxIndex = range.tempMaxIndex
  }

  function scrollToToday() {
    if (!segmentCount || hourWidth <= 0) {
      barFlick.contentX = 0
      updateViewportTemps()
      return
    }
    var index = Model.segmentIndexForLocalToday(segments)
    var maxX = Math.max(0, stripContentWidth - barFlick.width)
    barFlick.contentX = Math.max(0, Math.min(maxX, segmentX(index)))
    updateViewportTemps()
  }

  onChartChanged: Qt.callLater(scrollToToday)
  onVisibleHoursChanged: Qt.callLater(function() {
    scrollToToday()
    updateViewportTemps()
  })
  onScrollToTodayTokenChanged: {
    if (scrollToTodayToken > 0) Qt.callLater(scrollToToday)
  }

  component TempViewportBadge: Item {
    id: badge
    property int segmentIndex: -1
    property string label: ""
    property bool isMaximum: false
    property bool showArrow: true
    property real trackWidth: 0

    readonly property color arrowColor: isMaximum ? "#E8955A" : "#5EC8E8"
    readonly property real hPad: Style.space(4)
    readonly property real vPad: Style.space(2)

    visible: label !== "" && segmentIndex >= 0 && trackWidth > 0
    height: pillRow.implicitHeight + vPad * 2
    width: pillRow.implicitWidth + hPad * 2
    z: 2
    anchors.verticalCenter: parent ? parent.verticalCenter : undefined
    x: root.segmentLabelX(segmentIndex, trackWidth, width)

    Rectangle {
      anchors.fill: parent
      radius: Style.space(3)
      color: Qt.rgba(0.07, 0.09, 0.09, 0.42)
      border.width: 1
      border.color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.22)
    }

    Row {
      id: pillRow
      anchors.centerIn: parent
      spacing: Style.space(3)
      layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight

      Text {
        visible: badge.showArrow
        textFormat: Text.PlainText
        text: isMaximum ? "▲" : "▼"
        color: badge.arrowColor
        font.family: root.fontFamily
        font.pixelSize: Math.max(8, Style.font.caption - 1)
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        textFormat: Text.PlainText
        text: label
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  Item {
    id: headerRow
    width: parent.width
    height: Math.max(Style.font.heading, Style.font.bodySmall, actionsRow.implicitHeight)
      + Style.space(4)

    readonly property real inset: Style.space(4)
    readonly property real headerGap: Style.space(8)
    readonly property bool showHeaderHover: root.stripHoverActive
      && root.hoverSegmentIndex >= 0
      && root.hoverSegment !== null
    readonly property real headerHoverMaxWidth: Math.max(
      Style.space(72),
      width - inset * 2 - actionsRow.width - headerGap * 3
    )

    Row {
      id: actionsRow
      spacing: Style.space(4)
      layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
      anchors.right: parent.right
      anchors.rightMargin: headerRow.inset
      anchors.verticalCenter: parent.verticalCenter

      Item {
        visible: root.showPanelActions
        implicitWidth: refreshBtn.implicitWidth
        implicitHeight: refreshBtn.implicitHeight

        PanelActionButton {
          id: refreshBtn
          anchors.fill: parent
          iconText: ""
          tooltipText: root.refreshTooltip
          foreground: root.foreground
          fontFamily: root.fontFamily
          enabled: !root.chartLoading
          onClicked: root.refreshClicked()
        }

        Text {
          id: refreshGlyph
          textFormat: Text.PlainText
          x: Math.round((parent.width - width) / 2)
          y: Math.round((parent.height - height) / 2)
          text: "󰑐"
          color: refreshBtn.enabled
            ? root.foreground
            : Qt.darker(root.foreground, 2.0)
          font.family: refreshBtn.fontFamily
          font.pixelSize: refreshBtn.fontSize

          RotationAnimator on rotation {
            running: root.chartLoading && !Style.reduceMotion
            from: 0
            to: 360
            duration: Style.duration(800)
            loops: Animation.Infinite
            onRunningChanged: if (!running) refreshGlyph.rotation = 0
          }
        }
      }

      PanelActionButton {
        visible: root.showPanelActions
        iconText: "?"
        tooltipText: root.helpTooltip
        foreground: root.foreground
        fontFamily: root.fontFamily
        fontSize: Style.font.body
        onClicked: root.helpClicked()
      }

      PanelActionButton {
        visible: root.showPanelActions
        iconText: "󰒓"
        tooltipText: root.settingsTooltip
        foreground: root.foreground
        fontFamily: root.fontFamily
        onClicked: root.settingsClicked()
      }
    }

    Item {
      id: headerMain
      anchors.left: parent.left
      anchors.leftMargin: headerRow.inset
      anchors.right: actionsRow.left
      anchors.rightMargin: headerRow.headerGap
      anchors.verticalCenter: parent.verticalCenter
      height: parent.height

      readonly property real heroFontSize: Style.font.heading
      readonly property real headerLineHeight: Math.round(heroFontSize * 1.15)
      readonly property color placeMuted: Qt.darker(root.foreground, 1.4)
      readonly property bool showPlace: chart && chart.locationName && String(chart.locationName) !== ""

      Row {
        id: headerLeading
        spacing: Style.space(6)
        height: headerMain.headerLineHeight
        layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
        anchors.left: parent.left
        anchors.verticalCenter: parent.verticalCenter

        Item {
          width: conditionIcon.implicitWidth
          height: headerLeading.height

          Text {
            id: conditionIcon
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.barIcon
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: headerMain.heroFontSize
          }
        }

        Item {
          visible: chart && chart.currentTempC !== null && chart.currentTempC !== undefined
          width: visible ? currentTempLabel.implicitWidth : 0
          height: headerLeading.height

          Text {
            id: currentTempLabel
            anchors.verticalCenter: parent.verticalCenter
            textFormat: Text.PlainText
            text: root.formatTemperatureLabel(chart ? chart.currentTempC : null)
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: headerMain.heroFontSize
            font.bold: true
          }
        }

        Item {
          width: Style.space(10)
          height: headerLeading.height
          visible: headerMain.showPlace
        }

        Item {
          id: placeRowSlot
          visible: headerMain.showPlace
          height: headerLeading.height
          implicitWidth: placeRow.implicitWidth

          Row {
            id: placeRow
            spacing: Style.space(4)
            anchors.verticalCenter: parent.verticalCenter

            Text {
              id: placePin
              textFormat: Text.PlainText
              text: "\uF041" // nf-fa-map_marker (Omarchy weather panel)
              color: headerMain.placeMuted
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
            }

            Text {
              id: placeName
              width: Math.max(
                0,
                headerMain.width
                  - placeRowSlot.x
                  - placePin.implicitWidth
                  - placeRow.spacing
              )
              textFormat: Text.PlainText
              text: chart && chart.locationName ? String(chart.locationName) : ""
              color: headerMain.placeMuted
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              font.weight: Font.Normal
              elide: Text.ElideRight
            }
          }
        }
      }
    }

    Column {
      id: headerHoverDetails
      visible: headerRow.showHeaderHover
      spacing: Style.space(1)
      width: headerRow.headerHoverMaxWidth
      anchors.horizontalCenter: parent.horizontalCenter
      anchors.verticalCenter: parent.verticalCenter
      z: 1

      Text {
        id: headerHoverWhen
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: root.hoverSegment
          ? Model.formatSegmentDayLine(root.hoverSegment.time, Commons.I18n.formatLocale)
            + " · "
            + Model.formatSegmentClock(root.hoverSegment.time)
          : ""
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        font.bold: true
      }

      Text {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        elide: Text.ElideRight
        textFormat: Text.PlainText
        text: root.hoverSegment
          ? root.weatherCategoryLabel(root.hoverSegment.category)
            + " · "
            + root.hoverTemperatureLabel(root.hoverSegment)
          : ""
        color: headerMain.placeMuted
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
      }
    }
  }

  Flickable {
    id: barFlick
    anchors.top: headerRow.bottom
    anchors.topMargin: Style.space(4)
    width: parent.width
    height: root.stripBlockHeight
    clip: true
      boundsBehavior: Flickable.StopAtBounds
      flickableDirection: Flickable.HorizontalFlick
      interactive: stripContentWidth > width + 1
      contentWidth: Math.max(width, stripContentWidth)
      contentHeight: height
      maximumFlickVelocity: 2800

      onContentXChanged: root.updateViewportTemps()
      onWidthChanged: Qt.callLater(function() {
        root.scrollToToday()
        root.updateViewportTemps()
      })

      ScrollBar.horizontal: ScrollBar {
        policy: barFlick.interactive ? ScrollBar.AsNeeded : ScrollBar.AlwaysOff
      }

      Item {
        id: stripContent
        width: root.stripContentWidth
        height: parent.height

        Item {
          id: dayRow
          width: parent.width
          height: Style.font.caption + Style.space(4)

          Repeater {
            model: chart && chart.dayMarkers ? chart.dayMarkers : []
            delegate: Text {
              required property var modelData
              required property int index
              textFormat: Text.PlainText
              x: root.segmentLabelX(modelData.index, dayRow.width, width)
              text: Model.formatDayShort(modelData.day, Commons.I18n.formatLocale)
              color: Qt.darker(root.foreground, 1.25)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Item {
          id: barBox
          width: parent.width
          height: root.barStripHeight
          anchors.top: dayRow.bottom
          anchors.topMargin: Style.space(2)

          Repeater {
            model: chart && chart.dayMarkers ? chart.dayMarkers : []
            delegate: Rectangle {
              required property var modelData
              required property int index
              readonly property int blockStart: parseInt(String(modelData.index), 10)
              readonly property int blockEnd: {
                var markers = chart && chart.dayMarkers ? chart.dayMarkers : []
                if (index + 1 < markers.length)
                  return parseInt(String(markers[index + 1].index), 10) - 1
                return root.segmentCount - 1
              }
              readonly property bool firstDay: index === 0
              readonly property bool lastDay: {
                var markers = chart && chart.dayMarkers ? chart.dayMarkers : []
                return index === markers.length - 1
              }
              visible: root.hourWidth > 0 && blockEnd >= blockStart
              z: 0
              y: 0
              height: parent.height
              x: root.segmentX(blockStart)
              width: Math.max(0, root.segmentX(blockEnd) + root.hourWidth - x)
              color: "transparent"
              border.width: root.stripBorderWidth
              border.color: root.borderColor
              topLeftRadius: firstDay ? root.stripCornerRadius : 0
              bottomLeftRadius: firstDay ? root.stripCornerRadius : 0
              topRightRadius: lastDay ? root.stripCornerRadius : 0
              bottomRightRadius: lastDay ? root.stripCornerRadius : 0
            }
          }

          Column {
            z: 1
            anchors.fill: parent
            spacing: 0

            Item {
              width: parent.width
              height: root.stripRowHeight
              Repeater {
                model: root.segments
                delegate: Rectangle {
                  required property var modelData
                  required property int index
                  x: root.segmentX(index)
                  height: parent.height
                  width: root.hourWidth
                  color: root.colorFor(modelData.category)
                }
              }
            }

            Item {
              width: parent.width
              height: 1
              Repeater {
                model: chart && chart.dayMarkers ? chart.dayMarkers : []
                delegate: Rectangle {
                  required property var modelData
                  required property int index
                  readonly property int blockStart: parseInt(String(modelData.index), 10)
                  readonly property int blockEnd: {
                    var markers = chart && chart.dayMarkers ? chart.dayMarkers : []
                    if (index + 1 < markers.length)
                      return parseInt(String(markers[index + 1].index), 10) - 1
                    return root.segmentCount - 1
                  }
                  visible: root.hourWidth > 0 && blockEnd >= blockStart
                  x: root.segmentX(blockStart)
                  width: Math.max(0, root.segmentX(blockEnd) + root.hourWidth - x)
                  height: 1
                  color: root.borderColor
                }
              }
            }

            Item {
              width: parent.width
              height: root.stripRowHeight

              Repeater {
                model: root.segments
                delegate: Rectangle {
                  required property var modelData
                  required property int index
                  x: root.segmentX(index)
                  height: parent.height
                  width: root.hourWidth
                  color: root.colorForTempSegment(modelData.tempBand, modelData.tempC)
                }
              }

              TempViewportBadge {
                segmentIndex: root.viewportTempMinIndex
                trackWidth: parent.width
                label: root.formatTempMinLabel()
                isMaximum: false
                showArrow: true
                visible: viewportTempMin !== null && viewportTempMax !== null
                  && viewportTempMin !== viewportTempMax
              }

              TempViewportBadge {
                segmentIndex: root.viewportTempMaxIndex
                trackWidth: parent.width
                label: root.formatTempMaxLabel()
                isMaximum: true
                showArrow: true
                visible: viewportTempMin !== null && viewportTempMax !== null
                  && viewportTempMin !== viewportTempMax
              }

              TempViewportBadge {
                segmentIndex: root.viewportTempMinIndex
                trackWidth: parent.width
                label: root.formatTempMaxLabel()
                isMaximum: false
                showArrow: false
                visible: viewportTempMin !== null && viewportTempMax !== null
                  && viewportTempMin === viewportTempMax
              }
            }
          }
        }

        Item {
          id: hourRow
          width: parent.width
          height: Style.font.caption + Style.space(2)
          anchors.top: barBox.bottom
          anchors.topMargin: Style.space(4)

          Repeater {
            model: chart && chart.hourTicks ? chart.hourTicks : []
            delegate: Text {
              required property var modelData
              textFormat: Text.PlainText
              x: root.segmentLabelX(modelData.index, hourRow.width, width)
              text: root.formatHourLabel(modelData.hour)
              color: Qt.darker(root.foreground, 1.35)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Rectangle {
          id: stripHoverColumn
          z: 30
          visible: root.stripHoverActive && root.hoverSegmentIndex >= 0 && root.hourWidth > 0
          y: dayRow.y
          height: hourRow.y + hourRow.height - dayRow.y
          width: root.hourWidth
          x: root.hoverSegmentIndex >= 0
            ? root.segmentX(root.hoverSegmentIndex)
            : 0
          color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.1)
          border.width: 0
        }

        Rectangle {
          id: stripHoverLine
          z: 31
          visible: root.stripHoverActive && root.hoverSegmentIndex >= 0
          y: dayRow.y
          height: hourRow.y + hourRow.height - dayRow.y
          width: Math.max(1, root.stripBorderWidth)
          x: root.hoverContentX - width / 2
          color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, 0.9)
        }

        MouseArea {
          id: stripHoverArea
          z: 50
          anchors.top: dayRow.top
          anchors.bottom: hourRow.bottom
          width: stripContent.width
          hoverEnabled: true
          acceptedButtons: Qt.NoButton
          cursorShape: containsMouse && root.segmentCount > 0 ? Qt.CrossCursor : Qt.ArrowCursor

          onContainsMouseChanged: root.stripHoverActive = containsMouse
          onExited: {
            root.hoverSegmentIndex = -1
            root.stripHoverActive = false
          }

          onPositionChanged: function(mouse) {
            if (!containsMouse || root.segmentCount <= 0) return
            root.hoverContentX = mouse.x
            root.hoverSegmentIndex = root.segmentIndexAtContentX(mouse.x)
          }

          onEntered: {
            if (root.segmentCount <= 0) return
            root.hoverContentX = stripHoverArea.mouseX
            root.hoverSegmentIndex = root.segmentIndexAtContentX(stripHoverArea.mouseX)
          }
        }
      }
    }

  Component.onCompleted: updateViewportTemps()
}
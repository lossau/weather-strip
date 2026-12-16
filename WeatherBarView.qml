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
  property int scrollToTodayToken: 0

  signal refreshClicked()
  signal helpClicked()
  signal settingsClicked()

  readonly property var segments: chart && chart.segments ? chart.segments : []
  readonly property int segmentCount: segments.length
  readonly property string barIcon: chart && chart.current
    ? Model.currentIcon(chart.current, "\uE33D")
    : "\uE33D"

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

  function formatTempMinLabel() {
    if (viewportTempMin === null || viewportTempMin === undefined) return ""
    return Commons.I18n.formatNumber(viewportTempMin) + "°"
  }

  function formatTempMaxLabel() {
    if (viewportTempMax === null || viewportTempMax === undefined) return ""
    return Commons.I18n.formatNumber(viewportTempMax) + "°"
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

  Item {
    id: headerRow
    width: parent.width
    height: Math.max(Style.font.body, Style.font.subtitle, refreshBtn.implicitHeight)
      + Style.space(4)

    readonly property real inset: Style.space(4)
    readonly property real headerGap: Style.space(8)

    Row {
      id: currentWeatherRow
      spacing: Style.space(4)
      layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
      anchors.left: parent.left
      anchors.leftMargin: headerRow.inset
      anchors.verticalCenter: parent.verticalCenter

      Text {
        visible: chart && chart.currentTempC !== null && chart.currentTempC !== undefined
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: "🌡️ " + Commons.I18n.formatNumber(chart ? chart.currentTempC : "") + "°C"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }

      Text {
        textFormat: Text.PlainText
        anchors.verticalCenter: parent.verticalCenter
        text: root.barIcon
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.subtitle
      }
    }

    Text {
      id: placeLabel
      anchors.left: currentWeatherRow.right
      anchors.leftMargin: headerRow.headerGap
      anchors.right: actionsRow.left
      anchors.rightMargin: headerRow.headerGap
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "📍 " + (chart && chart.locationName ? chart.locationName : "")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
    }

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
                  color: root.colorForTemp(modelData.tempBand)
                }
              }

              Text {
                readonly property int segmentIndex: root.viewportTempMinIndex
                visible: viewportTempMin !== null && viewportTempMax !== null
                  && viewportTempMin !== viewportTempMax && segmentIndex >= 0
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                x: root.segmentLabelX(segmentIndex, parent.width, width)
                text: root.formatTempMinLabel()
                color: "#000000"
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Text {
                readonly property int segmentIndex: root.viewportTempMaxIndex
                visible: viewportTempMin !== null && viewportTempMax !== null
                  && viewportTempMin !== viewportTempMax && segmentIndex >= 0
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                x: root.segmentLabelX(segmentIndex, parent.width, width)
                text: root.formatTempMaxLabel()
                color: "#000000"
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
              }

              Text {
                readonly property int segmentIndex: root.viewportTempMinIndex
                visible: viewportTempMin !== null && viewportTempMax !== null
                  && viewportTempMin === viewportTempMax && segmentIndex >= 0
                textFormat: Text.PlainText
                anchors.verticalCenter: parent.verticalCenter
                x: root.segmentLabelX(segmentIndex, parent.width, width)
                text: root.formatTempMaxLabel()
                color: "#000000"
                font.family: root.fontFamily
                font.pixelSize: Style.font.caption
                font.bold: true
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
      }
    }

  Component.onCompleted: updateViewportTemps()
}
import QtQuick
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
  property string settingsTooltip: ""

  signal refreshClicked()
  signal settingsClicked()

  readonly property var segments: chart && chart.segments ? chart.segments : []
  readonly property int segmentCount: segments.length
  readonly property string barIcon: chart && chart.current
    ? Model.currentIcon(chart.current, "\uE33D")
    : "\uE33D"
  readonly property bool hasTempRange: chart && chart.displayTempMin !== null
    && chart.displayTempMin !== undefined

  implicitWidth: Style.space(640)
  readonly property real barStripHeight: Style.space(40)
  readonly property real stripRowHeight: (barStripHeight - 1) / 2

  implicitHeight: headerRow.height + Style.space(4) + dayRow.height
    + barBox.height + hourRow.height + Style.space(4)

  function colorFor(category) {
    var key = String(category || "cloudy")
    return colors[key] || colors.cloudy || "#9E9E9E"
  }

  function colorForTemp(band) {
    var key = String(band || "unknown")
    return tempColors[key] || tempColors.unknown || "#6B7280"
  }

  function formatTempMinLabel() {
    if (!hasTempRange) return ""
    return Commons.I18n.formatNumber(chart.displayTempMin) + "°"
  }

  function formatTempMaxLabel() {
    if (!hasTempRange) return ""
    return Commons.I18n.formatNumber(chart.displayTempMax) + "°"
  }

  function formatHourLabel(hour) {
    var h = parseInt(String(hour), 10)
    if (isNaN(h)) return ""
    return (h < 10 ? "0" : "") + String(h)
  }

  Item {
    id: headerRow
    width: parent.width
    height: Math.max(Style.font.body, Style.font.subtitle, refreshBtn.implicitHeight)
      + Style.space(4)

    readonly property real inset: Style.space(4)

    Text {
      id: placeLabel
      anchors.left: parent.left
      anchors.leftMargin: headerRow.inset
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "📍 " + (chart && chart.locationName ? chart.locationName : "")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
      width: Math.max(0, headerRow.width - actionsRow.width - headerRow.inset * 2 - Style.space(8))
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
        iconText: "󰒓"
        tooltipText: root.settingsTooltip
        foreground: root.foreground
        fontFamily: root.fontFamily
        onClicked: root.settingsClicked()
      }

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
  }

  Item {
    id: dayRow
    width: parent.width
    height: Style.font.caption + Style.space(4)
    anchors.top: headerRow.bottom
    anchors.topMargin: Style.space(4)

    Repeater {
      model: chart && chart.dayMarkers ? chart.dayMarkers : []
      delegate: Text {
        required property var modelData
        required property int index
        textFormat: Text.PlainText
        x: root.segmentCount > 0
          ? (modelData.index / root.segmentCount) * dayRow.width
          : 0
        text: Model.formatDayShort(modelData.day, Commons.I18n.formatLocale)
        color: Qt.darker(root.foreground, 1.25)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }

  Rectangle {
    id: barBox
    width: parent.width
    height: root.barStripHeight
    anchors.top: dayRow.bottom
    anchors.topMargin: Style.space(2)
    radius: Style.space(4)
    color: "transparent"
    border.width: Math.max(1, root.borderWidth * Style.space(4))
    border.color: root.borderColor
    clip: true

    Column {
      anchors.fill: parent
      spacing: 0

      Row {
        width: parent.width
        height: root.stripRowHeight
        spacing: 0
        Repeater {
          model: root.segments
          delegate: Rectangle {
            required property var modelData
            required property int index
            height: parent.height
            width: root.segmentCount > 0 ? barBox.width / root.segmentCount : 0
            color: root.colorFor(modelData.category)
          }
        }
      }

      Rectangle {
        width: parent.width
        height: 1
        color: root.borderColor
      }

      Item {
        width: parent.width
        height: root.stripRowHeight

        Row {
          anchors.fill: parent
          spacing: 0
          Repeater {
            model: root.segments
            delegate: Rectangle {
              required property var modelData
              required property int index
              height: parent.height
              width: root.segmentCount > 0 ? barBox.width / root.segmentCount : 0
              color: root.colorForTemp(modelData.tempBand)
            }
          }
        }

        Text {
          readonly property int segmentIndex: chart && chart.tempMinIndex !== undefined
            ? parseInt(String(chart.tempMinIndex), 10)
            : -1
          visible: root.hasTempRange && chart.displayTempMin !== chart.displayTempMax
            && segmentIndex >= 0
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          x: root.segmentCount > 0
            ? ((segmentIndex + 0.5) / root.segmentCount) * parent.width - width / 2
            : 0
          text: root.formatTempMinLabel()
          color: "#000000"
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          readonly property int segmentIndex: chart && chart.tempMaxIndex !== undefined
            ? parseInt(String(chart.tempMaxIndex), 10)
            : -1
          visible: root.hasTempRange && chart.displayTempMin !== chart.displayTempMax
            && segmentIndex >= 0
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          x: root.segmentCount > 0
            ? ((segmentIndex + 0.5) / root.segmentCount) * parent.width - width / 2
            : 0
          text: root.formatTempMaxLabel()
          color: "#000000"
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          font.bold: true
        }

        Text {
          readonly property int segmentIndex: chart && chart.tempMinIndex !== undefined
            ? parseInt(String(chart.tempMinIndex), 10)
            : -1
          visible: root.hasTempRange && chart.displayTempMin === chart.displayTempMax
            && segmentIndex >= 0
          textFormat: Text.PlainText
          anchors.verticalCenter: parent.verticalCenter
          x: root.segmentCount > 0
            ? ((segmentIndex + 0.5) / root.segmentCount) * parent.width - width / 2
            : 0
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
        x: root.segmentCount > 0
          ? (modelData.index / root.segmentCount) * hourRow.width - width / 2
          : 0
        text: root.formatHourLabel(modelData.hour)
        color: Qt.darker(root.foreground, 1.35)
        font.family: root.fontFamily
        font.pixelSize: Style.font.caption
      }
    }
  }
}
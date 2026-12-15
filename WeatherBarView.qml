import QtQuick
import qs.Commons
import qs.Commons as Commons
import "Model.js" as Model

Item {
  id: root

  property var chart: null
  property var colors: Model.defaultBarColors()
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property real borderWidth: 0.2
  property color borderColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.35)

  readonly property var segments: chart && chart.segments ? chart.segments : []
  readonly property int segmentCount: segments.length
  readonly property string barIcon: chart && chart.current
    ? Model.currentIcon(chart.current, "\uE33D")
    : "\uE33D"

  implicitWidth: Style.space(640)
  implicitHeight: headerRow.height + Style.space(6) + dayRow.height + barBox.height + hourRow.height + Style.space(4)

  function colorFor(category) {
    var key = String(category || "cloudy")
    return colors[key] || colors.cloudy || "#9E9E9E"
  }

  function formatHourLabel(hour) {
    var h = parseInt(String(hour), 10)
    if (isNaN(h)) return ""
    return (h < 10 ? "0" : "") + String(h)
  }

  Item {
    id: headerRow
    width: parent.width
    height: Math.max(Style.font.body, Style.font.subtitle) + Style.space(8)

    Text {
      id: placeLabel
      anchors.left: parent.left
      anchors.leftMargin: Style.space(4)
      anchors.verticalCenter: parent.verticalCenter
      textFormat: Text.PlainText
      text: "📍 " + (chart && chart.locationName ? chart.locationName : "")
      color: root.foreground
      font.family: root.fontFamily
      font.pixelSize: Style.font.body
      elide: Text.ElideRight
      width: Math.min(implicitWidth, root.width * 0.5)
    }

    Row {
      spacing: Style.space(10)
      layoutDirection: Commons.I18n.rightToLeft ? Qt.RightToLeft : Qt.LeftToRight
      anchors.right: parent.right
      anchors.rightMargin: Style.space(4)
      anchors.verticalCenter: parent.verticalCenter

      Text {
        visible: chart && chart.currentTempC !== null && chart.currentTempC !== undefined
        textFormat: Text.PlainText
        text: "🌡️ " + Commons.I18n.formatNumber(chart ? chart.currentTempC : "") + "°C"
        color: root.foreground
        font.family: root.fontFamily
        font.pixelSize: Style.font.body
      }

      Rectangle {
        width: 1
        height: Style.font.body
        color: Qt.rgba(root.foreground.r, root.foreground.g, root.foreground.b, 0.25)
        anchors.verticalCenter: parent.verticalCenter
      }

      Text {
        textFormat: Text.PlainText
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
    height: Style.space(36)
    anchors.top: dayRow.bottom
    anchors.topMargin: Style.space(2)
    radius: Style.space(4)
    color: "transparent"
    border.width: Math.max(1, root.borderWidth * Style.space(4))
    border.color: root.borderColor
    clip: true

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
          color: root.colorFor(modelData.category)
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
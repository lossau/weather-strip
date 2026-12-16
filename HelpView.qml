import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Column {
  id: root

  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family
  property var barColors: Model.defaultBarColors()
  property var tempColors: Model.defaultTempColors()

  readonly property color mutedText: Qt.darker(root.foreground, 1.25)
  readonly property color borderColor: Qt.rgba(foreground.r, foreground.g, foreground.b, 0.35)
  readonly property real stripHeight: Math.max(14, Style.space(12))
  readonly property var demoWeatherPattern: [
    "clear", "clear", "clear", "partlyCloudy", "partlyCloudy", "cloudy", "cloudy",
    "scatteredRain", "rain", "rain", "scatteredRain", "partlyCloudy", "clear", "clear",
    "cloudy", "scatteredRain", "rain", "cloudy", "partlyCloudy", "clear",
    "scatteredSnow", "snow", "cloudy", "clear"
  ]
  readonly property var demoTempPattern: [
    "freezing", "veryCold", "cold", "chilly", "cool", "mild", "warm", "hot", "scorching",
    "hot", "warm", "mild", "cool", "chilly", "cold", "veryCold", "mild", "warm", "hot",
    "warm", "mild", "cool", "chilly", "cold"
  ]

  signal backClicked()

  Commons.Translations { id: i18n; directory: Qt.resolvedUrl("i18n") }

  width: parent ? parent.width : implicitWidth
  spacing: Style.space(10)

  function t(key) {
    return i18n.t(key)
  }

  function colorForBar(category) {
    var key = String(category || "cloudy")
    return barColors[key] || barColors.cloudy || "#9E9E9E"
  }

  function colorForTemp(band) {
    var key = String(band || "unknown")
    return tempColors[key] || tempColors.unknown || "#6B7280"
  }

  function pickColor(colorMap, key, fallback) {
    var k = String(key || "")
    if (k !== "" && colorMap && colorMap[k] !== undefined && colorMap[k] !== null)
      return String(colorMap[k])
    return fallback
  }

  function paintDemoStrip(ctx, w, h, pattern, colorMap, fallback) {
    if (!ctx || w <= 1 || h <= 1 || !pattern || pattern.length === 0)
      return

    var cols = pattern.length
    var colW = w / cols
    if (colW <= 0)
      return

    ctx.clearRect(0, 0, w, h)
    ctx.strokeStyle = root.borderColor.toString()
    ctx.lineWidth = 1
    ctx.strokeRect(0.5, 0.5, w - 1, h - 1)

    var i
    for (i = 0; i < cols; i++) {
      var x0 = i * colW
      var x1 = i + 1 < cols ? (i + 1) * colW : w
      var ix0 = Math.ceil(x0) + (i === 0 ? 1 : 0)
      var ix1 = i + 1 < cols ? Math.floor(x1) : w - 1
      var sw = Math.max(0, ix1 - ix0)
      if (sw <= 0)
        continue
      ctx.fillStyle = pickColor(colorMap, pattern[i], fallback)
      ctx.fillRect(ix0, 1, sw, h - 2)
    }
  }

  component LegendFlow: Flow {
    property var keys: []
    property bool forTemp: false
    width: parent.width
    spacing: Style.space(6)

    Repeater {
      model: parent.keys
      delegate: Row {
        required property var modelData
        spacing: Style.space(4)

        Rectangle {
          width: Style.space(12)
          height: Style.space(12)
          radius: Style.space(2)
          anchors.verticalCenter: parent.verticalCenter
          color: parent.parent.forTemp
              ? root.colorForTemp(modelData)
              : root.colorForBar(modelData)
          border.width: 1
          border.color: root.borderColor
        }

        Text {
          textFormat: Text.PlainText
          text: parent.parent.forTemp
              ? root.t("help.temp." + String(modelData))
              : root.t("help.weather." + String(modelData))
          color: Qt.darker(root.foreground, 1.15)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          anchors.verticalCenter: parent.verticalCenter
        }
      }
    }
  }

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: root.t("help.stripIntro")
    wrapMode: Text.WordWrap
    color: Qt.darker(root.foreground, 1.1)
    font.family: root.fontFamily
    font.pixelSize: Style.font.bodySmall
  }

  Column {
    width: parent.width
    spacing: Style.space(6)

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.t("help.upperTitle")
      color: root.mutedText
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    Canvas {
      width: parent.width
      height: root.stripHeight + 2
      antialiasing: false
      property var pattern: root.demoWeatherPattern
      property var colors: root.barColors
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()
      onPatternChanged: requestPaint()
      onColorsChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        root.paintDemoStrip(ctx, width, height, pattern, colors, root.colorForBar("cloudy"))
      }
      Component.onCompleted: requestPaint()
    }

    LegendFlow {
      keys: Model.BAR_CATEGORIES || []
      forTemp: false
    }
  }

  Column {
    width: parent.width
    spacing: Style.space(6)

    Text {
      width: parent.width
      textFormat: Text.PlainText
      text: root.t("help.lowerTitle")
      color: root.mutedText
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
    }

    Canvas {
      width: parent.width
      height: root.stripHeight + 2
      antialiasing: false
      property var pattern: root.demoTempPattern
      property var colors: root.tempColors
      onWidthChanged: requestPaint()
      onHeightChanged: requestPaint()
      onPatternChanged: requestPaint()
      onColorsChanged: requestPaint()
      onPaint: {
        var ctx = getContext("2d")
        root.paintDemoStrip(ctx, width, height, pattern, colors, root.colorForTemp("unknown"))
      }
      Component.onCompleted: requestPaint()
    }

    LegendFlow {
      keys: Model.TEMP_BANDS || []
      forTemp: true
    }
  }

  Text {
    width: parent.width
    textFormat: Text.PlainText
    text: root.t("help.footer")
    wrapMode: Text.WordWrap
    color: Qt.darker(root.foreground, 1.35)
    font.family: root.fontFamily
    font.pixelSize: Style.font.caption
    topPadding: Style.space(2)
  }

  Row {
    width: parent.width
    spacing: Style.space(8)
    topPadding: Style.space(4)
    Button {
      text: root.t("action.back")
      onClicked: root.backClicked()
    }
  }
}
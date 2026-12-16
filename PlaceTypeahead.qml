import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

Item {
  id: root

  property string label: ""
  property string placeholderText: ""
  property string text: ""
  property var suggestions: []
  property int selectedIndex: 0
  property bool loading: false
  property string emptyText: ""
  property color foreground: Commons.Color.foreground
  property color accent: Commons.Color.accent
  property string fontFamily: Style.font.family

  signal textEdited(string value)
  signal suggestionPicked(var item)
  signal selectionDelta(int delta)
  signal highlightIndex(int index)
  signal commitSelection()

  readonly property bool inputActive: field.activeFocus
  readonly property bool pickerActive: field.activeFocus || suggestionPopup.opened
  readonly property string fieldText: field.text
  function blurInput() { field.focus = false }

  function syncFieldText() {
    if (field.text === root.text) return
    _programmaticFieldSync = true
    field.text = root.text
    _programmaticFieldSync = false
  }

  readonly property bool showDropdown: field.activeFocus
      && String(field.text || "").replace(/^\s+|\s+$/g, "").length >= 2

  readonly property bool popupOpen: showDropdown
      && (loading || suggestions.length > 0 || emptyText !== "")

  property bool _programmaticFieldSync: false

  implicitWidth: Style.spacing.searchableDropdownWidth
  implicitHeight: fieldBlock.height
  width: parent ? parent.width : implicitWidth

  function applySuggestion(item) {
    if (!item) return
    var display = Model.locationSelectorText(item)
    _programmaticFieldSync = true
    root.text = display
    field.text = display
    _programmaticFieldSync = false
    suggestionPopup.close()
    field.focus = false
    root.suggestionPicked(item)
  }

  onTextChanged: syncFieldText()
  onPopupOpenChanged: {
    if (popupOpen) suggestionPopup.open()
    else suggestionPopup.close()
  }

  Column {
    id: fieldBlock
    width: parent.width
    spacing: Style.spacing.labelGap

    Text {
      textFormat: Text.PlainText
      visible: root.label !== ""
      text: root.label
      color: Qt.darker(root.foreground, 1.4)
      font.family: root.fontFamily
      font.pixelSize: Style.font.caption
      font.bold: true
    }

    TextField {
      id: field
      width: parent.width
      placeholderText: root.placeholderText
      foreground: root.foreground
      accent: root.accent
      font.family: root.fontFamily
      onTextChanged: {
        root.text = text
        if (!root._programmaticFieldSync) root.textEdited(text)
      }

      Keys.onPressed: function(event) {
        if (event.key === Qt.Key_Escape) {
          suggestionPopup.close()
          field.focus = false
          event.accepted = true
        } else if (event.key === Qt.Key_Down) {
          if (root.suggestions.length > 0) {
            root.selectionDelta(1)
            event.accepted = true
          }
        } else if (event.key === Qt.Key_Up) {
          if (root.suggestions.length > 0) {
            root.selectionDelta(-1)
            event.accepted = true
          }
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
          if (root.suggestions.length > 0) {
            var idx = Math.max(0, Math.min(root.selectedIndex, root.suggestions.length - 1))
            root.applySuggestion(root.suggestions[idx])
          }
          event.accepted = true
        }
      }
    }
  }

  Popup {
    id: suggestionPopup
    parent: field
    x: 0
    y: field.height + Style.space(4)
    width: field.width
    modal: false
    focus: false
    closePolicy: Popup.CloseOnPressOutsideParent | Popup.CloseOnEscape
    padding: Style.spacing.hairline
    leftPadding: Border.left(popupBorderSpec) + Style.spacing.hairline
    rightPadding: Border.right(popupBorderSpec) + Style.spacing.hairline
    topPadding: Border.top(popupBorderSpec) + Style.spacing.hairline
    bottomPadding: Border.bottom(popupBorderSpec) + Style.spacing.hairline

    readonly property var popupBorderSpec: Border.localOrSurfaceSpec(
      "popups", "border", Commons.Color.popups.border, Commons.Color.popups.border, Style.normalBorderWidth)

    background: BorderSurface {
      color: Commons.Color.popups.background
      borderSpec: suggestionPopup.popupBorderSpec
      radius: Style.cornerRadius
    }

    implicitHeight: Math.min(
      listColumn.implicitHeight + topPadding + bottomPadding,
      Style.spacing.popupRowHeight * 7 + Style.space(24))

    contentItem: Column {
      id: listColumn
      width: parent.width
      spacing: 0

      Text {
        width: parent.width
        visible: root.loading
        textFormat: Text.PlainText
        text: Commons.I18n.t("common.loading")
        horizontalAlignment: Text.AlignHCenter
        color: Qt.darker(root.foreground, 1.45)
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        topPadding: Style.space(8)
        bottomPadding: Style.space(8)
      }

      Text {
        width: parent.width
        visible: !root.loading && root.suggestions.length === 0 && root.emptyText !== ""
        textFormat: Text.PlainText
        text: root.emptyText
        color: Qt.darker(root.foreground, 1.5)
        font.family: root.fontFamily
        font.pixelSize: Style.font.bodySmall
        wrapMode: Text.WordWrap
        topPadding: Style.space(8)
        bottomPadding: Style.space(8)
        leftPadding: Style.space(8)
        rightPadding: Style.space(8)
      }

      Repeater {
        model: root.loading ? [] : root.suggestions

        Rectangle {
          required property var modelData
          required property int index
          width: listColumn.width
          height: nameRow.implicitHeight + Style.space(10)
          radius: Style.cornerRadius
          color: index === root.selectedIndex
            ? Style.hoverFillFor(root.foreground, root.accent)
            : "transparent"

          Row {
            id: nameRow
            anchors.left: parent.left
            anchors.leftMargin: Style.space(10)
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(8)
            width: parent.width - Style.space(20)

            Text {
              id: cityName
              textFormat: Text.PlainText
              text: modelData.name
              color: index === root.selectedIndex
                ? Style.hoverStateColor(root.foreground, root.accent)
                : root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
              maximumLineCount: 1
              width: Math.min(implicitWidth, nameRow.width * 0.42)
            }
            Text {
              textFormat: Text.PlainText
              visible: text !== ""
              text: modelData.description || ""
              color: Qt.darker(root.foreground, 1.5)
              font.family: root.fontFamily
              font.pixelSize: Style.font.bodySmall
              elide: Text.ElideRight
              width: Math.max(0, nameRow.width - cityName.width - Style.space(8))
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onEntered: root.highlightIndex(index)
            onClicked: root.applySuggestion(modelData)
          }
        }
      }
    }
  }

  Component.onCompleted: syncFieldText()
}
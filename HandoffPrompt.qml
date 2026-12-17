import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import QtQuick
import qs.Commons
import qs.Commons as Commons
import qs.Ui

Item {
  id: root

  property var shell: null
  property var manifest: null

  property bool opened: false
  property bool fileExists: false
  property bool applyingText: false

  readonly property string promptPath: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy/handoff-prompt.txt"
  readonly property string defaultPromptPath: Qt.resolvedUrl("default-prompt.txt").toString().replace(/^file:\/\//, "")

  property string fontFamily: Style.font.menuFamily
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property color accent: Commons.Color.accent
  property color scrim: Commons.Color.menu.scrim
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  readonly property int cornerRadius: Style.cornerRadius
  property int contentMargin: Style.spacing.panelPadding
  property int contentSpacing: Style.spacing.lg
  property int cardWidth: Math.min(Style.space(560), Math.max(Style.space(260), panel.width - Style.gapsOut * 2))

  readonly property int minEditorHeight: Style.space(110)
  readonly property int maxEditorHeight: Style.space(280)
  readonly property int desiredEditorHeight: Math.max(
    minEditorHeight,
    Math.min(
      maxEditorHeight,
      Math.ceil(editor.contentHeight) + Style.spacing.inputPaddingY * 2 + Border.top(editorFrame.borderSpec) + Border.bottom(editorFrame.borderSpec)
    )
  )
  readonly property int availableEditorHeight: Math.max(
    Style.space(64),
    panel.height - Style.gapsOut * 2 - card.contentTopInset - card.contentBottomInset - headerItem.implicitHeight - footerItem.implicitHeight - root.contentSpacing * 2
  )

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  FileView {
    id: defaultPromptFile
    path: root.defaultPromptPath
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: promptFile
    path: root.promptPath
    blockLoading: true
    printErrors: false
    onLoaded: root.fileExists = true
    onLoadFailed: root.fileExists = false
  }

  Process {
    id: saveProc
    property string pendingText: ""
    command: [
      "bash", "-c",
      "umask 077; dir=$(dirname \"$1\"); mkdir -p \"$dir\"; tmp=$(mktemp \"$dir/.hp.XXXXXX\"); cat > \"$tmp\"; mv -f \"$tmp\" \"$1\"",
      "_",
      root.promptPath
    ]
    stdinEnabled: true
    onStarted: {
      write(saveProc.pendingText)
      stdinEnabled = false
    }
  }

  function applyLoadedText() {
    defaultPromptFile.reload()
    promptFile.reload()
    var next = root.fileExists ? promptFile.text() : defaultPromptFile.text()
    root.applyingText = true
    editor.text = next || ""
    editor.cursorPosition = editor.length
    editorFlickable.contentY = Math.max(0, editorFlickable.contentHeight - editorFlickable.height)
    root.applyingText = false
  }

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }
    if (payload.fontFamily) root.fontFamily = payload.fontFamily

    root.applyLoadedText()
    root.opened = true
    Qt.callLater(function() { editor.forceActiveFocus() })
  }

  function close() {
    root.opened = false
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "le-dawg.handoff-prompt")
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function saveAndClose() {
    saveProc.pendingText = editor.text
    saveProc.stdinEnabled = true
    saveProc.running = true
    root.fileExists = true
    root.dismiss()
  }

  OverlayWindow {
    id: panel
    shown: root.opened
    WlrLayershell.namespace: "le-dawg-handoff-prompt"

    Rectangle {
      anchors.fill: parent
      color: root.scrim
    }

    MouseArea {
      anchors.fill: parent
      onClicked: root.dismiss()
    }

    BorderSurface {
      id: card
      width: root.cardWidth
      height: contentColumn.implicitHeight + card.contentTopInset + card.contentBottomInset
      radius: root.cornerRadius
      anchors.centerIn: parent
      color: root.background
      borderSpec: root.borderSpec
      padding: root.contentMargin

      MouseArea {
        anchors.fill: parent
        onClicked: {}
      }

      Column {
        id: contentColumn
        anchors.fill: parent
        anchors.topMargin: card.contentTopInset
        anchors.rightMargin: card.contentRightInset
        anchors.bottomMargin: card.contentBottomInset
        anchors.leftMargin: card.contentLeftInset
        spacing: root.contentSpacing

        Item {
          id: headerItem
          width: parent.width
          implicitHeight: Math.max(titleLabel.implicitHeight, countLabel.implicitHeight)

          Text {
            id: titleLabel
            textFormat: Text.PlainText
            text: strings.t("title")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Text {
            id: countLabel
            textFormat: Text.PlainText
            text: strings.tn("chars", editor.length).arg(Commons.I18n.formatNumber(editor.length))
            color: root.foreground
            opacity: 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        BorderSurface {
          id: editorFrame
          width: parent.width
          height: Math.min(root.desiredEditorHeight, root.availableEditorHeight)
          radius: Style.cornerRadius
          color: Style.controlFill(editor.activeFocus, false, root.foreground, root.accent)
          borderSpec: Border.controlSpec(editor.activeFocus ? "focus" : "normal", root.foreground, root.accent)
          leftPadding: Style.spacing.controlPaddingX
          rightPadding: Style.spacing.controlPaddingX
          topPadding: Style.spacing.inputPaddingY
          bottomPadding: Style.spacing.inputPaddingY

          Flickable {
            id: editorFlickable
            anchors.fill: parent
            anchors.topMargin: editorFrame.contentTopInset
            anchors.rightMargin: editorFrame.contentRightInset
            anchors.bottomMargin: editorFrame.contentBottomInset
            anchors.leftMargin: editorFrame.contentLeftInset
            clip: true
            flickableDirection: Flickable.VerticalFlick
            boundsBehavior: Flickable.StopAtBounds
            contentWidth: width
            contentHeight: Math.max(height, editor.contentHeight)

            Text {
              textFormat: Text.PlainText
              visible: editor.length === 0
              width: editorFlickable.width
              wrapMode: Text.Wrap
              text: strings.t("placeholder")
              color: root.foreground
              opacity: 0.45
              font.family: root.fontFamily
              font.pixelSize: Style.font.body
            }

            TextEdit {
              id: editor
              width: editorFlickable.width
              height: Math.max(editorFlickable.height, contentHeight)
              textFormat: TextEdit.PlainText
              wrapMode: TextEdit.Wrap
              selectByMouse: true
              persistentSelection: false
              color: root.foreground
              selectionColor: Style.selectionFillFor(root.foreground, root.accent)
              selectedTextColor: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.body

              onCursorRectangleChanged: {
                if (cursorRectangle.y < editorFlickable.contentY) {
                  editorFlickable.contentY = cursorRectangle.y
                } else if (cursorRectangle.y + cursorRectangle.height > editorFlickable.contentY + editorFlickable.height) {
                  editorFlickable.contentY = cursorRectangle.y + cursorRectangle.height - editorFlickable.height
                }
              }

              Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                  root.dismiss()
                  event.accepted = true
                } else if (((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) || event.key === Qt.Key_S) && (event.modifiers & Qt.ControlModifier)) {
                  root.saveAndClose()
                  event.accepted = true
                }
              }
            }
          }
        }

        Item {
          id: footerItem
          width: parent.width
          implicitHeight: Math.max(hintLabel.implicitHeight, actionsRow.implicitHeight)

          Text {
            id: hintLabel
            textFormat: Text.PlainText
            text: strings.t("hint")
            color: root.foreground
            opacity: 0.58
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            anchors.right: actionsRow.left
            anchors.rightMargin: Style.spacing.md
            elide: Text.ElideRight
          }

          Row {
            id: actionsRow
            spacing: Style.spacing.controlGap
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter

            Button {
              text: strings.t("cancel")
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              foreground: root.foreground
              accent: root.accent
              focusable: true
              onClicked: root.dismiss()
            }

            Button {
              text: strings.t("save")
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              foreground: root.foreground
              accent: root.accent
              selected: true
              bordered: true
              focusable: true
              onClicked: root.saveAndClose()
            }
          }
        }
      }
    }
  }
}

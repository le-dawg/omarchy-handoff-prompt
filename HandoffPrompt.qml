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
  property bool isDirty: false
  property bool confirmDiscard: false
  property bool applyingText: false

  property var slots: []
  property string activeSlotId: "handoff"
  property int activeSlotIndex: 0
  property var savedSnapshot: null

  readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")) + "/omarchy"
  readonly property string libraryPath: configDir + "/handoff-prompts.json"
  readonly property string legacyPromptPath: configDir + "/handoff-prompt.txt"
  readonly property string defaultLibraryPath: Qt.resolvedUrl("defaults/prompts.json").toString().replace(/^file:\/\//, "")
  readonly property string pasteScriptPath: Qt.resolvedUrl("paste.sh").toString().replace(/^file:\/\//, "")

  readonly property var templateTokens: ["{{date}}", "{{time}}", "{{cwd}}", "{{branch}}", "{{clipboard}}"]

  property string fontFamily: Style.font.menuFamily
  property color background: Commons.Color.menu.background
  property color foreground: Commons.Color.menu.text
  property color border: Commons.Color.menu.border
  property color accent: Commons.Color.accent
  property color scrim: Commons.Color.menu.scrim
  property var borderSpec: Border.surfaceSpec("menu", "border", border, Math.max(1, Style.space(2)))
  readonly property int cornerRadius: Style.cornerRadius
  property int contentMargin: Style.spacing.panelPadding
  property int contentSpacing: Style.spacing.md
  property int cardWidth: Math.min(Style.space(660), Math.max(Style.space(280), panel.width - Style.gapsOut * 2))

  readonly property int minEditorHeight: Style.space(120)
  readonly property int maxEditorHeight: Style.space(300)
  readonly property int desiredEditorHeight: Math.max(
    minEditorHeight,
    Math.min(
      maxEditorHeight,
      Math.ceil(editor.contentHeight) + Style.spacing.inputPaddingY * 2 + Border.top(editorFrame.borderSpec) + Border.bottom(editorFrame.borderSpec)
    )
  )
  readonly property int availableEditorHeight: Math.max(
    Style.space(64),
    panel.height - Style.gapsOut * 2 - card.contentTopInset - card.contentBottomInset
      - headerItem.implicitHeight - slotsFlow.implicitHeight - tokensFlow.implicitHeight - footerItem.implicitHeight
      - root.contentSpacing * 4
  )

  readonly property int approxTokens: editor.length > 0 ? Math.max(1, Math.round(editor.length / 4)) : 0
  readonly property string statsText: strings.t("stats")
    .arg(Commons.I18n.formatNumber(root.approxTokens))
    .arg(strings.tn("chars", editor.length).arg(Commons.I18n.formatNumber(editor.length)))

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  FileView {
    id: defaultLibraryFile
    path: root.defaultLibraryPath
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: userLibraryFile
    path: root.libraryPath
    atomicWrites: true
    blockLoading: true
    printErrors: false
  }

  FileView {
    id: legacyPromptFile
    path: root.legacyPromptPath
    atomicWrites: true
    blockLoading: true
    printErrors: false
  }

  Process {
    id: chmodProc
    command: ["chmod", "600", root.libraryPath, root.legacyPromptPath]
  }

  Timer {
    id: pasteDelayTimer
    interval: 120
    repeat: false
    onTriggered: Quickshell.execDetached([root.pasteScriptPath])
  }

  function cloneSlots(list) {
    var out = []
    if (!Array.isArray(list)) return out
    for (var i = 0; i < list.length; i++) {
      var item = list[i] || {}
      out.push({
        id: String(item.id || ("slot-" + (i + 1))),
        name: String(item.name || ("Slot " + (i + 1))),
        text: String(item.text || "")
      })
    }
    return out
  }

  function parseLibraryJson(rawText) {
    if (!rawText || !rawText.trim()) return null
    try {
      var parsed = JSON.parse(rawText)
      if (parsed && Array.isArray(parsed.slots) && parsed.slots.length > 0) {
        return {
          version: 1,
          activeId: String(parsed.activeId || parsed.slots[0].id || "handoff"),
          slots: cloneSlots(parsed.slots)
        }
      }
    } catch (e) {}
    return null
  }

  function indexForId(list, id) {
    for (var i = 0; i < list.length; i++) {
      if (list[i].id === id) return i
    }
    return 0
  }

  function loadLibrary() {
    defaultLibraryFile.reload()
    userLibraryFile.reload()
    legacyPromptFile.reload()

    var lib = parseLibraryJson(userLibraryFile.text())
    if (!lib) {
      lib = parseLibraryJson(defaultLibraryFile.text()) || {
        version: 1,
        activeId: "handoff",
        slots: [{ id: "handoff", name: "Handoff", text: "" }]
      }
      var legacy = legacyPromptFile.text()
      if (legacy && legacy.length > 0 && lib.slots.length > 0) {
        lib.slots[0].text = legacy
      }
    }

    root.slots = cloneSlots(lib.slots)
    root.activeSlotIndex = indexForId(root.slots, lib.activeId)
    root.activeSlotId = root.slots[root.activeSlotIndex].id
    root.savedSnapshot = JSON.stringify({ activeId: root.activeSlotId, slots: root.slots })
    root.isDirty = false
    root.confirmDiscard = false

    applyActiveSlotToEditor()
  }

  function applyActiveSlotToEditor() {
    var slot = root.slots[root.activeSlotIndex]
    var next = slot ? String(slot.text || "") : ""
    root.applyingText = true
    editor.text = next
    editor.cursorPosition = editor.length
    editorFlickable.contentY = Math.max(0, editorFlickable.contentHeight - editorFlickable.height)
    root.applyingText = false
  }

  function commitEditorToActiveSlot() {
    if (!root.slots.length) return
    var next = root.slots.slice()
    var current = next[root.activeSlotIndex]
    next[root.activeSlotIndex] = {
      id: current.id,
      name: current.name,
      text: editor.text
    }
    root.slots = next
    updateDirtyState()
  }

  function updateDirtyState() {
    var currentState = JSON.stringify({ activeId: root.activeSlotId, slots: root.slots })
    root.isDirty = (currentState !== root.savedSnapshot)
    if (!root.isDirty) root.confirmDiscard = false
  }

  function selectSlot(idx) {
    if (idx < 0 || idx >= root.slots.length) return
    commitEditorToActiveSlot()
    root.activeSlotIndex = idx
    root.activeSlotId = root.slots[idx].id
    root.confirmDiscard = false
    applyActiveSlotToEditor()
    updateDirtyState()
    Qt.callLater(function() { editor.forceActiveFocus() })
  }

  function addSlot() {
    if (root.slots.length >= 9) return
    commitEditorToActiveSlot()
    var num = root.slots.length + 1
    var id = "slot-" + Date.now()
    var next = root.slots.slice()
    next.push({
      id: id,
      name: strings.t("newSlot").arg(Commons.I18n.formatNumber(num)),
      text: ""
    })
    root.slots = next
    root.activeSlotIndex = next.length - 1
    root.activeSlotId = id
    root.confirmDiscard = false
    applyActiveSlotToEditor()
    updateDirtyState()
    Qt.callLater(function() { editor.forceActiveFocus() })
  }

  function removeActiveSlot() {
    if (root.slots.length <= 1) return
    var next = root.slots.slice()
    next.splice(root.activeSlotIndex, 1)
    var nextIndex = Math.min(root.activeSlotIndex, next.length - 1)
    root.slots = next
    root.activeSlotIndex = nextIndex
    root.activeSlotId = next[nextIndex].id
    root.confirmDiscard = false
    applyActiveSlotToEditor()
    updateDirtyState()
    Qt.callLater(function() { editor.forceActiveFocus() })
  }

  function insertToken(token) {
    var pos = editor.cursorPosition
    var before = editor.text.slice(0, pos)
    var after = editor.text.slice(pos)
    editor.text = before + token + after
    editor.cursorPosition = pos + token.length
    editor.forceActiveFocus()
  }

  function open(payloadJson) {
    var payload = ({})
    try { payload = JSON.parse(payloadJson || "{}") } catch (e) { payload = ({}) }
    if (payload.fontFamily) root.fontFamily = payload.fontFamily

    root.loadLibrary()
    root.opened = true
    Qt.callLater(function() { editor.forceActiveFocus() })
  }

  function close() {
    root.opened = false
    root.confirmDiscard = false
  }

  function dismiss() {
    root.close()
    if (root.shell && typeof root.shell.hide === "function")
      root.shell.hide((root.manifest && root.manifest.id) || "le-dawg.handoff-prompt")
  }

  function requestDismiss() {
    if (root.isDirty && !root.confirmDiscard) {
      root.confirmDiscard = true
      return
    }
    root.dismiss()
  }

  function toggle() {
    if (root.opened) root.dismiss()
    else root.open("{}")
  }

  function saveAll(andPaste) {
    commitEditorToActiveSlot()
    var payload = {
      version: 1,
      activeId: root.activeSlotId,
      slots: root.slots
    }
    var serialized = JSON.stringify(payload, null, 2) + "\n"
    var activeText = root.slots[root.activeSlotIndex] ? root.slots[root.activeSlotIndex].text : ""
    userLibraryFile.setText(serialized)
    legacyPromptFile.setText(activeText)
    chmodProc.running = true

    root.savedSnapshot = JSON.stringify({ activeId: root.activeSlotId, slots: root.slots })
    root.isDirty = false
    root.confirmDiscard = false
    root.dismiss()

    if (andPaste) pasteDelayTimer.start()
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
      onClicked: root.requestDismiss()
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
          implicitHeight: Math.max(titleRow.implicitHeight, countLabel.implicitHeight)

          Row {
            id: titleRow
            spacing: Style.spacing.md
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter

            Text {
              id: titleLabel
              textFormat: Text.PlainText
              text: strings.t("title")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }

            Text {
              visible: root.isDirty
              textFormat: Text.PlainText
              text: "• " + strings.t("unsaved")
              color: root.accent
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              anchors.verticalCenter: parent.verticalCenter
            }
          }

          Text {
            id: countLabel
            textFormat: Text.PlainText
            text: root.statsText
            color: root.foreground
            opacity: 0.62
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
          }
        }

        Flow {
          id: slotsFlow
          width: parent.width
          spacing: Style.spacing.xs

          Repeater {
            model: root.slots
            delegate: Button {
              required property int index
              required property var modelData
              text: Commons.I18n.formatNumber(index + 1) + "  " + String(modelData.name || "")
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              horizontalPadding: Style.spacing.md
              verticalPadding: Style.spacing.xs
              foreground: root.foreground
              accent: root.accent
              selected: index === root.activeSlotIndex
              bordered: index === root.activeSlotIndex
              onClicked: root.selectSlot(index)
            }
          }

          Button {
            visible: root.slots.length < 9
            text: "+"
            tooltipText: strings.t("addSlotTooltip")
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            horizontalPadding: Style.spacing.md
            verticalPadding: Style.spacing.xs
            foreground: root.foreground
            accent: root.accent
            onClicked: root.addSlot()
          }

          Button {
            visible: root.slots.length > 1
            text: "×"
            tooltipText: strings.t("removeSlotTooltip")
            fontFamily: root.fontFamily
            fontSize: Style.font.bodySmall
            horizontalPadding: Style.spacing.md
            verticalPadding: Style.spacing.xs
            foreground: root.foreground
            accent: root.accent
            onClicked: root.removeActiveSlot()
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

              onTextChanged: {
                if (!root.applyingText) {
                  root.commitEditorToActiveSlot()
                }
              }

              onCursorRectangleChanged: {
                if (cursorRectangle.y < editorFlickable.contentY) {
                  editorFlickable.contentY = cursorRectangle.y
                } else if (cursorRectangle.y + cursorRectangle.height > editorFlickable.contentY + editorFlickable.height) {
                  editorFlickable.contentY = cursorRectangle.y + cursorRectangle.height - editorFlickable.height
                }
              }

              Keys.onPressed: function(event) {
                var ctrl = (event.modifiers & Qt.ControlModifier) !== 0
                var shift = (event.modifiers & Qt.ShiftModifier) !== 0
                var alt = (event.modifiers & Qt.AltModifier) !== 0

                if (event.key === Qt.Key_Escape) {
                  root.requestDismiss()
                  event.accepted = true
                } else if (ctrl && shift && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter)) {
                  root.saveAll(true)
                  event.accepted = true
                } else if (ctrl && (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_S)) {
                  root.saveAll(false)
                  event.accepted = true
                } else if (alt && event.key >= Qt.Key_1 && event.key <= Qt.Key_9) {
                  var slotIdx = event.key - Qt.Key_1
                  if (slotIdx < root.slots.length) root.selectSlot(slotIdx)
                  event.accepted = true
                }
              }
            }
          }
        }

        Flow {
          id: tokensFlow
          width: parent.width
          spacing: Style.spacing.xs

          Text {
            textFormat: Text.PlainText
            text: strings.t("tokensLabel")
            color: root.foreground
            opacity: 0.55
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
            height: Style.space(22)
            verticalAlignment: Text.AlignVCenter
          }

          Repeater {
            model: root.templateTokens
            delegate: Button {
              required property string modelData
              text: modelData
              fontFamily: root.fontFamily
              fontSize: Style.font.caption
              horizontalPadding: Style.spacing.sm
              verticalPadding: Style.spacing.xxs
              foreground: root.foreground
              accent: root.accent
              onClicked: root.insertToken(modelData)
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
            text: root.confirmDiscard ? strings.t("discardHint") : strings.t("hint")
            color: root.confirmDiscard ? root.accent : root.foreground
            opacity: root.confirmDiscard ? 1.0 : 0.58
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
              onClicked: root.requestDismiss()
            }

            Button {
              text: strings.t("saveAndPaste")
              fontFamily: root.fontFamily
              fontSize: Style.font.bodySmall
              foreground: root.foreground
              accent: root.accent
              focusable: true
              onClicked: root.saveAll(true)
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
              onClicked: root.saveAll(false)
            }
          }
        }
      }
    }
  }
}

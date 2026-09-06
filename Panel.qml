import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui
import "Model.js" as Model

Panel {
  id: root
  moduleName: "io.github.rliessum.luxafor-dot"
  ipcTarget: "io.github.rliessum.luxafor-dot"
  manageIpc: false

  readonly property color foreground: bar ? bar.foreground : Color.foreground
  readonly property color dim: Qt.darker(foreground, 1.55)
  readonly property string fontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property string rightClickLabel: String(setting("rightClickAction", "Cycle presence"))

  property int cursorIndex: 0
  property bool cursorActive: false

  readonly property var presence: Model.PRESETS
  readonly property var swatches: Model.SWATCHES
  readonly property var effects: Model.EFFECTS
  readonly property int presenceCount: presence.length
  readonly property int effectCount: effects.length
  readonly property int cursorCount: presenceCount + effectCount

  readonly property bool connected: light.connected
  readonly property string hex: light.hex
  readonly property bool isOff: light.off
  readonly property color lightColor: isOff ? foreground : Qt.color(hex)
  readonly property var wheelPos: Model.hueSatFromHex(hex)

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  function runRightClick() {
    var target = Model.rightClickTarget(root.rightClickLabel, light.preset || hex)
    light.setPreset(target)
  }

  function activateCursor() {
    if (cursorIndex < presenceCount) {
      light.setPreset(presence[cursorIndex].id)
      return
    }
    var effect = effects[cursorIndex - presenceCount]
    if (!effect) return
    if (effect.id === "strobe") light.strobe(hexIsUsable() ? hex : "#ef4444")
    else light.pattern(effect.id)
  }

  function hexIsUsable() {
    return !Model.hexIsOff(hex)
  }

  function moveCursor(delta) {
    if (cursorCount === 0) return
    cursorIndex = Math.max(0, Math.min(cursorCount - 1, cursorIndex + delta))
  }

  onOpenedChanged: if (opened) {
    light.refresh()
    cursorIndex = 0
    cursorActive = false
  }

  Service {
    id: light
    settings: root.settings
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function toggle(): void { root.toggle() }
    function set(color: string): string {
      var value = Model.coerceColorArg(color)
      if (!value) return "invalid color"
      light.setColor(value)
      return "ok"
    }
    function preset(name: string): string {
      var item = Model.presetById(String(name || "").trim().slice(0, 32))
      if (!item) return "unknown preset"
      light.setPreset(item.id)
      return "ok"
    }
    function off(): string {
      light.off()
      return "ok"
    }
    function strobe(color: string): string {
      var value = Model.coerceColorArg(color) || (root.hexIsUsable() ? hex : "red")
      if (!Model.coerceColorArg(value)) return "invalid color"
      light.strobe(value)
      return "ok"
    }
    function connectDevice(): string {
      light.connectDevice()
      return "ok"
    }
    function status(): string {
      return JSON.stringify({
        ok: light.status.ok === true,
        connected: light.connected,
        hex: hex,
        mode: Model.clipText(light.status.mode, 16),
        preset: Model.clipText(light.preset, 32),
        brightness: light.brightness
      })
    }
  }

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    tooltipText: "Luxafor · " + Model.statusLabel(light.status)
    iconComponent: lampIcon
    onPressed: function(buttonCode) {
      if (buttonCode === Qt.RightButton) {
        root.runRightClick()
        return
      }
      if (buttonCode === Qt.MiddleButton) {
        light.off()
        return
      }
      root.toggle()
    }
  }

  Component {
    id: lampIcon
    Item {
      Rectangle {
        anchors.centerIn: parent
        width: Math.round(parent.width * 0.46)
        height: width
        radius: width / 2
        color: root.isOff ? "transparent" : root.lightColor
        border.width: Math.max(1, Math.round(width * 0.12))
        border.color: root.isOff
          ? (root.connected ? root.foreground : root.dim)
          : Qt.rgba(root.lightColor.r, root.lightColor.g, root.lightColor.b, root.connected ? 0.95 : 0.55)
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight, Style.space(720))

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      onMoveRequested: function(dx, dy) {
        if (!root.cursorActive) { root.cursorActive = true; return }
        if (dy !== 0) root.moveCursor(dy)
      }
      onActivateRequested: {
        if (root.cursorActive) root.activateCursor()
        else root.cursorActive = true
      }
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) {
        var preset = Model.presetByKey(text)
        if (preset) {
          light.setPreset(preset.id)
          return
        }
        if (text === "r" || text === "R") light.refresh()
        if (text === "c" || text === "C") light.connectDevice()
        if (text === "b" || text === "B") light.strobe(root.hexIsUsable() ? root.hex : "#ef4444")
      }

      Flickable {
        id: panelFlick
        anchors.fill: parent
        contentWidth: width
        contentHeight: contentColumn.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        flickableDirection: Flickable.VerticalFlick
        interactive: contentHeight > height
        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

        Column {
          id: contentColumn
          width: panelFlick.width
          spacing: Style.space(10)

          PanelHero {
            width: parent.width
            title: Model.displayName(light.status)
            meta: Model.heroMeta(light.status)
            detail: Model.statusLabel(light.status)
            foreground: root.foreground
            fontFamily: root.fontFamily
            iconComponent: lampIcon
            trailingControl: root.connected ? null : connectToggle
          }

          Text {
            visible: !root.connected
            width: parent.width
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            text: light.status.paired || light.status.address
              ? "Paired but not connected. Click Connect, or pick a colour to wake it."
              : "No Luxafor Dot found. Pair “LUX DOT” in the Bluetooth panel, then come back here."
            color: root.dim
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
          }

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            width: parent.width
            text: "PRESENCE"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Flow {
            width: parent.width
            spacing: Style.space(8)

            Repeater {
              model: root.presence
              PresenceChip {}
            }
          }

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            width: parent.width
            text: "COLOR"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Item {
            width: parent.width
            height: colorWheel.height

            ColorWheel {
              id: colorWheel
              anchors.horizontalCenter: parent.horizontalCenter
              hue: root.wheelPos.hue
              saturation: root.wheelPos.saturation
              knobBorder: bar ? bar.background : Color.background
              onMoved: function(h, s) {
                var next = Model.hexFromHueSat(h, s)
                light.status = Object.assign({}, light.status, { hex: next, preset: "", mode: "solid" })
              }
              onReleased: function(h, s) {
                light.setHex(Model.hexFromHueSat(h, s))
              }
            }
          }

          Flow {
            width: parent.width
            spacing: Style.space(8)

            Repeater {
              model: root.swatches
              Swatch {}
            }
          }

          Row {
            width: parent.width
            spacing: Style.space(10)

            Text {
              anchors.verticalCenter: parent.verticalCenter
              text: "Bright"
              textFormat: Text.PlainText
              color: root.dim
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              width: Style.space(48)
            }

            PanelSlider {
              id: brightnessSlider
              width: parent.width - Style.space(48) - parent.spacing
              bar: root.bar
              minimum: 10
              maximum: 100
              step: 5
              integer: true
              value: light.brightness
              onReleased: function(v) { light.setBrightness(Math.round(v)) }
            }
          }

          PanelSeparator { foreground: root.foreground }

          PanelSectionHeader {
            width: parent.width
            text: "EFFECTS"
            foreground: root.foreground
            fontFamily: root.fontFamily
          }

          Flow {
            width: parent.width
            spacing: Style.space(8)

            Repeater {
              model: root.effects
              EffectChip {}
            }
          }

          Text {
            width: parent.width
            visible: light.error !== "" && !root.connected
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            maximumLineCount: 3
            elide: Text.ElideRight
            text: Model.plainText(light.error, 240)
            color: Color.urgent
            font.family: root.fontFamily
            font.pixelSize: Style.font.caption
          }
        }
      }
    }
  }

  component PresenceChip: CursorSurface {
    id: chip
    required property var modelData
    required property int index
    readonly property var preset: modelData
    readonly property bool selected: light.preset === preset.id
      || (preset.id === "off" && root.isOff && light.preset === "off")

    width: (contentColumn.width - Style.space(8) * 2) / 3
    height: Style.space(36)
    current: chip.selected
    hasCursor: root.cursorActive && root.cursorIndex === chip.index
    foreground: root.foreground
    accent: Qt.color(preset.hex || "#ffffff")

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: {
        root.cursorActive = true
        root.cursorIndex = chip.index
      }
      onClicked: light.setPreset(chip.preset.id)
    }

    Rectangle {
      anchors.left: parent.left
      anchors.leftMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      width: Style.space(10)
      height: width
      radius: width / 2
      color: chip.preset.id === "off" ? "transparent" : Qt.color(chip.preset.hex)
      border.width: 1
      border.color: chip.preset.id === "off" ? root.foreground : Qt.color(chip.preset.hex)
    }

    Text {
      anchors.left: parent.left
      anchors.leftMargin: Style.space(26)
      anchors.right: parent.right
      anchors.rightMargin: Style.space(8)
      anchors.verticalCenter: parent.verticalCenter
      text: chip.preset.label
      textFormat: Text.PlainText
      elide: Text.ElideRight
      color: chip.selected ? root.foreground : root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: chip.selected
    }
  }

  component Swatch: Rectangle {
    id: swatch
    required property var modelData
    readonly property string hex: String(modelData)
    readonly property bool selected: Model.normalizeHex(root.hex) === Model.normalizeHex(hex) && light.preset === ""

    width: Style.space(22)
    height: width
    radius: width / 2
    color: Qt.color(hex)
    border.width: selected ? 2 : (hex === "#ffffff" || hex === "#64748b" ? 1 : 0)
    border.color: selected ? root.foreground : root.dim

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: light.setHex(swatch.hex)
    }
  }

  component EffectChip: CursorSurface {
    id: effectChip
    required property var modelData
    required property int index
    readonly property var effect: modelData
    readonly property bool selected: light.status.mode === (effect.id === "strobe" ? "strobe" : "pattern")
      && (effect.id === "strobe" || light.preset === effect.id)

    width: (contentColumn.width - Style.space(8) * 2) / 3
    height: Style.space(34)
    current: effectChip.selected
    hasCursor: root.cursorActive && root.cursorIndex === root.presenceCount + effectChip.index
    foreground: root.foreground

    MouseArea {
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onEntered: {
        root.cursorActive = true
        root.cursorIndex = root.presenceCount + effectChip.index
      }
      onClicked: {
        if (effectChip.effect.id === "strobe")
          light.strobe(root.hexIsUsable() ? root.hex : "#ef4444")
        else
          light.pattern(effectChip.effect.id)
      }
    }

    Text {
      anchors.centerIn: parent
      text: effectChip.effect.label
      textFormat: Text.PlainText
      color: effectChip.selected ? root.foreground : root.dim
      font.family: root.fontFamily
      font.pixelSize: Style.font.bodySmall
      font.bold: effectChip.selected
    }
  }

  component ConnectToggle: Button {
    text: "Connect"
    foreground: root.foreground
    fontFamily: root.fontFamily
    fontSize: Style.font.caption
    onClicked: light.connectDevice()
  }

  Component {
    id: connectToggle
    ConnectToggle {}
  }
}

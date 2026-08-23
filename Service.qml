import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import "Model.js" as Model

Item {
  id: root

  property var settings: ({})
  property var status: ({
    ok: false,
    connected: false,
    paired: false,
    address: "",
    name: "",
    hex: "#000000",
    mode: "off",
    preset: "",
    brightness: 100,
    error: ""
  })
  property int brightness: 100
  property bool refreshing: false
  property bool sending: false

  readonly property bool connected: status.connected === true
  readonly property string hex: Model.normalizeHex(status.hex)
  readonly property string preset: String(status.preset || "")
  readonly property string error: String(status.error || "")
  readonly property bool off: Model.hexIsOff(hex) && status.mode !== "strobe" && status.mode !== "pattern"

  readonly property string helperPath: {
    var url = Qt.resolvedUrl("bin/luxafor-dot")
    return decodeURIComponent(String(url).replace(/^file:\/\//, ""))
  }

  property var queue: []

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function applyStatus(raw) {
    var parsed = Model.parseStatus(Model.clipText(raw, 4096))
    if (!parsed || parsed.ok === undefined) return
    status = parsed
    if (isFinite(parsed.brightness) && parsed.brightness > 0)
      brightness = Math.max(1, Math.min(100, parsed.brightness))
  }

  function extraArgs() {
    var args = []
    var addr = Model.clipText(String(setting("address", "")).trim(), 32)
    if (addr !== "") {
      args.push("--address")
      args.push(addr)
    }
    args.push("--brightness")
    args.push(String(root.brightness))
    return args
  }

  function enqueue(argv) {
    queue = queue.concat([argv])
    pump()
  }

  function pump() {
    if (commandProcess.running || queue.length === 0) return
    var next = queue[0]
    queue = queue.slice(1)
    sending = next[0] !== "status"
    refreshing = true
    commandProcess.command = ["/usr/bin/python3", helperPath].concat(extraArgs()).concat(next)
    commandProcess.running = true
  }

  function refresh() {
    if (commandProcess.running) return
    enqueue(["status"])
  }

  function connectDevice() {
    enqueue(["connect"])
  }

  function setColor(color, presetId) {
    var value = String(color || "").trim()
    if (!value) return
    var preset = presetId ? Model.presetById(presetId) : null
    var shown = preset ? preset.hex : Model.normalizeHex(value)
    status = Object.assign({}, status, {
      hex: shown,
      preset: preset ? preset.id : "",
      mode: Model.hexIsOff(shown) ? "off" : "solid"
    })
    enqueue(["set", value])
  }

  function setPreset(id) {
    var preset = Model.presetById(id)
    if (!preset) return
    setColor(preset.id, preset.id)
  }

  function setHex(hex) {
    setColor(Model.normalizeHex(hex), "")
  }

  function strobe(color) {
    var value = String(color || hex || "red")
    status = Object.assign({}, status, { mode: "strobe", preset: "" })
    enqueue(["strobe", value, "--repeat", "0", "--speed", "20"])
  }

  function pattern(name) {
    status = Object.assign({}, status, { mode: "pattern", preset: String(name || "") })
    enqueue(["pattern", String(name || "rainbow")])
  }

  function off() {
    setPreset("off")
  }

  function setBrightness(value) {
    var n = parseInt(value, 10)
    if (!isFinite(n)) return
    brightness = Math.max(1, Math.min(100, n))
    if (off) return
    if (preset) setPreset(preset)
    else setHex(hex)
  }

  Process {
    id: commandProcess
    running: false
    stdout: StdioCollector {
      id: commandStdout
      waitForEnd: true
    }
    stderr: StdioCollector {
      id: commandStderr
      waitForEnd: true
    }
    onExited: function(code) {
      root.refreshing = false
      root.sending = false
      var raw = Model.clipText(String(commandStdout.text || "").trim(), 4096)
      if (raw) root.applyStatus(raw)
      else if (code !== 0)
        root.status = Object.assign({}, root.status, {
          error: Model.plainText(commandStderr.text || "helper failed", 240)
        })
      Qt.callLater(root.pump)
    }
  }

  Timer {
    interval: 8000
    running: true
    repeat: true
    triggeredOnStart: true
    onTriggered: root.refresh()
  }

  Component.onCompleted: {
    var n = parseInt(setting("brightness", 100), 10)
    if (isFinite(n)) brightness = Math.max(10, Math.min(100, n))
    connectDevice()
  }
}

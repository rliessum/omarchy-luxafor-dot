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
  property string stdoutBuf: ""
  property string stderrBuf: ""
  readonly property int maxStdout: 4096
  readonly property int maxStderr: 1024
  readonly property int maxQueue: 2

  function setting(name, fallback) {
    var value = settings ? settings[name] : undefined
    return value === undefined || value === null ? fallback : value
  }

  function applyStatus(raw) {
    var parsed = Model.parseStatus(Model.clipText(raw, root.maxStdout))
    if (!parsed || parsed.ok === undefined) return
    status = parsed
    if (isFinite(parsed.brightness) && parsed.brightness > 0)
      brightness = Math.max(1, Math.min(100, parsed.brightness))
  }

  function extraArgs() {
    var args = []
    var addr = Model.coerceAddress(setting("address", ""))
    if (addr !== "") {
      args.push("--address")
      args.push(addr)
    }
    args.push("--brightness")
    args.push(String(root.brightness))
    return args
  }

  function enqueue(argv) {
    if (root.queue.length >= root.maxQueue) {
      root.queue = root.queue.filter(function(item) { return item[0] !== "status" })
      if (root.queue.length >= root.maxQueue)
        root.queue = root.queue.slice(1)
    }
    root.queue = root.queue.concat([argv])
    pump()
  }

  function stopHelper() {
    if (!commandProcess.running) return
    commandProcess.signal(15)
    killTimer.start()
  }

  function pump() {
    if (commandProcess.running || root.queue.length === 0) return
    var next = root.queue[0]
    root.queue = root.queue.slice(1)
    sending = next[0] !== "status"
    refreshing = true
    root.stdoutBuf = ""
    root.stderrBuf = ""
    commandProcess.command = ["/usr/bin/python3", "-I", helperPath].concat(extraArgs()).concat(next)
    watchdog.restart()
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
    var value = Model.coerceColorArg(color)
    if (!value) return
    var preset = presetId ? Model.presetById(presetId) : Model.presetById(value)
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
    var value = Model.coerceColorArg(color) || Model.coerceColorArg(hex) || "red"
    status = Object.assign({}, status, { mode: "strobe", preset: "" })
    enqueue(["strobe", value, "--repeat", "0", "--speed", "20"])
  }

  function pattern(name) {
    var key = Model.coercePattern(name) || "rainbow"
    status = Object.assign({}, status, { mode: "pattern", preset: key })
    enqueue(["pattern", key])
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
    clearEnvironment: true
    environment: ({
      "HOME": null,
      "PATH": "/usr/bin:/bin",
      "XDG_RUNTIME_DIR": null,
      "LANG": "C.UTF-8"
    })
    stdout: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        root.stdoutBuf += chunk
        if (root.stdoutBuf.length > root.maxStdout) {
          root.stdoutBuf = ""
          root.stopHelper()
        }
      }
    }
    stderr: SplitParser {
      splitMarker: ""
      onRead: function(chunk) {
        root.stderrBuf += chunk
        if (root.stderrBuf.length > root.maxStderr) {
          root.stderrBuf = root.stderrBuf.slice(0, root.maxStderr)
          root.stopHelper()
        }
      }
    }
    onExited: function(code) {
      watchdog.stop()
      killTimer.stop()
      root.refreshing = false
      root.sending = false
      var raw = Model.clipText(String(root.stdoutBuf || "").trim(), root.maxStdout)
      root.stdoutBuf = ""
      var err = Model.plainText(root.stderrBuf, 240)
      root.stderrBuf = ""
      if (raw) root.applyStatus(raw)
      else if (code !== 0)
        root.status = Object.assign({}, root.status, {
          error: err || "helper failed"
        })
      Qt.callLater(root.pump)
    }
  }

  Timer {
    id: watchdog
    interval: 30000
    repeat: false
    onTriggered: root.stopHelper()
  }

  Timer {
    id: killTimer
    interval: 2000
    repeat: false
    onTriggered: commandProcess.signal(9)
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

  Component.onDestruction: {
    watchdog.stop()
    if (commandProcess.running) {
      commandProcess.signal(15)
      commandProcess.signal(9)
    }
  }
}

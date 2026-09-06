.pragma library

var PRESETS = [
  { id: "available", label: "Available", hex: "#22c55e", key: "1", hint: "Free to talk" },
  { id: "busy", label: "Busy", hex: "#ef4444", key: "2", hint: "Do not disturb" },
  { id: "away", label: "Away", hex: "#f59e0b", key: "3", hint: "Back later" },
  { id: "meeting", label: "Meeting", hex: "#a855f7", key: "4", hint: "In a call" },
  { id: "off", label: "Off", hex: "#000000", key: "0", hint: "Light off" }
]

var SWATCHES = [
  "#ef4444", "#f97316", "#f59e0b", "#eab308",
  "#22c55e", "#14b8a6", "#3b82f6", "#6366f1",
  "#a855f7", "#ec4899", "#ffffff", "#64748b"
]

var EFFECTS = [
  { id: "strobe", label: "Blink", icon: "󰂷" },
  { id: "rainbow", label: "Rainbow", icon: "󰕬" },
  { id: "police", label: "Police", icon: "󰈻" }
]

var RIGHT_CLICK = {
  "Cycle presence": "cycle",
  "Available": "available",
  "Busy": "busy",
  "Off": "off"
}

var NAMED_COLORS = {
  off: true, black: true, red: true, orange: true, yellow: true,
  green: true, cyan: true, blue: true, purple: true, magenta: true,
  pink: true, white: true
}

var PATTERN_IDS = { rainbow: true, police: true }

function presetById(id) {
  var key = String(id || "").toLowerCase()
  for (var i = 0; i < PRESETS.length; i++) {
    if (PRESETS[i].id === key) return PRESETS[i]
  }
  return null
}

function presetByKey(text) {
  var key = String(text || "")
  for (var i = 0; i < PRESETS.length; i++) {
    if (PRESETS[i].key === key) return PRESETS[i]
  }
  return null
}

function normalizeHex(value) {
  var raw = String(value || "").trim().toLowerCase()
  if (!raw) return "#000000"
  if (raw.charAt(0) !== "#") raw = "#" + raw
  if (/^#[0-9a-f]{3}$/.test(raw)) {
    return "#" + raw.charAt(1) + raw.charAt(1) + raw.charAt(2) + raw.charAt(2) + raw.charAt(3) + raw.charAt(3)
  }
  if (/^#[0-9a-f]{6}$/.test(raw)) return raw
  return "#000000"
}

function hexIsOff(value) {
  return normalizeHex(value) === "#000000"
}

function cyclePresetId(current) {
  var order = ["available", "busy", "away", "meeting", "off"]
  var idx = order.indexOf(String(current || "").toLowerCase())
  if (idx < 0) {
    if (hexIsOff(current)) idx = order.indexOf("off")
    else idx = -1
  }
  return order[(idx + 1) % order.length]
}

function rightClickTarget(settingValue, currentPreset) {
  var mapped = RIGHT_CLICK[String(settingValue || "Cycle presence")]
  if (!mapped || mapped === "cycle") return cyclePresetId(currentPreset)
  return mapped
}

function clipText(value, limit) {
  var text = String(value || "")
  if (text.length > limit) return text.slice(0, limit)
  return text
}

function plainText(value, limit) {
  var text = clipText(value, limit)
  var out = ""
  for (var i = 0; i < text.length && out.length < limit; i++) {
    var ch = text.charAt(i)
    var code = text.charCodeAt(i)
    if (ch === "<" || ch === ">" || ch === "&") continue
    if (code < 32 || (code >= 0x7f && code <= 0x9f)) continue
    if (code === 0x061c || code === 0x200e || code === 0x200f) continue
    if (code >= 0x202a && code <= 0x202e) continue
    if (code >= 0x2066 && code <= 0x2069) continue
    out += ch
  }
  return out.trim()
}

function coerceAddress(value) {
  var raw = String(value || "").trim().toUpperCase().replace(/-/g, ":")
  if (!raw) return ""
  if (!/^([0-9A-F]{2}:){5}[0-9A-F]{2}$/.test(raw)) return ""
  return raw
}

function coerceColorArg(value) {
  var raw = String(value || "").trim()
  if (!raw || raw.length > 32 || raw.charAt(0) === "-") return ""
  var key = raw.toLowerCase()
  if (presetById(key)) return key
  if (NAMED_COLORS[key]) return key
  var hex = key.charAt(0) === "#" ? key : "#" + key
  if (/^#[0-9a-f]{3}$/.test(hex) || /^#[0-9a-f]{6}$/.test(hex)) return normalizeHex(hex)
  return ""
}

function coercePattern(value) {
  var key = String(value || "").trim().toLowerCase()
  return PATTERN_IDS[key] ? key : ""
}

function displayName(state) {
  var name = plainText(state && state.name, 64)
  return name || "Luxafor Dot"
}

function parseStatus(raw) {
  try {
    var source = clipText(raw, 4096)
    var parsed = JSON.parse(source.trim())
    if (!parsed || typeof parsed !== "object") return { ok: false }
    return {
      ok: parsed.ok !== false,
      connected: parsed.connected === true,
      paired: parsed.paired === true,
      address: coerceAddress(parsed.address),
      name: plainText(parsed.name, 64),
      hex: normalizeHex(parsed.hex),
      mode: clipText(parsed.mode, 16),
      preset: clipText(parsed.preset, 32),
      brightness: Number(parsed.brightness || 100),
      error: plainText(parsed.error, 240)
    }
  } catch (e) {
    return { ok: false, error: "invalid helper output" }
  }
}

function hueSatFromHex(hex) {
  hex = normalizeHex(hex)
  var r = parseInt(hex.slice(1, 3), 16) / 255
  var g = parseInt(hex.slice(3, 5), 16) / 255
  var b = parseInt(hex.slice(5, 7), 16) / 255
  var max = Math.max(r, g, b)
  var min = Math.min(r, g, b)
  var delta = max - min
  var hue = 0
  if (delta > 0) {
    if (max === r) hue = ((g - b) / delta) % 6
    else if (max === g) hue = (b - r) / delta + 2
    else hue = (r - g) / delta + 4
    hue = hue * 60
    if (hue < 0) hue += 360
  }
  var sat = max === 0 ? 0 : delta / max * 100
  return { hue: hue, saturation: sat }
}

function hexFromHueSat(hue, saturation) {
  var h = ((Number(hue) % 360) + 360) % 360
  var s = Math.max(0, Math.min(100, Number(saturation))) / 100
  var c = s
  var x = c * (1 - Math.abs((h / 60) % 2 - 1))
  var m = 1 - c
  var r = 0, g = 0, b = 0
  if (h < 60) { r = c; g = x }
  else if (h < 120) { r = x; g = c }
  else if (h < 180) { g = c; b = x }
  else if (h < 240) { g = x; b = c }
  else if (h < 300) { r = x; b = c }
  else { r = c; b = x }
  function ch(v) {
    var n = Math.round((v + m) * 255)
    var s = n.toString(16)
    return s.length === 1 ? "0" + s : s
  }
  return "#" + ch(r) + ch(g) + ch(b)
}

function statusLabel(state) {
  if (!state) return "Searching"
  if (state.preset) {
    var preset = presetById(state.preset)
    if (preset) return preset.label
  }
  if (state.mode === "strobe") return "Blinking"
  if (state.mode === "pattern") return "Pattern"
  if (!hexIsOff(state.hex)) return "On"
  if (state.connected) return "Off"
  if (state.paired || state.address) return "Disconnected"
  return "Not found"
}

function heroMeta(state) {
  if (!state) return "NO DEVICE"
  if (state.connected) return "CONNECTED"
  if (state.paired || state.address) return "PAIRED"
  return "NOT FOUND"
}

function shortAddress(address) {
  var value = String(address || "")
  if (value.length < 8) return value
  return value.slice(-8)
}

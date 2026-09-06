# Luxafor Dot — Omarchy bar widget

A presence lamp for the [Omarchy](https://omarchy.org/) bar. It talks to a paired
**Luxafor Dot** over Bluetooth (BlueZ GATT) and sets solid colours, blink, and
built-in patterns.

![The panel with presence chips and a colour wheel](preview.svg)

Pair the Dot once in the Bluetooth panel (it advertises as `LUX DOT …`). After
that the widget finds it by name.

## Install

```sh
omarchy plugin add https://github.com/rliessum/omarchy-luxafor-dot.git --enable
```

Dependencies (already present on a typical Omarchy install):

- BlueZ (`bluetoothctl`)
- `/usr/bin/python3` with `python-dbus` and `python-gobject`

Saved plugin files reload automatically. If the lamp does not appear:

```sh
omarchy-shell shell rescanPlugins
```

## Remove

```sh
omarchy plugin remove io.github.rliessum.luxafor-dot
```

That removes the plugin files. It does not unpair the Dot, change other
Bluetooth settings, or delete last-colour state. The state file is
`~/.local/state/omarchy/luxafor-dot.json` and is left in place.

## Use

- **Left click** — open the panel
- **Right click** — cycle Available → Busy → Away → Meeting → Off (configurable)
- **Middle click** — turn the light off

In the panel:

| Key | Does |
|---|---|
| `1` `2` `3` `4` | Available, Busy, Away, Meeting |
| `0` | Off |
| `b` | Blink the current colour |
| `c` | Connect |
| `r` | Refresh |
| `esc` | Close |

### IPC

`set` and `strobe` accept a presence id (`available`, `busy`, `away`,
`meeting`, `off`), a named colour (`red`, `green`, …), or `#rrggbb`. Other
strings are rejected.

```sh
omarchy-shell io.github.rliessum.luxafor-dot preset busy
omarchy-shell io.github.rliessum.luxafor-dot preset available
omarchy-shell io.github.rliessum.luxafor-dot set '#3b82f6'
omarchy-shell io.github.rliessum.luxafor-dot off
omarchy-shell io.github.rliessum.luxafor-dot strobe red
```

### CLI

The helper is the same process the panel runs:

```sh
~/.config/omarchy/plugins/io.github.rliessum.luxafor-dot/bin/luxafor-dot status
~/.config/omarchy/plugins/io.github.rliessum.luxafor-dot/bin/luxafor-dot set busy
~/.config/omarchy/plugins/io.github.rliessum.luxafor-dot/bin/luxafor-dot set '#22c55e'
~/.config/omarchy/plugins/io.github.rliessum.luxafor-dot/bin/luxafor-dot strobe red --repeat 5
~/.config/omarchy/plugins/io.github.rliessum.luxafor-dot/bin/luxafor-dot pattern rainbow
~/.config/omarchy/plugins/io.github.rliessum.luxafor-dot/bin/luxafor-dot off
```

Last colour is stored in `~/.local/state/omarchy/luxafor-dot.json` (0600 in a
0700 directory). The device does not report the colour it is showing, so the
bar lamp is the last command that succeeded. The helper talks to BlueZ on the
system bus and may run `/usr/bin/bluetoothctl connect` for a paired Dot. It
does not use the network.

## Protocol

Service `00001234-0000-1000-8000-00805f9b34fb`, write characteristic
`00001235-…` (write-without-response), notify `00001236-…`. Solid colour is
`A1 FF R G B` (command `0xA1`, all LEDs, then RGB). USB HID `01 FF R G B`
is ignored on the Dot. Enable notifications before writing.

## License

MIT. See [LICENSE](LICENSE).

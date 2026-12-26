# Design handoff

Claude Design can replace the placeholder art without touching control logic.

## Stream Deck keys (144×144)

Drop final files into `assets/icons/svg/` and `assets/icons/png/` using these names, then run `npm run icons` or copy them into `streamdeck-plugin/com.calldeck.controls.sdPlugin/imgs/actions/`.

| File | Key state |
| --- | --- |
| `mic-unmuted` | Mic live |
| `mic-muted` | Call mic muted, red |
| `mic-system-muted` | System mic muted, amber, SYS badge |
| `camera-on` | Camera on |
| `camera-off` | Camera off, red |
| `camera-idle` | No active call, dimmed |
| `call-join` | Join Meeting |
| `call-answer` | Answer, green |
| `call-leave` | Leave, red |

Keep SVG as the source of truth. The plugin loads SVG at runtime through `setImage`.

## Menu bar

The SwiftUI popover is intentionally plain: dark background, 340px width, status pill, three controls, health rows, settings. Swap colors in `macos-app/Sources/CallDeckMenuBar/PopoverView.swift` after the visual system is final.

## Preview

Enable **Test Key States preview** in the menu bar popover to cycle Stream Deck art without a live call.

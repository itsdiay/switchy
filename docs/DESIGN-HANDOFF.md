# Design handoff

Claude Design can replace the placeholder art without touching control logic.

## Stream Deck keys (144×144)

Drop final files into `assets/icons/svg/` and `assets/icons/png/` using these names, then run `pnpm run icons` or copy them into `streamdeck-plugin/com.switchy.controls.sdPlugin/imgs/actions/`.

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

The popover follows [the menu bar app handoff](../.design/handoff/updates/2026-12-25-02-menu-bar-app/prompt.md). Colors are in `PopoverStyle.swift`, the drawn icons in `Art.swift`, and what each state says in `PopoverState.swift`.

### Checking it against the design

`BoardPicturesTests` draws the real popover in every state on the boards, using sample data and no daemon. It fails if a state is not the designed size.

- **On a pull request:** the "Mac design check" workflow runs it on a Mac and puts the design and the app side by side in the description.
- **On a Mac:** `cd macos-app && SWITCHY_SHOTS_DIR=/tmp/switchy-shots swift test`, then open that folder.

Only the size is checked automatically. Someone still has to look at the pictures. They do not show the menu bar icon, the desktop blur or open menus.

When a design changes, update the sample states in `BoardFixtures.swift` and the folder in `BoardPicturesTests.swift`.

## Preview

Use **Test key states** in Settings to show each state on the Stream Deck without a live call. Pressing Incoming or In call again steps through its versions. Testing ends when Settings or the popover closes.

# Penguins

MobaXterm's idle penguin animation, for macOS.

![Six penguins: a plain one, a skateboarder, a snowboarder, a skier, a surfer and one on a toboggan](docs/penguins.png)

Leave your Mac alone for five minutes and a colony of Tux penguins invades the screen.
They fall in from the top, patrol the bottom edge, walk along invisible ledges at every
height, scale the sides, drift upward under umbrellas, and occasionally meet a comic end.
Some of them turn up on skateboards, snowboards, skis, surfboards and toboggans.

Your desktop stays visible and live underneath the whole time, clicks pass straight
through, and the penguins vanish the instant you touch the keyboard or trackpad.

---

## Install

**You need:** macOS 10.15 Catalina or later, Intel or Apple Silicon, and the Xcode
command line tools. No Apple Developer account, no Xcode project, no dependencies.

```bash
xcode-select --install          # skip if you already have them
git clone https://github.com/wxldon/penguins.git
cd penguins
./install.sh
```

That builds the app, copies it to `/Applications`, and launches it. A small penguin
appears in your menu bar — everything is controlled from there.

To have it start with your Mac, choose **Launch at login** from that menu.

### Don't want to build it?

`./release.sh` produces `dist/Penguins-1.0.zip`, a universal, ready-to-run app. Anyone
can unzip that into `/Applications` with no developer tools at all. Because it is
ad-hoc signed rather than notarized, the first launch is blocked by Gatekeeper: open
**System Settings → Privacy & Security**, scroll to Security, and click **Open Anyway**.
A `READ ME FIRST.txt` in the zip explains this.

---

## Using it

Click the penguin in the menu bar.

| Item | What it does |
| --- | --- |
| **Penguins are on/off** | Master switch |
| **Release the penguins now** | Skip the wait and see them immediately |
| **Appear after** | Idle delay: 1, 2, 5, 10, 15 or 30 minutes. Defaults to 5 |
| **Colony size** | 4, 8, 12, 20, 40, 100 or 200. Defaults to 20 |
| **Penguin size** | Small, Medium, Large or Huge. Defaults to Small |
| **Launch at login** | Starts Penguins with your Mac |
| **Quit Penguins** | Stops it entirely |

Nothing here asks for permissions, collects anything, or touches the network.

---

## If the penguins never show up

**Your Mac's own screen saver is probably starting first**, blanking the display right
over them. So can display sleep. The penguin menu detects this and shows a warning with a
shortcut to the right settings pane.

Set both of these to Never, or to something comfortably later than your penguin delay:

- **System Settings → Wallpaper → Screen Saver…** → "Show screen saver when inactive"
- **System Settings → Lock Screen** → "Turn display off when inactive"

To check the current screen saver delay:

```bash
defaults -currentHost read com.apple.screensaver idleTime   # seconds
```

**On an older Intel Mac**, drop the colony size to 20 or fewer. A full-screen overlay is
more work for integrated graphics than the penguin count suggests.

**If the app won't launch at all**, run it straight from Terminal — any error prints to
the console:

```bash
/Applications/Penguins.app/Contents/MacOS/Penguins
```

---

## Uninstall

Quit from the menu bar icon, then:

```bash
rm -rf /Applications/Penguins.app
defaults delete com.weldonyang.Penguins
rm -f ~/Library/LaunchAgents/com.weldonyang.Penguins.plist   # only on macOS 12 and older
```

---

## What the penguins actually do

The behaviour is a port of Robin Hogan's **XPenguins**, the X11 program that MobaXterm's
"consolesaver" is imitating — its config even exposes `NbPenguins` and `TimerConst`. The
timings come from XPenguins' original theme files, so the motion should feel like the real
thing: a 60 ms tick, 30×30 sprites, eight-frame walk cycles, walkers at 4 px/tick, fallers
at 3, tumblers accelerating at 1 px/tick² up to a terminal velocity of 8.

```
        spawn
          │
          ▼
      ┌────────┐  lands   ┌────────┐
      │ faller │─────────▶│ walker │◀─── gets up ───┐
      └────────┘          └───┬────┘                │
          ▲                   │ reaches a ledge end │
          │                   ├─ turn around        │
   bumps its head             ├─ step off ──▶ tumbler
          │                   └─ umbrella ──▶ floater
      ┌────────┐                            │       │
      │floater │◀──── or from anywhere ──────┘       │
      └────────┘      on the floor                   │
                              ┌─────────┐            │
                    long drop │ tumbler │────────────┘ soft landing
                              └────┬────┘
                                   │ 260+ units
                                   ▼
   ┌──────────────────────────────────────────────┐
   │  splatted  ·  zapped  ·  bomber → explosion  │  deaths
   └───────────────────────┬──────────────────────┘
                           ▼
                       ┌───────┐
                       │ angel │──ascends off-screen──▶ reborn as a faller
                       └───────┘
```

Walkers also occasionally stop to read a book (`action0` in the original theme), getting
up again with a one-in-four chance after each read-through.

### Ledges

Penguins do not all pile up on the bottom of the screen. The world is seeded with a dozen
or so invisible ledges at staggered heights; penguins land on them, patrol them, step off
the ends and tumble down to whatever is below. Real XPenguins gets this for free by walking
penguins along the top edges of your open windows — these are synthetic, which gives the
same layered look over any desktop. Roughly half the colony is on the floor at any moment
and the rest is spread across the ledges.

Two details matter for how it reads:

- **Vertical movement is not confined to the screen edges.** A penguin on the floor can pop
  its umbrella and drift up from anywhere. Without that the only route up was hugging a
  side wall, and since the floor spans the whole screen a penguin needed some four hundred
  ticks of marching just to reach an edge — which made the floor an overwhelming attractor.
- **Climbs are short and rare.** A climber picks a target a bounded distance above and
  stops at the first ledge it meets, rather than scaling the entire screen.

Splatting is reserved for long drops. Hopping between neighbouring ledges is survivable,
and penguins falling in from the sky always land safely, exactly as in XPenguins.

### Who turns up

About half the colony are plain penguins. The rest arrive with something strapped to their
feet:

| Genus | Gear | Terminal velocity |
| --- | --- | --- |
| `classic` | — | 4 px/tick, no acceleration |
| `skateboarder` | Kicked deck on silver trucks | 12 |
| `snowboarder` | Crimson twin-tip, knees bent | 12 |
| `skier` | Blue and red skis, two poles | 12 |
| `surfer` | White board with a stripe, foam at the tail | 12 |
| `sledder` | Slatted wooden toboggan and a tow rope | 9 |

This is XPenguins' own "toon" idea. Its default theme pairs the normal penguin with a
`skateboarder` whose walker sprite *is* the board, ridden with `acceleration 1` and
`terminal_velocity 12` — so riders here genuinely pick up speed, and you can watch a
snowboarder outrun the crowd and slam into a wall. A genus is re-rolled each time a penguin
is reborn, so a long session shows off the whole set.

---

## Design notes

**Why not a `.saver` screen saver?** Two reasons. A screen saver replaces your screen, so
it cannot show penguins *over* your live desktop. And on macOS 26 the legacy `.saver` path
is in poor shape: third-party savers run inside a sandboxed `legacyScreenSaver.appex` with
open bugs around `isPreview`, leaked view instances and multi-display selection. A plain
background app avoids all of it.

**Idle detection** uses `CGEventSource.secondsSinceLastEventType` with
`kCGAnyInputEventType`. That is a system-wide counter, so unlike an event tap or a global
`NSEvent` monitor it needs no Accessibility or Input Monitoring permission — the app never
prompts for anything. Waking up polls the same counter rather than watching for events, for
the same reason.

Worth knowing: `kCGAnyInputEventType` is `(CGEventType)(~0)` in the C headers and has no
Swift enum case. Reaching for `.null` instead looks reasonable and is silently wrong — it
reports time since the last *null* event, which never resets.

**Rendering** is one `CALayer` per penguin inside one transparent full-screen window per
display, at window level `.screenSaver` (1000) with `.fullScreenAuxiliary` so the overlay
survives full-screen apps. The simulation steps on a fixed 60 ms accumulator driven by
`CADisplayLink` on macOS 14+, falling back to a plain 60 ms `Timer` below that — no real
loss, since a fixed tick is XPenguins' own cadence. Measured cost is about 3% CPU while
animating, even at a hundred penguins, and nothing at all when idle.

**The artwork is drawn from scratch.** XPenguins' own sprites derive from Pingus and are
GPL-licensed, so shipping them would impose copyleft. `SpriteFactory.swift` defines Tux
parametrically — body, belly, flippers, feet, beak, eyes, plus props like the umbrella,
halo, book and each rider's gear — and renders every frame once at launch into a 30×30
bitmap with antialiasing off, which gives the pixel-art look for free. The palette is
sampled from the original sprites. To see the whole sheet:

```bash
ZOOM=8 ./tools/dump-sprites sprites.png
```

**Building for older Macs.** A Catalina machine cannot build this itself: it tops out at
Xcode 12.4, whose SDK contains neither `SMAppService` nor `CADisplayLink`, and `#available`
cannot rescue a symbol that is absent from the SDK. Cross-build for it instead —
`./release.sh` emits a universal binary with the Intel slice at `minos 10.15` and the ARM
slice at 11.0, since Apple Silicon never existed before Big Sur.

---

## Layout

```
Sources/
  main.swift              NSApplication bootstrap (menu-bar-only agent)
  AppDelegate.swift       status item, menu, sleep/lock handling
  Preferences.swift       UserDefaults-backed settings
  LoginItem.swift         launch at login, SMAppService with a LaunchAgent fallback
  IdleMonitor.swift       HID idle polling, arm/disarm
  OverlayController.swift one window per screen, rebuilds on display changes
  OverlayWindow.swift     borderless transparent click-through window
  PenguinView.swift       display link or timer, one CALayer per penguin
  World.swift             60 ms fixed-tick simulation, ledges and collisions
  Toon.swift              per-penguin state
  Genus.swift             penguin varieties and their riding physics
  Activity.swift          the XPenguins constants table
  SpriteFactory.swift     parametric Tux rendering
```

`build.sh` negotiates the SDK and target triple rather than hardcoding them, because
`xcrun` often returns the Command Line Tools SDK while `xcode-select` points at Xcode, and
older Swift drivers accept only the `macosx` spelling of the target triple. Every build
prints a toolchain report.

Scriptable triggers, if you want to bind a hotkey:

```
com.weldonyang.Penguins.release   # distributed notification
com.weldonyang.Penguins.recall
```

---

## Ideas

- **Walking on your actual window title bars.** `CGWindowListCopyWindowInfo` returns window
  bounds without needing Screen Recording permission, and would feed the same collision
  code the synthetic ledges already use.
- The skateboarder toon's balloon and digger animations, and XPenguins' other themes.
- Notarized distribution, so it installs without the Gatekeeper detour.

## License

MIT — see [LICENSE](LICENSE). The penguin artwork here is drawn from scratch and carries no
obligations from XPenguins' own GPL sprites.

## Credit

Robin Hogan's [XPenguins](https://xpenguins.seul.org/), and Mobatek's MobaXterm for putting
it in front of a generation of sysadmins.

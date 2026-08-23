# Penguins

MobaXterm's idle penguin animation, for macOS.

Leave your MacBook alone for five minutes and a colony of Tux penguins invades the
screen — falling in from the top, patrolling the bottom edge, scaling the sides,
floating off under umbrellas, and occasionally meeting a comic end. Your desktop stays
visible and live underneath, and the whole thing vanishes the instant you touch
anything.

Every frame is drawn in code. To see the whole sprite sheet:

```bash
ZOOM=8 ./tools/dump-sprites sprites.png
```

## Install

```bash
./install.sh
```

That builds the app, copies it to `/Applications`, and launches it. A Tux icon appears
in your menu bar. To make it permanent, choose **Launch at login** from that menu.

Requires macOS 14 or later and the Xcode command line tools. No Apple Developer account
needed — the app is ad-hoc signed for this machine.

## The menu

| Item | What it does |
| --- | --- |
| **Penguins are on/off** | Master switch |
| **Release the penguins now** | Skip the wait and see them immediately |
| **Appear after** | Idle delay: 1, 2, 5, 10, 15, or 30 minutes |
| **Colony size** | 4 (MobaXterm's default), 8 (XPenguins' default), 12, 20, 40, 100 |
| **Penguin size** | Small through Huge |
| **Launch at login** | Registers the app as a login item via `SMAppService` |

## One thing to check

If macOS's own screen saver or display sleep starts *sooner* than the penguins do, it
blanks the display right over them. The menu shows a warning when your settings
conflict, with a shortcut to the right settings pane.

To give the penguins room, set these to Never (or to something well past your penguin
delay):

- **System Settings → Wallpaper → Screen Saver…** — "Show screen saver when inactive"
- **System Settings → Lock Screen** — "Turn display off when inactive"

You can read the current screen saver delay with:

```bash
defaults -currentHost read com.apple.screensaver idleTime   # seconds
```

## What the penguins actually do

The behaviour is a port of Robin Hogan's **XPenguins**, the X11 program MobaXterm's
"consolesaver" is imitating. The timings come from its original theme files, so the
motion should feel like the real thing: a 60 ms tick, 30×30 sprites, eight-frame walk
cycles, walkers at 4 px/tick, fallers at 3, tumblers accelerating at 1 px/tick² up to a
terminal velocity of 8.

The full state machine:

```
        spawn
          │
          ▼
      ┌────────┐  lands   ┌────────┐
      │ faller │─────────▶│ walker │◀─── gets up ───┐
      └────────┘          └───┬────┘                │
          ▲                   │ hits a wall         │
          │                   ├─ 55% turn around    │
   bumps its head             ├─ 30% ──▶ climber ───┤ reaches the top:
          │                   └─ 15% ──▶ floater    │ floats off or loses grip
      ┌────────┐                            │       │
      │floater │◀───────────────────────────┘       │
      └────────┘                                    │
                              ┌─────────┐           │
                    lose grip │ tumbler │───────────┘ soft landing
                              └────┬────┘
                                   │ lands hard (≥5 px/tick, 55%)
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

Penguins here walk on the bottom of the screen and climb its sides. Real XPenguins also
treats the top edge of every open window as a walkable platform; that isn't implemented
(see *Ideas* below).

## Design notes

**Why not a `.saver` screen saver?** Two reasons. A screen saver replaces your screen, so
it can't show penguins *over* your live desktop. And on macOS 26 the legacy `.saver` path
is in poor shape — third-party savers run inside a sandboxed `legacyScreenSaver.appex`
with open bugs around `isPreview`, leaked view instances, and multi-display selection.
A plain background app avoids all of it.

**Idle detection** uses `CGEventSource.secondsSinceLastEventType` with
`kCGAnyInputEventType`. That is a system-wide counter, so unlike an event tap or a global
`NSEvent` monitor it needs no Accessibility or Input Monitoring permission — this app
never asks you for anything. Waking up polls the same counter rather than watching for
events, for the same reason.

Note that `kCGAnyInputEventType` is `(CGEventType)(~0)` in the C headers and has no Swift
enum case. Using `.null` instead looks reasonable and is silently wrong: it reports time
since the last *null* event, which never resets.

**Rendering** is one `CALayer` per penguin inside one transparent full-screen window per
display, at window level `.screenSaver` (1000) with `.fullScreenAuxiliary` so the overlay
survives full-screen apps. The simulation steps on a fixed 60 ms accumulator driven by
`CADisplayLink`, which keeps XPenguins' deliberately choppy cadence without inheriting
timer jitter. Measured cost is about 2–3% CPU while animating and nothing at all when
idle.

**The artwork is drawn from scratch.** XPenguins' own sprites are derived from Pingus and
are GPL-licensed, so shipping them would impose copyleft. `SpriteFactory.swift` instead
defines Tux parametrically — body, belly, flippers, feet, beak, eyes, plus props like the
umbrella, halo, and book — and renders each frame once at launch into a 30×30 bitmap with
antialiasing off, which gives the pixel-art look for free. The palette is sampled from the
original sprites.

## Layout

```
Sources/
  main.swift              NSApplication bootstrap (menu-bar-only agent)
  AppDelegate.swift       status item, menu, sleep/lock handling
  Preferences.swift       UserDefaults-backed settings
  IdleMonitor.swift       HID idle polling, arm/disarm
  OverlayController.swift one window per screen, rebuilds on display changes
  OverlayWindow.swift     borderless transparent click-through window
  PenguinView.swift       CADisplayLink, one CALayer per penguin
  World.swift             60 ms fixed-tick simulation and collisions
  Toon.swift              per-penguin state
  Activity.swift          the XPenguins constants table
  SpriteFactory.swift     parametric Tux rendering
```

Scriptable triggers, if you want to bind a hotkey:

```
com.weldonyang.Penguins.release   # distributed notification
com.weldonyang.Penguins.recall
```

## Ideas

- **Window platforms.** The signature XPenguins move is walking along the tops of your
  open windows. `CGWindowListCopyWindowInfo` returns window bounds without needing Screen
  Recording permission, which would feed the same collision code the floor already uses.
- The skateboarder toon and the other XPenguins themes.
- Notarized distribution, so other people can install it without Gatekeeper complaining.

## License

MIT — see [LICENSE](LICENSE). The penguin artwork here is drawn from scratch and carries
no obligations from XPenguins' own GPL sprites.

## Credit

Robin Hogan's [XPenguins](https://xpenguins.seul.org/), and Mobatek's MobaXterm for
putting it in front of a generation of sysadmins.

# TamagochiBar

A Tamagotchi that lives in the **Touch Bar** of your MacBook Pro. Every egg hatches a different pixel-art creature of a given type (fire, water, grass...) with a random shape and colours. You play using touch only, right on the bar.

![The Touch Bar with the pet at work](docs/screenshots/touchbar-lavoro.png)

*(Real screenshot of the Touch Bar of a 2019 16" MacBook Pro: the pet, wearing a hard hat, builds a house while you use Claude.)*

## Features

- **Original collectible-monster-style creatures:** every birth is different and randomly generated, with sprites up to 28 pixels, three-tone shading, big eyes with a highlight and an invented name. No existing character is copied.
- **6 types:** Fire, Water, Grass, Electric, Ghost and Rock. The type decides the colours, the body parts (flame, fins, leaves and flower, antennae with sparks, a ghost with floating orbs, plates and crystals) and the icon next to the hearts. One birth in eight is **shiny**, with completely random colours.
- **Evolutions:** baby, child and adult are the same creature growing up (16, 22 and 28 pixels). New parts appear at each stage and the name changes (for example Fiami → Fiamaro → Fiamarax). Name, type and stage are shown in the menu of the icon at the top.
- **Life cycle:** egg → baby → child → adult → (only if neglected) death. After death you can hatch a new egg.
- **Animated:** the pet walks along the bar, blinks, sleeps, eats and cries when it is unwell. When you play with it, it does something different at random each time: it jumps, chases a ball, casts magic (with symbols of its type) or dances. When it needs something, a speech bubble with the matching icon appears.
- **Work mode:** when the **Claude** app for Mac is in front, the pet puts on a hard hat and starts working, pretending to build something (a house, a tower or a rocket, in turn). As soon as you switch app it goes back to walking around.
- **Day counter** (☀️), **network speed** for download (↓) and upload (↑) and **battery percentage** (🔋, ⚡️ while charging, 🔌 on mains) on the right of the bar.
- **Always visible:** the bar stays on top of other apps.
- **Lives in the menu bar** at the top: no Dock icon. The icon is a white silhouette of the current pet (white on a dark menu bar, black on a light one) and opens the menu (show on Touch Bar, launch at login, quit).
- **Automatic launch** at login, with state saving.
- **Very low battery use:** it redraws only when something changes, drops to 1 frame per second while the pet sleeps and suspends completely when the system pauses.

Menu bar icon (preview, from egg to adult):

![White icon in the menu bar](docs/screenshots/menubar.png)

One specimen per type, from egg to adult (the last two rows are shiny):

![Evolution lines by type](docs/screenshots/evolutions.png)

![States: egg, growth, sleep, sickness, grave](docs/screenshots/states.png)

## How to play

Everything is done with taps on the Touch Bar.

| Tap | Effect |
| --- | --- |
| The pet | You play with it: it jumps and shows little hearts (+happiness). If it is an egg, you warm it and it hatches sooner. |
| 🍎 | Feed it (+fullness). Refused if it is asleep or full. |
| 🎾 | Play more: a different random animation every time (jumps, a ball to chase, magic or dance), lots of happiness, but it uses up hunger and energy. |
| 🧹 | Clean up the poop. |
| 💡 | Turn the light off (it sleeps) or back on (☀️ wakes it up). |
| 💊 | Cure the pet when it is sick (only active in that case). |
| 🥚 | New egg (only active after death). |

Top left: the hearts are happiness, the apples are fullness and the blue bar is energy. To the right of the buttons: ☀️ days of life, then ↓ and ↑ for network speed and finally the battery (red below 20%).

### Game timings

| Event | Real time |
| --- | --- |
| Egg hatching | 30 seconds |
| Baby → child | 1 hour |
| Child → adult | 1 day |
| Death by hunger | 30 minutes on an empty stomach |
| Death by sickness | 20 minutes without treatment |
| Death by old age | never (an adult lives as long as you care for it) |
| One "day" on the counter | 1 real day (24 hours on the clock) |

Growth (baby → child → adult) only advances while the Mac is awake, because the pet is suspended along with the system. The day counter, on the other hand, uses the real clock. The values are constants in [`Sources/Pet.swift`](Sources/Pet.swift) and can be changed.

When the system pauses (Mac asleep, display off, screen locked, screen saver or user switch) the pet **suspends**: animations, timers and game time stop, and when it resumes it picks up where it left off, as if no time had passed. If you quit the app or shut the Mac down, the pet "dozes": time passes at one sixth of the speed and it cannot die, so you won't find it dead in the morning.

## Requirements

- A MacBook Pro with a Touch Bar (tested on a 2019 16" MacBook Pro, macOS 26).
- Xcode Command Line Tools (`xcode-select --install`) to build.

## Installation

### From source

```bash
git clone https://github.com/giovannidad/TamagochiBar.git
cd TamagochiBar
./install.sh
```

`install.sh` builds the app, copies it to `/Applications` and launches it. On first launch it registers itself as a login item (you can turn this off from the **Avvia al login** menu item, or from System Settings → General → Login Items).

Build only, without installing:

```bash
./build.sh            # creates build/Tamagochi.app
```

### Distributable package

```bash
./package.sh          # creates dist/Tamagochi.zip and dist/Tamagochi.dmg
```

The app is *ad hoc* signed (not with an Apple Developer ID): on another Mac, right-click → **Open** the first time you launch it.

### If the bar is not visible

- Click the pet icon in the menu bar at the top → **Mostra sulla Touch Bar** (show on Touch Bar).
- Tap the egg icon in the Control Strip.

## How it works

- **Interface:** an `NSTouchBar` with a custom view that draws the pixel art by hand (1 game pixel = 2 points) and six buttons. To keep it visible above other apps it uses the same private macOS APIs as MTMR and Pock (`presentSystemModalTouchBar`).
- **Creatures:** a random seed generates a creature on a half grid, which is then mirrored and outlined. The same genes produce the three sizes (16, 22 and 28 pixels).
- **Simulation:** the pet's state covers hunger, happiness, energy, poop, sleep and sickness; it is updated every 5 seconds and saved to `~/Library/Application Support/Tamagochi/state.json`.
- **Network:** the byte counters of the `en*` interfaces (Wi-Fi/Ethernet), sampled every 2 seconds.

### Project structure

| File | Contents |
| --- | --- |
| `Sources/Pet.swift` | Model and simulation (states, timings, actions, saving) |
| `Sources/Sprite.swift` | Creature generation (types, evolutions, names, shading), palettes, icons |
| `Sources/SceneView.swift` | Animated scene drawn on the bar |
| `Sources/TouchBar.swift` | Buttons, counters and presentation on the Touch Bar |
| `Sources/Network.swift` | Network speed |
| `Sources/Battery.swift` | Battery percentage |
| `Sources/Snapshot.swift` | Test mode without a Touch Bar |
| `Sources/main.swift` | Startup, menu, launch at login, pause/resume handling |
| `build.sh`, `package.sh`, `install.sh` | Build, packaging and installation |

### Preview without a Touch Bar

```bash
./build/Tamagochi.app/Contents/MacOS/Tamagochi --snapshot build/snap
```

It saves `states.png` (the scene in various states), `evolutions.png` (evolution lines by type), `gallery.png` and `menubar.png` (top icons).

## Known limitations

- It uses **private** macOS APIs: they are not official, so a system update could break them, and the app is not suitable for the Mac App Store.
- It only works on Macs with a Touch Bar.
- The interface text (menu items, creature names) is in Italian.

## Uninstall

1. From the top icon's menu turn off **Avvia al login**, then choose **Esci da Tamagochi**.
2. Delete `/Applications/Tamagochi.app`.
3. Optional: delete the saved state `~/Library/Application Support/Tamagochi`.

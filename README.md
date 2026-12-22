# Foldy

A two-player hinge game for iPhone Duo. One player folds, the other reads the fold.

## How to play

Hold the phone open between you.

- The **Folder** sees the inner screen.
- The **Reader** sits across the table and sees the cover screen and the physical fold.

**Fold & Read.** Each round, both players guess at the same time, one by hand and one by eye.

1. The Folder gets a target and folds to it blind, without numbers, then taps **Lock**. Targets come in three kinds:
   - a number;
   - a shape (a pentagon corner, a clock at 5:00, the golden angle and so on);
   - a ghost of an earlier fold.
2. The cover lights up for the Reader, who judges the fold by eye on a dial.
3. **Reveal**: both screens sweep to the true angle. The Folder scores on how close the fold is to the target, and the Reader on how close the guess is to the fold.
4. Close the phone and hand it over. Opening it starts the next round with the roles swapped.

Points per guess are `round(100 · e^(−|error|/12))`, plus 25 for a bullseye (within 1°).

**Coach.** A co-op mode. The cover shows the outside player the target and the live angle, and they talk the Folder in against a 20-second clock.

**Copycat.** One player sets any fold while the other studies it from outside for four seconds. The setter opens the phone flat (the game notices) and hands it over, and the copier refolds it blind, from memory. Only the copier scores; roles swap each round.

**Hot & Cold.** Fold to a target against a 30-second clock with no numbers. The screen warms from blue to orange and the haptics grow stronger as you close in. Holding within 2° for a moment locks it. Faster finds score more (120 points at 0 s, 4 fewer per second); running out of time halves your accuracy points.

**Sound.** Soft synthesized effects: a click on lock, a chime at the reveal (brighter for a bullseye), countdown ticks, and a sonar ping in Hot & Cold that rises as you warm up. The silent switch mutes them, and the lobby has a toggle.

**Protractor.** Live degrees on both screens. The cover shows the inside angle θ and the outside angle 360−θ.

**Inside play.** No cover screen needed. The Folder locks the fold, then hands the phone over still folded, and the Reader guesses on the inner screen. Turn on **Numbers inside** to keep live degrees on the inner screen.

## Hardware APIs used (iOS 27.1)

- **Fold angle:** `.onHingeChange` (SwiftUI) feeds `HingeModel`. Readings get a median filter, and a lock takes a time-weighted average.
- **Crease:** `GeometryProxy.reservedRegions(kind: .division)` gives the crease (`CreaseGeometry`). Nothing interactive is placed in it, and the protractor's vertex sits on it.
- **Cover screen while open:** `.sceneAccessory { CameraCaptureAccessory { … } }`. The system shows this only while a camera session is running, so the rear camera doubles as the **Reaction Cam**, which catches the Reader's face at the reveal. Frames stay in memory and are never saved.
- **Phone closed:** the app moves to the cover, which shows the scoreboard and hand-off prompts.

## Development

```sh
xcodegen generate
xcodebuild -scheme Foldy -destination 'platform=iOS Simulator,name=iPhone Duo' test
```

DEBUG launch arguments:

| Argument | Effect |
| --- | --- |
| `-FoldySimHinge 72` | Fake hinge angle. There is also an in-app `SIM` pill when no real hinge reports. |
| `-FoldyDemo reveal` | Jump to a fixture: an optional mode prefix (`coach-`, `copycat-`, `hotcold-`) plus a phase, e.g. `copycat-study`, `hotcold-reveal`. Also lobby, protractor, inside. |
| `-FoldyFakeStatus 1` | Draw a stand-in for the status items where the system puts them (84×124 top-right inside, 84×174 on the cover), for resizable-window captures. |
| `-FoldyCoverPreview 1` | Show the open-phone cover views full-window. |
| `-FoldySnapshots 1` | Render every phase offscreen to `Documents/snapshots/*.png` in the app container: `inner-` (951×669), `tall-` (669×951), `cover-` and `closed-`, with the status items drawn in red. `-FoldySnapshotOnly <fixture>` renders one. |
| `-FoldySFX 1` | Play sound effects in the Simulator (they're muted there by default). |

Logs use subsystem `com.davidlam.Foldy`, with categories hinge, accessory, engine and camera.

Debug builds also write scene geometry and orientation decisions to `Documents/geometry.log`. To pull it off a real phone:

```sh
xcrun devicectl device copy from --device <udid> --domain-type appDataContainer \
  --domain-identifier online.davidlam.Foldy --source Documents/geometry.log --destination geometry.log
```

### Design

Foldy follows Apple's native design language: SF type, SF Symbols, system colors, Liquid Glass and standard controls. The rules are in [DESIGN.md](DESIGN.md).

### Checking layouts without opening the simulated phone

The iPhone Duo simulator boots shut, and DeviceHub's fold control can't be scripted. To render the inner screen at its real size and read the framebuffer silently:

```sh
U=<sim udid>
xcrun simctl launch $U online.davidlam.Foldy -FoldyDemo reveal -FoldySimHinge 112
xcrun devicectl device appResize start --device $U --preferred-size 669x951 &   # or 951x669
sleep 6 && xcrun simctl io $U screenshot --display=resizable reveal.png
```

Add `-FoldyCoverPreview 1` to see the open-phone cover views at 466x678.

Always end the resize session (`pkill -f "appResize start"`) and terminate the app before relaunching. Relaunching mid-session can wedge the simulator.

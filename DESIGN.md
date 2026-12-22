# Foldy design spec

Foldy should look and feel like an app Apple shipped with iOS 27. Use Apple's design language as published in the Human Interface Guidelines and its design resources: SF fonts, SF Symbols, system colors, Liquid Glass and system materials, standard controls, and native motion. Never use Apple's logo, product names as branding, or any Apple trademark artwork. Foldy is its own app; it only speaks Apple's design language.

## Type: SF Pro, Dynamic Type
- Use system text styles only: `.largeTitle`, `.title`, `.title2`, `.title3`, `.headline`, `.body`, `.callout`, `.subheadline`, `.footnote`, `.caption`. Apply emphasis with `.fontWeight(...)` or `.bold()`. No custom font widths or letter-spacing.
- Big numbers (angles, scores, countdowns) use SF Pro Rounded, the way Clock, Timer and Fitness do: `Theme.numeral(size)` or `.font(.system(size:, weight:, design: .rounded))`. Always add `.monospacedDigit()`, and `.contentTransition(.numericText(value:))` when the value changes.
- Write in sentence case, like Apple's own apps. Be short and direct.
- Labels above values are quiet: `.subheadline.weight(.semibold)` + `.secondary` (the `Eyebrow` component). Never all-caps with tracking.

## Color
- Use semantic colors only: `.primary`, `.secondary`, `.tertiary`, `Color(.systemBackground)`, `Color(.secondarySystemBackground)`, `.background.secondary`, `Color(.separator)`, and `.fill.tertiary` for subtle fills.
- App tint is `Theme.accent` (system orange), already set at the root with `.tint`. Use it for primary actions, the live needle and highlights.
- Player colors are `Theme.seat(.a)` (system indigo) and `Theme.seat(.b)` (system teal). Use them for names, marks and score gauges.
- Error verdicts use system green (sharp), `.primary` (close) and system red (wide). `ErrorBadge` already does this.
- Inside screens follow light and dark mode automatically.
- The **cover screen is always dark**, like StandBy: `.environment(\.colorScheme, .dark)` on `CoverRoot`, with a pure black background. It is read from across a table.
- No gradients on surfaces, no heavy shadows, no textures or grids.

## Materials and surfaces
- Content cards use `.background(.background.secondary, in: .rect(cornerRadius: 26))` (the `Panel` component), or grouped `Form`/`List` sections.
- **Liquid Glass** is for controls that float over content: `.buttonStyle(.glassProminent)` for the one primary action on a screen and `.buttonStyle(.glass)` for secondary actions.
  - Use `.controlSize(.large)` or `.extraLarge` for primary game actions, `.buttonBorderShape(.capsule)` (default) or `.circle` for icon-only buttons.
  - Use `.glassEffect(.regular, in: shape)` for floating HUD chips, and group neighbouring glass elements in a `GlassEffectContainer`.
  - Don't put glass on glass, and don't glass plain text.
- Use continuous corners (the default for `.rect(cornerRadius:)`).

## Controls: standard SwiftUI, no hand-drawn look-alikes
- `Toggle`, `Picker` with `.pickerStyle(.segmented)` (mode, rounds), `TextField` (names) inside a `Form` section or with `.textFieldStyle(.roundedBorder)`, `Stepper` if needed.
- `Gauge` for countdowns (`.gaugeStyle(.accessoryCircularCapacity)`, scaled) and score bars (`.gaugeStyle(.accessoryLinearCapacity)` or `ProgressView(value:)`), tinted with seat colors.
- `Label(title, systemImage:)` everywhere an icon accompanies text. Use SF Symbols for every icon; no custom glyphs or emoji. Choose symbols Apple would use: `lock.fill`, `lock.open`, `arrow.uturn.backward`, `flag.checkered`, `trophy.fill`, `person.2.fill`, `eye`, `hand.raised`, `angle`, `timer`, `arrow.left.and.right`, `checkmark.circle.fill`, `xmark`.
- **The phone itself is always Apple's iPhone Duo SF Symbols** (iOS 27.2), via `DuoGlyph` in `UI/Components/DuoGlyph.swift`: closed, partly open, tent, flat, the outside with the cover screen, hand over, close, and lock/unlock.
  - Apple's terms: they *may not be modified and may only be used to refer to iPhone Duo*. So size and tint them only. Never rotate, skew, clip, 3D-transform or redraw them.
  - Show posture changes by swapping glyphs with `.contentTransition(.symbolEffect(.replace))` (`DuoPostureGlyph` follows the live hinge).
  - Foldy's own instruments (protractor, wedge) draw continuous angles beside the glyph, never on it.
  - There is no Apple 3D model or device bezel licensed for in-app use, so don't ship simulator chrome or marketing renders. A home-made 3D model was tried and rejected by the user; the icons are the illustrations.
- `ContentUnavailableView` for empty and fallback states (no cover screen, no camera, unsupported device).
- `Grid` / `GridRow` for tables (the recap).
- `.toolbar`-style placement for exits and secondary actions: a glass circle `xmark` button at the top corner to leave a match (with `confirmationDialog`).

## Layout
- **Margins:** 20 pt on the cover. On the inner pages use `Theme.pagePadding` (32 pt) on outer edges and 24 pt toward the crease.
- **Hierarchy:** generous whitespace and clear vertical rhythm (8/12/16/24/32). Each page has one clear focal point, either the big numeral or the instrument. Primary actions sit at the bottom of a page, full width or trailing-aligned, as Apple does.
- **Orientation:** set by `App/OrientationLock.swift`, which answers iOS 27's per-scene `supportedInterfaceOrientations(for:)`.
  - The cover is portrait only.
  - The inner screen turns freely between rounds.
  - During play (protractor, Copycat setting/study, folding, reading with the cover, reveal), the inner screen holds the orientation the phase started in, so tilting while folding never spins the interface.
  - The hold is released whenever the phone changes hands (intro, Copycat reset, Inside play's reading), so it turns to face the new holder.
- **Inner display:** it must work in BOTH orientations.
  - Upright it is **669×951** with a **horizontal** 40 pt crease at y≈455–496, so the pages are top and bottom, each ~669×455.
  - On its side it is **951×669** with a **vertical** crease, so the pages are left and right, each ~455×669.
  - `TwoPage` already splits by crease axis; each page's content must adapt, using `ViewThatFits`, `AnyLayout` (`HStackLayout`/`VStackLayout`) or size checks.
  - Nothing interactive goes in the crease.
- **Cover:** 466×678. Clock and status items occupy the top-right corner (an occlusion region about 84×174 pt). Keep text clear of it.
- **Status items on the open inner screen:** the system reports an `.occlusion` region of **84×124 pt in the top-right corner** (measured `{867, 0, 84, 124}` in 951×669).
  - Read it from `@Environment(\.pageOcclusion)` (page-local, nil when it isn't on this page), or use `.clearsPageStatus()`.
  - Nothing may sit under it: not text, buttons, cards or the exit button. The exit ✕ lives in the **top-leading corner of the leading page**.
  - Use `-FoldyFakeStatus 1` in captures to draw a stand-in.
- **Balance:** each page's main content is **centered horizontally and vertically** in the page's free area (inside margins, below the status items when they're on that page). Small page headers ("Round 3 of 5") may stay top-leading. Hero content (numerals, instruments, titles, role cards, primary buttons) must not hug one edge and leave the rest of the page empty. Both pages should feel equally weighted.
- Respect Dynamic Type up to at least `.xxxLarge` without clipping. Allow scrolling where a page could overflow.

## Simplicity (binding; it overrides anything above that adds text)
The user found the screens cluttered. Each page should read in under two seconds.
- **One hero, one line, one action per page.** A page holds at most:
  - one hero (a numeral, a Duo glyph, or the instrument);
  - one title;
  - one short sentence;
  - one primary button;
  - optionally one small secondary element (a score line or a single secondary button).
- **No footnotes, scoring explanations, "why" notes, helper captions, or second and third lines of instructions in play screens.** The rules live in the tutorials. Play screens only say what to do *now*.
- **Say each thing once per screen.** If the left page says "fold by feel", the right page doesn't repeat it.
- **No badges on badges or icons inside pills inside cards.** One container level at most. Prefer plain layout on the page background to cards.
- **Names in seat colours only in the title**, not in every sentence.
- **Lobby:** a short list of modes and one Start. Rarely used things go behind one glass `ellipsis` menu in the top corner: Meet iPhone Duo, How to play, Protractor, Sound effects.
- **Copy:** at most ~8 words for a title, ~12 for a sentence. Examples: "Fold to the target, then lock." "Close the phone and hand it to Leo."
- **Glyphs:** the Duo icons are the illustrations. Show one big glyph per page rather than many small ones.

## Motion: native and purposeful
- Use springs for everything: `.smooth`, `.snappy`, `.bouncy`, `.spring(duration:bounce:)`. No linear or ease-in-out tweens for UI.
- Phase changes use `.transition(.blurReplace)` or `.opacity.combined(with: .scale(0.98))` with `.smooth`.
- Numbers roll with `.contentTransition(.numericText(value:))`.
- SF Symbol effects:
  - `.symbolEffect(.bounce, value:)` on lock and confirm;
  - `.symbolEffect(.pulse)` / `.breathe` for waiting states;
  - `.symbolEffect(.variableColor.iterative)` for "reading…" states.
- The reveal is a little moment. Use `KeyframeAnimator` or a spring-driven sweep of the protractor to the true angle, the number counting up with `.numericText`, and a success haptic on a bullseye. Show the settled end state when `\.isSnapshot` is true.
- Use `matchedGeometryEffect` / `glassEffectID` where an element moves between states.
- Haptics: use `.sensoryFeedback` with `.impact(weight:)` on lock, `.selection` on detents and dial ticks, and `.success` / `.warning` on reveal.
- Honor Reduce Motion (`@Environment(\.accessibilityReduceMotion)`): swap sweeps for fades.

### Medium motion and layout blurs (the user asked for more life)
- **Entrances:** a screen's elements arrive in a short stagger, 40–70 ms apart. Each one comes in with `.blurReplace` / opacity + a small offset or scale on `.smooth` or `.snappy`.
- **State changes inside a screen** (locked/unlocked, drifting/steady, hidden/revealed, warmer/colder): use `.blurReplace` or `.contentTransition(.interpolate)`. Never hard-cut.
- **Layout changes** (rotation, page re-flow, an element appearing or disappearing): animate with springs, so the layout blurs and settles rather than jumps.
- **Continuity:** use `matchedGeometryEffect` / `glassEffectID` + `GlassEffectContainer` for continuity between states, so glass buttons morph.
- **Ambient motion** for waiting and live states: `PhaseAnimator`, `.symbolEffect(.breathe / .pulse / .variableColor)`, a slow glow on hot targets. Keep it subtle. Medium means noticeable and delightful, not busy.
- Phase changes are already a blur-replace spring in `InnerRoot`.
- Honor Reduce Motion everywhere: fades instead of movement and blur.
- Snapshots (`isSnapshot`) show the settled end state.

## Sound
- Sound effects are short and soft, synthesized in `App/SoundFX.swift` (mallet and bell tones, no audio files), in the spirit of system UI sounds.
- They play through an `.ambient` session, so the silent switch mutes them and they mix with other audio.
- `GameSounds` (on `RootView`) cues them from engine state:
  - lock, start, reveal (bullseye, wide and time-up variants), hand-over and the end-of-match fanfare;
  - protractor detents;
  - the last-5-seconds countdown;
  - Hot & Cold's sonar ping, which gets higher and faster as you warm up.
- Screens don't play sounds themselves.
- Players can turn sound off in the lobby (`soundEffects`). Sound is muted in the Simulator unless launched with `-FoldySFX 1`.

## Accessibility
- Every custom control needs an `accessibilityLabel` and `accessibilityValue`. The dial and protractor are adjustable.
- Tap targets are ≥ 44 pt. Contrast must meet the system's standard.

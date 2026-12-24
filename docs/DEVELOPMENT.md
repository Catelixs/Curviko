# Curviko: how it works

Custom mouse cursors, trails, motion blur and buddies for macOS 14 and newer. The normal explanation is in the [README](../README.md).

## Build

```sh
Scripts/build-app.sh   # makes build.noindex/Curviko.app, Xcode is not needed
open build.noindex/Curviko.app
Scripts/make-dmg.sh    # the app plus dist.noindex/Curviko.dmg and its SHA-256
```

The official releases are signed with the self-signed certificate of the Catelixs apps, so macOS sees every new
version as the same app. On your own Mac the script signs ad hoc instead: everything works the same.

## The cursor itself

- `SystemCursor.swift` replaces the real macOS cursor with private SkyLight functions. There is no public API for this,
  so Curviko can't be in the App Store and a macOS update can break something.
- macOS doesn't put a replaced arrow or text cursor back by itself. Curviko first saves the original in
  `~/Library/Application Support/Curviko/Origineel` and puts it back when it quits, or at the next start after a crash.
- On macOS 27 `com.apple.coregraphics.Arrow` is an alias. Changes only work on `ArrowS` (and `IBeamS`).
- "My cursor everywhere" also registers your arrow as `com.apple.cursor.2` to `43`. Screenshot cursors and the
  wait cursor stay macOS's own.
- Only removing a numbered cursor (`com.apple.cursor.N`) isn't enough: apps that are already running then show nothing new.
  That is why `SystemCursor` keeps the original of every cursor and registers it again.
- macOS enlarges the cursor when you shake the mouse. That is why 5x and 10x pictures are registered too, and the effects fade out then.
- Self-repair: when another app comes to the front, and every minute, Curviko checks whether its cursors are still registered
  (about 5 ms). If they are gone or changed it puts them back; otherwise it registers them again, so the app in front
  doesn't keep showing the macOS cursor.
- `CursorRenderer.tip` finds the click point of a drawing: the furthest visible point at the top left.
- `CursorDesign.pressed` is the picture while clicking. `ClickWatcher` swaps the pictures that were made beforehand; a click GIF plays at least once (at most 1.2 seconds).

### Room around the cursor (MacBook Neo)
- On a MacBook Neo (`Mac17,5`) with macOS 26 or newer, a replaced cursor smaller than 96 points jumps back to the normal
  arrow as soon as another app is in front. `SystemCursor.padsCanvas` therefore puts the drawing at the top left of a
  transparent square of at least 96 points. The click point stays the same.
- Found in MaCursor (another cursor app, GPL), which solves the same problem this way. Only the idea, the Mac model and
  the number 96 come from there; the code is our own.
- With room every size costs more memory, so there is one large version less. Trails and blur cut the room off (`SystemCursor.withoutRoom`).
- To test on another Mac: `CURVIKO_PAD=1`, or `defaults write io.github.catelixs.curviko ruimte-om-cursor -bool true` (and `false` to turn it off).

## Themes, pictures and animation

- A theme (`Catalog.swift`) is an arrow, hand, text cursor and effects together. Built-in themes have fixed ids:
  never renumber them, because users' settings point to them.
- An emoji, photo or GIF is a `Sticker`, with a little arrow that points at the click point.
- macOS accepts at most 24 frames per cursor, all with the same duration. `ImageFiles.animation` spreads longer GIFs again.
- `Playback` (speed, order, motion) belongs to a picture; `Timeline` turns it into at most 24 frames. The source files never change.
- macOS repeats every animation. With "Once", `SystemCursor` replaces the cursor with the last frame when it ends; it plays again when you pick up the mouse after a second of rest.
- `IdleWatch` only listens to the mouse while it rests. Hiding the cursor and the resting picture both use it.
- `AniFile` reads .ani; when imported it becomes an animated PNG.
- `ShapeArt.swift` holds 29 shapes from Kenney's Cursor Pack (https://kenney.nl/assets/cursor-pack, CC0 1.0), turned into paths. Colour, outline, glow and pattern work the same as on our own shapes.
- `ShapePattern` moves inside a shape: frames that loop smoothly, in the shape's colours.
- `Emoji.swift` reads all emoji and their names from the private framework EmojiFoundation, with a simple fallback.

## Effects

- `Effects.swift` draws trails and blur in a click-through window per screen, behind the cursor.
  The maths (`EffectModel`) is separate from the windows. When the mouse rests, drawing stops.
- Every mouse point remembers the distance travelled. Dots and shadows sit at fixed distances (`marks`), so they stay in place. The ribbon (`path`) is cut off exactly at its age.
- `Preview.swift` uses the same model as the real effects, so a preview is always right.
- `EffectArt` is the user's own picture for an effect, trail or click. `ArtFiles` reads it, cuts off empty edges and shrinks it to 256 points. Files live in Images and go into the backup.
- The details in `EffectSettings` are factors: 1 is what the style does by itself, so existing themes look exactly the same.
- In Low Power Mode effects draw at most 60 frames per second.

## Pixel art

- `PixelArt` keeps every pixel as one number and saves it packed; drawings from before 0.6 can still be read.
- `PixelPen` holds all tools apart from the screens, so they can be tested. `PixelFrames` is one drawing or an animation.
- `Exporter` only enlarges pixel art in whole steps. A GIF has no half transparency; for soft edges there is the animated PNG.

## Buddies

- `BuddyArt.swift` draws five buddies in code, so colour and size stay free. `BuddyModel` decides the walking and is separate from the windows.
- The pixel animals are packed in `SpriteData.swift`; `Sprite.read` gives three films per animal, bug or monster: walk, sit, sleep. All of them look to the right.
- `OwnBuddy` is a buddy of the user. Only sitting is required; when walking or sleeping is missing, `BuddyStudio` moves the sitting picture.
- `SpriteSheet` (in `BuddyFiles.swift`) guesses the grid of a sheet and knows the common oneko layout (8 by 4).
- `Explorer.swift` is only maths: `Ground` are the edges someone can stand on (the bottom of the screen and the visible tops of windows), `Explorer` plans one step at a time.
- `BuddyEngine` hands that whole step to the window server, so the app does nothing while a buddy walks. Only a buddy on a window checks once a second whether that window is still there.
- Of windows only the position is used. That needs no permission.
- When a buddy stands still, the maths stops; macOS plays the frames itself.

## Sharing files

- A `.curvikobuddy` is JSON with the pictures inside. A `.curvikotheme` is JSON with the theme, the user's own cursors and their files; built-in cursors go along as a number.
- Such a file can come from anyone. When opened, everything gets new ids and file names, every file must really be a picture or sound, and `EffectSettings.limited()` keeps every number within the sliders.
- Double-clicking in Finder works through `CFBundleDocumentTypes` in `build-app.sh`.

## Automatic themes

- `Automation.moment` works out which rule applies now and when the next one starts; `Automator` sets one timer for it. Only one way of switching is active at a time.
- A switch happens once (`handled`), so a theme you chose yourself stays until the next switch. A mix that wasn't a theme yet is first saved as "Your mix".
- `Automation.season` gives the theme for each day: holidays win from the season. Every period has its own key.
- The theme of an app is only shown (`Store.live`) and never saved.

## Interface

- Six pages: Themes, Customize, Buddies, Tools, Automatic and Settings. Themes, Customize and Buddies start with a coloured stage (`StageColors`) in the theme's colours.
- `AppState.scale` multiplies every cursor, `AppState.tint` colours drawn shapes. The designs themselves don't change, so "Original" and undo always work.
- `Store.remember()` keeps every change for ⌘Z; dragging a slider counts as one step.
- `Store.Blocker` says why a setting is greyed out and fixes it with one button. Add new reasons there, not in the screens.
- The window only exists while it is open. When it closes, `Store.purge()` frees the pictures.
- `Look.swift`: the style of the window, with the same themes, names and colours as Widiko and Velieko. Snow, stars, rain and mist are moved by Core Animation, outside the app.
- `Tour.swift`: the short walk past the pages at the first start, also in Settings.
- `NuvikoLink.swift` and `NuvikoFamily.swift` are shared with the other apps of the family; copy them as they are from Nuviko.
- AppKit refuses to quit while an editor is open. `CurvikoApplication.terminate` closes it first, otherwise the cursor stays changed.
- `ViewState` replaces `@State`, because its macro only works with full Xcode.

## Language

- English is the default. `L("…")` gives the text in the chosen language; the Dutch text is the key in `Language.table`.
- A key that is in the table twice makes the app crash at start, so check before adding one.

## Tools

- `Tools.swift` draws highlight, spotlight and "find my cursor" in windows of their own. When everything is off there are no windows and nothing listens to the mouse.
- `Store.mode` and `Store.spotlight` aren't saved: the app never starts with a dark screen.
- `IdleHider` hides the cursor with `CGDisplayHideCursor`. That works in the background thanks to `SetsCursorInBackground`; when Curviko stops, macOS shows the cursor again by itself.
- `Shortcuts.swift`: only changed keys are saved; a missing one is the default.
- `Speaker.swift` uses macOS's voices. The shortcut reads the copied text; the Services menu passes on selected text. Neither asks for Accessibility permission.

## Safety and updates

- `Updater.swift` asks GitHub at most once a day for the newest version, downloads the dmg, checks the SHA-256 and signature, replaces itself and restarts. Nothing about the user is sent.
- Safe start after two failed starts (cursors, effects and buddy off, with an explanation).
- A backup of the settings at every good start; a damaged file is restored from it.
- **Report a problem** (`ProblemReport`) only fills in the versions, the Mac model and the kind of cursor.
- With the environment variable `CURVIKO_DATA` the app uses another data folder, handy for tests.

## Tests

- `Tests/build.sh <folder> [test…]` builds the app once as a library and then every test against it.
- `Tests/run.sh <folder>` runs the checks (Curviko stops for a moment and opens again).
- `stress` is an impatient user: 6000 quick actions in random order (themes, undo, buddies, spotlight, files, the window)
  with the real engines, then checks for hitches, windows or memory that pile up, the saved settings and idle CPU.
  `STRESS_FIND=1` runs every action 40 times on its own and shows which one leaves windows or memory behind.
  The test gives every action its own autorelease pool, as the event loop does in the app; without it, closed windows seem to pile up.
- `safety` makes bad backups and file names (`../`, absolute paths, files that are no picture) and checks that nothing
  outside Curviko's own folders is read, written or deleted.
- The tests build the app with `-D DEBUG`: the test hooks (`CURVIKO_DATA`, `CURVIKO_PAD`, `CURVIKO_UPDATE_TEST`,
  `NUVIKO_OFFLINE`) only exist then. A release build has none of them.
- `t2` to `t18`, `fs` and `review` are checks and screenshots. `perf-…` measure CPU, memory and the window server; run them by hand, alone.
  `perf-effects` and `perf-tools` move the mouse in circles. `readme` makes the pictures in `docs/images` (quit Curviko first).

## Where the pictures come from (all CC0)

The pixel data in `SpriteData.swift` was made with a separate script from the original PNG files.

- Shapes: Kenney, Cursor Pack (https://kenney.nl/assets/cursor-pack)
- Pixel cursors: Megabyte Games (https://megabyte-games.itch.io/mouse-cursor-pack); crosshairs: CyanGlaz (https://cyanglaz.itch.io/animated-crosshair-cursor-pack)
- Fox, rabbit, wolf, bear, deer, boar: https://opengameart.org/content/animated-wild-animals
- Frog, owl, squirrel: https://opengameart.org/node/185579
- Kitten and black cat: LuizMelo (https://luizmelo.itch.io/pet-cat-pack); duckling: originally by Alex Eckardt, published by pale-tale (https://pale-tale.itch.io/duck-animated-sprite)
- Slime: https://opengameart.org/content/pixel-art-animated-slime
- Butterfly, beetle, spider and the little monsters: hensji (https://opengameart.org/content/71-monsters-animations)

### Rights check (21 December 2026)
- Read again, with CC0 on the page: LuizMelo, pale-tale, Megabyte Games, CyanGlaz.
- OpenGameArt and Kenney can't be read automatically. OpenGameArt was read on 20 December 2026 (CC0 on all four pages) and the search results of 21 December say the same.
- Duckling: in the comments Alex Eckardt says the drawing facing right is theirs, and then: "Consider the asset CC0 - use it however you want". That is why the name is listed.
- CC0 is not about trademarks and doesn't guarantee the maker drew everything themselves. So we also check that no figure looks like a known character, and the red fox isn't called "Fire fox" (Firefox is a trademark of Mozilla).
- Nano Pet (github.com/Poseima/nano-pet): the README says MIT, but there is no licence file; the figures belong to Nintendo, HoYoverse and others. `actions.xml` comes from Shimeji (zlib/BSD, with attribution). We use nothing from it: no code, no pictures, no settings.
- MaCursor is GPL-3.0. Code from it would make Curviko GPL too, so we don't take any.

### Rights check (22 December 2026)
- All 62 built-in sprites looked at on one sheet: no figure is a copy of a known character.
- Wii cursor: not included. The hand, the blue edge and the numbers belong to Nintendo. Instead there is our own round hand in `Shapes.swift` (`roundHand`), built from simple rounded shapes, without a number and without anything from the Wii menu.
- App styles (`Look.swift`): colours and names come from Widiko, by the same maker.
- Click sounds are macOS's system sounds; Curviko plays them from the Mac itself and doesn't ship them. Emoji are drawn by the Mac's emoji font; Curviko ships no emoji pictures.
- Blurred glass uses an undocumented macOS function (`CGSSetWindowBackgroundBlurRadius`). That is allowed outside the App Store; when it is missing, the window simply gets a colour.

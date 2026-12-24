<div align="center">

<img src="docs/images/icon.png" width="128" alt="Curviko icon">

# Curviko

**Make your cursor your own.** Custom cursors, trails, motion blur, click effects and a little buddy that follows your mouse.

> **Beta:** Curviko is still in beta. We are working hard towards a full release, so things can change and something may not work yet. Found a problem? [Let us know](https://github.com/Catelixs/Curviko/issues).

### [⬇︎ Download Curviko](https://github.com/catelixs/Curviko/releases/latest/download/Curviko.dmg)

macOS 14 or newer · Apple Silicon and Intel · free

<img src="docs/images/themes.png" width="720" alt="The themes in Curviko">

</div>

## Install

1. Download and open **Curviko.dmg**.
2. Drag **Curviko** to **Applications**.
3. Open Curviko. macOS says it *could not verify* that Curviko is free of malware. Click **Done** (not *Move to Trash*).
4. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to Curviko. Confirm with your password or Touch ID.

You only do this once. Updates from inside the app don't show the warning again.

**Why the warning?** Apple only trusts apps from developers who pay for a developer account and send every version to Apple to be checked. Curviko is a free hobby project without that account. The warning does not mean something is wrong: all the source code is here, so anyone can check it or build the app themselves.

**Prefer Terminal?** After step 2 this does the same as step 3 and 4:

```bash
xattr -dr com.apple.quarantine /Applications/Curviko.app
```

## First steps

1. The first time, Curviko opens with a short tour (less than a minute). You can skip it and find it again under **Settings → Show me around**.
2. **Themes**: click a theme, and your cursor and its effects change at once.
3. **Customize**: change the cursor, effect, trail and click one step at a time, and try them in the box at the top.
4. Close the window: Curviko keeps working. Open it again with the cursor icon in the menu bar at the top right of your screen.
5. Want your normal cursor back? Choose **Quit Curviko** in that menu.

<p align="center"><img src="docs/images/cursors.png" width="720" alt="Customising the cursor"></p>

## Updates

Curviko looks once a day whether there is a new version. When there is, **Update to …** appears in the menu bar and under Settings: one click, and Curviko restarts with your cursors and settings kept. You can turn the daily check off under **Settings → About Curviko**.

## What can it do?

- **39 themes**: a cursor, hand, text cursor and effects that belong together. Most of them move: flowing colours, flames, waves, northern lights, snow, falling code, a rainbow.
- **Your own cursor** from an emoji, a photo or GIF, a shape, or pixel art you draw yourself. Show another picture while you click, or when the mouse rests. Windows cursors (`.cur` and `.ani`) work too.
- **Pixel art studio** with frames for animation; export as PNG or GIF.
- **Motion blur and trails**: ribbon, comet, dots, sparks, stars, bubbles, emoji, shadow, or your own picture or GIF. Every detail has a slider.
- **Click effects**: rings, waves, bursts, confetti, emoji, and a click sound.
- **Buddies**: up to six little friends at once. Each one follows your cursor or explores by itself: it walks along the bottom of your screen, sits on your windows, takes naps, and you can pick it up and throw it. Choose a cat, dog, ghost, robot or spaceship, 26 pixel animals, bugs and little monsters, or make your own from a photo, GIF or sprite sheet.
- **Handy tools**: find my cursor, spotlight, highlight, presentation and game mode, hide the cursor when it rests, read selected text aloud.
- **Automatic themes**: switch with light and dark mode, at set times, with the seasons and holidays, at random, or per app.
- **Share a theme**: right-click one of your themes and choose **Share as File…**. Your friend double-clicks the file and has it too, with your own pictures.
- **Light on your Mac**: nothing is drawn while the mouse rests. Save energy on battery, or turn effects off there.
- **Your style for the window**: nine themes for the window itself, such as Frost & Snow, Space and Northern Lights, with snow, stars, rain or mist, light or dark, and your own accent colour.
- **A short tour** the first time, and again whenever you like under Settings.
- **English and Dutch**, to choose under Settings.

<img src="docs/images/buddy.png" width="720" alt="Choosing a buddy">

## Good to know

Curviko changes the real macOS cursor with private system functions, because there is no public way to do this. That is also why it is not in the App Store, and a macOS update could break something. Your original cursors are saved first and come back when you quit Curviko, even after a crash at the next start.

## Something wrong?

- **You still see the normal arrow somewhere:** Settings → Cursor → **Repair cursor**. Curviko also checks this by itself whenever you switch apps.
- **Your normal cursor is back, always:** quit Curviko from the menu bar. Even after a crash, the next start puts macOS's own cursors back first.
- **Curviko keeps crashing at start:** after two failed starts it starts with your cursors, effects and buddy turned off. Turn them on one by one to find the cause.
- **Damaged settings:** Curviko keeps a copy from the last good start and uses it automatically.
- **Still stuck?** Settings → **Report a problem** opens GitHub with your macOS version and Mac model already filled in. Nothing else is sent.

## More apps

Curviko is part of a family of small, free apps for your Mac. They share one style and work together.

**Try [Nuviko](https://github.com/catelixs/Nuviko)** (beta): it installs and updates all of them with one click, and after Nuviko itself you don't see the macOS warning again.

| App | What it does |
|---|---|
| [**Velieko**](https://github.com/catelixs/Velieko) | Bring your desktop to life: your own videos and photos, or calm, moving landscapes, with a clock. |
| [**Widiko**](https://github.com/catelixs/Widiko) | Widgets you design yourself: clocks, weather, calendar, photos and more. |
| **Ikooniko** | Coming soon: make your icons your own: other icons, folder colours and packs for your whole Mac. |
| **Dockiko** | Coming soon: make your Dock your own. |

## Privacy

No account, no ads, no tracking. The only thing Curviko does online is ask GitHub once a day what the newest version is; nothing about you or your Mac is sent, and you can turn it off. Your pictures and settings stay on your Mac, in `~/Library/Application Support/Curviko`.

## Remove

Quit Curviko from the menu bar (your normal cursor comes back), turn off **Open at login** under Settings if you turned it on, and drag the app to the Trash. Delete `~/Library/Application Support/Curviko` to remove your settings too.

## Build it yourself

You don't need Xcode, only the Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/catelixs/Curviko.git
cd Curviko
./Scripts/build-app.sh
open build.noindex/Curviko.app
```

How it works inside is explained in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Support

Curviko is free and stays free. If you like it, you can [buy us a coffee on Ko-fi](https://ko-fi.com/catelixs).

## Licence

The code is available under the [MIT licence](LICENSE): use, change and share it as you like, as long as you include the licence text.

Everything else that comes with Curviko is either drawn in its own code (such as the arrows, the round hands, the patterns and the cat, dog, ghost, robot and spaceship buddies, also under MIT) or CC0 (public domain) from these makers:

| What | Maker | Licence |
| --- | --- | --- |
| Shapes | [Kenney, Cursor Pack](https://kenney.nl/assets/cursor-pack) | CC0 |
| Pixel cursors | [Megabyte Games](https://megabyte-games.itch.io/mouse-cursor-pack) | CC0 |
| Crosshairs | [CyanGlaz](https://cyanglaz.itch.io/animated-crosshair-cursor-pack) | CC0 |
| Fox, rabbit, wolf, bear, deer, boar | [Animated wild animals](https://opengameart.org/content/animated-wild-animals) | CC0 |
| Frog, owl, squirrel | [Seasons of Forest, free part](https://opengameart.org/node/185579) | CC0 |
| Kitten, black cat | [LuizMelo, Pet Cats Pack](https://luizmelo.itch.io/pet-cat-pack) | CC0 |
| Duckling | Alex Eckardt (original drawing), [pale-tale](https://pale-tale.itch.io/duck-animated-sprite) | CC0 |
| Slime | [Pixel art animated slime](https://opengameart.org/content/pixel-art-animated-slime) | CC0 |
| Bugs and little monsters | [hensji, 71 monsters animations](https://opengameart.org/content/71-monsters-animations) | CC0 |

The way buddies move is our own code; nothing was taken from other desktop pet apps. Curviko comes without characters from games, films or anime, because those belong to their makers; that is also why it has its own round hand instead of a game console's pointer. Click sounds are the ones built into macOS, played from your own Mac, and emoji are drawn by your Mac's own emoji font. If you import or share a picture yourself, make sure you are allowed to use it. Is something of yours in here by mistake? [Tell us](https://github.com/Catelixs/Curviko/issues) and we take it out.

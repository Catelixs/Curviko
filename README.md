<div align="center">

<a href="https://github.com/Catelixs/Curviko/releases/latest"><img src="docs/images/readme/hero-en.svg" width="100%" alt="Curviko: your cursor, your style. A cursor with a blue ribbon trail, and two buddies"></a>

# Curviko

**Make your cursor your own.**

[![Download Curviko](https://img.shields.io/github/v/release/Catelixs/Curviko?style=for-the-badge&label=Download&color=5b3df5)](https://github.com/Catelixs/Curviko/releases/latest/download/Curviko.dmg)
[![macOS 14 or newer](https://img.shields.io/badge/macOS-14%2B-14104a?style=for-the-badge&logo=apple&logoColor=white)](#install)
[![Ko-fi](https://img.shields.io/badge/Support-Ko--fi-ff5e5b?style=for-the-badge&logo=kofi&logoColor=white)](https://ko-fi.com/catelixs)

Free · open source · no account · no tracking · Apple silicon and Intel · in beta

**English** · [Nederlands](README.nl.md)

</div>

Your Mac has had the same black arrow for decades. **Curviko gives it a look of its own:** a cursor you like, a trail that follows every move, a little party when you click, and a buddy that keeps you company on your screen. Pick a theme and it changes at once; quit Curviko and your normal cursor is back.

<img src="docs/images/readme/own-en.svg" width="100%" alt="Your own cursors: an emoji cat and unicorn, a round photo, pixel art and a shape">

Make one from an emoji, a photo or GIF, a shape, or pixel art you draw yourself. Show another picture while you click, or when the mouse rests. Windows cursors (`.cur` and `.ani`) work too.

<br>

<img src="docs/images/readme/trails-en.svg" width="100%" alt="Four real trails: a ribbon, flames, bubbles and a rainbow">

Ribbons, comets, dots, sparks, bubbles, emoji or your own picture, with motion blur if you like. **Themes** put a cursor and its effects together; every detail has a slider.

<br>

<img src="docs/images/readme/clicks-en.svg" width="100%" alt="Real click effects: confetti, rays, a ring, a burst and a wave">

Rings, waves, bursts, confetti or emoji, and a click sound. You can also show another picture while the button is down.

<br>

<img src="docs/images/readme/buddies-en.svg" width="100%" alt="Buddies: a ghost, an owl, a little monster on a window, a fox, a sleeping cat and a bear">

Up to six at once. Each one follows your cursor or explores by itself: it walks along the bottom of your screen, sits on your windows, takes naps, and you can pick it up and throw it.

<details>
<summary><b>Everything else it can do</b></summary>

- **Pixel art studio** with frames for animation; export as PNG or GIF.
- **Buddies of every kind:** a cat, dog, ghost, robot or spaceship in your own colours, pixel animals, bugs and little monsters, or your own from a photo, GIF or sprite sheet.
- **Handy tools:** find my cursor, spotlight, highlight, presentation and game mode, hide the cursor when it rests, read selected text aloud.
- **Automatic themes** (under Tools): switch with light and dark mode, at set times, with the seasons and holidays, at random, or per app.
- **Find anything with ⌘F:** type a word like *trail*, *confetti* or *shortcuts* and jump straight to that setting, theme or effect.
- **Share a theme:** click **Share…** on one of your themes, or right-click it and choose **Share as File…**. Your friend double-clicks the file and has it too, with your own pictures.
- **Plain cursor in one click:** back to the normal macOS cursor while you try things; ⌘Z brings your theme back.
- **Light on your Mac:** nothing is drawn while the mouse rests. Save energy on battery, or turn effects off there.
- **Your style for the window:** themes for the window itself, light or dark, and your own accent colour.
- **Calm and clear:** rest the mouse on any slider, switch or button and it says in one line what it does. The finer sliders wait behind **More**.
- **A short tour** the first time, and again whenever you like under Settings.
- **English and Dutch**, to choose under Settings.
</details>

## Install

1. Download and open **Curviko.dmg**, and drag **Curviko** to **Applications**.
2. Open Curviko. macOS says it *could not verify* Curviko. Click **Done**.
3. Open **System Settings → Privacy & Security**, scroll down and click **Open Anyway**.

You only do this once. Updates from inside the app don't show the warning again. Even easier: install it with **[Nuviko](https://github.com/Catelixs/Nuviko)**, and the warning is gone for every app of the family.

<details>
<summary><b>Why does macOS warn?</b></summary>

Apple only trusts apps from developers with a paid developer account who send every version to Apple. Curviko is a free hobby project without that account. All the code is here, so anyone can check it or build the app themselves.

**Prefer Terminal?** After step 1 this does the same as step 2 and 3:

```bash
xattr -dr com.apple.quarantine /Applications/Curviko.app
```
</details>

<details>
<summary><b>First steps, updates and removing</b></summary>

- The first time, Curviko opens with a short tour. You can skip it and find it again under **Settings → Show me around**.
- **Themes:** click a theme, and your cursor and its effects change at once. **Customise:** change the cursor, blur, trail and click one step at a time, and try them in the box at the top.
- Close the window: Curviko keeps working. Open it again with the cursor icon in the menu bar. **Quit Curviko** there gives you your normal cursor back.
- **Updates:** Curviko looks once a day. When there is a new version, **Update to …** appears in the menu bar and under Settings: one click, and your cursors and settings are kept. You can turn the check off under **Settings → About Curviko**.
- **Remove:** quit Curviko, turn off **Open at login** if you turned it on, and drag the app to the Trash. Delete `~/Library/Application Support/Curviko` to remove your settings too.
</details>

<details>
<summary><b>Something wrong?</b></summary>

Curviko changes the real macOS cursor with private system functions, because there is no public way to do this. That is also why it is not in the App Store, and a macOS update could break something. Your original cursors are saved first and come back when you quit Curviko, even after a crash at the next start.

- **You still see the normal arrow somewhere:** Settings → Cursor → **Repair cursor**. Curviko also checks this by itself whenever you switch apps.
- **Curviko keeps crashing at start:** after two failed starts it starts with your cursors, effects and buddy turned off. Turn them on one by one to find the cause.
- **Damaged settings:** Curviko keeps a copy from the last good start and uses it automatically.
</details>

## Privacy

**No account, no ads, no tracking, nothing is counted.** The only thing Curviko does online is ask GitHub once a day what the newest version is; nothing about you or your Mac is sent, and you can turn it off. Like every website, GitHub sees your IP address. Your pictures and settings stay on your Mac.

## Say hello

| | |
|---|---|
| 🐛 **Something wrong?** | Settings → **Report a problem**, or [open the form](https://github.com/Catelixs/Curviko/issues/new/choose) |
| 💡 **An idea?** | [Tell us](https://github.com/Catelixs/Curviko/issues/new/choose) |
| ☕ **Like it?** | Everything is free and stays free. You can [buy us a coffee](https://ko-fi.com/catelixs), or give Curviko a star. |

## The family

Curviko is one of a few small, free apps that give your Mac a look of its own. **[Nuviko](https://github.com/Catelixs/Nuviko)** installs and updates them all with one click.

| | App | What it does |
|:---:|---|---|
| <img src="docs/images/apps/Velieko.png" width="40"> | **[Velieko](https://github.com/Catelixs/Velieko)** | Live wallpapers: your own videos and photos, or calm moving landscapes. |
| <img src="docs/images/apps/Widiko.png" width="40"> | **[Widiko](https://github.com/Catelixs/Widiko)** | Desktop widgets you design yourself: clocks, weather, calendar, photos and more. |
| <img src="docs/images/apps/Ikooniko.png" width="40"> | **[Ikooniko](https://github.com/Catelixs/Ikooniko)** | Other icons for your apps and folders, and packs that restyle your whole Mac. |
| <img src="docs/images/apps/Dockiko.png" width="40"> | **[Dockiko](https://github.com/Catelixs/Dockiko)** | A Dock of your own, with looks, animations and tidy groups. |

<details>
<summary><b>For developers</b></summary>

You don't need Xcode, only the Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/Catelixs/Curviko.git
cd Curviko
./Scripts/build-app.sh
open build.noindex/Curviko.app
```

How it works inside is explained in [docs/DEVELOPMENT.md](docs/DEVELOPMENT.md).
</details>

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

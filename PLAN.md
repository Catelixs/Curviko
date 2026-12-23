# Plan for Curviko

## Done

**0.5** GIF as a cursor; another picture while clicking; your own hand cursor; Cursor Creator; quick switching from the menu bar; open at login; restore everything; pause shortcut, energy saving, pause per app and in full-screen apps.

**0.6** Pixel art studio (16 to 64 pixels, pencil, eraser, fill, line, rectangle, circle, mirror, undo); animation of up to 24 frames; photo or GIF to pixels; export as PNG or GIF; nine click effects with a click sound.

**0.7** Tools page: find my cursor, spotlight, presentation and game mode, highlight, hide the cursor when it rests; seven shortcuts you choose yourself; battery settings.

**0.8** Speed and order of GIFs and animations; motion for still pictures (pulse, wobble, float, spin); another picture when the mouse rests; Windows cursors (.ani).

**0.9** Automatic page: switch with light and dark, at set times or at random; a theme per app; favourite themes.

**1.0** Cursor Buddy: cat, dog, ghost, robot, spaceship or your own picture or GIF.

**1.1** 33 themes in four groups; 29 new shapes (Kenney, CC0) and moving patterns; customize a theme fully; smoother trails plus comet, stars and bubbles; read text aloud; greyed-out settings explain why and fix it with one button.

**1.2** Thirteen flowing patterns; 24 pixel cursors; 26 pixel buddies; your own buddies from a photo, GIF, emoji, drawing or sprite sheet, shared as a file.
- 1.2.1: update with one click (checked once a day, SHA-256 and signature checked).
- 1.2.2: self-repair when another app comes to the front.
- 1.2.3: safe start after two failed starts, settings backup, warning when running from the dmg, **Repair cursor** button.

**1.3** Exploring buddies (up to six, climb on windows, nap, pick them up); a page of their own; refreshed interface; a slider for every detail; your own pictures for effect, trail and click; try your cursor on your own desktop; rights checked.

**1.4** Soft Hand theme; nine app styles with snow, stars, rain or mist; a short tour at the first start; less memory for very large photos.
- 1.4.1: the same top bar as the other apps of the family, a link with Nuviko, a DMG window that explains the first start, British English throughout.

**1.5** Three new themes (Christmas, Fireworks, Summer) and a Seasons group; automatic themes for the seasons and holidays; share a theme as a file and open it with a double click; **Report a problem** with the versions and Mac model filled in; a fix for cursors on the MacBook Neo.
- 1.5.1: **Open at login** works again when Curviko was opened from another place before; calm when buttons are pressed fast (one update question at a time, one notice window); a kind notice when offline; theme names up to 60 characters.

## Waiting for the next version
Fixes:
- The page names in the top bar no longer slide over "Curviko Beta" in a narrow window or in Dutch.
- Dutch: "Trail" is now "Spoor", the same word Nuviko uses.

New:
- The button to open a theme file on the Themes page shows its name when there is room.

## Next
- More customizing and small details.
- Real-mouse testing of the app styles.

## Look into first
- Magnifier and colour that follows the background: the app would need permission to record your screen, and it costs more energy.
- Focus profiles: macOS probably needs a part that is built with Xcode.
- Several displays: the effects are made for it, but never tested on a second screen.
- Reading a selection aloud with only the shortcut: needs Accessibility permission.

## At the very end: Windows
- A Windows version with the same idea, name and themes. Only once the Mac version is a full (non-beta) release.
- A separate app (another language and parts than Swift). On Windows an app may officially replace the cursor, so that part is easier.
- It can be built from the Mac through GitHub; testing only works on Windows (own PC, a friend, or Windows in Parallels or UTM).

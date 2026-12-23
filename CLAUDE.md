# Curviko: notes for Claude

Curviko is part of the **Catelixs app family**. The family rules (releasing, translations, shared files, no tracking)
are in `~/Documents/Apps/CLAUDE.md`, which Claude reads too: this file only holds what is special to Curviko.

## Offline: always say so, kindly
When something needs the internet and the Mac is offline, the app tells the user at that spot instead of showing
an error, an empty box or a spinner that never stops. Use `NuvikoOffline.swift` (already in `Sources/`):

```swift
OfflineNotice(.weather)                 // an orange "You are offline" bar, only while offline; it goes away by itself
OfflineNotice(.updates, dutch: isDutch) // follow the language of the app
OfflineNotice(.other(en: "…", nl: "…"))
if NuvikoOnline.shared.isOnline { … }  // in code: skip a question that cannot work now, and try again once online
```

Test without going offline: start a debug build with `NUVIKO_OFFLINE=1`. Everything that works offline stays silent.

## What needs the internet in Curviko
- Only looking for updates (`Updater.swift`): when the user checks by hand while offline, show `OfflineNotice(.updates)` instead of an error.
- Cursors, trails, click effects and the buddy work fully offline.

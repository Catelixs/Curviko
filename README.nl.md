<div align="center">

<img src="docs/images/icon.png" width="128" alt="Icoon van Curviko">

# Curviko

**Maak je cursor van jezelf.** Eigen cursors, trails, motion blur, klikeffecten en een buddy die je muis volgt.

[English](README.md) · **Nederlands**

### [⬇︎ Download Curviko](https://github.com/catelixs/Curviko/releases/latest/download/Curviko.dmg)

macOS 14 of nieuwer · Apple Silicon en Intel · gratis

<img src="docs/images/themes-nl.png" width="720" alt="De thema's in Curviko">

</div>

## Installeren

1. Download en open **Curviko.dmg**.
2. Sleep **Curviko** naar **Apps** (Applications).
3. Open Curviko. De eerste keer toont macOS een waarschuwing; klik op **Gereed**.
4. Ga naar **Systeeminstellingen → Privacy en beveiliging**, scrol naar beneden en klik op **Toch openen** bij Curviko.

Stap 4 doe je één keer per download. De waarschuwing komt doordat Apple Curviko niet heeft gecontroleerd; daarvoor is een betaald ontwikkelaarsaccount nodig. Alle code staat hier, dus je kunt de app ook zelf nakijken of bouwen.

## Wat kan het?

- **35 thema's**: pijl, handje, tekstcursor en effecten die bij elkaar horen. De meeste bewegen: kleurverloop, vlammen, golven, noorderlicht, sneeuw, vallende code, een regenboog.
- **Je eigen cursor** van een emoji, foto of GIF, een vorm of zelfgetekende pixel art. Een ander plaatje als je klikt of als de muis stilstaat. Windows-cursors (`.cur` en `.ani`) werken ook.
- **Pixel-art-studio** met beeldjes voor animatie; exporteren als PNG of GIF.
- **Motion blur en trails**: lint, komeet, stippen, vonken, sterren, bubbels, emoji, schaduw.
- **Klikeffecten**: ringen, golven, spetters, confetti, emoji en een klikgeluid.
- **Cursor Buddy**: kat, hond, spookje, robot of ruimteschip, 26 pixeldieren, insecten en monstertjes, of een buddy die je zelf maakt. Importeer een foto, GIF of spritesheet en deel je buddy als bestand.
- **Handig**: vind mijn cursor, spotlight, markering, presentatie- en gamestand, cursor verbergen bij stilstand, geselecteerde tekst voorlezen.
- **Automatische thema's**: wisselen met licht en donker, op vaste tijden, willekeurig of per app.
- **Licht voor je Mac**: als de muis stilstaat, wordt er niets getekend. Bespaar energie op de batterij, of zet de effecten daar uit.
- **Engels en Nederlands**, te kiezen bij Instellingen.

<img src="docs/images/buddy-nl.png" width="720" alt="Een buddy kiezen">

## Goed om te weten

Curviko verandert de echte macOS-cursor met verborgen systeemfuncties, want een officiële manier bestaat niet. Daarom staat de app niet in de App Store, en kan een macOS-update iets kapotmaken. Je originele cursors worden eerst bewaard en komen terug als je Curviko stopt, en na een crash bij de volgende start.

## Privacy

Geen account, geen reclame, geen tracking, en Curviko gaat nooit online. Je plaatjes en instellingen blijven in `~/Library/Application Support/Curviko`.

## Verwijderen

Stop Curviko via de menubalk (je gewone cursor komt terug), zet **Openen bij inloggen** uit bij Instellingen als je dat had aangezet, en sleep de app naar de prullenmand. Verwijder ook `~/Library/Application Support/Curviko` om je instellingen weg te halen.

## Zelf bouwen

Xcode is niet nodig, alleen de Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/catelixs/Curviko.git
cd Curviko
./Scripts/build-app.sh
open Curviko.app
```

Technische uitleg staat in [docs/ONTWIKKELING.md](docs/ONTWIKKELING.md).

## Licentie

De code valt onder de [MIT-licentie](LICENSE): gebruik, verander en deel hem zoals je wilt, als je de licentietekst meegeeft.

De plaatjes in Curviko zijn allemaal CC0 (publiek domein) en door anderen gemaakt; zie de tabel in de [Engelse README](README.md#licence).

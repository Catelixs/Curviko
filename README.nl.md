<div align="center">

<img src="docs/images/icon.png" width="128" alt="Icoon van Curviko">

# Curviko

**Maak je cursor van jezelf.** Eigen cursors, trails, motion blur, klikeffecten en een buddy die je muis volgt.

[English](README.md) · **Nederlands**

> **Bèta:** Curviko is nog in bèta. We werken hard aan een volledige versie, dus er kan nog van alles veranderen en niet alles werkt misschien al. Iets gevonden? [Laat het ons weten](https://github.com/Catelixs/Curviko/issues).

### [⬇︎ Download Curviko](https://github.com/catelixs/Curviko/releases/latest/download/Curviko.dmg)

macOS 14 of nieuwer · Apple Silicon en Intel · gratis

<img src="docs/images/themes-nl.png" width="720" alt="De thema's in Curviko">

</div>

## Installeren

1. Download en open **Curviko.dmg**.
2. Sleep **Curviko** naar **Apps** (Applications).
3. Open Curviko. macOS zegt dat het *niet kon verifiëren* dat Curviko vrij is van malware. Klik op **Gereed** (niet op *Verplaats naar prullenmand*).
4. Ga naar **Systeeminstellingen → Privacy en beveiliging**, scrol naar beneden en klik op **Toch openen** bij Curviko. Bevestig met je wachtwoord of Touch ID.

Dit doe je maar één keer. Updates vanuit de app geven de waarschuwing niet opnieuw.

**Waarom die waarschuwing?** Apple vertrouwt alleen apps van ontwikkelaars die betalen voor een ontwikkelaarsaccount en elke versie naar Apple sturen om te laten controleren. Curviko is een gratis hobbyproject zonder dat account. De waarschuwing betekent niet dat er iets mis is: alle code staat hier, dus iedereen kan hem nakijken of de app zelf bouwen.

**Liever Terminal?** Na stap 2 doet dit hetzelfde als stap 3 en 4:

```bash
xattr -dr com.apple.quarantine /Applications/Curviko.app
```

## Eerste stappen

1. De eerste keer opent Curviko met een korte rondleiding (nog geen minuut). Je kunt hem overslaan en later terugvinden bij **Instellingen → Leid me rond**.
2. **Thema's**: klik op een thema, en je cursor en de effecten veranderen meteen.
3. **Aanpassen**: verander stap voor stap de cursor, het effect, het spoor en de klik, en probeer ze uit in het vak bovenaan.
4. Sluit het venster: Curviko blijft werken. Open hem weer met het cursorpictogram rechtsboven in de menubalk.
5. Wil je je gewone cursor terug? Kies **Stop Curviko** in dat menu.

## Updates

Curviko kijkt één keer per dag of er een nieuwe versie is. Is die er, dan zie je **Bijwerken naar …** in de menubalk en bij Instellingen: één klik, en Curviko start opnieuw met je cursors en instellingen bewaard. Het dagelijkse zoeken zet je uit bij **Instellingen → Over Curviko**.

## Wat kan het?

- **36 thema's**: pijl, handje, tekstcursor en effecten die bij elkaar horen. De meeste bewegen: kleurverloop, vlammen, golven, noorderlicht, sneeuw, vallende code, een regenboog.
- **Je eigen cursor** van een emoji, foto of GIF, een vorm of zelfgetekende pixel art. Een ander plaatje als je klikt of als de muis stilstaat. Windows-cursors (`.cur` en `.ani`) werken ook.
- **Pixel-art-studio** met beeldjes voor animatie; exporteren als PNG of GIF.
- **Motion blur en trails**: lint, komeet, stippen, vonken, sterren, bubbels, emoji, schaduw, of je eigen plaatje of GIF. Voor elk detail is er een slider.
- **Klikeffecten**: ringen, golven, spetters, confetti, emoji en een klikgeluid.
- **Buddy's**: tot zes vriendjes tegelijk. Elke buddy volgt je cursor of gaat zelf op ontdekking: hij loopt onderaan je scherm, zit op je vensters, doet dutjes, en je kunt hem oppakken en gooien. Kies een kat, hond, spookje, robot of ruimteschip, 26 pixeldieren, insecten en monstertjes, of maak er zelf een van een foto, GIF of spritesheet.
- **Handig**: vind mijn cursor, spotlight, markering, presentatie- en gamestand, cursor verbergen bij stilstand, geselecteerde tekst voorlezen.
- **Automatische thema's**: wisselen met licht en donker, op vaste tijden, willekeurig of per app.
- **Licht voor je Mac**: als de muis stilstaat, wordt er niets getekend. Bespaar energie op de batterij, of zet de effecten daar uit.
- **Jouw stijl voor het venster**: negen thema's voor het venster zelf, zoals Vorst & sneeuw, Ruimte en Noorderlicht, met sneeuw, sterren, regen of mist, licht of donker, en je eigen accentkleur.
- **Een korte rondleiding** de eerste keer, en daarna wanneer je wilt bij Instellingen.
- **Engels en Nederlands**, te kiezen bij Instellingen.

<img src="docs/images/buddy-nl.png" width="720" alt="Een buddy kiezen">

## Goed om te weten

Curviko verandert de echte macOS-cursor met verborgen systeemfuncties, want een officiële manier bestaat niet. Daarom staat de app niet in de App Store, en kan een macOS-update iets kapotmaken. Je originele cursors worden eerst bewaard en komen terug als je Curviko stopt, en na een crash bij de volgende start.

## Werkt iets niet?

- **Je ziet ergens toch de gewone pijl:** Instellingen → Cursor → **Herstel cursor**. Curviko controleert dit ook zelf als je van app wisselt.
- **Je wilt je gewone cursor terug:** stop Curviko via de menubalk. Ook na een crash zet de volgende start eerst de cursors van macOS terug.
- **Curviko crasht steeds bij het starten:** na twee mislukte starts begint hij met je cursors, effecten en buddy uit. Zet ze één voor één aan om de oorzaak te vinden.
- **Beschadigde instellingen:** Curviko bewaart een kopie van de laatste goede start en gebruikt die vanzelf.

## Meer apps

Curviko hoort bij een familie van kleine, gratis apps voor je Mac. Ze hebben dezelfde stijl en werken samen.

**Probeer [Nuviko](https://github.com/catelixs/Nuviko)** (bèta): daarmee installeer en update je ze allemaal met één klik, en na Nuviko zelf zie je de waarschuwing van macOS niet meer.

| App | Wat het doet |
|---|---|
| [**Velieko**](https://github.com/catelixs/Velieko) | Breng je bureaublad tot leven: je eigen video's en foto's, of rustige, bewegende landschappen, met een klok. |
| [**Widiko**](https://github.com/catelixs/Widiko) | Widgets die je zelf ontwerpt: klokken, weer, agenda, foto's en meer. |
| **Ikooniko** | Binnenkort: maak je iconen van jezelf: andere iconen, gekleurde mappen en pakketten voor je hele Mac. |
| **Dockiko** | Binnenkort: maak je Dock van jezelf. |

## Privacy

Geen account, geen reclame, geen tracking. Het enige wat Curviko online doet, is GitHub één keer per dag vragen wat de nieuwste versie is; er gaat niets over jou of je Mac mee, en je kunt het uitzetten. Je plaatjes en instellingen blijven op je Mac, in `~/Library/Application Support/Curviko`.

## Verwijderen

Stop Curviko via de menubalk (je gewone cursor komt terug), zet **Openen bij inloggen** uit bij Instellingen als je dat had aangezet, en sleep de app naar de prullenmand. Verwijder ook `~/Library/Application Support/Curviko` om je instellingen weg te halen.

## Zelf bouwen

Xcode is niet nodig, alleen de Command Line Tools (`xcode-select --install`):

```bash
git clone https://github.com/catelixs/Curviko.git
cd Curviko
./Scripts/build-app.sh
open build.noindex/Curviko.app
```

Technische uitleg staat in [docs/ONTWIKKELING.md](docs/ONTWIKKELING.md).

## Licentie

De code valt onder de [MIT-licentie](LICENSE): gebruik, verander en deel hem zoals je wilt, als je de licentietekst meegeeft.

Al het andere in Curviko is in de eigen code getekend (zoals de pijlen, de ronde handen, de patronen en de buddy's kat, hond, spookje, robot en ruimteschip, ook onder MIT) of is CC0 (publiek domein) van andere makers; zie de tabel in de [Engelse README](README.md#licence).

Hoe buddy's bewegen is onze eigen code; er is niets overgenomen uit andere apps met bureaubladdiertjes. Curviko heeft geen figuren uit games, films of anime, want die zijn van hun makers; daarom heeft hij ook een eigen ronde hand in plaats van de aanwijzer van een spelcomputer. Klikgeluiden zijn die van macOS zelf en spelen af vanaf je eigen Mac, en emoji tekent je Mac met zijn eigen emojilettertype. Importeer of deel je zelf een plaatje, let er dan op dat je het mag gebruiken. Staat er per ongeluk iets van jou in? [Laat het weten](https://github.com/Catelixs/Curviko/issues), dan halen we het eruit.

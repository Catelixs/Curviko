# Curviko: techniek en ontwikkeling

Eigen muiscursors, trails, motion blur en een buddy voor macOS 14 en nieuwer. De gewone uitleg staat in de [README](../README.md).

## Bouwen

```sh
Scripts/build-app.sh   # maakt build.noindex/Curviko.app, Xcode is niet nodig
open build.noindex/Curviko.app
```

## Hoe het werkt

- `SystemCursor.swift` vervangt de echte macOS-cursor via privéfuncties van SkyLight. Er is geen openbare API voor.
  Daarom kan Curviko niet in de App Store en kan een macOS-update iets breken.
- macOS zet een vervangen pijl of tekstcursor niet zelf terug. Curviko bewaart het origineel daarom eerst in
  `~/Library/Application Support/Curviko/Origineel` en zet het terug bij stoppen, of bij de volgende start na een crash.
- Op macOS 27 is `com.apple.coregraphics.Arrow` een alias. Wijzigingen werken alleen op `ArrowS` (en `IBeamS`).
- `Effects.swift` tekent trails en blur in een doorklikbaar venster per scherm, achter de cursor.
  Het rekenwerk (`EffectModel`) staat los van de vensters. Als de muis stilstaat, staat het tekenen stil.
- "Overal mijn cursor" registreert je pijl ook onder de namen `com.apple.cursor.2` t/m `43`. Screenshotcursors en de
  wachtcursor blijven van macOS. Verwijderen is hier genoeg om het origineel terug te krijgen.
- macOS vergroot de cursor bij schudden. Daarom registreren we ook 5x en 10x beelden, en faden de effecten dan weg.
- Een thema (`Catalog.swift`) is een pijl, handje, tekstcursor en effecten samen. De ingebouwde thema's hebben vaste id's:
  nooit hernummeren, want de instellingen van gebruikers verwijzen ernaar.
- Een emoji, foto of GIF is een `Sticker`, met een pijltje dat het klikpunt aanwijst. macOS accepteert hooguit 24 beeldjes
  per cursor, met een gelijke duur. `ImageFiles.animation` verdeelt langere GIF's daarom opnieuw.
- `Emoji.swift` haalt alle emoji's en Nederlandse namen uit het privéframework EmojiFoundation, met een eenvoudige terugval.
- `Preview.swift` gebruikt hetzelfde rekenmodel als de echte effecten, dus een voorbeeld klopt altijd.
- `ViewState` vervangt `@State`, omdat de macro daarvan alleen met de volledige Xcode werkt.
- Met de omgevingsvariabele `CURVIKO_DATA` gebruikt de app een andere datamap, handig bij testen.

## Interface en verbruik

- Zes pagina's: Thema's, Aanpassen, Buddy's, Handig, Automatisch en Instellingen. Thema's, Aanpassen en Buddy's beginnen met een gekleurd vlak (`StageColors`) in de kleuren van het thema. Bij Aanpassen staan grootte en kleur altijd in beeld; de rest is verdeeld over vier stappen, met de keuze van nu eronder.
- `AppState.scale` vermenigvuldigt elke cursor, `AppState.tint` kleurt getekende vormen. De ontwerpen zelf veranderen niet, dus "Origineel" en ongedaan maken werken altijd.
- `Store.remember()` bewaart elke wijziging voor ⌘Z; slepen aan een schuif telt als één stap.
- Het venster bestaat alleen als het open is. Bij sluiten geeft `Store.purge()` de plaatjes vrij.
- In de energiebesparingsmodus tekenen effecten met hooguit 60 beelden per seconde.
- AppKit weigert te stoppen als er een editor open is. `CurvikoApplication.terminate` sluit die daarom eerst, anders blijft de cursor veranderd.

## Klikbeeld, taal en terugzetten

- `CursorDesign.pressed` is het beeld bij het klikken. `ClickWatcher` ruilt de vooraf gemaakte beelden om; een klik-GIF speelt minstens één keer af (hooguit 1,2 seconde).
- `L("…")` geeft de tekst in de gekozen taal; de Nederlandse tekst is de sleutel in `Language.table`.
- Een genummerde cursor (`com.apple.cursor.N`) alleen verwijderen is niet genoeg: apps die al draaien tonen dan niets nieuws. Daarom bewaart `SystemCursor` van elke cursor het origineel en registreert dat opnieuw.
- `CursorRenderer.tip` bepaalt het klikpunt van een tekening: het uiterste zichtbare punt linksboven.

## Pixel art

- `PixelArt` bewaart elke pixel als één getal en slaat ingepakt op; tekeningen van voor 0.6 worden nog gelezen.
- `PixelPen` bevat alle gereedschappen los van de schermen, zodat ze te testen zijn. `PixelFrames` is een tekening of een animatie.
- `Exporter` vergroot pixel art alleen met hele stappen. Een GIF kent geen halve doorzichtigheid; voor zachte randen is er de PNG met animatie.

## Handige functies

- `Tools.swift` tekent markering, spotlight en "vind mijn cursor" in eigen vensters, los van de effecten. Staat alles uit, dan zijn er geen vensters en luistert niets naar de muis.
- `Store.mode` en `Store.spotlight` worden niet bewaard: de app start nooit met een donker scherm.
- `IdleHider` verbergt de cursor met `CGDisplayHideCursor`. Dat werkt op de achtergrond dankzij `SetsCursorInBackground`; stopt Curviko, dan toont macOS de cursor vanzelf weer.
- `Shortcuts.swift`: alleen gewijzigde toetsen worden bewaard; een ontbrekende is de standaard.

## Animatie

- `Playback` (snelheid, volgorde, beweging) hoort bij een beeld; `Timeline` rekent dat om naar hooguit 24 beeldjes. De bronbestanden veranderen nooit.
- macOS herhaalt elke animatie. Bij "Eén keer" vervangt `SystemCursor` de cursor na afloop door het laatste beeldje; hij speelt opnieuw als je de muis na een seconde rust weer oppakt.
- `IdleWatch` luistert alleen naar de muis zolang die stilstaat. Het verbergen van de cursor en het stilstandbeeld gebruiken het allebei.
- `AniFile` leest .ani; bij het importeren wordt het een PNG met animatie.

## Automatische thema's

- `Automation.moment` rekent uit welke regel nu geldt en wanneer de volgende ingaat; `Automator` zet daar één timer voor. Er is altijd maar één manier van wisselen actief.
- Een wissel wordt één keer uitgevoerd (`handled`), dus een zelf gekozen thema blijft tot de volgende wissel. Een mix die nog geen thema was, wordt eerst bewaard als "Jouw mix".
- Het thema van een app wordt alleen getoond (`Store.live`) en nooit bewaard.

## Cursor Buddy

- `BuddyArt.swift` tekent vijf maatjes met code, dus kleur en grootte blijven vrij. `BuddyModel` bepaalt het lopen en staat los van de vensters.
- De pixeldieren zitten ingepakt in `SpriteData.swift`; `Sprite.read` geeft per dier, insect of monstertje drie films: lopen, zitten, slapen. Alle dieren kijken naar rechts.
- `OwnBuddy` is een buddy van de gebruiker. Alleen zitten is verplicht; ontbreekt lopen of slapen, dan beweegt `BuddyStudio` het zitplaatje.
- `SpriteSheet` (in `BuddyFiles.swift`) raadt het raster van een vel met beeldjes en herkent de bekende oneko-indeling (8 bij 4).
- Een `.curvikobuddy` is JSON met de plaatjes erin. Bij het openen krijgt elk plaatje een nieuwe naam, want het bestand kan van iedereen komen.
- Staat de buddy stil, dan staat het rekenen stil; de beeldjes speelt macOS zelf af.

## Vormen en patronen

- `ShapeArt.swift` bevat 29 vormen uit het Cursor Pack van Kenney (https://kenney.nl/assets/cursor-pack, rechtenvrij: CC0 1.0), omgezet naar lijnen. Kleur, rand, gloed en patroon werken daardoor hetzelfde als bij de eigen vormen.
- `ShapePattern` beweegt binnen een vorm: 16 beeldjes die op elkaar aansluiten, in de kleuren van de vorm.

## Trails

- Elk muispunt onthoudt de afgelegde afstand. Stippen en schaduwen staan op vaste afstanden (`marks`) en blijven dus op hun plek. Het lint (`path`) wordt precies op zijn leeftijd afgeknipt.

## Voorlezen

- `Speaker.swift` gebruikt de stemmen van macOS. De sneltoets leest de gekopieerde tekst; het menu Voorzieningen geeft de geselecteerde tekst door. Geen van beide vraagt toestemming voor Toegankelijkheid.

## Instellingen die nu niets doen

- `Store.Blocker` zegt waarom een instelling grijs is en lost het met één knop op. Voeg een nieuwe reden daar toe, niet in de schermen.

## Bronnen van plaatjes (allemaal CC0, rechtenvrij)

De pixeldata in `SpriteData.swift` is gemaakt met een los script uit de originele PNG-bestanden.

- Vormen: Kenney, Cursor Pack (https://kenney.nl/assets/cursor-pack)
- Pixelcursors: Megabyte Games (https://megabyte-games.itch.io/mouse-cursor-pack); vizieren: CyanGlaz (https://cyanglaz.itch.io/animated-crosshair-cursor-pack)
- Vos, konijn, wolf, beer, hert, zwijn: https://opengameart.org/content/animated-wild-animals
- Kikker, uil, eekhoorn: https://opengameart.org/node/185579
- Poesje en zwarte kat: LuizMelo (https://luizmelo.itch.io/pet-cat-pack); eendje: oorspronkelijk van Alex Eckardt, uitgegeven door pale-tale (https://pale-tale.itch.io/duck-animated-sprite)
- Slijm: https://opengameart.org/content/pixel-art-animated-slime
- Vlinder, kever, spin en de monstertjes: hensji (https://opengameart.org/content/71-monsters-animations)

### Controle van de rechten (21 december 2026)
- Opnieuw zelf gelezen, met CC0 op de pagina: LuizMelo, pale-tale, Megabyte Games, CyanGlaz.
- OpenGameArt en Kenney laten zich niet automatisch lezen. OpenGameArt is gelezen op 20 december 2026 (CC0 op alle vier de pagina's) en de zoekresultaten van 21 december zeggen hetzelfde.
- Eendje: in de reacties meldt Alex Eckardt dat de tekening die naar rechts kijkt van hem of haar is, en zegt daarna: "Consider the asset CC0 - use it however you want". Daarom staat die naam erbij.
- CC0 gaat niet over merken en garandeert niet dat de maker alles zelf tekende. Daarom kijken we ook zelf of een figuur niet op een bekend figuur lijkt, en heet de rode vos geen "Fire fox" (Firefox is een merk van Mozilla).
- Nano Pet (github.com/Poseima/nano-pet): de README zegt MIT, maar er is geen licentiebestand; de figuren zijn van Nintendo, HoYoverse en anderen. `actions.xml` komt uit Shimeji (zlib/BSD, met naamsvermelding). Wij gebruiken er niets van: geen code, geen plaatjes, geen instellingen.
- MaCursor is GPL-3.0. Code daaruit zou Curviko ook GPL maken, dus die nemen we niet over.

### Controle van de rechten (22 december 2026)
- Alle 62 ingebouwde sprites op één vel bekeken: geen figuur dat een kopie is van een bekend personage.
- Wii-cursor: niet opgenomen. De hand, het blauwe randje en de cijfers zijn van Nintendo. In plaats daarvan staat er een eigen ronde hand in `Shapes.swift` (`roundHand`), gebouwd uit simpele afgeronde vormen, zonder cijfer en zonder iets uit het Wii-menu.
- App-stijlen (`Look.swift`): kleuren en namen komen uit Widiko, van dezelfde maker.
- Klikgeluiden zijn de systeemgeluiden van macOS; Curviko speelt ze af vanaf de Mac zelf en levert ze niet mee. Emoji tekent het emojilettertype van de Mac; Curviko levert geen emoji-plaatjes mee.
- Wazig glas gebruikt een niet-gedocumenteerde functie van macOS (`CGSSetWindowBackgroundBlurRadius`). Dat mag buiten de App Store; ontbreekt hij, dan krijgt het venster gewoon een kleur.

## Buddy's die op ontdekking gaan
- `Explorer.swift` is alleen rekenwerk: `Ground` zijn de randen waarop iemand kan staan (onderkant van het scherm en de zichtbare bovenranden van vensters), `Explorer` plant steeds één stap.
- `BuddyEngine` geeft die hele stap aan de window server. De app doet dus niets terwijl een buddy loopt. Alleen wie op een venster zit, kijkt eens per seconde of dat venster er nog is.
- Van vensters gebruiken we alleen de plaats. Daar is geen toestemming voor nodig.

## Testen
- `Tests/build.sh <map>` bouwt de app één keer als bibliotheek en daarna alle tests; `Tests/run.sh <map>` draait ze (Curviko stopt dan even).

## Eigen plaatjes bij effecten
- `EffectArt` is een plaatje van de gebruiker voor effect, trail of klik. `ArtFiles` leest het, knipt lege randen weg en verkleint het tot 256 punten. Bestanden staan in Images en gaan mee in de reservekopie.
- De details in `EffectSettings` zijn factoren: 1 is wat de stijl zelf doet. Bestaande thema's zien er daardoor precies hetzelfde uit; dat is per stijl vergeleken met 1.2.4.
- `Wallpaper` leest het bureaublad pas als iemand erop klikt. Bij een bewegend bureaublad noemt macOS alleen zijn standaardplaatje; dan zoekt Curviko de film op in een bestand dat Apple niet beschrijft. Lukt dat niet, dan valt hij terug op het standaardplaatje of een patroon.

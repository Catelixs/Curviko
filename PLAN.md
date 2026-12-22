# Plan voor Curviko

## Al klaar (0.5)
- GIF als cursor, herhalen van animaties
- Andere afbeelding of GIF bij het klikken (Click Animation)
- Andere cursor bij aanwijzen: kies bij stap 1 een eigen Handje (Hover Animation)
- Cursor Creator: pixels tekenen, kleuren, afbeeldingen, klikpunt
- Snel wisselen via de menubalk, automatisch starten, alles herstellen
- Sneltoets om te pauzeren, energie besparen, pauzeren per app en in schermvullende apps
- Effecten verdwijnen vanzelf als de muis stilstaat

## Al klaar (0.6)
- Pixel-art-studio: 16 tot 64 pixels, potlood, gum, vullen, lijn, rechthoek, cirkel, spiegelen, ongedaan maken
- Animatie van losse beeldjes (hooguit 24), met snelheid; foto of GIF omzetten naar pixels
- Exporteren als PNG of GIF, ook beeld A en B samen
- Negen klikeffecten met grootte, duur, dikte, aantal en kleur per muisknop; cursor krimpt of groeit bij klikken; klikgeluid

## Al klaar (0.7)
- Pagina Handig: vind mijn cursor, spotlight, presentatiestand, gamestand, markering, cursor verbergen bij stilstand
- Zeven sneltoetsen die je zelf kunt kiezen, met een korte melding in beeld
- Op de batterij: niets veranderen, energie besparen of effecten uit; effecten alleen op het hoofdscherm

## Al klaar (0.8)
- Snelheid van GIF's en animaties (kwart tot viermaal), steeds opnieuw, één keer, heen en terug of achterstevoren
- Beweging voor elk stilstaand beeld: pulseren, wiebelen, zweven, draaien
- Ander beeld of andere beweging als de muis stilstaat, na 1 tot 30 seconden
- Windows-cursors met animatie (.ani)
- Grens: macOS staat hooguit 24 beeldjes per cursor toe

## Al klaar (0.9)
- Pagina Automatisch: wisselen bij licht en donker, op vaste tijden of willekeurig (bij het starten, elk kwartier, elk uur, elke dag)
- Een eigen thema per app, alleen zolang die app vooraan staat
- Ster voor favoriete thema's; willekeurig wisselen en de sneltoets gebruiken die

## Al klaar (1.0)
- Cursor Buddy: kat, hond, spookje, robot, ruimteschip of een eigen plaatje of GIF; grootte, afstand, snelheid en kleur

## Al klaar (1.1)
- 33 thema's in vier groepen, waaronder Galaxy met bewegende sterren; 29 nieuwe vormen (Kenney, CC0) en vier bewegende patronen
- Een thema volledig aanpassen: onderdelen weghalen, bewaren in je eigen thema, hernoemen en dupliceren
- Vloeiendere trails, en drie nieuwe: komeet, sterren en bubbels
- Voorlezen van gekopieerde of geselecteerde tekst
- Instellingen die nu niets doen zijn grijs, met de reden en een knop die het oplost

## Al klaar (1.2)
- Dertien vloeiende patronen (kleurverloop, vlammen, golven, noorderlicht, sneeuw, code…) met 24 beeldjes; 27 van de 35 thema's bewegen nu
- 24 pixelcursors, waarvan 11 met animatie, en de thema's Retro en Pizza
- 26 pixelbuddy's (13 dieren, 3 insecten, 10 monstertjes), met een eigen kleur of helemaal zelf hertekend
- Eigen buddy's: apart plaatje voor zitten, lopen en slapen; foto, GIF, emoji, tekening of spritesheet; delen als bestand

## Al klaar (1.2.1)
- Bijwerken met één klik: Curviko vraagt GitHub één keer per dag naar de nieuwste versie (uit te zetten), downloadt de dmg, controleert de SHA-256 en handtekening, vervangt zichzelf en start opnieuw.
- UI: "Pauzeren in apps" staat nu bij Automatisch naast "Thema per app"; uitleg bij "Wissel van thema"; duidelijkere schakelaars in Instellingen; nieuwe sectie "Over Curviko".

## Al klaar (1.2.2)
- Zelfherstel: als een andere app vooraan komt, en elke minuut, controleert Curviko of de eigen cursors nog geregistreerd staan. Zijn ze weg of veranderd, dan zet hij ze terug; anders meldt hij ze opnieuw aan, zodat de app vooraan niet de macOS-cursor blijft tonen. Kost ongeveer 5 ms per keer.
- Open: een tester zag de eigen cursor alleen in Curviko en het Dock. Eén keer nagebootst met de bewegende Oceaan-cursor, daarna niet meer.

## Al klaar (1.2.3)
- Veilige start na twee mislukte starts (cursors, effecten en buddy uit, met uitleg).
- Reservekopie van de instellingen bij elke goede start; beschadigd bestand wordt daarmee hersteld.
- Waarschuwing als Curviko vanaf de dmg draait. Bijwerken wacht tot de editor dicht is.
- Knop "Herstel cursor" bij Instellingen → Cursor.

## Klaar voor de volgende versie
- App-stijlen zoals in Widiko: negen thema's voor het venster, licht/donker, accentkleur en sneeuw, sterren, regen of mist (Instellingen → Stijl van de app).
- Rondleiding bij de eerste start, ook te openen bij Instellingen.
- Thema ‘Zachte hand’: een eigen ronde witte wijshand met gloed, plus losse ‘Wijzende hand’ en ‘Zwaaiende hand’. Bewust geen kopie van de Wii-cursor (die is van Nintendo).

## Al klaar (1.3.0)
- Buddy's op ontdekking: tot zes tegelijk. Elke buddy volgt je cursor of loopt zelf rond, klimt op vensters, valt eraf en doet dutjes. Je kunt hem met de muis oppakken.
- Buddy's hebben een eigen pagina.
- Opgefriste UI: tabbladen met icoon, ‘Nu in gebruik’ en filters bij Thema's, een plek om te proberen bij Aanpassen, en stappen die laten zien wat er gekozen is.
- Alles fijn in te stellen: sliders met waarden bij effect, trail en klik, en een knop voor de standaardwaarden.
- Eigen plaatjes of GIF's voor effect, trail en klik, met uitleg, controle en een voorbeeldbestand.
- Je cursor uitproberen op je eigen bureaublad.
- Rechten nagekeken: eigen code, alleen eigen of CC0-tekeningen, geen bekende figuren (zie docs/ONTWIKKELING.md).

## Hierna
- Meer aanpassingen en kleine details

## Helemaal op het laatst: Windows
- Een Windows-versie van Curviko met hetzelfde idee, dezelfde naam en dezelfde thema's. Pas als de Mac-versie een volledige (niet-bèta) versie is.
- Wordt een aparte app (andere taal en onderdelen dan Swift). Op Windows mag een app officieel de cursor vervangen, dus dat deel is makkelijker.
- Bouwen kan vanaf de Mac via GitHub; testen kan alleen op Windows (eigen pc, een vriend, of Windows in Parallels of UTM op de Mac).

## Eerst uitzoeken
- Vergrootglas en kleur naar achtergrond: hiervoor moet de app je scherm mogen opnemen. Dat vraagt toestemming en kost meer energie.
- Focus-profielen: macOS heeft hiervoor waarschijnlijk een onderdeel nodig dat met Xcode gebouwd wordt.
- Meerdere beeldschermen: de effecten zijn ervoor gemaakt, maar nog nooit op een tweede scherm getest.

- Voorlezen van een selectie met alleen de sneltoets: vraagt toestemming voor Toegankelijkheid.

# WordCraft für iPadOS 27

Mit WordCraft bearbeitest du formatierte Texte auf dem iPad. Die App speichert deine Änderungen
automatisch im RTF-Dokument. DOCX-Dateien kannst du als Kopie importieren und nach dem Bearbeiten
wieder als DOCX exportieren.

## WordCraft 9.0 – Apple Pencil und PC-Modus 0.22.0

Öffne eine PDF direkt in WordCraft. Tippe auf **Apple Pencil**, um den Schreibmodus zu starten.
Im PC-Modus erzeugt derselbe Knopf eine PDF-Arbeitskopie des aktuellen Dokuments.
Im iPad-Editor erreichst du ihn über **PDF → Apple Pencil**. Die App verändert die Quelldatei nicht.

- Wähle Bleistift, Kuli, Füller, Radierer oder Textmarker. Der Farbkreis ändert die Schreibfarbe.
- Schreibe mit dem Apple Pencil, verschiebe die Seite mit dem Finger und zoome mit zwei Fingern.
- Erneutes Tippen auf **Apple Pencil** blendet die Werkzeuge aus und sperrt die Zeichenfläche.
  Deine Striche bleiben sichtbar. Ein weiterer Tipp aktiviert denselben Stift wieder.
- Der Radierer entfernt ganze neue Striche. Rückgängig und Wiederholen gelten bis zum Seitenwechsel.
- Wechsle unten mit den Pfeilen oder der Seitenzahl die Seite.
- Sichere über **PDF-Kopie sichern** unter neuem Namen. Die Kopie enthält feste Notizen.
  Interaktive Elemente wie Links und Formulare können auf beschrifteten Seiten verloren gehen.
  Sichere vor dem App-Wechsel. **Fertig** führt zurück. Speichere Textänderungen im PC-Modus separat.
- Verschlüsselte oder für Anmerkungen gesperrte PDFs werden im Stiftmodus nicht unterstützt.
- Unter **Datei → Testliste 9.0** findest du 12 Tests.

Für 9.0 bindet das Buildskript die geprüfte [Webausgabe 0.22.0](https://github.com/storytold/wordcraft/releases/tag/v0.22.0)
statt 0.21.0 ein. Desktop-spezifische Funktionen bleiben plattformabhängig. Der PDF-Arbeitsbereich verwendet
die nativen iPadOS-Frameworks PDFKit und PencilKit. Er benötigt keine weiteren Downloads.

## WordCraft 8.0 – PC-Modus

Öffne eine DOCX-Datei und tippe auf **Im PC-Modus bearbeiten**. Die App übergibt die
unveränderten DOCX-Daten an die lokal eingebundene WebAssembly-Ausgabe von WordCraft 0.21.0.
Bei einer RTF-Datei öffnet **Datei → PC-Modus** eine separate konvertierte DOCX-Kopie.
Über **Datei → PC-Datei öffnen…** kannst du auch DOC, ODT, RTF, TXT, HTML, Markdown und LaTeX direkt an den PC-Modus übergeben. Wähle eine Originaldatei ohne WordCraft-spezifische RTF-Anhänge.
Sichere Änderungen über **Kopie sichern** unter neuem Namen. Für eine Druckfassung wähle
**PDF**. Die Vorschau und der bisherige RTF-Editor bleiben verfügbar.

Die Arbeitskopie im PC-Modus ist bis zum Speichern flüchtig. Sichere regelmäßig und vor
dem App-Wechsel. Der PC-Modus verwendet die deutsche Sprachwahl der offiziellen Webausgabe.
Einzelne Texte können englisch sein. Zugriffe auf externe Programme, Onlinedienste und
lokale PC-Dateipfade sind eingeschränkt. Prüfe die Formatierung vor der Weitergabe.
Die Liste unter **Datei → Testliste 8.0** enthält 13 Aufgaben.

### Herkunft und Build

Der zusätzliche Editor verwendet die [offizielle Ausgabe 0.21.0](https://github.com/storytold/wordcraft/releases/tag/v0.21.0)
des ArtCraft-Teams. Das Xcode-Buildskript `bundle-desktop.py` prüft die SHA-256-Prüfsumme
und übernimmt die Distribution einschließlich Lizenz-, Herkunfts- und Schriftinformationen
in den App-Ordner `Desktop`. Beim ersten Build ist Netzwerkzugang erforderlich.
Die Startseite wird auf Deutsch und den dokumentierten Seitenmodus umgestellt.
Das eingebettete WebKit-Fenster stellt die Oberfläche und den Rust-Dokumentkern derselben
Veröffentlichung gemeinsam bereit. Dies ist eine Abweichung von der Empfehlung für reine
Rust-Oberflächen, um den vorhandenen Editor ohne Neuentwicklung auf iPadOS zu nutzen.
Eine private URL lädt ausschließlich gebündelte Ressourcen und die gewählte Dateikopie.
Der Adapter leitet Speicherereignisse an den iPad-Dateidialog weiter.

## WordCraft 7.0 – DOCX direkt öffnen

Tippe in der Dokumentübersicht auf eine DOCX-Datei. Auch über **Dateien → Öffnen mit → WordCraft**
kannst du sie ansehen. Die Vorschau verwendet die iPad-Systemvorschau und ist schreibgeschützt.
Sie arbeitet mit einer temporären Kopie der unveränderten DOCX-Daten. Die Darstellung hängt von
iPadOS ab. Passwortgeschützte Dateien kannst du nicht in Arbeitskopien umwandeln.

1. Wähle **Bearbeitbare Kopie erstellen → RTF-Kopie sichern…** und einen Speicherort.
2. Schließe die Vorschau und öffne die gesicherte RTF-Kopie in WordCraft.
3. Vergleiche Bilder, Tabellen und Seitenumbrüche. Komplexe Objekte wie Diagramme oder
   Textfelder können in der Arbeitskopie fehlen. Bewahre das Original auf.
4. Zum Weitergeben wähle **DOCX → DOCX-Kopie exportieren…** und einen neuen Namen.

Über das Listensymbol in der Vorschau oder **Datei → Testliste 7.0** im Editor kannst du
zehn Prüfungen abhaken. Der bisherige Import in ein leeres RTF-Dokument bleibt verfügbar.

## WordCraft 6.0 – Farben auf dem iPad

Sichere deine Dateien, lasse die bisherige App installiert und starte AltServer auf
dem Windows-Laptop. Wähle auf dem iPad in AltStore Classic unter **My Apps → +**
die Datei **WordCraft.ipa** mit dem bisherigen Apple Account. Öffne eine Testdatei
und wähle **Datei → Testliste 6.0**. Die älteren Listen bleiben separat gespeichert.

- **Start → Schriftfarbe** und **Textmarker** zeigen je 64 Farben in acht Reihen.
  Tippe auf die gewünschte Farbe. Farngrün liegt in Reihe 6, Spalte 5.
  Mit „Automatisch“ erhältst du wieder schwarze Schrift. Vorhandene Dokumente
  behalten auch Farben, die im neuen Raster fehlen.
- **Einfügen → Tabelle** oder **Tabelle bearbeiten → Tabellenvorlagen** bietet
  acht Vorlagen. Für eine einfarbige Tabelle wähle „Tabellenfläche“ und deaktiviere
  bei Bedarf die Hervorhebung der ersten Zeile. Stelle danach Wechselzeilen,
  Kopfzeile und Rahmenfarbe nach Wunsch ein.
- Wähle **… → Zellfarbe**, eine Zeilennummer oder einen Spaltenbuchstaben.
  „Automatisch“ setzt die markierte Fläche auf die Vorlage zurück.
  Individuelle Farben gehen der Vorlage vor. Die direkte Wahl der Kopfzeilenfarbe
  färbt die gesamte erste Zeile neu. Mit „Übernehmen“ speicherst du die Änderungen.
- **RTF** erhält die Vorlage und individuelle Farben getrennt. **DOCX** speichert
  die Farben als einzelne Zellfüllungen. Setze diese nach dem Import bei Bedarf
  zurück, bevor du eine andere Vorlage anwendest.
- Der Seitenring füllt sich nun farngrün. Der Weg bis zur neuen Seite bleibt
  bei 256,5 Punkten. Vor 100 % kannst du die Geste abbrechen.

## WordCraft 5.0 auf dem iPad

Sichere deine Dateien, lasse die bisherige App installiert und starte AltServer auf dem
Windows-Laptop. Entpacke die ZIP auf dem iPad. Öffne in AltStore Classic **My Apps → +**
und wähle **WordCraft.ipa** mit dem bisherigen Apple Account. Unter **Datei → Testliste 5.0**
findest du 20 Prüfungen. Die früheren Listen und Ergebnisse bleiben erhalten.

- Unter **Seite X von Y → Seiten verwalten** öffnet eine kurze Bewegung nach links
  die Aktionen. Mit der Maus die Taste beim Ziehen gedrückt halten. Nach rechts schließen.
  Löschen erfordert eine Bestätigung. Der Seitenring braucht jetzt 256,5 statt 171 Punkte.
  Der Zoom bleibt unten und über die Gesten erreichbar. Der Schieberegler in „Ansicht“ entfällt.
- Rechtsklick auf ein Bild öffnet **Bild kopieren**, **Bild ersetzen** und **Bild löschen**.
  „Rückgängig“ stellt das Bild wieder her. Zwei frei platzierte Bilder derselben Seite kannst
  du über **Bild ausrichten → Bilder gruppieren** zusammen bewegen.
- **Start → Listen** öffnet die Bibliotheken. Wähle Aufzählungszeichen, Zahlenformate
  oder mehrere Ebenen. Die Marker sind bearbeitbarer Text. Die Eingabetaste am Zeilenende
  setzt eine Liste fort. Eine zweite Eingabe auf einem leeren Listenpunkt beendet die Liste.
  Bei Änderungen bestehender Reihenfolgen die Absätze erneut nummerieren.
- **Start → Formatvorlagen** bietet neun Überschriftenebenen und eigene Vorlagen.
  Wähle **Einfügen → Inhaltsverzeichnis** an der gewünschten Stelle. Nach Änderungen
  erneut anwählen, um das erzeugte Verzeichnis samt Seitenzahlen zu ersetzen.
- **Start → Rahmen und Schattierung** formatiert Absätze oder zeichnet ein Tabellenraster.
  Im Tabelleneditor stehen zusätzlich Innenlinien, Diagonalen und Gitternetzlinien zur Verfügung.
- **Layout → Einzug und Abstand** enthält Einzüge in cm, Abstände in pt und Silbentrennung.
  Über **Layout** erreichst du außerdem Seitenumbruch, Textumbruch, Zeilennummern unter
  „Seite einrichten“ und Spalten. Spalten sind ein bearbeitbarer rahmenloser Tabellenblock
  für kurzen unformatierten Text. Sie fließen nicht automatisch ineinander.
- **Einfügen → Fuß- und Endnoten** setzt kurze Fußnoten in den Fußbereich und hängt
  Endnoten als Text an. Nummern bleiben bei Umstellungen fest. DOCX sammelt Fußnoten am Ende.
  **Einfügen → Kopf- und Fußzeile** legt ein eigenes Deckblatt und den Nummerierungsbeginn fest.
- **Ansicht → Fokusmodus** blendet die Leisten aus. Das Symbol oben rechts beendet den Modus.
  **Darstellung** wechselt zwischen hell, dunkel und System. Das Papier bleibt weiß.
- **Datei → Wiederherstellung** speichert auf Wunsch bis zu drei verschiedene lokale
  Fassungen pro Dateipfad. Automatische Sicherungen sind optional. Sie bleiben auf dem iPad.

Speichere deine Arbeitsdatei in WordCraft als RTF. Für ein festes Druckbild verwende PDF.
DOCX überträgt Listen als Text. Eigene Vorlagen, Absatzrahmen, Deckblatt, Bildgruppen,
Diagonalen und die Platzierung frei beweglicher Bilder können in anderen Programmen abweichen.

## WordCraft 4.0 auf dem iPad

Sichere deine Dateien, lasse die bisherige App installiert und starte AltServer auf dem
Windows-Laptop. Öffne in AltStore Classic **My Apps → +**. Wähle **WordCraft.ipa**
und nutze denselben Apple Account. Öffne **Datei → Testliste 4.0** für die 20 Prüfungen.

- **Seite X von Y → Seiten verwalten** unten links oder **Ansicht → Navigation → Seiten**.
  Wische in der Liste nach links oder ziehe eine Zeile mit gedrückter Maustaste nach links.
  Bestätige **Seite löschen**. Über Rechtsklick oder **…** kannst du außerdem eine Seite
  duplizieren, ein leeres Blatt dahinter einfügen oder sie verschieben. **Bearbeiten** zeigt
  die Griffe zum Umsortieren. Mit **Fertig** und **Rückgängig** stellst du den Inhalt wieder her.
  Die letzte verbleibende Seite wird geleert. Bei fließendem Text können Zeilen neu umbrechen.
  Beim Verschieben werden die betroffenen Seitengrenzen als feste Umbrüche gespeichert.
- **Start → A mit Farbbalken** bzw. **Textmarker**. Modern und Klassisch mit je 60 Feldern,
  Standardfarben, zuletzt verwendete Farben und freie Auswahl mit sechsstelligen Hex-Codes.
  Bei einer freien Farbe mit **Übernehmen** bestätigen. Die Schriftarten sind unverändert.
- **Ansicht → Lineale**. Ziehe eine blaue Markierung, um den gemeinsamen Seitenrand
  in Schritten von 5 mm zwischen 10 und 30 mm zu ändern.
- Am Seitenende sind jetzt 171 statt 114 Anzeigepunkte nötig. Das sind 50 % mehr Weg.
  Zoome auf dem Bildschirm oder mit einer von iPadOS gelieferten Zwei-Finger-Zoomgeste.
  Die Magic Mouse liefert üblicherweise nur Scrollbewegungen. Verwende dann **⌘ + Scrollen**
  oder **− / +**. Der alte Ein-Finger-Mauszoom-Schalter entfällt.
- **Tabelle bearbeiten**. Ziehe die blauen Griffe, verschiebe Zeilen und Spalten über
  die Kopfmenüs. Unter **…** lassen sich zwei benachbarte Zellen horizontal verbinden.
  Beim Teilen bleibt der gemeinsame Text links. Das Verschieben einer einzelnen Spalte kann
  eine Verbindung lösen. Die Zellfarbe und der Rahmen erscheinen im Dokument.
- **Bild bearbeiten**. Drehe das Bild und schneide gegenüberliegende Seiten gleichmäßig zu.
  Im Seitenlayout kannst du das Bild vor, hinter oder neben Text auf seiner Seite platzieren.
  Ziehe einen markierten Eckpunkt seitlich für die Größe. Über **Einfügen → Objekt bearbeiten**
  erreichst du auch Bilder hinter Text. DOCX setzt frei platzierte Bilder als Absatz ein.
  Verwende RTF zum Weiterarbeiten und PDF für ein festes Druckbild.
- **Datei → Wiederherstellung**. Manuell sichern oder automatische lokale Sicherung
  einschalten. Acht Sekunden nach der letzten Textänderung ersetzt eine nicht leere Datei
  die vorherige Sicherung unter demselben Pfad. Das funktioniert in einer geöffneten Datei
  und ersetzt keine externe Datensicherung. Durch Löschen der App gehen diese Kopien verloren.
  Das Wiederherstellen ersetzt den aktuellen Inhalt und kann rückgängig gemacht werden.

## WordCraft 3.0 auf dem iPad

Sichere deine Dateien, lasse die bisherige App installiert und starte AltServer auf dem
Windows-Laptop. In AltStore Classic öffnest du **My Apps → +** und wählst die neue
**WordCraft.ipa** mit dem bisherigen Apple Account. Unter **Datei → Testliste 3.0** findest
du zwölf Schritte. Die alten Listen bleiben unter **Datei → Frühere Testlisten** verfügbar.

- **Ansicht → Mauszoom** schaltet die Touchfläche einer Magic Mouse zwischen Scrollen
  und Zoomen um. Bewege den Zeiger über das Blatt und streiche auf der Maus auf und ab.
  Unten neben dem Minus kannst du den Modus am Maussymbol ebenfalls umschalten.
  Für vorübergehenden Mauszoom halte beim Scrollen **⌘** gedrückt. Welche Ereignisse
  iPadOS liefert, hängt von der angeschlossenen Maus und den Systemeinstellungen ab.
  Der Regler unter **Ansicht** und **− / +** unten funktionieren auch per Mausklick.
- **Fingerzoom** bleibt unabhängig vom Mausmodus verfügbar. Ziehe zwei Finger auseinander
  oder zusammen. Der Bereich reicht von 20 bis 500 Prozent. Tippe auf die Prozentzahl,
  um wieder **Standardansicht (100 %)** zu wählen.
- **Neue Seite** funktioniert in **Ansicht → Seitenlayout**. Scrolle mit ausgeschaltetem
  Mauszoom bis zum Ende und ziehe das Blatt mit einem Finger weiter nach oben oder scrolle
  auf der Maus weiter. Der Ring füllt sich während der Bewegung. Lässt du vor 100 % los,
  bleibt die Datei unverändert. Bei 100 % kommt genau ein Blatt hinzu.
  Alternativ wähle **Einfügen → Neue Seite** oder **⌘⇧Eingabe**.
  Die Seite übernimmt das aktuelle Format, standardmäßig A4. **Rückgängig** entfernt
  den zuletzt eingefügten Umbruch. Der automatische Umbruch beim Schreiben bleibt erhalten.
- **Seite X von Y** steht im Seitenlayout unten links. Für den Ausdruck schalte unter
  **Layout → Seite einrichten** zuerst **Seitenzahlen**, dann **Gesamtseitenzahl anzeigen** ein.
  Speichere Arbeitsdateien mit manuellen Umbrüchen in WordCraft ab 3.0. Zum Weitergeben
  verwende PDF oder DOCX. Die Seitenaufteilung kann in anderen Textprogrammen abweichen.

## Planung für Apple Pencil

Die Unterstützung für handschriftliche Notizen und Zeichnen mit dem Apple Pencil ist
erst **nach der Veröffentlichung von Version 8.0** vorgesehen. Bis einschließlich 8.0
steht die Bearbeitung über Touch, Maus und Tastatur im Vordergrund.

## Direkt von 1.2 oder 1.6 auf 2.0 aktualisieren

Ein einziges Update reicht. Sichere wichtige Dateien, lasse WordCraft installiert und wähle
in AltStore Classic unter **My Apps → +** die neue **WordCraft.ipa** aus. Lass dabei
AltServer auf deinem Windows-Laptop laufen und nutze denselben Apple Account.

Öffne in WordCraft ein leeres Dokument und wähle **Datei → Testliste 2.0**. Die 16 Schritte
decken die Neuerungen aus 1.6 und 2.0 gemeinsam ab. Unter **Datei → Frühere Testlisten**
bleiben deine Ergebnisse aus 1.2 und 1.6 getrennt abrufbar. Am Ende kannst du mit
**Bericht kopieren** deine Rückmeldung als Text einfügen. Es wird nichts automatisch versendet.

- **Datei → Vorlagen** zeigt Brief, Besprechungsprotokoll, Bericht und Wochenplan.
  Wähle eine Vorlage in einem leeren Dokument, fülle die Felder in eckigen Klammern aus
  und bearbeite Tabellen wie gewohnt. Zum Entfernen der ganzen Vorlage direkt nach dem
  Einfügen wählst du **Rückgängig**.
- **Ansicht → Navigation** oder **⌘⌥G** öffnet die Gliederung und im Drucklayout zusätzlich
  die Seitenliste. Suche eine Überschrift, den Anfang einer Seite oder eine Seitenzahl.
  Tippe zum Springen auf die entsprechende Zeile. Die Gliederung erkennt Absätze, die mit
  fetter Schrift ab 18 Punkt beginnen. Nutze unter **Start** die Vorlagen Titel, Überschrift 1
  und Überschrift 2. Auch manuell fett gesetzte Absätze können erscheinen.
- **Ansicht → Ganze Seite** und **Seitenbreite** passen den Zoom einmalig an den sichtbaren
  Platz an. Für die ganze Seite blende die Bildschirmtastatur aus. Der Zoom reicht jetzt
  von 20 bis 300 Prozent. Er verändert die Druckausgabe nicht.
- Unter **Layout → Seite einrichten** oder in der Druckvorschau kannst du zusätzlich zu
  den Seitenzahlen die **Gesamtseitenzahl anzeigen**. WordCraft und PDF zeigen etwa
  „Seite 2 von 5“. DOCX verwendet die Felder PAGE und NUMPAGES im Format „2 / 5“.
  Beim Öffnen in anderen Programmen müssen diese Felder eventuell aktualisiert werden.

## Direkt von 1.2 auf 1.6 aktualisieren

Schließe deine Dokumente, sichere wichtige Dateien und lasse die vorhandene App installiert.
Öffne AltServer auf dem Windows-Laptop. Wähle auf dem verbundenen iPad in AltStore Classic
unter **My Apps → +** die neue **WordCraft.ipa** mit demselben Apple Account aus.
Deine bisherige Testliste bleibt unter **Datei → Testliste 1.2** erreichbar. Für das Update
gibt es unter **Datei → Testliste 1.6** eine eigene Liste mit 16 Schritten. Kopiere am Schluss
den Bericht. Die App verschickt ihn nicht selbst.

- **Start → Listen** bietet Aufzählungen und Nummerierungen. Markiere dafür mehrere Absätze
  oder beginne in einer leeren Zeile. Mit der Eingabetaste am Zeilenende schreibst du die
  Liste weiter. Drücke sie in einem leeren Listenpunkt erneut, um die Liste zu beenden.
  Die Tastenkürzel im Startmenü sind **⌘⇧8** und **⌘⇧7**. Listenzeichen sind bearbeitbarer
  Text. DOCX erhält die sichtbaren Zeichen. Um nach Einfügungen durchgehend neu zu nummerieren,
  markiere die ganze Liste und wähle erneut **Nummerierung**.
- **Start → Textwerkzeuge (Aa)** ändert die Groß- und Kleinschreibung deiner Auswahl,
  vergrößert oder verkleinert die Schrift schrittweise und entfernt Zeichenformatierungen.
  Kommentare und Absatzausrichtung bleiben erhalten. Aus ß wird in Großbuchstaben SS.
  Mit **Rückgängig** bekommst du die ursprüngliche Schreibweise zurück.
- **Tabelle bearbeiten** öffnet die Tabelle nach dem Auswählen. Die Zeilennummern und
  Spaltenbuchstaben bieten Einfügen und Löschen direkt an dieser Stelle. Die Buchstaben
  bieten zusätzlich eine Sortierung. Sie verschiebt ganze Zeilen, belässt eine hervorgehobene
  Kopfzeile oben und leere Werte unten. Die Tabelle hat höchstens zehn Zeilen und sechs Spalten.
  Die letzte Menüaktion kannst du vor der nächsten Eingabe mit **Tabellenänderung rückgängig**
  aufheben. **Abbrechen** verwirft alle Änderungen im Dialog. Nach **Übernehmen** macht
  **Rückgängig** die gesamte Bearbeitung rückgängig.

## Korrekturen in Version 0.8.1

- Beim Schreiben zählt der freie Platz unter dem Text zur Blattfläche. Die App hält die
  sichtbare Schreibposition, bis die Schreibmarke an den Rand kommt.
- Spreize zwei Finger zum Vergrößern oder ziehe sie zusammen zum Verkleinern.
  In der Statusleiste unten kannst du mit **−** und **+** von 50 bis 300 Prozent zoomen.
  Tippe auf die Prozentzahl und wähle **Standardansicht (100 %)** zum Zurücksetzen.
  Die Prozentwerte beziehen sich auf die Ausgangsansicht im aktuellen Fenster.
  Für die Tastatur gibt es **⌘+**, **⌘−** und **⌘0**. Der Zoom ändert die PDF-Ausgabe nicht.
- Klicke oder tippe einmal auf eine Tabelle oder ein Bild. Am blauen Rahmen erkennst du
  die Auswahl. Ein zweiter Klick oder **Tabelle bearbeiten** bzw. **Bild bearbeiten** im
  Menüband öffnet den Dialog. Per Rechtsklick oder langem Drücken erreichst du das Objektmenü.
- Ziehe das Objekt im Dokument nach oben oder unten. Die blaue Linie markiert den
  neuen Absatzplatz. Im Menüband kannst du auch **Nach oben** oder **Nach unten** wählen.
  **Fertig** verlässt die Auswahl. Mit **Rückgängig** lässt sich ein Verschieben zurücknehmen.
  Bilder und Tabellen bleiben zwischen den Absätzen im Textfluss.
- Prüfe bei eingeblendeter Tastatur eine kurze erste Zeile, schreibe über die Blattgrenze
  hinweg und tippe nach dem Zurückscrollen wieder im ersten Absatz. Probiere das auch bei
  150 Prozent. Öffne eine vorhandene Tabelle, ändere eine Zelle und kontrolliere das Ergebnis
  nach dem Schließen und erneuten Öffnen.

## Direkt von 0.3, 0.4 oder 0.8 auf 0.8.1 aktualisieren

Sichere deine Dokumente. Lass die alte App installiert. Starte AltServer am Laptop und
verbinde das entsperrte iPad. Verwende denselben Apple Account und wähle in AltStore
unter **My Apps → +** die neue **WordCraft.ipa** aus. Du brauchst keine Zwischenversionen.

## Mit Windows und einem iPad starten

Für die vollständige App mit DOCX brauchst du ein iPad mit iPadOS 27, deinen Windows-Laptop,
ein USB-Kabel und einen Apple Account. GitHub Actions übernimmt den Build auf einem Cloud-Mac.

1. Öffne [GitHub Actions](https://github.com/WhoisGengar/wordcraft-ipados/actions) und melde dich
   bei GitHub an. Wähle den letzten erfolgreichen Lauf von **WordCraft für iPad** auf dem Branch
   `ipad/wordcraft-27`. Unter **Artifacts** findest du **WordCraft-iPad-unsigned**.
2. Lade das ZIP herunter und entpacke es. Übertrage die enthaltene Datei `WordCraft.ipa` auf das
   iPad, zum Beispiel über iCloud Drive. Lass die IPA selbst verpackt.
3. Richte auf Windows **AltServer** und auf dem iPad **AltStore Classic** nach der
   [Windows-Anleitung des Anbieters](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)
   ein. Verbinde das entsperrte iPad per USB, bestätige die Verbindung und wähle in AltServer
   **Install AltStore** und dein iPad aus. Folge den Hinweisen auf dem iPad zum Entwicklerprofil
   und zum Entwicklermodus.
4. Lass AltServer auf dem Laptop laufen. Öffne auf dem iPad **AltStore Classic → My Apps → +**
   und wähle `WordCraft.ipa` aus der App „Dateien“ aus. AltStore signiert die App mit deinem
   Apple Account und installiert sie. Danach öffnest du **WordCraft** auf dem Home-Bildschirm.

Mit einem kostenlosen Apple Account gilt die Signatur sieben Tage. Öffne vor Ablauf der Frist
**My Apps → Refresh All**, während das iPad AltServer auf deinem Laptop erreichen kann.
Die [AltStore-Anleitung zur Verlängerung](https://faq.altstore.io/altstore-classic/your-altstore)
beschreibt auch die Aktualisierung im Hintergrund.

Die Datei `WordCraft-iPadOS-27.zip` enthält den Quellcode. Für die Installation mit AltStore
brauchst du die `.ipa` aus dem erfolgreichen Build.

## Optional auf einem Mac selbst kompilieren

Du brauchst einen Mac mit Apple-Chip, Xcode mit dem SDK für iPadOS 27 und Rust ab Version 1.95.
Installiere Rust mit [rustup](https://rustup.rs/). Für den ersten Build braucht der Mac eine
Internetverbindung, damit Cargo die im Projekt festgelegten Abhängigkeiten herunterladen kann.

1. Entpacke die ZIP-Datei. Öffne im Terminal den Projektordner, in dem die Datei `Cargo.lock` liegt.
2. Führe die beiden Befehle aus. Der erste installiert die Rust-Zielplattformen für iPad und Simulator.
   Der zweite öffnet das Projekt in Xcode.

   ```sh
   rustup target add aarch64-apple-ios aarch64-apple-ios-sim
   open apps/wordcraft-ipad/WordCraft.xcodeproj
   ```

3. Wähle in Xcode das Schema **WordCraft** und als Ausführungsziel einen iPad-Simulator mit iPadOS 27.
4. Drücke **⌘R**. Xcode erstellt die Rust-Bibliothek und die Swift-Anbindung und startet anschließend die App.

Für einen Test auf deinem eigenen iPad verbindest du es mit dem Mac und wählst es in Xcode als
Ausführungsziel. Wähle im App-Ziel **WordCraft** unter **Signing & Capabilities** dein Entwicklungsteam
aus. Trage unter **Bundle Identifier** eine für dein Team verfügbare App-Kennung ein. Drücke dann **⌘R**.

## Auf Papierseiten schreiben

Version 0.8 öffnet den Editor im Seitenlayout mit A4 im Hochformat und 20 mm Rand. Wenn du das
Seitenende erreichst, läuft der Text automatisch auf dem nächsten Blatt weiter. Markiere und
lösche über die Blattgrenze hinweg wie in einem einzigen Text. Die grauen Abstände zwischen den
Blättern sind keine Leerzeilen. Tippe unten auf die Seitenangabe, um zu blättern.

Unter **Layout → Seite einrichten** wählst du Papierformat, Ausrichtung, Ränder und Seitenzahlen.
Die Druckvorschau verwendet dieselben Einstellungen. WordCraft speichert sie zusammen mit dem Text in der RTF-Datei.

In einem schmalen Fenster kannst du mit **Ansicht → Entwurf** die ganze Breite zum Schreiben
nutzen. Mit **Ansicht → Seitenlayout** siehst du die Blätter wieder.

## Das Menüband in Version 0.8 verwenden

Tippe mit dem Finger oder klicke mit der Maus oder dem Trackpad auf einen Reiter. Du kannst
während der Arbeit zwischen den Eingabegeräten wechseln. In einem schmalen Fenster wischst du
die Reiter oder die Befehle seitlich. Mit dem Pfeil rechts blendest du das Menüband ein und aus.

| Reiter | Was du dort machen kannst |
|---|---|
| Start | Schriftart, Größe, Fett, Kursiv, Unterstreichen, Durchstreichen, Farbe und Ausrichtung wählen |
| Einfügen | Tabellen, Bilder, Kopf- und Fußzeilen, Datum, Uhrzeit und Sonderzeichen einsetzen |
| Layout | Druckvorschau öffnen, Absätze ausrichten, Einzüge und Abstände ändern |
| Überprüfen | Suchen, Ersetzen und Wörter zählen |
| Ansicht | Zwischen Seitenlayout und fortlaufendem Entwurf wechseln, Druckvorschau öffnen |

Markiere zuerst die Wörter, deren Schrift du ändern möchtest. Ohne Auswahl wirkt die Änderung
auf den Text, den du als Nächstes eingibst. Absatzbefehle wirken auf den ganzen aktuellen Absatz
oder auf alle markierten Absätze. Die beiden gebogenen Pfeile oben machen Änderungen rückgängig
oder wiederholen sie.

Unten links steht die Wortzahl. Tippe darauf, um die Zeichen mit und ohne Leerzeichen zu zählen.
Wenn du Text markiert hast, siehst du die Werte auch für die Auswahl. WordCraft verwendet dazu
die Zählfunktionen der PC-Version.

## Tabellen, Bilder und Seitenbeschriftungen in Version 0.8

- **Einfügen → Tabelle** öffnet ein Raster mit bis zu zehn Zeilen und sechs Spalten.
  Trage kurze Texte ein und wähle **Übernehmen**. Jede Tabelle bleibt als Ganzes auf einem Blatt.
  Verkleinerst du das Raster, entfallen am Ende die überzähligen Zeilen oder Spalten.
- **Einfügen → Bild** öffnet die Auswahl für Fotos oder Dateien. Lege Breite und Beschreibung fest.
  Bilder werden für das iPad verkleinert und als JPEG gespeichert. Bewahre die Originale auf.
- **Einfügen → Objekt bearbeiten** listet alle Tabellen und Bilder in der Reihenfolge im Dokument.
  Wähle einen Eintrag, ändere ihn oder entferne ihn. Rückgängig funktioniert auch für diese Aktionen.
- **Einfügen → Kopf- und Fußzeile** wiederholt kurze Texte auf allen Seiten. Bei eingeschalteten
  Seitenzahlen steht die Nummer neben der Fußzeile. Prüfe lange Zeilen in der PDF-Vorschau.
- **Start → Vorlagen** formatiert den Absatz als Titel, Überschrift oder Fließtext.
  Der Textmarker unter **Start** hebt ausgewählte Wörter hervor.

WordCraft legt die Objekte und Seiteneinstellungen in einer eigenen RTF-Erweiterung ab.
Öffne diese Arbeitsdatei in WordCraft für iPad ab 0.8. Andere RTF-Programme können Platzhalter
zeigen und beim Speichern Objekte entfernen. Teile eine PDF für die Druckansicht oder eine
DOCX-Kopie zur Weiterbearbeitung. DOCX enthält echte Tabellenzellen und Bilder. Die Farben
der Tabellen können sich ändern. Der Import unterstützt einfache rechteckige Tabellen und
einzelne PNG- oder JPEG-Bilder in eigenen Absätzen. Verbundene Zellen, mehrere Abschnitte,
komplexe Bilder und individuelle Seitenränder können sich ändern oder verloren gehen.
Im iPad-Editor bearbeitest du die Zellen im Dialog. Die Wortzählung und Textsuche im Haupttext
umfassen keine Zelltexte. Tabellen werden in der PDF als Bild ausgegeben.

## Ein Dokument bearbeiten

Erstelle in der Dokumentübersicht ein leeres RTF-Dokument oder öffne eine vorhandene RTF-Datei.
Markiere Text und wähle in der Werkzeugleiste **Fett**, **Kursiv** oder **Unterstreichen**.
Mit **Suchen** findest du Textstellen im Dokument.

| Aktion | Tastenkürzel |
|---|---|
| Fett | ⌘B |
| Kursiv | ⌘I |
| Unterstreichen | ⌘U |
| Suchen | ⌘F |
| Menüband ein- oder ausblenden | ⌥⌘R |
| Wörter zählen | ⌥⌘W |
| Seitenlayout oder Entwurf | ⌥⌘D |
| Rückgängig | ⌘Z |
| Wiederholen | ⇧⌘Z |
| DOCX-Kopie exportieren | ⇧⌘E |
| Druckvorschau öffnen | ⌘P |
| PDF in der Vorschau sichern | ⌘S |

## Seiten prüfen, als PDF sichern und drucken

1. Öffne dein Dokument. Wähle oben **PDF** oder **Layout → Druckvorschau**.
2. Wähle A4, A5 oder US Letter, Hoch- oder Querformat und die Seitenränder in Millimetern.
   Du kannst die Seitenzahlen am unteren Rand abschalten. Wische in schmalen Fenstern
   seitlich über die Einstellungen, um alle Befehle zu sehen.
3. Blättere durch die Vorschau. Ziehe zwei Finger auseinander, um die Seite zu vergrößern.
   Unten links steht die Gesamtzahl der Seiten.
4. Wähle **PDF sichern** und einen Ordner in der App „Dateien“. Mit dem Druckersymbol öffnest
   du den Druckdialog von iPadOS. Zum Drucken benötigst du einen erreichbaren AirPrint-Drucker.
5. Über **Fertig** kommst du zurück zum Text. Die gewählten Einstellungen siehst du auch im
   Seitenlayout. Sie gelten auch für die nächste DOCX-Kopie.

WordCraft verwendet die Schriften und den Textsatz des iPads. Prüfe deshalb Seitenumbrüche
vor der Ausgabe. Bei fremden Anhängen oder über 1.000 Seiten stoppt die PDF-Erstellung.
Teile lange Dokumente auf oder entferne eingebettete Objekte in einer Kopie.

## Eine DOCX-Datei bearbeiten

1. Erstelle ein **leeres RTF-Dokument**. Sobald es Text enthält, ist der Import deaktiviert.
2. Wähle **DOCX → DOCX importieren…** und anschließend **DOCX-Datei auswählen…**.
3. Wähle die Datei in der App „Dateien“ aus. WordCraft lädt eine bearbeitbare Kopie in das RTF-Dokument.
4. Bearbeite den Text und wähle **DOCX → DOCX-Kopie exportieren…**.
5. Prüfe den vorgeschlagenen Namen mit dem Zusatz `-Kopie`, wähle den Speicherort und sichere die Datei.

**Bewahre die ursprüngliche DOCX-Datei auf.** Beim Konvertieren können sich Seitenumbrüche und
aufwendige Formatierungen ändern. Bilder, eingebettete Objekte, Kommentare und nachverfolgte
Änderungen können verloren gehen. Die iPad-Version verwendet für die Textdarstellung das Layout
von iPadOS. Die Druckvorschau zeigt die PDF-Ausgabe des aktuellen Textes.

## Die Einrichtung prüfen

Schreibe zwei Absätze, formatiere ein Wort fett und öffne das Dokument nach dem Schließen erneut.
Prüfe, ob Text und Formatierung erhalten geblieben sind. Probiere die Bildschirmtastatur, die Suche,
das Drehen des iPads und ein schmales Fenster aus. Öffne eine exportierte DOCX-Kopie in WordCraft
auf dem Computer und vergleiche sie mit dem Original.

Die Umwandlung zwischen DOCX und RTF kannst du auch ohne Xcode testen. Führe dazu im Projektordner
`cargo test --locked -p wordcraft-ipad` aus. Die Tests verwenden den DOCX-Leser und -Schreiber der
Desktop-Version.

## Automatischer Test auf dem Cloud-Mac

Im GitHub-Lauf prüft der Auftrag **simulator** die App auf einem simulierten iPad mit iPadOS 27.
Der Test öffnet einen formatierten Beispieltext nach dem Export als DOCX erneut im Editor.
Er prüft Absätze, Umlaute, Schriftgrößen, Fettdruck, die deutsche VoiceOver-Beschriftung und die
Fehlermeldung bei einer beschädigten DOCX-Datei. Weitere Tests prüfen das Zählen von mehrsprachigem
Text sowie Schriftgrößen, Absatzgrenzen und Rückgängig/Wiederholen bei gemischten Formatierungen.
Die PDF-Tests prüfen die Lesereihenfolge über mehrere Seiten, Hoch- und Querformat, leere Seiten,
Seitenzahlen und die Anzeige des Dokuments. Der Editor-Test vergleicht den Seitenanfang mit dem
PDF, prüft die Seitenränder und löscht über mehrere Blätter hinweg. Unter **Artifacts → WordCraft-iPad-Test**
findest du Bildschirmfotos, eine Beispiel-PDF und die Testergebnisse. Die Dateiauswahl, die Installation
und das automatische Speichern auf deinem iPad prüfst du mit den Schritten oben.

## WordCraft 1.2 testen

Sichere deine Dateien, lasse 0.8.1 installiert und wähle in AltStore mit demselben Apple
Account die neue IPA. Öffne in WordCraft ein Dokument und dann **Datei → Testliste 1.2**.
Der Teststand und deine Notizen bleiben auf dem iPad gespeichert. Tippe auf das Häkchen
oder Kreuz eines Schritts und erneut darauf, um die Markierung aufzuheben. Mit
**Bericht kopieren** kannst du deine Rückmeldung als Text einfügen. Die App sendet nichts.

- **Überprüfen → Rechtschreibung** prüft den Haupttext mit dem deutschen Wörterbuch von
  iPadOS. Bei Bedarf füge die deutsche Tastatur hinzu. Du kannst einen Vorschlag wählen,
  selbst korrigieren oder den Treffer einmal überspringen.
- **Überprüfen → Neuer Kommentar** kommentiert eine markierte Textstelle innerhalb eines
  Absatzes. Lasse Bilder, Tabellen und schon kommentierte Wörter aus. Offene Stellen sind
  hellblau. Unter **Kommentare** kannst du zum Zitat springen, bearbeiten, erledigen, wieder
  öffnen oder löschen. Einfachen Kommentaren im Haupttext folgt die App beim DOCX-Austausch.
  Überlappungen, Antworten, Kommentare über Absatzgrenzen und Zellkommentare können verloren
  gehen. Bewahre komplexe Originaldateien auf.
- **Datei → Dokumentinfo** zeigt den Dateinamen, den Ordner und die Zählungen zum Dokument.
  Unter **Kopie sichern** kannst du einen neuen Namen und Ordner wählen. RTF-Kopien behalten
  die Notizen. Wähle **RTF ohne Kommentare** oder PDF zum Teilen ohne Kommentare. Öffne eine
  Arbeitsdatei mit Kommentaren nur in WordCraft für iPad ab 1.2, damit diese erhalten bleiben.
  Eine TXT-Kopie enthält den Text, Zellwerte und Bildbeschreibungen ohne Formatierungen.

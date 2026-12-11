# Daten, Rechte und Zukunftssicherheit

## Kurzfassung

Die Originaldaten von **Johnny Castaway** (1992, Sierra On-Line / Dynamix) dürfen
**ohne ausdrückliche Erlaubnis der Rechteinhaber nicht weiterverbreitet werden**.
Dieses Repository enthält deshalb **keine** Originaldaten, keine Engine-Daten und
keine fertigen Saver-Builds. Der Installer lädt die Daten nur auf dem Rechner der
Nutzerin bzw. des Nutzers für den privaten Gebrauch.

## Was geprüft wurde

- Das Internet-Archive-Item
  [Screen Antics – Johnny Castaway](https://archive.org/details/screen-antics-johnny-castaway-16-color-v1.01-int.-1.4.93-win3.1-1.44m)
  hat **keine** `licenseurl`- und **keine** `rights`-Angabe (Metadaten geprüft).
  Eine Preservation-Upload ist keine Lizenz zur Weiterverbreitung.
- Das Engine-Projekt [johnny_web](https://github.com/khawkins98/johnny_web)
  schreibt selbst: *„The original game data is proprietary and isn't included
  in this repository.“* Und: *„the original artwork and scripts are still
  Sierra/Dynamix copyright, so no game assets are bundled“* (so auch das
  macOS-Projekt [mindtricks](https://mindtricks.io/blog/20260611-johnny-castaway)).
- Fan-Ports wie der [PS1-Port](http://hunterdavis.com/johnny-castaway-ps1/lab/fan-port-in-public/)
  sagen ausdrücklich: *„I do not have a license to the character.“* Sie liefern
  die Sierra-Daten ebenfalls nicht mit.
- Die Original-Readme sagt, der Saver sei „FREE to download“; das ist eine
  kostenlose Bezugsquelle, **keine** Erlaubnis zur Weiterverbreitung
  ([GOG-Forum-Zitat](https://www.gog.com/forum/system_shock_series/where_is_system_shock_1/post34)).
- Die Rechtezuordnung ist unklar: ursprünglich Sierra/Dynamix, später
  Activision/Microsoft; einzelne Quellen nennen eine Übertragung an
  morescreensavers.com ([BBC h2g2](https://www.bbc.co.uk/dna/mb6music/A2815517)).
  Das ist keine belastbare Lizenz. „Abandonware“ ist kein Rechtsstatus.

## Was das für dieses Projekt bedeutet

- **Keine Originaldaten im Repo, in Releases, CI-Artefakten oder im
  Installer-ZIP.** Der lokale Installer mit Daten ist privat und darf nicht
  weitergegeben werden.
- Der öffentliche Installer **lädt** die Daten auf dem Zielrechner für den
  privaten Gebrauch; er verteilt sie nicht über dieses Repository.
- Der CI-Workflow baut die native Hülle mit `JOHNNY_SKIP_DATA=1` **ohne**
  Originaldaten; er lädt keine Spieldaten herunter.
- Screenshots dienen der Dokumentation/Identifikation und bleiben Eigentum der
  Rechteinhaber; sie sind keine Lizenz für die Assets.
- Wenn die Daten gebündelt werden sollen, ist vorher eine **schriftliche
  Erlaubnis** des aktuellen Rechteinhabers nötig. Bis dahin bleibt der
  Datenimport durch die Nutzerin bzw. den Nutzer der einzige saubere Weg.
- Der native Hüllencode steht unter MIT (siehe `LICENSE`); die Engine
  `johnny_web` steht ebenfalls unter MIT. Die Spieldaten und die Originalkunst
  sind davon **nicht** erfasst.

## Zukunftssicher

Die Architektur ist absichtlich **datenfrei**: Engine und Hülle sind
austauschbar, die Daten kommen aus einer Originalkopie der Nutzerin bzw. des
Nutzers. Damit bleibt das Projekt unabhängig von einzelnen Download-Quellen und
muss keine geschützten Assets mitverteilen.

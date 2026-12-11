# Johnny Castaway – macOS 15+

[English](README.en.md) · **Deutsch**

![Johnny Castaway Bildschirmschoner](docs/preview.png)

> **Johnny Castaway** ist der **Windows-3.1**-Bildschirmschoner von 1992
> (Dynamix / Sierra On-Line – Jeff Tunnell, Rich Rayl, Shawn Bird,
> Sherry Wheeler, Brian Hahn). Dieses Projekt ist ein nativer
> macOS-15+-Host für die Open-Source-Engine
> [johnny_web](https://github.com/khawkins98/johnny_web).
> **Die Original-Spieldaten sind nicht enthalten** (siehe [LEGAL.md](LEGAL.md)).

## Installation

Voraussetzungen: macOS 15+, Xcode Command Line Tools, Node 24+, pnpm 10.

```bash
git clone https://github.com/iSp33dy/johnny-castaway-screensaver-macos.git
cd johnny-castaway-screensaver-macos
./install.sh
```

Der Installer klont die MIT-Engine, wendet `patches/wide-stage.patch` an,
lädt die originale 1,44-MB-Diskette vom Internet Archive auf diesem Rechner
für den privaten Gebrauch, baut den Saver sowie die App „Johnny Castaway
Optionen“, installiert beides, deaktiviert die macOS-Bildschirmschoner-Uhr
und öffnet die Einstellungen.

Nur bauen:

```bash
./install.sh --build-only
```

## Bild

Das Original-**4:3**-Bild bleibt **1:1 und unbeschnitten** in der Mitte.
Die Seitenflächen werden mit einem **zeitabhängigen Verlauf** gefüllt
(Tag: Cyan/Blau, Nacht: dunkles Blau), passend zu Himmel und Meer – ohne
Strecken, ohne Hochskalieren und ohne die frühere Spiegelung, die bei
Flugzeug, Boot oder Hubschraubern Doppelbilder erzeugte.

Die macOS-Bildschirmschoner-Uhr ist aus (`showClock = false`). Ton ist
standardmäßig an, die Live-Vorschau bleibt stumm.

## Optionen

macOS 15 zeigt für Legacy-`.saver` keinen Options-Knopf in der
Bildschirmschoner-Karte; die Vorschau ist ein nicht-interaktiver Schnappschuss.
Die funktionierende Oberfläche ist die App
**`~/Applications/Johnny Castaway Optionen.app`** (Ton, Uhr, CRT, Wolken,
Wellen, Feiertage, Geschichte). Ohne App lassen sich dieselben Werte hier
ändern:

```
~/Library/Application Support/JohnnyCastaway/settings.json
```

Tageszeit und Feiertage werden sofort nach jeder Änderung gespeichert und in
allen Container-Dateien abgelegt, damit sie zuverlässig übernommen werden.

## Quellen

- [Ken Hawkins – Rehabilitating Johnny Castaway for the browser](https://www.allaboutken.com/posts/20261019-johnny-castaway-browser/)
- [johnny_web](https://github.com/khawkins98/johnny_web) (MIT)
- [Original 1,44-MB-Diskette](https://archive.org/details/screen-antics-johnny-castaway-16-color-v1.01-int.-1.4.93-win3.1-1.44m)
- [Jeff Tunnell Q&A](https://jefftunnell.com/johnny-castaway-common-questions/),
  [Sierra Chest](https://sierrachest.com/index.php?a=games&id=255&title=johnny-castaway&fld=making)
- ScummVM DGDS (Vasco Costa und Team), xesf/castaway, Hans Milling

Original-Artwork und -Daten © 1992 Dynamix / Sierra On-Line. Nur für den
privaten Gebrauch; nicht weiterverbreiten. Nicht mit den Rechteinhabern
verbunden.

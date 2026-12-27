# Formkurve für iPhone

Echte iPhone-App in Swift, ab iOS 17. Läuft offline, alle Daten bleiben auf dem iPhone.

## 1. Auf GitHub bauen

1. Auf github.com anmelden, oben rechts **+**, **New repository**. Name: `formkurve-iphone`, **Public** wählen, **Create repository**.
2. Auf der neuen Seite **uploading an existing file** anklicken.
3. Den entpackten Ordner `Formkurve-iPhone` öffnen, **alles darin** markieren (Strg+A) und in das Browserfenster ziehen. Wichtig: Der Ordner `.github` muss dabei sein.
4. Unten **Commit changes** klicken. Der Bau startet von selbst. Unter **Actions** siehst du den Stand.
5. Grüner Haken: Auf der Startseite des Projekts rechts unter **Releases** liegt `Formkurve.ipa`. Herunterladen.
   Rotes Kreuz: Den Lauf anklicken und den Text unter „Der Bau hat nicht geklappt“ an Claude schicken.

Der Code ist öffentlich sichtbar. Deine Trainingsdaten sind nicht dabei.

## 2. Aufs iPhone installieren

1. Am PC **iTunes** und **iCloud** von apple.com installieren, nicht aus dem Microsoft Store. Danach **Sideloadly** von https://sideloadly.io.
2. iPhone per Kabel anschließen und „Diesem Computer vertrauen“ bestätigen.
3. In Sideloadly `Formkurve.ipa` hineinziehen, Apple-Konto eintragen, **Start**. Am besten ein eigenes Apple-Konto dafür nehmen.
4. Am iPhone: Einstellungen, Allgemein, **VPN und Geräteverwaltung**, dein Konto antippen, **Vertrauen**.
5. Einstellungen, Datenschutz und Sicherheit, ganz unten **Entwicklermodus** einschalten. Das iPhone startet neu.

Mit kostenlosem Apple-Konto läuft die App 7 Tage. Danach Schritt 3 mit demselben Apple-Konto wiederholen, **ohne die App vorher zu löschen**. Dann bleiben deine Daten erhalten.

## 3. Mit dem PC abgleichen

- iPhone zu PC: In der App unter **Mehr**, **An den PC schicken**. Am PC in Formkurve unter **Profil**, **Vom iPhone übernehmen**.
- PC zu iPhone: Am PC unter **Profil**, **Für iPhone speichern**. Die Datei aufs iPhone schicken und in der App unter **Mehr**, **Vom PC übernehmen** wählen.

Abgeglichen werden Trainings, eigene und geänderte Workouts, eigene Übungen und Körpergewicht. Es wird nur ergänzt, nie gelöscht. Termine, Ziele und Körpermaße bleiben auf ihrem Gerät.

## Aufbau

- `Kern/` Logik ohne Oberfläche: Modelle, Steigerung, Live-Training, Statistik, Speichern, Abgleich
- `App/` Oberfläche in SwiftUI
- `Inhalt/inhalt.json` 111 Übungen, 41 Vorlagen, 5 Pläne, Zeichnungen
- `Tests/main.swift` Prüfungen der Logik. Aufruf: `swiftc -swift-version 5 Kern/*.swift Tests/main.swift -o pruefung && ./pruefung "$PWD"`
- `project.yml` Projektbeschreibung für XcodeGen, `.github/workflows/bauen.yml` der Bau in der Cloud

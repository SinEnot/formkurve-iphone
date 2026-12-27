import XCTest

/// Bedient die App wie ein Mensch und macht Bilder davon.
final class Bedienung: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
    }

    func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? FileManager.default.createDirectory(atPath: "/tmp/bilder", withIntermediateDirectories: true)
        try? png.write(to: URL(fileURLWithPath: "/tmp/bilder/\(name).png"))
    }

    func tap(_ element: XCUIElement, _ name: String, line: UInt = #line) {
        guard element.waitForExistence(timeout: 8) else {
            XCTFail("Nicht gefunden: \(name)", line: line)
            shot("fehlt-\(name)")
            return
        }
        var tries = 0
        while !element.isHittable && tries < 6 { app.swipeUp(); tries += 1 }
        element.tap()
    }

    func button(_ name: String) { tap(app.buttons[name].firstMatch, name) }
    func tab(_ name: String) { tap(app.tabBars.buttons[name], name) }

    func allowNotifications() {
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for title in ["Allow", "Erlauben"] where board.buttons[title].waitForExistence(timeout: 2) { board.buttons[title].tap(); return }
    }

    func test1Krafttraining() {
        tab("Training")
        button("Kraft")
        shot("01-vorlagen")
        tap(app.staticTexts["Arme im Supersatz"].firstMatch, "Arme im Supersatz")
        shot("02-workout")
        button("Training starten")
        allowNotifications()
        shot("03-live")
        let weight = app.textFields["Gewicht in kg"].firstMatch
        tap(weight, "Gewicht")
        weight.typeText("22,5")
        shot("04-tastatur")
        button("Satz 1 abhaken")
        shot("05-naechste-uebung")
        button("Satz 1 abhaken")
        shot("06-pause")
        XCTAssertTrue(app.buttons["Pause beenden"].waitForExistence(timeout: 3), "Pausentimer fehlt")
        button("Pause beenden")
        button("Satz 2 abhaken")
        // Beenden und neu starten: Das Training muss noch da sein.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.navigationBars.buttons["Fertig"].waitForExistence(timeout: 8), "Training nach Neustart weg")
        shot("07-nach-neustart")
        tap(app.navigationBars.buttons["Fertig"].firstMatch, "Fertig")
        shot("08-abschluss")
        button("Speichern")
        XCTAssertTrue(app.staticTexts["Training gespeichert"].waitForExistence(timeout: 5), "Nicht gespeichert")
        shot("09-gespeichert")
        button("Fertig")
        shot("10-heute")
    }

    func test2Fortschritt() {
        tab("Fortschritt")
        for (n, name) in ["Kraft", "Umfang", "Körper", "Rekorde", "Verlauf"].enumerated() {
            button(name)
            shot("2\(n)-\(name)")
        }
        tap(app.staticTexts["Arme im Supersatz"].firstMatch, "Verlaufseintrag")
        shot("25-training")
    }

    func test3Planer() {
        tab("Planer")
        button("Trainingsplan")
        tap(app.buttons.containing(NSPredicate(format: "label CONTAINS 'Einsteiger'")).firstMatch, "Einsteigerplan")
        shot("30-plan")
        button("Eintragen")
        shot("31-woche")
    }

    func test4Editor() {
        tab("Training")
        button("Neu")
        button("Kraft-Workout")
        button("Übungen hinzufügen")
        shot("40-auswahl")
        let search = app.searchFields.firstMatch
        tap(search, "Suche")
        search.typeText("Bankdr")
        tap(app.staticTexts["Bankdrücken"].firstMatch, "Bankdrücken")
        tap(app.staticTexts["Kurzhantel-Bankdrücken"].firstMatch, "Kurzhantel-Bankdrücken")
        tap(app.buttons["2 Übungen hinzufügen"].firstMatch, "2 Übungen hinzufügen")
        shot("41-editor")
        tap(app.staticTexts["Bankdrücken"].firstMatch, "Bankdrücken im Editor")
        let weight = app.textFields["Gewicht in kg"].firstMatch
        tap(weight, "Gewicht")
        weight.typeText("60")
        shot("42-saetze")
        tap(app.toolbars.buttons["Fertig"].firstMatch, "Tastatur zu")
        button("Ersten Arbeitssatz auf alle übertragen")
        button("Aufwärmsätze ergänzen")
        app.swipeDown()
        shot("43-aufwaermen")
        button("Mehr zu Satz 1")
        shot("44-satz")
        button("Fertig")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app.staticTexts["Bankdrücken"].firstMatch, "zurück im Editor", line: #line)
        XCTAssertTrue(app.buttons["Aufwärmsätze ergänzen"].waitForExistence(timeout: 5) || app.textFields["Gewicht in kg"].firstMatch.exists, "Sätze weg")
    }

    func test5Ausdauer() {
        tab("Training")
        button("Ausdauer")
        tap(app.staticTexts["Tabata"].firstMatch.exists ? app.staticTexts["Tabata"].firstMatch : app.cells.element(boundBy: 2), "Ausdauer-Workout")
        button("Training starten")
        shot("50-ausdauer")
        button("Weiter")
        shot("51-weiter")
        tap(app.navigationBars.buttons["Fertig"].firstMatch, "Fertig")
        shot("52-abschluss")
        button("Speichern")
        button("Fertig")
    }

    func test6Mehr() {
        tab("Mehr")
        shot("60-mehr")
        button("Übungen")
        tap(app.staticTexts["Bankdrücken"].firstMatch.waitForExistence(timeout: 2) ? app.staticTexts["Bankdrücken"].firstMatch : app.cells.element(boundBy: 3), "Übung")
        shot("61-uebung")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        button("An den PC schicken")
        Thread.sleep(forTimeInterval: 2)
        shot("62-teilen")
    }
}

import Testing
import XCUIAutomation

/// UI tests share one app process, so they must not run in parallel.
@MainActor
@Suite(.serialized)
struct RecallUITests {
    private let english = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    @Test func completesOnboardingAndOpensAddMenu() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--test-onboarding"] + english
        app.launch()
        defer { app.terminate() }
        try #require(app.wait(for: .runningForeground, timeout: 10))

        let start = app.buttons["onboarding.continue"]
        try #require(start.waitForExistence(timeout: 8))
        start.tap()
        let add = app.buttons["library.add"]
        try #require(add.waitForExistence(timeout: 5))
        add.tap()
        #expect(app.buttons["Choose Photos"].waitForExistence(timeout: 5))
        #expect(app.buttons["Take Photo"].exists)
        #expect(app.buttons["Scan Document"].exists)
    }

    @Test func showsTurkishInterface() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-library", "-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"]
        app.launch()
        defer { app.terminate() }
        let library = app.tabBars.buttons["Kütüphane"]
        try #require(library.waitForExistence(timeout: 8))
        #expect(app.staticTexts["Akıllı Koleksiyonlar"].exists)
        app.tabBars.buttons["Ara"].tap()
        let field = app.searchFields.firstMatch
        try #require(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("ıspanak")
        // The Turkish sample receipt says "Ispanaklı"; dotless ı and the suffix must not block the match.
        #expect(app.buttons["memory.Köşe Kafe Fişi"].firstMatch.waitForExistence(timeout: 8))
    }

    @Test func opensSettingsAndShareButton() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-library"] + english
        app.launch()
        defer { app.terminate() }
        let settings = app.buttons["library.settings"]
        try #require(settings.waitForExistence(timeout: 8))
        settings.tap()
        try #require(app.buttons["settings.export"].waitForExistence(timeout: 5))
        #expect(app.buttons["settings.export"].isEnabled)
        #expect(app.staticTexts["Version"].exists)
        app.buttons["settings.done"].tap()

        let receipt = app.buttons["memory.Corner Café Receipt"].firstMatch
        try #require(receipt.waitForExistence(timeout: 5))
        receipt.tap()
        #expect(app.buttons["detail.share"].waitForExistence(timeout: 5))

        let recognize = app.buttons["detail.recognize"]
        try #require(recognize.waitForExistence(timeout: 5))
        recognize.tap()
        let confirm = app.sheets.buttons["Recognize Again"].firstMatch
        try #require(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        // Vision reads the seeded image again; the button is enabled once it is done.
        let deadline = Date.now.addingTimeInterval(20)
        repeat { usleep(250_000) } while !recognize.isEnabled && Date.now < deadline
        #expect(recognize.isEnabled)
        #expect(!app.alerts.firstMatch.exists)
        let text = app.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'Spinach'")).firstMatch
        #expect(text.waitForExistence(timeout: 5))
    }

    @Test func searchesRecognizedTextAndEditsResult() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-library"] + english
        app.launch()
        defer { app.terminate() }

        let search = app.tabBars.buttons["Search"]
        try #require(search.waitForExistence(timeout: 8))
        search.tap()
        let field = app.searchFields.firstMatch
        try #require(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("spinach")
        let result = app.buttons["memory.Corner Café Receipt"].firstMatch
        try #require(result.waitForExistence(timeout: 8))
        result.tap()

        let edit = app.buttons["detail.edit"]
        try #require(edit.waitForExistence(timeout: 5))
        edit.tap()
        let title = app.textFields["editor.title"]
        try #require(title.waitForExistence(timeout: 5))
        title.tap()
        title.typeText(" Saturday")
        app.buttons["Save"].tap()
        let updated = app.staticTexts["detail.title"]
        try #require(updated.waitForExistence(timeout: 5))
        #expect(updated.label.contains("Saturday"))
    }

    @Test func opensFavoriteAndDeletesIt() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--seed-library"] + english
        app.launch()
        defer { app.terminate() }
        let favoritesTab = app.tabBars.buttons["Favorites"]
        try #require(favoritesTab.waitForExistence(timeout: 8))
        favoritesTab.tap()
        let favorite = app.buttons["memory.Lisbon Boarding Pass"].firstMatch
        try #require(favorite.waitForExistence(timeout: 8))
        favorite.tap()
        let heart = app.buttons["detail.favorite"]
        try #require(heart.waitForExistence(timeout: 5))
        heart.tap()
        #expect(heart.label == "Add to Favorites")
        if !app.buttons["Delete Memory"].isHittable { app.swipeUp() }
        app.buttons["Delete Memory"].tap()
        let confirm = app.alerts.buttons["Delete"]
        try #require(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        #expect(app.staticTexts["No Favorites Yet"].waitForExistence(timeout: 5))
    }
}

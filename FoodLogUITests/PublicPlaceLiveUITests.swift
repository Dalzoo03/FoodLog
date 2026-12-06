import XCTest

/// Live end-to-end check against a locally running Spring backend (port 8787).
/// Skipped unless TEST_RUNNER_FOODLOG_LIVE_BACKEND=1 is set for xcodebuild.
final class PublicPlaceLiveUITests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FOODLOG_LIVE_BACKEND"] == "1", "Live backend not requested")
        continueAfterFailure = false
    }

    @MainActor
    func testSelectingPublicCandidateFillsFormAndPinsOnMap() {
        let app = XCUIApplication(); app.launch()
        app.tabBars.buttons["가게"].tap()
        app.buttons["가게 추가"].firstMatch.tap()
        app.buttons["네이버 음식점 검색"].tap()
        let field = app.textFields["음식점 검색어"]
        field.tap(); field.typeText("파리바게트 양천향교")
        let candidate = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH '공공데이터 후보'")).firstMatch
        XCTAssertTrue(candidate.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["저장 가능한 가게 후보 (공공데이터)"].exists || app.staticTexts["저장 가능한 가게 후보 (공공데이터)".uppercased()].exists)
        let naverRow = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH '검색 결과'")).firstMatch
        XCTAssertTrue(naverRow.waitForExistence(timeout: 10), "NAVER temporary results should also render")
        capture("live-01-search-both-sections")
        candidate.tap()
        let nameField = app.textFields["가게 이름"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "파리바게트 양천향교점")
        XCTAssertTrue(app.staticTexts["지도에 표시할 위치가 있어요"].exists)
        app.buttons["좌표 직접 입력"].tap()
        // Catalog coordinates come from EPSG:5174 conversion; allow ~50 m around 강서로 462.
        XCTAssertEqual(Double(app.textFields["위도"].value as? String ?? "") ?? 0, 37.5666, accuracy: 0.0005)
        XCTAssertEqual(Double(app.textFields["경도"].value as? String ?? "") ?? 0, 126.8414, accuracy: 0.0005)
        capture("live-02-form-filled")
        app.buttons["저장"].tap()
        app.tabBars.buttons["기록"].tap()
        let pin = app.buttons["지도 핀 파리바게트 양천향교점"]
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        capture("live-03-map-pin")
    }

    @MainActor
    func testUnknownNameFallsBackToOwnQuery() {
        let app = XCUIApplication(); app.launch()
        app.tabBars.buttons["가게"].tap()
        app.buttons["가게 추가"].firstMatch.tap()
        app.buttons["네이버 음식점 검색"].tap()
        let field = app.textFields["음식점 검색어"]
        field.tap(); field.typeText("없는가게xyz")
        XCTAssertTrue(app.staticTexts["공공데이터에서 일치하는 가게를 찾지 못했어요. 아래에서 직접 등록할 수 있어요."].waitForExistence(timeout: 15))
        capture("live-04-no-public-match")
        app.buttons["내 검색어 사용"].tap()
        let nameField = app.textFields["가게 이름"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        XCTAssertEqual(nameField.value as? String, "없는가게xyz")
        capture("live-05-own-name")
    }

    @MainActor private func capture(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIApplication().screenshot()); a.name = name; a.lifetime = .keepAlways; add(a)
    }
}

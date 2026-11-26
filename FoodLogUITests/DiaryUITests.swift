import XCTest

final class DiaryUITests: XCTestCase {
    @MainActor
    func testAMapPinAndListShareOneRestaurantAndOpenBottomSheet() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.segmentedControls.buttons["지도"].isSelected)
        XCTAssertTrue(app.buttons["현재 위치"].exists)
        let name = "서촌 작은식탁 " + UUID().uuidString.prefix(4)
        addRestaurant(app, name: name, coordinates: true)
        app.buttons[name].tap()
        addVisit(app, memo: "창가에서 먹은 따뜻한 점심. 다음에는 친구와 다시 오기.")
        app.tabBars.buttons["기록"].tap()
        let pin = app.buttons["지도 핀 \(name)"]
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        capture("01-map-home")
        pin.tap()
        XCTAssertTrue(app.buttons["가게 상세 닫기"].waitForExistence(timeout: 5))
        capture("02-pin-bottom-sheet")
        addVisit(app, memo: "두 번째 방문에도 편안했던 창가 자리.")
        app.buttons["가게 상세 닫기"].tap()
        XCTAssertEqual(app.buttons.matching(identifier: "지도 핀 \(name)").count, 1)
        app.segmentedControls.buttons["리스트"].tap()
        let row = app.buttons["방문한 가게 \(name)"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(identifier: "방문한 가게 \(name)").count, 1)
        XCTAssertTrue(app.staticTexts["2회 방문"].exists)
        XCTAssertTrue(app.staticTexts["두 번째 방문에도 편안했던 창가 자리."].exists)
        capture("03-recent-place-list")
        row.tap()
        XCTAssertTrue(app.buttons["가게 상세 닫기"].exists)
        app.buttons["가게 상세 닫기"].tap()
        app.tabBars.buttons["자동 감지"].tap()
        simulateEntry(app, name: name)
        app.tabBars.buttons["기록"].tap()
        app.buttons["대기 후보 보기"].tap()
        XCTAssertTrue(app.staticTexts["방문 후보"].waitForExistence(timeout: 5))
        capture("04-candidate-list")
        app.terminate()
        app.launch()
        XCTAssertTrue(app.segmentedControls.buttons["지도"].isSelected)
        XCTAssertTrue(app.buttons["지도 핀 \(name)"].waitForExistence(timeout: 10))
        app.terminate()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        XCTAssertTrue(app.buttons["방문 기록 추가"].exists)
        capture("05-large-text-map")
    }

    @MainActor
    func testCoordinateFreeHistorySurvivesRelaunchAndCanGainAMapPin() {
        let app = XCUIApplication()
        app.launch()
        let name = "위치 없는 가게 " + UUID().uuidString.prefix(4)
        let memo = "직접 남긴 식사 " + UUID().uuidString.prefix(4)
        addRestaurant(app, name: name, coordinates: false)
        app.buttons[name].tap()
        addVisit(app, memo: String(memo))
        app.terminate()
        app.launch()
        XCTAssertTrue(app.segmentedControls.buttons["지도"].isSelected)
        app.buttons["위치 없는 가게 보기"].tap()
        XCTAssertTrue(app.segmentedControls.buttons["리스트"].isSelected)
        XCTAssertTrue(app.staticTexts[String(memo)].waitForExistence(timeout: 5))
        app.buttons["방문한 가게 \(name)"].tap()
        app.buttons["가게 수정"].tap()
        enterCoordinates(app)
        app.buttons["저장"].tap()
        app.buttons["가게 상세 닫기"].tap()
        app.segmentedControls.buttons["지도"].tap()
        XCTAssertTrue(app.buttons["지도 핀 \(name)"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testSimulatedCandidateRequiresExplicitConfirmation() {
        let app = XCUIApplication()
        app.launch()
        let name = "모의식당-" + UUID().uuidString.prefix(6)
        addRestaurant(app, name: name, coordinates: true)
        app.tabBars.buttons["자동 감지"].tap()
        simulateEntry(app, name: name)
        app.tabBars.buttons["확인 대기"].tap()
        app.staticTexts[name].tap()
        app.buttons["방문했어요 · 기록 확인"].tap()
        XCTAssertTrue(app.staticTexts["모의 감지로 만든 기록임을 표시해 저장해요."].exists)
        app.buttons["저장"].tap()
        app.tabBars.buttons["기록"].tap()
        app.segmentedControls.buttons["지도"].tap()
        let pin = app.buttons["지도 핀 \(name)"]
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        XCTAssertTrue(pin.label.contains("모의 기록 포함"))
        app.segmentedControls.buttons["리스트"].tap()
        XCTAssertTrue(app.buttons["방문한 가게 \(name)"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["모의 기록 포함"].exists)
    }

    @MainActor private func addRestaurant(_ app: XCUIApplication, name: String, coordinates: Bool) {
        app.tabBars.buttons["가게"].tap()
        app.buttons["가게 추가"].firstMatch.tap()
        app.textFields["가게 이름"].tap()
        app.textFields["가게 이름"].typeText(name)
        if coordinates { enterCoordinates(app) }
        app.buttons["저장"].tap()
    }
    @MainActor private func enterCoordinates(_ app: XCUIApplication) {
        if !app.textFields["위도"].isHittable { app.swipeUp() }
        app.textFields["위도"].tap()
        app.textFields["위도"].typeText("37.5796")
        app.textFields["경도"].tap()
        app.textFields["경도"].typeText("126.9730")
    }
    @MainActor private func addVisit(_ app: XCUIApplication, memo: String) {
        app.collectionViews.buttons["방문 기록 추가"].tap()
        app.textViews["메모"].tap()
        app.textViews["메모"].typeText(memo)
        app.buttons["저장"].tap()
    }
    @MainActor private func simulateEntry(_ app: XCUIApplication, name: String) {
        for _ in 0..<5 {
            if app.buttons["테스트 가게"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["테스트 가게"].tap()
        app.buttons[name].tap()
        app.buttons["모의 진입"].tap()
    }
    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIApplication().screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}

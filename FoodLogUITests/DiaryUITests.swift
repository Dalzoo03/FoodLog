import XCTest
import UIKit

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
        if app.buttons[name].waitForExistence(timeout: 1) { app.buttons[name].tap() }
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
        XCTAssertTrue(app.buttons["현재 위치"].isHittable)
        XCTAssertTrue(app.buttons["대기 후보 보기"].isHittable)
        capture("05-large-text-map")
        app.segmentedControls.buttons["리스트"].tap()
        XCTAssertTrue(app.buttons["방문한 가게 \(name)"].isHittable)
        capture("08-large-text-list")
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

    @MainActor
    func testOverlappingPinsSelectEachPlaceAndDeletingLastVisitKeepsSavedPlace() {
        let app = XCUIApplication()
        app.launch()
        let first = "같은 건물 A " + UUID().uuidString.prefix(4)
        let second = "같은 건물 B " + UUID().uuidString.prefix(4)
        for name in [first, second] {
            addRestaurant(app, name: name, coordinates: true)
            app.buttons[name].tap()
            addVisit(app, memo: "겹친 핀 선택 확인 \(name)")
        }
        app.tabBars.buttons["기록"].tap()
        let groupedPin = app.buttons["지도 핀 \(second)"]
        XCTAssertTrue(groupedPin.waitForExistence(timeout: 10))
        groupedPin.tap()
        capture("06-overlapping-pin-menu")
        app.buttons[first].tap()
        XCTAssertTrue(app.staticTexts[first].waitForExistence(timeout: 5))
        app.buttons["가게 상세 닫기"].tap()
        groupedPin.tap()
        app.buttons[second].tap()
        XCTAssertTrue(app.staticTexts[second].waitForExistence(timeout: 5))
        // Expand the native sheet to reach the visit and its destructive action.
        app.swipeUp()
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", "겹친 핀 선택 확인 \(second)")).firstMatch.tap()
        app.buttons["방문 기록 삭제"].tap()
        app.sheets.buttons["방문 기록 삭제"].tap()
        XCTAssertTrue(app.buttons["가게 상세 닫기"].waitForExistence(timeout: 5))
        app.buttons["가게 상세 닫기"].tap()
        app.terminate()
        app.launch()
        app.segmentedControls.buttons["리스트"].tap()
        XCTAssertTrue(app.buttons["방문한 가게 \(first)"].exists)
        app.buttons["방문한 가게 \(first)"].tap()
        for _ in 0..<4 {
            if app.buttons["가게 삭제"].isHittable { break }
            app.swipeUp()
        }
        app.buttons["가게 삭제"].tap()
        app.sheets.buttons["가게와 기록 삭제"].tap()
        XCTAssertTrue(app.buttons["가게 상세 닫기"].waitForNonExistence(timeout: 5))
        XCTAssertFalse(app.buttons["방문한 가게 \(first)"].exists)
        app.tabBars.buttons["가게"].tap()
        XCTAssertFalse(app.buttons[first].exists)
        app.tabBars.buttons["기록"].tap()
        for _ in 0..<20 {
            if app.buttons["방문한 가게 \(second)"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.buttons["방문한 가게 \(second)"].exists)
    }

    @MainActor
    func testZFirstLocationPermissionReturnsToTheMapWithAFix() {
        let app = XCUIApplication()
        app.resetAuthorizationStatus(for: .location)
        app.launch()
        app.buttons["현재 위치"].tap()
        let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = system.buttons["앱을 사용하는 동안 허용"]
        XCTAssertTrue(allow.waitForExistence(timeout: 5))
        allow.tap()
        let map = app.descendants(matching: .any).matching(identifier: "방문 지도").firstMatch
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", "마지막으로 확인한 내 위치 표시"), object: map)], timeout: 15), .completed)
        XCTAssertTrue(app.buttons["현재 위치"].isEnabled)
        capture("07-current-location-permission")
    }

    @MainActor
    func testNaverCoordinatePickerSavesSelectedPoint() {
        let app = XCUIApplication()
        app.launch()
        let name = "네이버 위치 선택 " + UUID().uuidString.prefix(4)
        addRestaurant(app, name: name, coordinates: false)
        app.buttons[name].tap()
        app.buttons["가게 수정"].tap()
        app.buttons["지도에서 위치 지정"].tap()
        let map = app.descendants(matching: .any).matching(identifier: "가게 위치 선택 지도").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 10))
        map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: app.buttons["이 위치 사용"])], timeout: 5), .completed)
        capture("naver-location-picker")
        app.buttons["이 위치 사용"].tap()
        app.buttons["저장"].tap()
        addVisit(app, memo: "지도에서 선택한 가게")
        app.tabBars.buttons["기록"].tap()
        XCTAssertTrue(app.buttons["지도 핀 \(name)"].waitForExistence(timeout: 10))
    }

    @MainActor
    func testNaverViewportSurvivesListSwitch() {
        let app = XCUIApplication()
        app.launch()
        let name = "지도 이동 유지 " + UUID().uuidString.prefix(4)
        addRestaurant(app, name: name, coordinates: true)
        app.buttons[name].tap()
        addVisit(app, memo: "지도 이동 유지 확인")
        app.tabBars.buttons["기록"].tap()
        let pin = app.buttons["지도 핀 \(name)"]
        XCTAssertTrue(pin.waitForExistence(timeout: 10))
        let map = app.descendants(matching: .any).matching(identifier: "방문 지도").firstMatch
        waitForMap(map)
        map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.3, thenDragTo: map.coordinate(withNormalizedOffset: CGVector(dx: 0.6, dy: 0.3)), withVelocity: .slow, thenHoldForDuration: 0.5)
        waitForMap(map)
        XCTAssertTrue(pin.isHittable)
        capture("naver-viewport-before-switch")
        let moved = pin.frame
        app.segmentedControls.buttons["리스트"].tap()
        app.segmentedControls.buttons["지도"].tap()
        XCTAssertTrue(pin.waitForExistence(timeout: 5))
        waitForMap(map)
        capture("naver-viewport-after-switch")
        XCTAssertEqual(pin.frame.midX, moved.midX, accuracy: 5)
        XCTAssertEqual(pin.frame.midY, moved.midY, accuracy: 5)
    }

    @MainActor
    func testSearchKeepsProviderFieldsOutOfOwnRecord() {
        let app = XCUIApplication()
        app.launchEnvironment["FOODLOG_SEARCH_BASE_URL"] = "http://localhost:8788"
        app.launch()
        app.buttons["가게 검색·등록"].tap()
        app.buttons["음식점 검색"].tap()
        let ownName = "내 검색어 " + UUID().uuidString.prefix(4)
        app.textFields["음식점 검색어"].tap()
        app.textFields["음식점 검색어"].typeText(ownName)
        XCTAssertTrue(app.buttons["검색 결과 fixture"].waitForExistence(timeout: 15))
        app.buttons["검색 결과 fixture"].tap()
        XCTAssertTrue(app.staticTexts["테스트 검색 주소"].waitForExistence(timeout: 5))
        app.navigationBars["가게 정보"].buttons["닫기"].tap()
        if !app.buttons["내 검색어 사용"].isHittable { app.swipeUp() }
        app.buttons["내 검색어 사용"].tap()
        XCTAssertEqual(app.textFields["가게 이름"].value as? String, ownName)
        XCTAssertFalse(app.staticTexts["테스트 검색 주소"].exists)
        enterCoordinates(app)
        app.buttons["저장"].tap()
        app.segmentedControls.buttons["리스트"].tap()
        for _ in 0..<20 {
            if app.buttons["방문한 가게 \(ownName)"].isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(app.buttons["방문한 가게 \(ownName)"].waitForExistence(timeout: 5))
        app.buttons["방문한 가게 \(ownName)"].tap()
        XCTAssertTrue(app.staticTexts[ownName].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["검색제공 식당"].exists)
        capture("search-own-record")
    }

    @MainActor
    func testListModeCanStartAVisit() {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        app.segmentedControls.buttons["리스트"].tap()
        XCTAssertTrue(app.buttons["방문 기록 추가"].isHittable)
        app.buttons["방문 기록 추가"].tap()
        XCTAssertTrue(app.navigationBars["방문 기록 추가"].waitForExistence(timeout: 5))
    }

    @MainActor
    func testLargeTextMapKeepsPinsAndActionsVisible() {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        app.launch()
        defer { XCUIDevice.shared.orientation = .portrait }
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            Thread.sleep(forTimeInterval: 2) // Let the simulator finish rotating before capturing SDK layers.
            XCTAssertTrue(app.buttons["전체 가게"].waitForExistence(timeout: 5))
            app.buttons["전체 가게"].tap()
            let map = app.descendants(matching: .any).matching(identifier: "방문 지도").firstMatch
            waitForMap(map)
            let pin = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "지도 핀 ")).firstMatch
            XCTAssertTrue(pin.waitForExistence(timeout: 10))
            XCTAssertTrue(pin.isHittable)
            XCTAssertTrue(app.buttons["현재 위치"].isHittable)
            capture(orientation == .portrait ? "stitch-large-portrait" : "stitch-large-landscape")
        }
    }

    @MainActor
    func testPhotoSelectionSaveReopenAndRemoval() {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        let name = "000 사진 " + UUID().uuidString.prefix(4)
        addRestaurant(app, name: name, coordinates: false)
        app.buttons[name].tap()
        app.collectionViews.buttons["방문 기록 추가"].tap()
        app.buttons["방문 사진 추가"].tap()
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo' OR label BEGINSWITH '사진'")).firstMatch
        guard photo.waitForExistence(timeout: 15) else {
            print(app.debugDescription)
            XCTFail("시뮬레이터 앨범에 합성 테스트 사진이 필요합니다.")
            return
        }
        photo.tap()
        let add = app.buttons["Add"]
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        XCTAssertTrue(app.buttons["사진 1 삭제"].waitForExistence(timeout: 15))
        capture("photo-editor")
        app.buttons["저장"].tap()
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.tap()
        XCTAssertTrue(app.buttons["첨부 사진 1 보기"].waitForExistence(timeout: 5))
        app.buttons["첨부 사진 1 보기"].tap()
        XCTAssertTrue(app.navigationBars["첨부 사진"].waitForExistence(timeout: 5))
        capture("photo-preview")
        app.buttons["닫기"].tap()
        app.terminate()
        app.launch()
        app.tabBars.buttons["가게"].tap()
        app.buttons[name].tap()
        app.collectionViews.buttons.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch.tap()
        XCTAssertTrue(app.buttons["첨부 사진 1 보기"].waitForExistence(timeout: 5))
        app.buttons["기록 수정"].tap()
        app.buttons["사진 1 삭제"].tap()
        app.buttons["저장"].tap()
        XCTAssertTrue(app.buttons["첨부 사진 1 보기"].waitForNonExistence(timeout: 5))
    }

    @MainActor private func waitForMap(_ map: XCUIElement) {
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", "지도 준비 완료"), object: map)], timeout: 15), .completed)
    }
    @MainActor private func addRestaurant(_ app: XCUIApplication, name: String, coordinates: Bool) {
        app.tabBars.buttons["가게"].tap()
        app.buttons["가게 추가"].firstMatch.tap()
        app.textFields["가게 이름"].tap()
        app.textFields["가게 이름"].typeText(name)
        if coordinates { enterCoordinates(app) }
        app.buttons["저장"].tap()
        // Repeated QA runs retain sample records; the alphabetical list may span several screens.
        for _ in 0..<16 {
            if app.buttons[name].isHittable { break }
            app.swipeUp()
        }
    }
    @MainActor private func enterCoordinates(_ app: XCUIApplication) {
        // Coordinates are set only through the map picker now (no manual latitude/longitude fields).
        app.buttons["지도에서 위치 지정"].tap()
        let map = app.otherElements["가게 위치 선택 지도"]
        XCTAssertTrue(map.waitForExistence(timeout: 5))
        map.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        app.buttons["이 위치 사용"].tap()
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
        for _ in 0..<20 {
            if app.buttons[name].isHittable { break }
            app.swipeUp()
        }
        app.buttons[name].tap()
        app.buttons["모의 진입"].tap()
    }
    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIApplication().screenshot())
        attachment.name = name; attachment.lifetime = .keepAlways
        add(attachment)
    }
}

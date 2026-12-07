import XCTest

final class MobileFlowTests: XCTestCase {
    @MainActor
    func testSocialProfileGateUnlocksNearbyAndMessages() async throws {
        continueAfterFailure = false
        let origin = "http://127.0.0.1:18786"
        let url = try XCTUnwrap(URL(string: origin + "/fixture/reset?case=incomplete-social"))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let fixture = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: String])
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-token-fixture", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        app.launchEnvironment["DOGIOS_API_BASE_URL"] = origin
        app.launchEnvironment["DOGIOS_UI_TEST_TOKEN_FIXTURE_PATH"] = try XCTUnwrap(fixture["fixture_path"])
        app.launch()
        defer { app.terminate() }

        let tabs = app.tabBars.buttons
        XCTAssertTrue(tabs["宠物"].waitForExistence(timeout: 15))
        tabs["附近"].tap()
        XCTAssertTrue(app.textFields["socialNameInput"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["saveSocialProfile"].isEnabled)
        tabs["订单"].tap()
        XCTAssertTrue(app.navigationBars["我的订单"].waitForExistence(timeout: 10))
        tabs["消息"].tap()
        XCTAssertTrue(app.textFields["socialNameInput"].waitForExistence(timeout: 10))
        capture("social-profile-gate")
        completeProfile(in: app)
        let peer = app.buttons["contact-fixture-social-peer"]
        XCTAssertTrue(peer.waitForExistence(timeout: 15))
        XCTAssertTrue(peer.label.contains("测试邻居"))
        capture("social-messages-unlocked")
        tabs["附近"].tap()
        let chooseRegion = app.buttons["chooseRegion"]
        XCTAssertTrue(chooseRegion.waitForExistence(timeout: 10))
        reveal(chooseRegion, in: app)
        chooseRegion.tap()
        XCTAssertTrue(app.buttons["confirmRegion"].waitForExistence(timeout: 10))
        app.buttons["取消"].tap()
        XCTAssertTrue(chooseRegion.waitForExistence(timeout: 10))
        tabs["我的"].tap()
        XCTAssertTrue(app.staticTexts["Fixture Neighbor"].waitForExistence(timeout: 10))
        tabs["消息"].tap()
        XCTAssertTrue(peer.waitForExistence(timeout: 10))
    }

    @MainActor
    func testRealBackendFlow() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let origin = ProcessInfo.processInfo.environment["DOGIOS_UI_TEST_API_ORIGIN"] ?? "http://127.0.0.1:18766"
        let url = try XCTUnwrap(URL(string: origin))
        XCTAssertTrue(["127.0.0.1", "localhost", "::1"].contains(url.host ?? ""), "Use the local UI acceptance backend")
        app.launchEnvironment["DOGIOS_API_BASE_URL"] = origin
        app.launchArguments += ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN", "-ui-test-reset-session"]
        app.launch()
        login("ios-ui-owner@example.test", in: app)
        let modelReady = app.staticTexts["modelReady"].waitForExistence(timeout: 30)
        capture("00-model-status")
        continueAfterFailure = true
        XCTAssertTrue(modelReady, "Real GLB renderer must signal ready")
        continueAfterFailure = false
        capture("01-pet-home-golden")
        let asset = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "asset-image-")).firstMatch
        reveal(asset, in: app)
        XCTAssertTrue(asset.waitForExistence(timeout: 15))
        capture("02-private-gallery")
        for tile in app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH %@", "asset-")).allElementsBoundByIndex {
            XCTAssertGreaterThanOrEqual(tile.frame.minX, 15)
            XCTAssertLessThanOrEqual(tile.frame.maxX, app.frame.maxX - 15)
        }
        asset.tap()
        XCTAssertTrue(app.images["privateAssetImage"].waitForExistence(timeout: 20))
        capture("03-private-image")
        app.buttons["完成"].tap()
        app.tabBars.buttons["附近"].tap()
        if app.textFields["socialNameInput"].waitForExistence(timeout: 3) {
            completeProfile(in: app)
        }
        let map = app.descendants(matching: .any).matching(identifier: "nearbyMap").firstMatch
        XCTAssertTrue(map.waitForExistence(timeout: 15))
        capture("04-nearby-map")
        app.tabBars.buttons["消息"].tap()
        let accept = app.buttons["接受"]
        if accept.waitForExistence(timeout: 8) { accept.firstMatch.tap() }
        let contact = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "contact-")).firstMatch
        XCTAssertTrue(contact.waitForExistence(timeout: 15))
        capture("05-contacts")
        contact.tap()
        let input = app.textFields["messageInput"]
        XCTAssertTrue(input.waitForExistence(timeout: 10))
        let invitation = "Walk " + String(UUID().uuidString.prefix(8))
        input.tap(); input.typeText(invitation)
        app.buttons["sendMessage"].tap()
        XCTAssertTrue(app.staticTexts[invitation].waitForExistence(timeout: 20))
        capture("06-chat")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(app.staticTexts["userIdentifier"].waitForExistence(timeout: 15))
        let firstUserID = app.staticTexts["userIdentifier"].label
        capture("07-account")
        let logout = app.buttons["logout"]
        reveal(logout, in: app)
        logout.tap()
        XCTAssertTrue(app.buttons["confirmLogout"].waitForExistence(timeout: 8))
        app.buttons["confirmLogout"].firstMatch.tap()
        XCTAssertTrue(app.textFields["emailInput"].waitForExistence(timeout: 15))
        XCTAssertFalse(app.images["privateAssetImage"].exists)
        capture("08-logged-out")

        login("ios-data-b@example.test", in: app)
        let emptyAlbum = app.staticTexts["暂无已保存的作品"]
        reveal(emptyAlbum, in: app)
        XCTAssertTrue(emptyAlbum.exists)
        XCTAssertFalse(asset.exists, "The previous account's private photo must be cleared")
        app.tabBars.buttons["我的"].tap()
        let otherID = app.staticTexts["userIdentifier"]
        XCTAssertTrue(otherID.waitForExistence(timeout: 10))
        XCTAssertNotEqual(firstUserID, otherID.label)
    }

    @MainActor private func login(_ address: String, in app: XCUIApplication) {
        let email = app.textFields["emailInput"]
        XCTAssertTrue(email.waitForExistence(timeout: 10))
        email.tap(); email.typeText(address)
        app.buttons["sendCode"].tap()
        let verify = app.buttons["verifyLogin"]
        XCTAssertTrue(verify.waitForExistence(timeout: 20))
        XCTAssertTrue(verify.isEnabled, "The isolated backend supplies a test verification code")
        verify.tap()
        XCTAssertTrue(app.tabBars.buttons["宠物"].waitForExistence(timeout: 20))
    }

    @MainActor private func completeProfile(in app: XCUIApplication) {
        let name = app.textFields["socialNameInput"]
        name.tap()
        name.typeText("Fixture Neighbor\n")
        let avatar = app.buttons["defaultAvatar-dog"]
        reveal(avatar, in: app)
        avatar.tap()
        let save = app.buttons["saveSocialProfile"]
        reveal(save, in: app)
        XCTAssertTrue(save.isEnabled)
        save.tap()
    }

    @MainActor private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        // Keep swipes outside the map or model, which handle pan gestures themselves.
        for _ in 0..<8 {
            if element.exists && element.isHittable {
                let center = CGPoint(x: element.frame.midX, y: element.frame.midY)
                if app.frame.contains(center) { return }
            }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.78))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.28))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
        XCTAssertTrue(element.isHittable)
    }

    @MainActor private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

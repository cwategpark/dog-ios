import XCTest

/// Isolated synthetic acceptance only. Requires qa/fixture_server.py on Mac localhost.
/// Uses the existing DEBUG simulator fixture -> InMemoryTokenStore path, never Keychain.
final class WebsiteAccountSyncTests: XCTestCase {
    private let fixtureOrigin = "http://127.0.0.1:18786"
    private var launchedApp: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        launchedApp?.terminate()
        launchedApp = nil
    }

    func testNormalLogisticsShowsWebsiteOrderAndBothShipmentsWithoutShopping() throws {
        let app = try launchFixture("normal")
        try openLogistics(app)
        let entry = element("logisticsOrder", in: app)
        XCTAssertTrue(entry.waitForExistence(timeout: 15))
        XCTAssertFalse(element("websiteCustomerAccount", in: app).exists)
        capture("website-orders-list")
        entry.tap()
        XCTAssertTrue(app.navigationBars["订单详情"].waitForExistence(timeout: 10))
        let order = app.staticTexts["订单 #FIXTURE-1001"]
        XCTAssertTrue(order.waitForExistence(timeout: 15))
        capture("website-order-detail")
        XCTAssertTrue(app.staticTexts["部分商品已发货"].exists)
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "隔离测试宠物玩具")).firstMatch.exists)
        for label in ["包裹 1 · 运输中", "运单号：FIXTURE-TRACK-001", "包裹 2 · 已送达", "运单号：FIXTURE-TRACK-002"] {
            let text = app.staticTexts[label].firstMatch
            reveal(text, in: app)
            XCTAssertTrue(text.exists, "Expected synthetic shipment detail: \(label)")
        }
        XCTAssertFalse(element("logisticsEmpty", in: app).exists)
        XCTAssertFalse(element("logisticsUnavailable", in: app).exists)
        assertNoShopping(in: app)
        capture("synthetic-website-logistics-normal")
    }

    func testEmptyLogisticsIsDistinctFromUnavailable() throws {
        let app = try launchFixture("empty")
        try openLogistics(app)
        XCTAssertTrue(app.staticTexts["暂无网站订单"].waitForExistence(timeout: 15))
        XCTAssertTrue(element("logisticsEmpty", in: app).exists)
        XCTAssertFalse(element("logisticsUnavailable", in: app).exists)
        XCTAssertFalse(app.staticTexts["订单暂时无法同步"].exists)
        XCTAssertFalse(element("logisticsOrder", in: app).exists)
        assertNoShopping(in: app)
        capture("synthetic-website-logistics-empty")
    }

    func testUnconfiguredLogisticsShowsUnavailableAndNeverEmptyHistory() throws {
        let app = try launchFixture("unavailable")
        try openLogistics(app)
        XCTAssertTrue(app.staticTexts["订单暂时无法同步"].waitForExistence(timeout: 15))
        XCTAssertTrue(element("logisticsUnavailable", in: app).exists)
        XCTAssertFalse(element("logisticsEmpty", in: app).exists)
        XCTAssertFalse(app.staticTexts["暂无网站订单"].exists)
        XCTAssertFalse(element("logisticsOrder", in: app).exists)
        XCTAssertTrue(app.buttons["重试"].exists)
        XCTAssertTrue(element("websiteCustomerAccount", in: app).exists)
        assertNoShopping(in: app)
        capture("synthetic-website-logistics-unavailable")
    }

    func testPublishedStoryOpensAndReturnsToAccount() throws {
        let app = try launchFixture("normal", stories: "published")
        app.tabBars.buttons["我的"].tap()
        let stories = app.buttons["websiteProductStories"]
        reveal(stories, in: app)
        stories.tap()
        closeWebsite(in: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(stories.isHittable)
    }

    func testUnpublishedStoryOffersWebsiteAndReturnsToAccount() throws {
        let app = try launchFixture("normal", stories: "unpublished")
        app.tabBars.buttons["我的"].tap()
        let stories = app.buttons["websiteProductStories"]
        reveal(stories, in: app)
        stories.tap()
        let alert = app.alerts["商品故事"]
        XCTAssertTrue(alert.staticTexts["商品故事尚未上线。"].waitForExistence(timeout: 10))
        alert.buttons["打开 Wagelpaw 官网"].tap()
        closeWebsite(in: app)
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        XCTAssertTrue(stories.isHittable)
    }

    func testWebsiteStudioOpensAndReturnsToPetProfile() throws {
        let app = try launchFixture("normal")
        let studio = app.buttons["websitePetStudio"]
        reveal(studio, in: app)
        XCTAssertTrue(studio.isHittable)
        studio.tap()
        closeWebsite(in: app)
        XCTAssertTrue(app.tabBars.buttons["订单"].waitForExistence(timeout: 10))
        XCTAssertTrue(studio.exists)
    }

    func testPetNamesUploadedPhotoAndTextGeneratedModelStayInAccount() throws {
        guard ProcessInfo.processInfo.environment["DOGIOS_RUN_WEBSITE_SYNC_ASSETS_UI"] == "1" else {
            throw XCTSkip("Optional asset preview acceptance; enable DOGIOS_RUN_WEBSITE_SYNC_ASSETS_UI=1")
        }
        let app = try launchFixture("normal")
        let firstPet = app.buttons["pet-" + String(repeating: "a", count: 32)]
        let secondPet = app.buttons["pet-" + String(repeating: "b", count: 32)]
        XCTAssertTrue(firstPet.waitForExistence(timeout: 15))
        XCTAssertTrue(firstPet.label.contains("团子"))
        XCTAssertTrue(secondPet.label.contains("麻薯"))
        capture("website-pet-profile")
        XCTAssertTrue(app.staticTexts["专属宠物模型"].firstMatch.waitForExistence(timeout: 20),
                      "text-generated models must receive the personal-model title")
        let photoID = "asset-image-" + String(repeating: "1", count: 32)
        let modelID = "asset-model-" + String(repeating: "2", count: 32)
        let uploadFilter = app.segmentedControls.buttons["上传照片"].firstMatch
        reveal(uploadFilter, in: app)
        XCTAssertTrue(uploadFilter.isHittable)
        uploadFilter.tap()
        let photo = app.buttons[photoID].firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 10))
        reveal(photo, in: app)
        XCTAssertFalse(app.buttons[modelID].exists)
        XCTAssertFalse(app.buttons["asset-image-" + String(repeating: "3", count: 32)].exists,
                       "Generated previews must not appear under original uploads")
        XCTAssertFalse(app.buttons["asset-image-" + String(repeating: "4", count: 32)].exists,
                       "Generated photos must not be passed off as original uploads")
        photo.tap()
        XCTAssertTrue(app.images["privateAssetImage"].waitForExistence(timeout: 15),
                      "Private upload must open through the authenticated download")
        XCTAssertTrue(app.navigationBars["上传照片"].exists)
        assertNoShopping(in: app)
        capture("synthetic-private-upload-preview")
    }

    func testWebsitePreviewAppearsInAllAndPreviewGalleryWithPrivateDownload() throws {
        guard ProcessInfo.processInfo.environment["DOGIOS_RUN_WEBSITE_SYNC_ASSETS_UI"] == "1" else {
            throw XCTSkip("Optional asset preview acceptance; enable DOGIOS_RUN_WEBSITE_SYNC_ASSETS_UI=1")
        }
        let app = try launchFixture("normal")
        let previewID = "asset-image-" + String(repeating: "3", count: 32)
        let photoID = "asset-image-" + String(repeating: "1", count: 32)
        let modelID = "asset-model-" + String(repeating: "2", count: 32)
        let preview = app.buttons[previewID].firstMatch
        let previewFilter = app.segmentedControls.buttons["预览图片"].firstMatch
        reveal(preview, in: app)
        XCTAssertTrue(preview.isHittable, "Saved website previews must be visible in All")
        for _ in 0..<6 where !previewFilter.isHittable { app.swipeDown() }
        XCTAssertTrue(previewFilter.isHittable)
        previewFilter.tap()
        XCTAssertTrue(preview.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons[photoID].exists)
        XCTAssertFalse(app.buttons[modelID].exists)
        reveal(preview, in: app)
        preview.tap()
        XCTAssertTrue(app.images["privateAssetImage"].waitForExistence(timeout: 15),
                      "Generated previews must open through the authenticated image download")
        XCTAssertTrue(app.navigationBars["商品预览"].exists)
        assertNoShopping(in: app)
        capture("synthetic-private-product-preview")
    }

    func testOptionalDarkLargeTextAndLandscapeLogisticsRemainsNavigable() throws {
        guard ProcessInfo.processInfo.environment["DOGIOS_RUN_WEBSITE_SYNC_LAYOUT_UI"] == "1" else {
            throw XCTSkip("Optional layout acceptance; enable DOGIOS_RUN_WEBSITE_SYNC_LAYOUT_UI=1")
        }
        let device = XCUIDevice.shared
        let previousAppearance = device.appearance
        device.appearance = .dark
        defer { device.appearance = previousAppearance }
        let app = try launchFixture("normal", extraArguments: [
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"
        ])
        XCTAssertEqual(device.appearance, .dark)
        app.tabBars.buttons["我的"].tap()
        let entry = element("websiteLogistics", in: app)
        reveal(entry, in: app)
        entry.tap()
        XCTAssertTrue(element("logisticsOrder", in: app).waitForExistence(timeout: 15))
        capture("synthetic-logistics-dark-accessibility-xxxl")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        XCTAssertTrue(app.navigationBars["我的订单"].exists)
        capture(app.frame.width > app.frame.height ? "synthetic-logistics-landscape" : "synthetic-logistics-portrait")
        let back = app.navigationBars["我的订单"].buttons.element(boundBy: 0)
        XCTAssertTrue(back.isHittable)
        back.tap()
        XCTAssertTrue(app.navigationBars["我的"].waitForExistence(timeout: 10))
        assertNoShopping(in: app)
    }

    private func closeWebsite(in app: XCUIApplication) {
        let done = app.buttons.matching(NSPredicate(
            format: "label IN %@ OR identifier == %@",
            ["Done", "完成", "Close", "关闭"], "Done"
        )).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 15))
        done.tap()
    }

    private func launchFixture(_ name: String, extraArguments: [String] = [], stories: String? = nil) throws -> XCUIApplication {
        let fixturePath = try resetFixture(name)
        XCTAssertEqual(URL(fileURLWithPath: fixturePath).lastPathComponent, ".pet-model-ui-token.private.json")
        let app = XCUIApplication()
        app.launchArguments = ["-ui-test-token-fixture"] + extraArguments
        app.launchEnvironment["DOGIOS_API_BASE_URL"] = fixtureOrigin
        app.launchEnvironment["DOGIOS_UI_TEST_STORIES"] = stories
        app.launchEnvironment["DOGIOS_UI_TEST_TOKEN_FIXTURE_PATH"] = fixturePath
        launchedApp = app
        app.launch()
        XCTAssertTrue(app.tabBars.buttons["我的"].waitForExistence(timeout: 20),
                      "Synthetic authenticated account did not reach the app tabs")
        assertNoShopping(in: app)
        return app
    }

    private func openLogistics(_ app: XCUIApplication) throws {
        let tab = app.tabBars.buttons["订单"]
        XCTAssertTrue(tab.waitForExistence(timeout: 10))
        tab.tap()
        XCTAssertTrue(app.navigationBars["我的订单"].waitForExistence(timeout: 10))
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func reveal(_ target: XCUIElement, in app: XCUIApplication) {
        // Swipe at the edge, outside the 3D viewer's orbit gesture region.
        for _ in 0..<8 {
            if target.exists && target.isHittable { return }
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.78))
            let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.25))
            start.press(forDuration: 0.05, thenDragTo: end)
        }
    }

    private func assertNoShopping(in app: XCUIApplication) {
        for title in ["购物", "购物车", "商城", "立即购买", "加入购物车", "Buy now", "Cart", "Shop"] {
            XCTAssertFalse(app.tabBars.buttons[title].exists, "Shopping tab must not exist: \(title)")
            XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label == %@", title)).firstMatch.exists,
                           "Shopping action must not exist: \(title)")
        }
    }

    private func resetFixture(_ name: String) throws -> String {
        let url = try XCTUnwrap(URL(string: fixtureOrigin + "/fixture/reset?case=" + name))
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 8
        let done = expectation(description: "Reset isolated synthetic website fixture")
        let result = FixtureRequestResult()
        URLSession.shared.dataTask(with: request) { data, response, error in
            result.complete(data: data, status: (response as? HTTPURLResponse)?.statusCode, error: error)
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 10)
        if let error = result.error { throw error }
        XCTAssertEqual(result.status, 200, "Start qa/fixture_server.py on the Mac before running this class")
        let data = try XCTUnwrap(result.data)
        let value = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertTrue((value["notice"] as? String)?.contains("TEST STUB") == true)
        return try XCTUnwrap(value["fixture_path"] as? String)
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

private final class FixtureRequestResult: @unchecked Sendable {
    private let lock = NSLock()
    private var storedData: Data?
    private var storedStatus: Int?
    private var storedError: Error?
    var data: Data? { lock.lock(); defer { lock.unlock() }; return storedData }
    var status: Int? { lock.lock(); defer { lock.unlock() }; return storedStatus }
    var error: Error? { lock.lock(); defer { lock.unlock() }; return storedError }
    func complete(data: Data?, status: Int?, error: Error?) {
        lock.lock(); defer { lock.unlock() }
        storedData = data; storedStatus = status; storedError = error
    }
}

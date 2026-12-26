import XCTest

final class MockUISmokeTests: XCTestCase {
    enum InitialScreen: String {
        case home
        case messages
        case marketplace
        case grade
        case profile
        case schedule
    }

    private var appUnderTest: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        // A terminated app cannot provide screenshot data; only capture a live failure screen.
        if let app = appUnderTest, app.state != .notRunning, let run = testRun, !run.hasSucceeded {
            attachScreenshot(app, name: "failure-screen")
            attachHierarchy(app, name: "failure-accessibility-tree")
        }
        appUnderTest = nil
    }

    func testDesignPreviewScreenshotsInLightAndDark() throws {
        let screens: [(name: String, screen: InitialScreen?, readyElement: (XCUIApplication) -> XCUIElement)] = [
            ("login", nil, { $0.textFields["login.username"] }),
            ("home", .home, { $0.buttons["home.entry.grade"] }),
            ("schedule", .schedule, { $0.navigationBars.firstMatch }),
            ("grade", .grade, { $0.staticTexts["grade.course.grade_2526_01"] }),
            ("messages", .messages, { $0.buttons["social.conversation.1"] }),
            ("profile", .profile, { $0.buttons["profile.stats.following"] })
        ]

        for appearance in ["light", "dark"] {
            for entry in screens {
                let app = launchApp(
                    authenticated: entry.screen != nil,
                    initialScreen: entry.screen,
                    appearance: appearance
                )
                XCTAssertTrue(entry.readyElement(app).waitForExistence(timeout: 10), "\(entry.name) not ready")
                waitForIdleContent()
                attachScreenshot(app, name: "design-preview-\(entry.name)-\(appearance)")
                app.terminate()
            }
        }
    }

    func testMockLoginShowsHomeEntries() throws {
        let app = launchApp()

        loginAsMockUser(app)

        XCTAssertTrue(app.buttons["home.entry.grade"].waitForExistence(timeout: 5))
        scrollToVisible(app.buttons["home.entry.marketplace"], in: app)
        XCTAssertTrue(app.buttons["home.entry.marketplace"].exists)
    }

    func testHomeTodayCoursesPrecedesServicesAndOpensSchedule() throws {
        let app = launchApp(authenticated: true, initialScreen: .home)
        let today = app.otherElements["home.todayCourses"]
        let schedule = app.buttons["home.todayCourses.schedule"]
        let grade = app.buttons["home.entry.grade"]
        XCTAssertTrue(today.waitForExistence(timeout: 10))
        XCTAssertTrue(schedule.waitForExistence(timeout: 10))
        XCTAssertTrue(grade.waitForExistence(timeout: 10))
        XCTAssertLessThan(today.frame.minY, grade.frame.minY)
        waitForIdleContent()
        attachScreenshot(app, name: "home-today-courses-before-services")
        schedule.tap()
        XCTAssertTrue(app.navigationBars["我的课程表"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["第 6 周"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["home.todayCourses.schedule"].exists)
        attachScreenshot(app, name: "home-today-courses-open-schedule")
    }

    func testHomeChecklistOpensDelivery() throws {
        let app = launchApp(authenticated: true, initialScreen: .home)
        let delivery = app.buttons["home.todo.delivery"]
        XCTAssertTrue(delivery.waitForExistence(timeout: 10))
        scrollToVisible(delivery, in: app)
        delivery.tap()
        XCTAssertTrue(app.navigationBars["我的跑腿"].waitForExistence(timeout: 10))
        attachScreenshot(app, name: "home-checklist-delivery-destination")
    }

    /// Opens every entry of the home directory once and keeps a picture of its page.
    func testHomeDirectoryOpensEveryEntry() throws {
        let app = launchApp(authenticated: true, initialScreen: .home)
        let groups: [(title: String, entryIDs: [String])] = [
            ("学业", ["schedule", "grade", "cet", "graduateExam", "pe", "evaluate", "spare", "library"]),
            ("生活服务", ["card", "electricity", "yellow_page", "delivery", "marketplace", "lost_found"]),
            ("校园社交", ["topic", "express", "secret", "dating", "photograph"])
        ]
        for group in groups {
            XCTAssertTrue(app.staticTexts[group.title].waitForExistence(timeout: 10), group.title)
            for id in group.entryIDs {
                let entry = app.buttons["home.entry.\(id)"]
                scrollToVisible(entry, in: app)
                entry.tap()
                waitForDisappearance(entry)
                waitForIdleContent()
                attachScreenshot(app, name: "page-\(id)")
                app.navigationBars.buttons.element(boundBy: 0).tap()
                XCTAssertTrue(entry.waitForExistence(timeout: 10), id)
            }
        }
    }

    func testHomeSearchFindsAnEntry() throws {
        let app = launchApp(authenticated: true, initialScreen: .home)
        let search = app.textFields["home.search"]
        scrollToVisible(search, in: app)
        search.tap()
        search.typeText("电费")
        let result = app.buttons["home.entry.electricity"]
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        waitForIdleContent()
        XCTAssertTrue(result.isHittable, "The keyboard must not cover the results")
        waitForDisappearance(app.buttons["home.entry.grade"])
        attachScreenshot(app, name: "home-search")
    }

    /// Every account page has one entry, in settings.
    func testSettingsOpensEveryEntry() throws {
        let app = launchApp(authenticated: true, initialScreen: .profile)
        let settings = app.buttons["profile.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        XCTAssertTrue(app.navigationBars["设置"].waitForExistence(timeout: 5))
        waitForIdleContent()
        attachScreenshot(app, name: "page-settings")
        let entries = [
            "appearance", "privacy", "campusCredential", "bindPhone", "bindEmail",
            "loginRecord", "downloadData", "feedback", "deleteAccount"
        ]
        for id in entries {
            let entry = app.buttons["settings.entry.\(id)"]
            scrollToVisible(entry, in: app)
            entry.tap()
            waitForDisappearance(entry)
            waitForIdleContent()
            attachScreenshot(app, name: "page-settings-\(id)")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(entry.waitForExistence(timeout: 5), id)
        }
        scrollToVisible(app.buttons["settings.logout"], in: app)
    }

    func testHomeLargeTypeInLightAndDarkKeepsScheduleAndServicesReachable() throws {
        for appearance in ["light", "dark"] {
            let app = launchApp(authenticated: true, initialScreen: .home, appearance: appearance, fontScaleStep: 3)
            let schedule = app.buttons["home.todayCourses.schedule"]
            XCTAssertTrue(schedule.waitForExistence(timeout: 10))
            XCTAssertTrue(schedule.isHittable)
            waitForIdleContent()
            attachScreenshot(app, name: "design-preview-home-\(appearance)-large-type")
            for id in ["card", "grade", "library", "delivery"] {
                scrollToVisible(app.buttons["home.entry.\(id)"], in: app)
            }
            attachScreenshot(app, name: "home-directory-\(appearance)-large-type")
            app.terminate()
        }
    }

    func testMessagesTabsShowChatsInteractionsAndNotices() throws {
        let app = launchApp(authenticated: true, initialScreen: .messages)

        XCTAssertTrue(app.buttons["social.conversation.1"].waitForExistence(timeout: 10))
        tab("互动", in: app).tap()
        XCTAssertTrue(app.buttons["messages.interaction.msg_interaction_001"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "messages-interactions")
        tab("通知", in: app).tap()
        XCTAssertTrue(app.staticTexts["messages.section.system"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "messages-notices")
        scrollToVisible(app.staticTexts["messages.section.news"], in: app)
    }

    func testMockMarketplaceFlowShowsDetailAndPublishEntry() throws {
        let app = launchApp(authenticated: true, initialScreen: .marketplace)

        XCTAssertTrue(app.buttons["marketplace.item.market_001"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["marketplace.publishEntry"].waitForExistence(timeout: 5))

        app.buttons["marketplace.item.market_001"].tap()

        XCTAssertTrue(app.staticTexts["marketplace.detail.description"].waitForExistence(timeout: 5))

        app.buttons["report.open"].tap()
        XCTAssertTrue(app.navigationBars["举报内容"].waitForExistence(timeout: 5))
        waitForIdleContent()
        attachScreenshot(app, name: "report-sheet")
        app.buttons["report.submit"].tap()
        let thanks = app.alerts.firstMatch
        XCTAssertTrue(thanks.waitForExistence(timeout: 5))
        thanks.buttons["知道了"].tap()

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons["marketplace.publishEntry"].waitForExistence(timeout: 5))
        app.buttons["marketplace.publishEntry"].tap()

        XCTAssertTrue(app.staticTexts["marketplace.publish.images"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["marketplace.publish.submit"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["marketplace.publish.submit"].isEnabled)
    }

    func testMockGradeEntryLoadsAcademicContent() throws {
        let app = launchApp(authenticated: true, initialScreen: .grade)

        XCTAssertTrue(app.segmentedControls["grade.yearPicker"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["grade.course.grade_2526_01"].waitForExistence(timeout: 5))
    }

    func testProfileHeaderStatsAndPrivacyEntriesInHongKongLocale() throws {
        let app = launchApp(authenticated: true, initialScreen: .profile, locale: "zh-HK")
        let following = app.buttons["profile.stats.following"]
        XCTAssertTrue(following.waitForExistence(timeout: 5))
        XCTAssertTrue(following.isHittable)
        XCTAssertTrue(app.buttons["profile.stats.followers"].isHittable)
        XCTAssertTrue(app.buttons["profile.stats.friends"].isHittable)
        XCTAssertFalse(app.buttons["privacy.dmPolicy"].exists)
        XCTAssertFalse(app.buttons["privacy.blockList"].exists)
        attachScreenshot(app, name: "profile-header-social-stats-hk")
        app.buttons["profile.settings"].tap()
        scrollToVisible(app.buttons["settings.entry.privacy"], in: app)
        XCTAssertTrue(app.buttons["settings.entry.privacy"].label.contains("私隱設定"))
        app.buttons["settings.entry.privacy"].tap()
        XCTAssertTrue(app.navigationBars["私隱設定"].waitForExistence(timeout: 5))
        scrollToVisible(app.buttons["privacy.dmPolicy"], in: app)
        XCTAssertTrue(app.buttons["privacy.blockList"].exists)
        attachScreenshot(app, name: "privacy-grouped-social-entries-hk")
        app.buttons["privacy.dmPolicy"].tap()
        XCTAssertTrue(app.navigationBars["邊啲人可以私訊我"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        scrollToVisible(app.buttons["privacy.blockList"], in: app)
        app.buttons["privacy.blockList"].tap()
        XCTAssertTrue(app.navigationBars["黑名單"].waitForExistence(timeout: 5))
    }

    func testAllLanguageSwitchesUpdateAppearanceWithoutLeavingTheScreen() throws {
        let app = launchApp(authenticated: true, initialScreen: .profile, locale: "en")
        app.buttons["profile.settings"].tap()
        app.buttons["settings.entry.appearance"].tap()
        XCTAssertTrue(app.navigationBars["Interface & Appearance"].waitForExistence(timeout: 5))
        let languages = [
            ("zh-CN", "界面和外观"), ("zh-HK", "介面同外觀"), ("zh-TW", "介面和外觀"),
            ("en", "Interface & Appearance"), ("ja", "インターフェースと外観"), ("ko", "인터페이스 및 외관")
        ]
        for (locale, title) in languages {
            let option = app.buttons["appearance.language.\(locale)"]
            scrollToVisible(option, in: app)
            option.tap()
            XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 5), locale)
            XCTAssertTrue(app.buttons["appearance.language.\(locale)"].exists, "Language switch must keep this screen open")
            attachScreenshot(app, name: "appearance-language-\(locale)")
        }
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["설정"].waitForExistence(timeout: 5))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["프로필"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["광저우, 광둥, 중국"].waitForExistence(timeout: 5), "Saved location must follow the current language after returning from Appearance")
        XCTAssertTrue(app.staticTexts["산터우, 광둥, 중국"].waitForExistence(timeout: 5), "Saved hometown must follow the current language without changing codes")
        attachScreenshot(app, name: "profile-system-region-after-language-switch-ko")
    }

    /// A tab also reads out its unread count.
    private func tab(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    func scrollToVisible(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<8 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable, "Expected visible element: \(element.identifier)")
    }

    func testChatSystemPhotoPickerPreviewRemoveSendViewAndLeaveCleanup() throws {
        let app = launchApp(authenticated: true, initialScreen: .messages)
        openMockChat(app)

        selectPhotoUsingSystemPicker(app)
        attachScreenshot(app, name: "chat-selected-photo-preview")
        XCTAssertTrue(app.buttons["social.chat.send"].isEnabled)
        app.buttons["social.chat.removeImage"].tap()
        waitForDisappearance(app.images["social.chat.draftImage"])
        XCTAssertFalse(app.buttons["social.chat.send"].isEnabled)
        XCTAssertEqual(ownImageButtons(app).count, 0)

        selectPhotoUsingSystemPicker(app)
        app.buttons["social.chat.send"].tap()
        let sentImage = ownImageButtons(app).firstMatch
        XCTAssertTrue(sentImage.waitForExistence(timeout: 10))
        let clientID = clientMessageID(from: sentImage)
        waitForDelivery(app, clientID: clientID, label: "已发送")
        XCTAssertEqual(sentImage.value as? String, "480 × 320")
        XCTAssertEqual(ownImageButtons(app).count, 1)
        XCTAssertFalse(app.images["social.chat.draftImage"].exists)
        attachScreenshot(app, name: "chat-image-sent")
        verifyImageViewer(app, imageButton: sentImage, name: "chat-sent-image-viewer")

        // Leave an actual picker-produced draft, then use the native Back action.
        selectPhotoUsingSystemPicker(app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        openMockChat(app)
        XCTAssertFalse(app.images["social.chat.draftImage"].exists)
        XCTAssertFalse(app.buttons["social.chat.send"].isEnabled)
        XCTAssertEqual(ownImageButtons(app).count, 1, "Committed history survives; the draft is cleared")
        attachScreenshot(app, name: "chat-draft-cleared-after-return")
    }

    func testChatSystemPhotoPickerFailedImageRetryKeepsOneMessage() throws {
        let app = launchApp(
            authenticated: true, initialScreen: .messages, failFirstImageSend: true
        )
        openMockChat(app)
        selectPhotoUsingSystemPicker(app)
        sendImageExpectingFailure(app)

        let failedImage = ownImageButtons(app).firstMatch
        let originalImageIdentifier = failedImage.identifier
        let clientID = clientMessageID(from: failedImage)
        waitForDelivery(app, clientID: clientID, label: "失败")
        attachScreenshot(app, name: "chat-image-send-failed")
        verifyImageViewer(app, imageButton: failedImage, name: "chat-failed-local-image-viewer")

        let retry = app.buttons["social.chat.retry.\(clientID)"]
        XCTAssertTrue(retry.waitForExistence(timeout: 5))
        retry.tap()
        waitForDelivery(app, clientID: clientID, label: "已发送")
        XCTAssertTrue(app.buttons[originalImageIdentifier].exists, "Retry retains the original clientMessageId")
        XCTAssertEqual(ownImageButtons(app).count, 1, "Retry must replace the failed bubble")
        XCTAssertFalse(retry.exists)
        verifyImageViewer(app, imageButton: ownImageButtons(app).firstMatch, name: "chat-retried-image-viewer")
        attachScreenshot(app, name: "chat-image-retry-succeeded")
    }

    func testChatLogoutClearsPickerDraftAndFailedLocalImage() throws {
        let app = launchApp(
            authenticated: true, initialScreen: .messages, failFirstImageSend: true
        )
        openMockChat(app)
        selectPhotoUsingSystemPicker(app)
        sendImageExpectingFailure(app)
        let failedClientID = clientMessageID(from: ownImageButtons(app).firstMatch)
        waitForDelivery(app, clientID: failedClientID, label: "失败")
        selectPhotoUsingSystemPicker(app)
        attachScreenshot(app, name: "chat-failed-message-and-unsent-draft-before-logout")

        // This test-only shortcut calls the normal AuthManager.logout/session cleanup.
        app.buttons["social.chat.testLogout"].tap()
        XCTAssertTrue(app.textFields["login.username"].waitForExistence(timeout: 10))
        loginAsMockUser(app, expectedEntry: "social.conversation.1")
        openMockChat(app)
        XCTAssertFalse(app.images["social.chat.draftImage"].exists)
        XCTAssertEqual(ownImageButtons(app).count, 0)
        XCTAssertFalse(app.buttons["social.chat.retry.\(failedClientID)"].exists)
        XCTAssertFalse(app.buttons["social.chat.send"].isEnabled)
        attachScreenshot(app, name: "chat-local-images-cleared-after-logout-and-login")
    }

    private func openMockChat(_ app: XCUIApplication) {
        let conversation = app.buttons["social.conversation.1"]
        XCTAssertTrue(conversation.waitForExistence(timeout: 10))
        conversation.tap()
        XCTAssertTrue(app.buttons["social.chat.pickImage"].waitForExistence(timeout: 10))
    }

    private func selectPhotoUsingSystemPicker(_ app: XCUIApplication) {
        let picker = app.buttons["social.chat.pickImage"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        // The iOS 26.2 system picker exposes thumbnails as Images, not Cells.
        // Scope the observed grid identifier to the system Photos scroll view so
        // icons/underlying chat images cannot match. CI imports the newest photo.
        let firstPhoto = app.scrollViews["photosView_content_scroll_view"]
            .images.matching(identifier: "PXGGridLayout-Info").firstMatch
        let photoExists = firstPhoto.waitForExistence(timeout: 20)
        attachScreenshot(app, name: "system-photos-picker")
        attachHierarchy(app, name: "system-photos-picker-accessibility-tree")
        XCTAssertTrue(
            photoExists,
            "System PhotosPicker must expose the seeded image in its photo grid."
        )
        // Photos renders this visible thumbnail as a virtual AX Image whose
        // automatic hit point is {-1, -1}. Send a real touch at its live center.
        let photoFrame = firstPhoto.frame
        let window = app.windows.firstMatch
        let windowFrame = window.frame
        XCTAssertFalse(photoFrame.isEmpty)
        XCTAssertTrue(windowFrame.contains(photoFrame), "The seeded photo must be visible on screen")
        window.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(CGVector(dx: photoFrame.midX - windowFrame.minX, dy: photoFrame.midY - windowFrame.minY))
            .tap()
        let preview = app.images["social.chat.draftImage"]
        if !preview.waitForExistence(timeout: 5) {
            // Some picker versions use an explicit confirmation for a single selection.
            let confirm = app.buttons.matching(
                NSPredicate(format: "label IN %@", ["添加", "完成", "Add", "Done"])
            ).firstMatch
            if confirm.exists { confirm.tap() }
        }
        XCTAssertTrue(preview.waitForExistence(timeout: 15), "Selected system photo must decode into a draft")
        XCTAssertEqual(preview.value as? String, "480 × 320", "Select the seeded synthetic photo")
        XCTAssertTrue(app.buttons["social.chat.removeImage"].exists)
    }

    private func sendImageExpectingFailure(_ app: XCUIApplication) {
        app.buttons["social.chat.send"].tap()
        let notice = app.alerts.firstMatch
        XCTAssertTrue(notice.waitForExistence(timeout: 10))
        attachScreenshot(app, name: "chat-image-failure-alert")
        notice.buttons["知道了"].tap()
        XCTAssertTrue(ownImageButtons(app).firstMatch.waitForExistence(timeout: 5))
    }

    private func verifyImageViewer(_ app: XCUIApplication, imageButton: XCUIElement, name: String) {
        imageButton.tap()
        XCTAssertTrue(app.buttons["social.chat.viewer.close"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.images["social.chat.viewer.image"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.images["social.chat.viewer.image"].value as? String, "480 × 320")
        attachScreenshot(app, name: name)
        app.buttons["social.chat.viewer.close"].tap()
        waitForDisappearance(app.buttons["social.chat.viewer.close"])
    }

    private func ownImageButtons(_ app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "social.chat.image.mine."))
    }

    private func clientMessageID(from imageButton: XCUIElement) -> String {
        String(imageButton.identifier.dropFirst("social.chat.image.mine.".count))
    }

    private func waitForDelivery(_ app: XCUIApplication, clientID: String, label: String) {
        let delivery = app.staticTexts["social.chat.delivery.\(clientID)"]
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label == %@", label), object: delivery
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed)
    }

    func waitForDisappearance(_ element: XCUIElement) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == false"), object: element
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 5), .completed)
    }

    private func waitForIdleContent() {
        let settle = XCTestExpectation(description: "content settles")
        _ = XCTWaiter.wait(for: [settle], timeout: 2)
    }

    func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func attachHierarchy(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    @discardableResult
    func launchApp(
        authenticated: Bool = false,
        initialScreen: InitialScreen? = nil,
        failFirstImageSend: Bool = false,
        singleSchool: Bool = false,
        locale: String = "zh-Hans",
        appearance: String? = nil,
        fontScaleStep: Int = 1
    ) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["GDEIASSISTANT_RUNNING_TESTS"] = "1"
        app.launchEnvironment["GDEI_UI_USE_MOCK"] = "1"
        app.launchEnvironment["GDEI_UI_LOCALE"] = locale
        if let appearance {
            app.launchEnvironment["GDEI_UI_APPEARANCE"] = appearance
        }
        if singleSchool {
            app.launchEnvironment["GDEI_UI_SINGLE_SCHOOL"] = "1"
        }
        if failFirstImageSend {
            app.launchEnvironment["GDEI_UI_FAIL_FIRST_CHAT_IMAGE"] = "1"
        }
        if authenticated {
            app.launchEnvironment["GDEI_UI_AUTHENTICATED"] = "1"
        }
        if let initialScreen {
            app.launchEnvironment["GDEI_UI_INITIAL_SCREEN"] = initialScreen.rawValue
        }
        app.launchArguments += [
            "-AppleLanguages", "(\(locale))",
            "-AppleLocale", locale,
            "-font_scale_step", String(fontScaleStep)
        ]
        appUnderTest = app
        app.launch()
        return app
    }

    func loginAsMockUser(
        _ app: XCUIApplication,
        username: String = "gdeiassistant",
        expectedEntry: String = "home.entry.grade"
    ) {
        let usernameField = app.textFields["login.username"]
        XCTAssertTrue(usernameField.waitForExistence(timeout: 5))
        if app.launchEnvironment["GDEI_UI_SINGLE_SCHOOL"] != "1" {
            // The mock catalogue arrives asynchronously and inserts the school picker above the fields.
            XCTAssertTrue(app.descendants(matching: .any)["login.school"].waitForExistence(timeout: 10))
        }
        usernameField.tap()
        usernameField.typeText(username)

        let passwordField = app.secureTextFields["login.password"]
        XCTAssertTrue(passwordField.waitForExistence(timeout: 5))
        passwordField.tap()
        passwordField.typeText("gdeiassistant")

        let submitButton = app.buttons["login.submit"]
        XCTAssertTrue(submitButton.waitForExistence(timeout: 5))
        if !submitButton.isHittable {
            app.scrollViews.firstMatch.swipeUp()
        }
        submitButton.tap()

        XCTAssertTrue(app.buttons[expectedEntry].waitForExistence(timeout: 20))
    }
}

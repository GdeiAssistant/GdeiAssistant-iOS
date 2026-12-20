import XCTest

extension MockUISmokeTests {
    func testOtherSchoolsEntryBelowSignInForm() {
        let app = launchApp(appearance: "light")
        assertLoginEntry(app, screenshot: "other-schools-login")
    }

    func testOtherSchoolsSearchResolvesToSchoolsOrRetry() {
        let app = launchApp(appearance: "light")
        openSchoolSearch(app)

        // Allow both mirrors their full resource timeout plus UI overhead.
        let resolved = XCTNSPredicateExpectation(
            predicate: NSPredicate { object, _ in
                guard let app = object as? XCUIApplication, app.state == .runningForeground else {
                    return false
                }
                let retry = app.buttons["重试"]
                return app.buttons.matching(identifier: "scheduleImport.school").firstMatch.exists
                    || (app.staticTexts["加载失败"].exists && retry.exists && retry.isHittable)
            },
            object: app
        )
        XCTAssertEqual(XCTWaiter.wait(for: [resolved], timeout: 60), .completed,
                       "School search must show a school or an actionable index error")
        XCTAssertEqual(app.state, .runningForeground)
        XCTAssertTrue(app.textFields["scheduleImport.search"].exists)
        attachScreenshot(app, name: "school-search-resolved")
    }

    func testClosingSchoolSearchPreservesLoginEntry() {
        let app = launchApp(appearance: "light")
        let originalLabel = openSchoolSearch(app)
        app.buttons["scheduleImport.close"].tap()
        waitForDisappearance(app.textFields["scheduleImport.search"])
        assertLoginEntry(app, screenshot: "other-schools-return")
        XCTAssertEqual(app.buttons["login.localMode"].label, originalLabel)
    }

    func testUnknownWeekCardOpensAllWeeksWithSharedWednesdaySlot() {
        let app = launchApp(appearance: "light")
        loginAsMockUser(app, username: "allweeks", expectedEntry: "home.todayCourses.schedule")
        let card = app.otherElements["home.todayCourses"]
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        XCTAssertEqual(card.buttons.count, 1)
        let action = card.buttons["home.todayCourses.schedule"]
        XCTAssertTrue(action.isHittable)
        // The title may be folded into the button's accessibility label.
        XCTAssertTrue(card.staticTexts["home.todayCourses.weekUnknown"].exists
                      || action.label.contains("无法显示今天的课程"))
        attachScreenshot(app, name: "home-week-unknown")
        action.tap()

        XCTAssertTrue(app.navigationBars["我的课程表"].waitForExistence(timeout: 10))
        let menu = app.buttons["schedule.weekMenu"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        XCTAssertEqual(menu.label, "全周 · 当前周未知")
        attachScreenshot(app, name: "all-weeks-header")

        let wednesday = app.buttons["schedule.day.3"]
        XCTAssertTrue(wednesday.waitForExistence(timeout: 5))
        wednesday.tap()
        let slot = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "3–4"))
        let first = slot.matching(NSPredicate(format: "label CONTAINS %@", "数据结构")).firstMatch
        let second = slot.matching(NSPredicate(format: "label CONTAINS %@", "操作系统")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        XCTAssertTrue(second.waitForExistence(timeout: 5))
        XCTAssertEqual(slot.count, 2)
        XCTAssertNotEqual(first.frame, second.frame)
        XCTAssertTrue(first.label.contains("1–8"))
        XCTAssertTrue(second.label.contains("9–16"))
        attachScreenshot(app, name: "all-weeks-wednesday")

        menu.tap()
        // The open menu is exposed as a collection view of buttons.
        let options = app.collectionViews.containing(.button, identifier: "第 1 周").firstMatch.buttons
        XCTAssertTrue(options["第 1 周"].waitForExistence(timeout: 5))
        XCTAssertEqual(options.element(boundBy: 0).label, "全周")
        XCTAssertEqual(options.element(boundBy: 1).label, "第 1 周")
        attachScreenshot(app, name: "all-weeks-options")
    }

    func testDefaultMockTimetableHasNoWeekMenu() {
        let app = launchApp(appearance: "light")
        loginAsMockUser(app, expectedEntry: "home.todayCourses.schedule")
        attachScreenshot(app, name: "home-known-week")
        app.buttons["home.todayCourses.schedule"].tap()
        XCTAssertTrue(app.navigationBars["我的课程表"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["第 6 周"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.descendants(matching: .any)["schedule.weekMenu"].exists)
        attachScreenshot(app, name: "known-week-header")
    }

    private func assertLoginEntry(_ app: XCUIApplication, screenshot: String) {
        XCTAssertTrue(app.textFields["login.username"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.secureTextFields["login.password"].exists)
        let submit = app.buttons["login.submit"]
        XCTAssertTrue(submit.exists)
        let entry = app.buttons["login.localMode"]
        XCTAssertTrue(entry.waitForExistence(timeout: 5))
        XCTAssertGreaterThanOrEqual(entry.frame.minY, submit.frame.maxY)
        scrollToVisible(entry, in: app)
        XCTAssertTrue(entry.isEnabled)
        XCTAssertTrue(entry.label.contains("其他学校的同学？无需登录即可导入课表"))
        attachScreenshot(app, name: screenshot)
    }

    @discardableResult
    private func openSchoolSearch(_ app: XCUIApplication) -> String {
        assertLoginEntry(app, screenshot: "before-school-search")
        let entry = app.buttons["login.localMode"]
        let label = entry.label
        entry.tap()
        XCTAssertTrue(app.textFields["scheduleImport.search"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["scheduleImport.close"].waitForExistence(timeout: 5))
        attachScreenshot(app, name: "school-search")
        return label
    }
}

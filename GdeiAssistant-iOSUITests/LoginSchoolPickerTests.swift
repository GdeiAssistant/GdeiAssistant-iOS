import XCTest

extension MockUISmokeTests {
    func testSingleSchoolKeepsOriginalLoginAndLocalImport() {
        let app = launchApp(singleSchool: true)
        XCTAssertTrue(app.textFields["login.username"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["login.localMode"].exists)
        XCTAssertFalse(app.buttons["login.school"].waitForExistence(timeout: 2))
        loginAsMockUser(app)
        XCTAssertTrue(app.buttons["home.entry.card"].waitForExistence(timeout: 5))
    }

    func testDefaultSchoolIsPreselectedAndKeepsCampusServices() {
        let app = launchApp()
        assertDefaultSchool(app)
        loginAsMockUser(app)
        for feature in ["card", "library", "schedule", "spare"] {
            XCTAssertTrue(app.buttons["home.entry.\(feature)"].waitForExistence(timeout: 5))
        }
    }

    func testExperimentalSchoolFiltersServicesAndLogoutRestoresDefault() {
        let app = launchApp()
        assertDefaultSchool(app)
        let picker = app.buttons["login.school"]
        picker.tap()
        let option = app.buttons.matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Example University", "实验性")
        ).firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        option.tap()
        XCTAssertTrue((picker.value as? String)?.contains("实验性") == true)
        XCTAssertTrue(app.buttons["login.localMode"].exists)
        loginAsMockUser(app, username: "samplelearner")
        XCTAssertTrue(app.buttons["home.entry.schedule"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["home.entry.delivery"].exists)
        assertNoLegacyServices(app)

        let schedule = app.buttons["home.entry.schedule"]
        scrollToVisible(schedule, in: app)
        schedule.tap()
        XCTAssertTrue(app.buttons["schedule.weekMenu"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let grades = app.buttons["home.entry.grade"]
        XCTAssertTrue(grades.waitForExistence(timeout: 5))
        scrollToVisible(grades, in: app)
        grades.tap()
        XCTAssertTrue(app.segmentedControls["grade.yearPicker"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        scrollToVisible(app.buttons["home.entry.marketplace"], in: app)
        assertNoLegacyServices(app)

        let profile = app.tabBars.buttons.element(boundBy: 2)
        XCTAssertTrue(profile.waitForExistence(timeout: 5))
        profile.tap()
        app.buttons["profile.settings"].tap()
        let logout = app.buttons["settings.logout"]
        scrollToVisible(logout, in: app)
        logout.tap()
        assertDefaultSchool(app)
        loginAsMockUser(app)
        XCTAssertTrue(app.buttons["home.entry.card"].waitForExistence(timeout: 5))
    }

    private func assertDefaultSchool(_ app: XCUIApplication) {
        let picker = app.buttons["login.school"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10))
        XCTAssertEqual(picker.label, "学校")
        XCTAssertEqual(picker.value as? String, "广东第二师范学院")
    }

    private func assertNoLegacyServices(_ app: XCUIApplication) {
        for feature in ["card", "library", "cet", "graduateExam", "pe", "evaluate", "spare", "electricity", "yellow_page"] {
            XCTAssertFalse(app.buttons["home.entry.\(feature)"].exists, feature)
        }
    }
}

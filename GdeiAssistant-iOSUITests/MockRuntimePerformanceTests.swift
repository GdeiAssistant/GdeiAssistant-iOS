import XCTest

final class MockRuntimePerformanceTests: XCTestCase {
    private var appUnderTest: XCUIApplication?

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    override func tearDownWithError() throws {
        appUnderTest?.terminate()
        appUnderTest = nil
    }

    func testLaunchToResponsiveHomeBaseline() throws {
        let app = makeMockHomeApp()
        let options = XCTMeasureOptions()
        options.iterationCount = 5

        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) {
            app.launch()
        }

        XCTAssertTrue(app.buttons["home.entry.grade"].waitForExistence(timeout: 10))
        attachScreenshot(app, name: "runtime-baseline-responsive-home")
    }

    func testScrollHomeDirectoryBaseline() throws {
        guard #available(iOS 26.0, *) else {
            XCTFail("The runtime baseline requires the pinned iOS 26 Simulator hitch metric")
            return
        }
        let app = makeMockHomeApp()
        app.launch()
        XCTAssertTrue(app.buttons["home.entry.grade"].waitForExistence(timeout: 10))

        let options = XCTMeasureOptions()
        options.iterationCount = 5
        options.invocationOptions = [.manuallyStart, .manuallyStop]
        let today = app.buttons["home.todayCourses.schedule"]
        let lastEntry = app.buttons["home.entry.photograph"]
        measure(metrics: [XCTHitchMetric(application: app), XCTClockMetric()], options: options) {
            // Reset outside the measured interval so every sample scrolls the same existing list.
            for _ in 0..<4 where !today.isHittable {
                app.swipeDown(velocity: .fast)
            }
            XCTAssertTrue(today.isHittable)
            let initialY = today.frame.minY
            startMeasuring()
            app.swipeUp(velocity: .fast)
            app.swipeUp(velocity: .fast)
            stopMeasuring()
            XCTAssertTrue(lastEntry.isHittable, "The measured gestures must reach the last group")
            XCTAssertTrue(
                !today.isHittable || today.frame.minY < initialY - 1,
                "The measured gestures must move the list"
            )
        }
        attachScreenshot(app, name: "runtime-baseline-home-directory-scrolled")
    }

    private func makeMockHomeApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["GDEIASSISTANT_RUNNING_TESTS"] = "1"
        app.launchEnvironment["GDEI_UI_USE_MOCK"] = "1"
        app.launchEnvironment["GDEI_UI_LOCALE"] = "zh-Hans"
        app.launchEnvironment["GDEI_UI_APPEARANCE"] = "light"
        app.launchEnvironment["GDEI_UI_AUTHENTICATED"] = "1"
        app.launchEnvironment["GDEI_UI_INITIAL_SCREEN"] = "home"
        app.launchArguments = ["-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh-Hans", "-font_scale_step", "1"]
        appUnderTest = app
        return app
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

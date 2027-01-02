import XCTest
@testable import GdeiAssistant_iOS

// MARK: - URLProtocol stub

private final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = MockURLProtocol.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.unknown))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

// MARK: - Tests

@MainActor
final class APIClientTests: XCTestCase {
    private var client: APIClient!
    private var unauthorizedCallCount = 0

    override func setUp() async throws {
        unauthorizedCallCount = 0

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let session = URLSession(configuration: config)

        let environment = AppEnvironment(
            networkEnvironment: .prod,
            dataSourceMode: .remote,
            isDebug: false,
            clientType: "IOS"
        )
        environment.baseURL = URL(string: "https://test.example.com")!

        client = APIClient(
            environment: environment,
            session: session,
            tokenProvider: { "test-token" },
            onUnauthorized: { [weak self] in self?.unauthorizedCallCount += 1 }
        )
    }

    override func tearDown() async throws {
        MockURLProtocol.handler = nil
        client = nil
    }

    // MARK: - Helpers

    private func stub(statusCode: Int, body: String, headers: [String: String] = [:]) {
        let bodyData = Data(body.utf8)
        MockURLProtocol.handler = { [bodyData] request in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: statusCode,
                httpVersion: nil,
                headerFields: headers
            )!
            return (response, bodyData)
        }
    }

    // MARK: - Tests

    func testStaleHTTP401DoesNotExpireReplacementSession() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let environment = AppEnvironment(networkEnvironment: .prod, dataSourceMode: .remote, isDebug: false, clientType: "IOS")
        environment.baseURL = URL(string: "https://test.example.com")!
        var reads = 0
        client = APIClient(environment: environment, session: URLSession(configuration: config), tokenProvider: {
            reads += 1
            return reads == 1 ? "old-token" : "new-token"
        }, onUnauthorized: { [weak self] in self?.unauthorizedCallCount += 1 })
        stub(statusCode: 401, body: "")
        do {
            let _: EmptyPayload = try await client.get("/protected")
            XCTFail("Expected unauthorized")
        } catch NetworkError.unauthorized {
            XCTAssertEqual(unauthorizedCallCount, 0)
        }
    }

    func testNoContentSucceedsOnlyForEmptyPayload() async throws {
        stub(statusCode: 204, body: "")
        let _: EmptyPayload = try await client.post("/command")
        do {
            let _: String = try await client.get("/required-value")
            XCTFail("Expected missing payload")
        } catch NetworkError.noData { }
    }

    func testNullDataSucceedsOnlyForEmptyPayload() async throws {
        stub(statusCode: 200, body: #"{"code":200,"success":true,"message":"","data":null}"#)
        let _: EmptyPayload = try await client.post("/command")
        do {
            let _: String = try await client.get("/required-value")
            XCTFail("Expected missing payload")
        } catch NetworkError.noData { }
    }

    func testSuccessResponseDecodesPayload() async throws {
        struct Payload: Codable { let name: String }
        stub(statusCode: 200, body: #"{"code":200,"success":true,"message":"","data":{"name":"张三"}}"#)

        let result: Payload = try await client.get("/user/name")
        XCTAssertEqual(result.name, "张三")
    }

    func testHTTP401ThrowsUnauthorizedAndCallsHandler() async throws {
        stub(statusCode: 401, body: "")

        do {
            let _: EmptyPayload = try await client.get("/protected")
            XCTFail("Expected NetworkError.unauthorized")
        } catch NetworkError.unauthorized {
            XCTAssertEqual(unauthorizedCallCount, 1)
        }
    }

    func testNon2xxThrowsHTTPStatusWithMessage() async throws {
        stub(statusCode: 403, body: #"{"code":403,"message":"无权访问","success":false}"#)

        do {
            let _: EmptyPayload = try await client.get("/admin")
            XCTFail("Expected NetworkError.httpStatus")
        } catch NetworkError.httpStatus(let code, let message) {
            XCTAssertEqual(code, 403)
            XCTAssertEqual(message, "无权访问")
        }
    }

    func testServerBusinessFailureThrowsServerError() async throws {
        stub(statusCode: 200, body: #"{"code":10001,"message":"商品已下架","success":false}"#)

        do {
            let _: EmptyPayload = try await client.get("/marketplace/item/1")
            XCTFail("Expected NetworkError.server")
        } catch NetworkError.server(let code, let message) {
            XCTAssertEqual(code, 10001)
            XCTAssertEqual(message, "商品已下架")
        }
    }

    func testContractErrorCodeIsSurfacedForNon2xx() async throws {
        stub(
            statusCode: 403,
            body: #"{"code":403,"success":false,"message":"privacy","errorCode":"PRIVACY_RESTRICTED"}"#
        )

        do {
            let _: EmptyPayload = try await client.get("/social/conversations")
            XCTFail("Expected NetworkError.contract")
        } catch NetworkError.contract(_, let message, let errorCode) {
            XCTAssertEqual(message, "privacy")
            XCTAssertEqual(errorCode, SocialErrorCode.privacyRestricted)
        }
    }

    func testSchoolsRequestIsPublicAndDisabledSchoolRetainsContractError() async throws {
        MockURLProtocol.handler = { request in
            XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"))
            XCTAssertEqual(request.httpMethod, "GET")
            let url = try XCTUnwrap(request.url)
            XCTAssertEqual(url.path, "/schools")
            let response = try XCTUnwrap(HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil))
            return (response, Data(#"{"success":true,"data":[{"id":"gdei","name":"Primary","isDefault":true}]}"#.utf8))
        }
        let auth = RemoteAuthRepository(apiClient: client)
        let schools = try await auth.fetchSchools()
        XCTAssertEqual(schools.first?.id, "gdei")
        stub(statusCode: 400, body: #"{"success":false,"code":400,"errorCode":"SCHOOL_NOT_AVAILABLE"}"#)
        do {
            _ = try await auth.login(request: LoginRequest(username: "student", password: "sample"))
            XCTFail("Expected rejection")
        } catch let error as NetworkError {
            XCTAssertEqual(error.errorCode, "SCHOOL_NOT_AVAILABLE")
        }
    }

    private func makeOtherSchoolClient() throws -> APIClient {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        let environment = AppEnvironment(networkEnvironment: .prod, dataSourceMode: .remote)
        environment.baseURL = try XCTUnwrap(URL(string: "https://test.example.com"))
        return APIClient(
            environment: environment, session: URLSession(configuration: config),
            tokenProvider: { "sample" }, isOtherSchool: { true }, onUnauthorized: { XCTFail("Unexpected expiry") }
        )
    }

    func testSchoolErrorCodesTakePrecedenceOverMessages() async throws {
        let scoped = try makeOtherSchoolClient()
        let disabled = localizedString("network.featureDisabled")
        stub(statusCode: 200, body: #"{"success":false,"errorCode":"FEATURE_NOT_ENABLED","message":"changed"}"#)
        do {
            let _: EmptyPayload = try await scoped.get("/schedule")
            XCTFail("Expected school restriction")
        } catch NetworkError.schoolFeatureUnavailable { }

        stub(statusCode: 200, body: #"{"success":false,"errorCode":"ACADEMIC_YEAR_UNAVAILABLE","message":"\#(disabled)"}"#)
        do {
            let _: EmptyPayload = try await scoped.get("/grade")
            XCTFail("Expected unavailable academic year")
        } catch NetworkError.gradeYearUnavailable { }
        do {
            let _: EmptyPayload = try await scoped.get("/schedule")
            XCTFail("Expected original schedule error")
        } catch NetworkError.contract(_, _, let code) {
            XCTAssertEqual(code, "ACADEMIC_YEAR_UNAVAILABLE")
        }
    }

    func testDefaultSchoolRetainsSchoolContractErrors() async throws {
        for code in ["FEATURE_NOT_ENABLED", "ACADEMIC_YEAR_UNAVAILABLE"] {
            stub(statusCode: 200, body: #"{"success":false,"errorCode":"\#(code)"}"#)
            do {
                let _: EmptyPayload = try await client.get("/grade")
                XCTFail("Expected original default-school error")
            } catch NetworkError.contract(_, _, let actual) {
                XCTAssertEqual(actual, code)
            }
        }
    }

    func testUnrelatedErrorCodePreventsSchoolMessageFallback() async throws {
        let scoped = try makeOtherSchoolClient()
        for key in ["network.featureDisabled", "grade.currentYearUnavailable"] {
            let message = localizedString(key)
            stub(statusCode: 200, body: #"{"success":false,"errorCode":"INVALID_REQUEST","message":"\#(message)"}"#)
            do {
                let _: EmptyPayload = try await scoped.get("/grade")
                XCTFail("Expected original contract error")
            } catch NetworkError.contract(_, let text, let code) {
                XCTAssertEqual(code, "INVALID_REQUEST")
                XCTAssertEqual(text, message)
            }
        }
    }

    func testOnlyKnownUncodedFeatureFailuresBecomeSchoolUnavailable() async throws {
        let scoped = try makeOtherSchoolClient()
        for locale in AppLanguage.supportedLocaleIdentifiers {
            let disabled = localizedString("network.featureDisabled", locale: locale)
            stub(statusCode: 200, body: #"{"success":false,"code":null,"message":"\#(disabled)"}"#)
            do {
                let _: EmptyPayload = try await scoped.get("/grade")
                XCTFail("Expected school restriction")
            } catch NetworkError.schoolFeatureUnavailable { }
            do {
                let _: EmptyPayload = try await client.get("/grade")
                XCTFail("Expected original default-school error")
            } catch NetworkError.server(_, let message) {
                XCTAssertEqual(message, disabled)
            }
        }
        stub(statusCode: 200, body: #"{"success":false,"message":"different business failure"}"#)
        do {
            let _: EmptyPayload = try await scoped.get("/schedule")
            XCTFail("Expected original error")
        } catch NetworkError.server(_, let message) {
            XCTAssertEqual(message, "different business failure")
        }
    }

    func testUnavailableGradeYearStopsReloadingOnlyForOtherSchools() async throws {
        let scoped = try makeOtherSchoolClient()
        for locale in AppLanguage.supportedLocaleIdentifiers {
            let message = localizedString("grade.currentYearUnavailable", locale: locale)
            stub(statusCode: 200, body: #"{"success":false,"code":null,"message":"\#(message)"}"#)
            let grades = GradeViewModel(repository: RemoteGradeRepository(apiClient: scoped))
            await grades.loadIfNeeded()
            XCTAssertEqual(grades.unavailableMessage, localizedString("grade.currentYearUnavailable"))
            XCTAssertNil(grades.errorMessage)
            XCTAssertNil(grades.report)
            XCTAssertFalse(grades.isLoading)

            let primary = GradeViewModel(repository: RemoteGradeRepository(apiClient: client))
            await primary.loadIfNeeded()
            XCTAssertNil(primary.unavailableMessage)
            XCTAssertEqual(primary.errorMessage, message)

            MockURLProtocol.handler = { _ in
                XCTFail("An unavailable academic year must not be retried")
                throw URLError(.badServerResponse)
            }
            await grades.loadIfNeeded()
        }
    }

    func testGradeYearMessageDoesNotMaskOtherEndpointsOrCodedErrors() async throws {
        let scoped = try makeOtherSchoolClient()
        let message = localizedString("grade.currentYearUnavailable")
        stub(statusCode: 200, body: #"{"success":false,"message":"\#(message)"}"#)
        do {
            let _: EmptyPayload = try await scoped.get("/schedule")
            XCTFail("Expected original schedule error")
        } catch NetworkError.server(_, let text) {
            XCTAssertEqual(text, message)
        }
        stub(statusCode: 200, body: #"{"success":false,"code":50001,"message":"\#(message)"}"#)
        do {
            let _: EmptyPayload = try await scoped.get("/grade")
            XCTFail("Expected original coded error")
        } catch NetworkError.server(let code, _) {
            XCTAssertEqual(code, 50001)
        }
    }

    // MARK: - Machine translation

    private struct Title: Codable { let title: String }

    /// Answers with one title and records the language that each request asked for.
    private func recordLanguages(translated: Bool) -> () -> [String] {
        var languages: [String] = []
        MockURLProtocol.handler = { request in
            languages.append(request.value(forHTTPHeaderField: "Accept-Language") ?? "")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: translated ? ["X-Machine-Translated": "true"] : [:]
            )!
            return (response, Data(#"{"success":true,"code":200,"message":"","data":{"title":"x"}}"#.utf8))
        }
        return { languages }
    }

    func testTranslatedAnswerMarksOnlyThePageThatAsked() async throws {
        let news = PageTranslation()
        let settings = PageTranslation()
        _ = recordLanguages(translated: true)

        news.appeared(language: "en") {}
        let _: Title = try await client.get("/information/news/1")
        settings.appeared(language: "en") {}
        news.disappeared()

        XCTAssertTrue(news.isTranslated)
        XCTAssertFalse(settings.isTranslated)
        XCTAssertTrue(PageTranslation.current === settings)
        settings.disappeared()
        XCTAssertNil(PageTranslation.current)
    }

    func testOriginalIsRequestedForReadsOfThatPageOnly() async throws {
        let appLanguage = AppLanguage.currentIdentifier()
        UserDefaults.standard.set("en", forKey: AppConstants.UserDefaultsKeys.selectedLocale)
        defer { UserDefaults.standard.set(appLanguage, forKey: AppConstants.UserDefaultsKeys.selectedLocale) }
        let page = PageTranslation()
        let languages = recordLanguages(translated: false)

        page.appeared(language: "en") {}
        page.toggleOriginal()
        let _: Title = try await client.get("/information/news/1")
        let _: Title = try await client.post("/card/query")
        let _: Title = try await client.post("/topic/1/like")
        page.disappeared()
        let _: Title = try await client.get("/information/news/1")

        XCTAssertEqual(languages(), ["zh-CN", "zh-CN", "en", "en"])
    }

    func testFailedSwitchGoesBackToWhatThePageStillShows() async throws {
        let page = PageTranslation()
        _ = recordLanguages(translated: true)
        page.appeared(language: "en") { [client] in
            let _: Title? = try? await client?.get("/information/news/1")
        }
        let _: Title = try await client.get("/information/news/1")

        stub(statusCode: 500, body: "{}")
        page.toggleOriginal()
        XCTAssertTrue(page.showsOriginal)
        while page.isReloading { await Task.yield() }
        XCTAssertFalse(page.showsOriginal)

        _ = recordLanguages(translated: false)
        page.toggleOriginal()
        while page.isReloading { await Task.yield() }
        XCTAssertTrue(page.showsOriginal)
        page.disappeared()
    }

    func testSwitchStaysWhenOnlyOneOfSeveralSourcesFails() async throws {
        let page = PageTranslation()
        _ = recordLanguages(translated: true)
        page.appeared(language: "en") { [client] in
            let _: Title? = try? await client?.get("/information/news/1")
            let _: Title? = try? await client?.get("/information/news/2")
        }
        let _: Title = try await client.get("/information/news/1")
        let _: Title = try await client.get("/information/news/2")

        MockURLProtocol.handler = { request in
            let failed = request.url!.path.hasSuffix("/2")
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: failed ? 500 : 200,
                httpVersion: nil,
                headerFields: [:]
            )!
            return (response, Data(#"{"success":true,"code":200,"message":"","data":{"title":"x"}}"#.utf8))
        }
        page.toggleOriginal()
        while page.isReloading { await Task.yield() }

        XCTAssertTrue(page.showsOriginal)
        page.disappeared()
    }

    func testReloadKeepsItsLanguageWhenTheReaderLeaves() async {
        let news = PageTranslation()
        let settings = PageTranslation()
        let languages = recordLanguages(translated: false)
        news.appeared(language: "en") { [client] in
            settings.appeared(language: "en") {}
            let _: Title? = try? await client?.get("/information/news/1")
        }

        news.toggleOriginal()
        while news.isReloading { await Task.yield() }

        XCTAssertEqual(languages(), ["zh-CN"])
        settings.disappeared()
    }

    func testAnotherLanguageStartsThePageAfreshAndReloadsIt() async {
        let page = PageTranslation()
        let reloaded = expectation(description: "reloaded")
        page.appeared(language: "en") {}
        page.noteTranslated(viewNumber: page.viewNumber, path: "/information/news/1")
        let oldView = page.viewNumber

        page.appeared(language: "ja") { reloaded.fulfill() }
        page.noteTranslated(viewNumber: oldView, path: "/information/news/1")

        XCTAssertFalse(page.isTranslated)
        XCTAssertFalse(page.showsOriginal)
        await fulfillment(of: [reloaded], timeout: 1)
        page.disappeared()
    }

    func testMalformedJSONThrowsDecoding() async throws {
        stub(statusCode: 200, body: "not-json")

        do {
            let _: EmptyPayload = try await client.get("/broken")
            XCTFail("Expected NetworkError.decoding")
        } catch NetworkError.decoding {
            // expected
        }
    }
}

import XCTest
@testable import GdeiAssistant_iOS

private final class SecretCommentsURLProtocol: URLProtocol {
    static var commentsStatus = 200
    static var commentsBody = #"{"code":200,"success":true,"message":"","data":[]}"#
    static var commentsError: Error?
    static var detailBody = #"{"code":200,"success":true,"message":"","data":{"id":7,"content":"hi","theme":1}}"#

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        let isComments = request.url?.path.hasSuffix("/comments") == true
        if isComments, let error = Self.commentsError {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        let status = isComments ? Self.commentsStatus : 200
        let body = isComments ? Self.commentsBody : Self.detailBody
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
final class RemoteSecretRepositoryTests: XCTestCase {
    private var repository: RemoteSecretRepository!

    override func setUp() async throws {
        SecretCommentsURLProtocol.commentsError = nil
        SecretCommentsURLProtocol.commentsStatus = 200
        SecretCommentsURLProtocol.commentsBody = #"{"code":200,"success":true,"message":"","data":[]}"#
        SecretCommentsURLProtocol.detailBody = #"{"code":200,"success":true,"message":"","data":{"id":7,"content":"hi","theme":1}}"#

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [SecretCommentsURLProtocol.self]
        let session = URLSession(configuration: config)

        let environment = AppEnvironment(
            networkEnvironment: .prod,
            dataSourceMode: .remote,
            isDebug: false,
            clientType: "IOS"
        )
        environment.baseURL = URL(string: "https://test.example.com")!

        let apiClient = APIClient(
            environment: environment,
            session: session,
            tokenProvider: { nil },
            onUnauthorized: {}
        )
        repository = RemoteSecretRepository(apiClient: apiClient)
    }

    override func tearDown() async throws {
        repository = nil
    }

    func testCommentsRequestFailureIsFlaggedNotShownAsNoComments() async throws {
        SecretCommentsURLProtocol.commentsStatus = 500
        SecretCommentsURLProtocol.commentsBody = #"{"code":500,"success":false,"message":"boom","data":null}"#

        let detail = try await repository.fetchDetail(postID: "7")
        XCTAssertTrue(detail.comments.isEmpty)
        XCTAssertTrue(detail.commentsLoadFailed)
    }

    func testCommentsRequestFailureFallsBackToEmbeddedComments() async throws {
        SecretCommentsURLProtocol.commentsStatus = 500
        SecretCommentsURLProtocol.commentsBody = #"{"code":500,"success":false,"message":"boom","data":null}"#
        SecretCommentsURLProtocol.detailBody = #"""
        {"code":200,"success":true,"message":"","data":{"id":7,"content":"hi","theme":1,
         "secretCommentList":[{"id":1,"contentId":7,"username":"a","comment":"embedded"}]}}
        """#

        let detail = try await repository.fetchDetail(postID: "7")
        XCTAssertEqual(detail.comments.map(\.content), ["embedded"])
        XCTAssertFalse(detail.commentsLoadFailed)
    }

    func testEmptyCommentsOnSuccessIsNotAFailure() async throws {
        let detail = try await repository.fetchDetail(postID: "7")
        XCTAssertTrue(detail.comments.isEmpty)
        XCTAssertFalse(detail.commentsLoadFailed)
    }

    func testCancelledCommentsRequestIsRethrownNotMappedToFailure() async {
        SecretCommentsURLProtocol.commentsError = URLError(.cancelled)
        do {
            _ = try await repository.fetchDetail(postID: "7")
            XCTFail("Cancellation must propagate")
        } catch {
            XCTAssertTrue(error.isCancellationLike)
        }
    }

    func testCancelledCommentsRequestIsRethrownEvenWithEmbeddedComments() async {
        SecretCommentsURLProtocol.commentsError = URLError(.cancelled)
        SecretCommentsURLProtocol.detailBody = #"""
        {"code":200,"success":true,"message":"","data":{"id":7,"content":"hi","theme":1,
         "secretCommentList":[{"id":1,"contentId":7,"username":"a","comment":"embedded"}]}}
        """#
        do {
            _ = try await repository.fetchDetail(postID: "7")
            XCTFail("Cancellation must propagate instead of the embedded fallback")
        } catch {
            XCTAssertTrue(error.isCancellationLike)
        }
    }

    func testNonCancellationTransportFailureStillFallsBack() async throws {
        SecretCommentsURLProtocol.commentsError = URLError(.notConnectedToInternet)
        let detail = try await repository.fetchDetail(postID: "7")
        XCTAssertTrue(detail.commentsLoadFailed)
    }

    func testCancellationLikeDetectionCoversWrappedForms() {
        XCTAssertTrue(CancellationError().isCancellationLike)
        XCTAssertTrue(URLError(.cancelled).isCancellationLike)
        XCTAssertTrue(NetworkError.transport(CancellationError()).isCancellationLike)
        XCTAssertTrue(NetworkError.transport(URLError(.cancelled)).isCancellationLike)
        XCTAssertFalse(NetworkError.transport(URLError(.timedOut)).isCancellationLike)
    }
}

import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class PEGuideTests: XCTestCase {
    func testPEExternalURLConstantMatchesWebDefault() throws {
        let expected = "https://open.weixin.qq.com/connect/oauth2/authorize?appid=wxa2d196aa4b8a7600&redirect_uri=http%3A%2F%2F5itsn.com%2FWeixin%2FOAuth2%2FUserInfoCallback&response_type=code&scope=snsapi_userinfo&state=TestUrlTestResult&connect_redirect=1#wechat_redirect"
        XCTAssertEqual(AppConstants.PE.defaultExternalURLString, expected)

        let url = try XCTUnwrap(URL(string: AppConstants.PE.externalURLString))
        XCTAssertEqual(url.scheme, "https")
        XCTAssertEqual(url.host, "open.weixin.qq.com")
        XCTAssertEqual(url.fragment, "wechat_redirect")
    }

    func testPEQRCodeGeneratorBuildsImageForValidURLAndRejectsEmpty() {
        let image = PEQRCodeGenerator.makeImage(from: AppConstants.PE.defaultExternalURLString)
        XCTAssertNotNil(image)
        if let image {
            XCTAssertGreaterThan(image.size.width, 0)
            XCTAssertGreaterThan(image.size.height, 0)
        }
        XCTAssertNil(PEQRCodeGenerator.makeImage(from: ""))
    }

    func testPEEntryLivesInStudyGroup() {
        XCTAssertEqual(AppDestination.pe.featureID, "pe")
        XCTAssertTrue(HomeEntryConfig.study.contains { $0.destination == .pe })
        XCTAssertFalse(HomeEntryConfig.lifeServices.contains { $0.destination == .pe })
        XCTAssertFalse(HomeEntryConfig.campusSocial.contains { $0.destination == .pe })
    }
}

import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class AnnouncementReadStateTests: XCTestCase {
    func testNoticeListFollowsReadsMadeOnADetailPageAndCanClearTheRest() async throws {
        let repository = MockMessagesRepository()
        let viewModel = SystemNoticeListViewModel(repository: repository)
        TestLifetimeRetainer.retain(viewModel)
        await viewModel.refresh()
        await viewModel.refreshUnreadCount()
        let initial = viewModel.unreadCount
        let first = try XCTUnwrap(viewModel.items.first)
        XCTAssertGreaterThan(initial, 1)

        try await repository.markAnnouncementRead(id: first.targetID ?? first.id)
        await viewModel.refreshUnreadCount()
        XCTAssertEqual(viewModel.unreadCount, initial - 1)

        await viewModel.markAllRead()
        XCTAssertEqual(viewModel.unreadCount, 0)
        await viewModel.refreshUnreadCount()
        XCTAssertEqual(viewModel.unreadCount, 0)
        XCTAssertNil(viewModel.errorMessage)
    }
}

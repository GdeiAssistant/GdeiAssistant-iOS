import XCTest
@testable import GdeiAssistant_iOS

@MainActor
final class HomeAllFunctionsTests: XCTestCase {
    private func withSelectedLocale(_ locale: String, body: () throws -> Void) rethrows {
        let defaults = UserDefaults.standard
        let key = AppConstants.UserDefaultsKeys.selectedLocale
        let previous = defaults.object(forKey: key)
        defaults.set(locale, forKey: key)
        defer {
            if let previous {
                defaults.set(previous, forKey: key)
            } else {
                defaults.removeObject(forKey: key)
            }
        }
        try body()
    }

    func testAllSectionsUseThreeGroupsInExactOrder() {
        XCTAssertEqual(HomeSection.allCases, [.study, .lifeServices, .campusSocial])
        XCTAssertEqual(HomeEntryConfig.allSections.map(\.section), [.study, .lifeServices, .campusSocial])
    }

    func testAllSectionsHaveExactMembershipAndOrder() {
        let sections = HomeEntryConfig.allSections
        XCTAssertEqual(sections.count, 3)

        XCTAssertEqual(sections[0].section, .study)
        XCTAssertEqual(sections[0].entries.map(\.destination), [
            .schedule, .grade, .cet, .graduateExam, .pe, .evaluate, .spare, .library
        ])

        XCTAssertEqual(sections[1].section, .lifeServices)
        XCTAssertEqual(sections[1].entries.map(\.destination), [
            .card, .dataCenter, .delivery, .marketplace, .lostFound
        ])

        XCTAssertEqual(sections[2].section, .campusSocial)
        XCTAssertEqual(sections[2].entries.map(\.destination), [
            .topic, .express, .secret, .dating, .photograph
        ])

        let flat = sections.flatMap { $0.entries.map(\.destination) }
        XCTAssertEqual(flat.count, 18)
        XCTAssertEqual(Set(flat).count, 18)
    }

    func testFilteredSectionsMatchesTitleSubtitleAndSectionName() {
        withSelectedLocale("zh-CN") {
            XCTAssertEqual(HomeEntryConfig.filteredSections(matching: "   ").count, 3)

            let cardMatch = HomeEntryConfig.filteredSections(matching: "校园卡")
            XCTAssertEqual(cardMatch.map(\.section), [.lifeServices])
            XCTAssertEqual(cardMatch[0].entries.map(\.destination), [.card])

            // Subtitle-only keywords: do not appear in any entry title or section title.
            let electricitySubtitleMatch = HomeEntryConfig.filteredSections(matching: "电费")
            XCTAssertEqual(electricitySubtitleMatch.map(\.section), [.lifeServices])
            XCTAssertEqual(electricitySubtitleMatch[0].entries.map(\.destination), [.dataCenter])

            let errandSubtitleMatch = HomeEntryConfig.filteredSections(matching: "跑腿")
            XCTAssertEqual(errandSubtitleMatch.map(\.section), [.lifeServices])
            XCTAssertEqual(errandSubtitleMatch[0].entries.map(\.destination), [.delivery])

            let studyMatch = HomeEntryConfig.filteredSections(matching: "学业")
            XCTAssertEqual(studyMatch.map(\.section), [.study])
            XCTAssertEqual(studyMatch[0].entries.count, 8)

            for entry in HomeEntryConfig.allEntries {
                XCTAssertFalse(entry.subtitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, entry.id)
                let titleMatched = HomeEntryConfig.filteredSections(matching: entry.title)
                    .flatMap(\.entries)
                    .map(\.destination)
                XCTAssertTrue(titleMatched.contains(entry.destination), "Title search missed \(entry.id)")
                let subtitleMatched = HomeEntryConfig.filteredSections(matching: entry.subtitle)
                    .flatMap(\.entries)
                    .map(\.destination)
                XCTAssertTrue(subtitleMatched.contains(entry.destination), "Subtitle search missed \(entry.id)")
            }

            let emptyMatch = HomeEntryConfig.filteredSections(matching: "不存在的功能xyz")
            XCTAssertTrue(emptyMatch.isEmpty)
        }
    }

    func testYellowPageFilterByCategoryAndKeyword() {
        let categories = [
            YellowPageCategory(id: "1", name: "教务服务", items: [
                YellowPageEntry(id: "y_1", section: "教务处值班室", campus: "白云校区", majorPhone: "020-12345678", minorPhone: "", address: "行政楼 302", email: "jwc@gdei.edu.cn", website: ""),
                YellowPageEntry(id: "y_2", section: "考务办公室", campus: "白云校区", majorPhone: "020-12345680", minorPhone: "020-12345681", address: "行政楼 306", email: "", website: "")
            ]),
            YellowPageCategory(id: "2", name: "后勤服务", items: [
                YellowPageEntry(id: "y_3", section: "宿舍报修", campus: "花都校区", majorPhone: "020-87654321", minorPhone: "", address: "后勤楼 1 楼", email: "", website: "")
            ])
        ]

        XCTAssertEqual(YellowPageViewModel.filter(categories: categories, searchText: "", selectedCategoryID: nil).count, 2)

        let byCategory = YellowPageViewModel.filter(categories: categories, searchText: "", selectedCategoryID: "2")
        XCTAssertEqual(byCategory.map(\.id), ["2"])
        XCTAssertEqual(byCategory[0].items.map(\.id), ["y_3"])

        let byPhone = YellowPageViewModel.filter(categories: categories, searchText: "12345681", selectedCategoryID: nil)
        XCTAssertEqual(byPhone.map(\.id), ["1"])
        XCTAssertEqual(byPhone[0].items.map(\.id), ["y_2"])

        let byCampus = YellowPageViewModel.filter(categories: categories, searchText: "花都", selectedCategoryID: nil)
        XCTAssertEqual(byCampus.map(\.id), ["2"])
        XCTAssertEqual(byCampus[0].items.map(\.id), ["y_3"])

        let mismatched = YellowPageViewModel.filter(categories: categories, searchText: "报修", selectedCategoryID: "1")
        XCTAssertTrue(mismatched.isEmpty)
    }

    func testDeliveryOrderFiltersMatchExpectedStates() {
        XCTAssertEqual(DeliveryHallTab.allCases, [.hall, .published, .accepted])

        XCTAssertTrue(DeliveryMineStatusFilter.all.matches(.pending))
        XCTAssertTrue(DeliveryMineStatusFilter.all.matches(.delivering))
        XCTAssertTrue(DeliveryMineStatusFilter.all.matches(.completed))
        XCTAssertTrue(DeliveryMineStatusFilter.all.matches(.unknown))

        XCTAssertTrue(DeliveryMineStatusFilter.pending.matches(.pending))
        XCTAssertFalse(DeliveryMineStatusFilter.pending.matches(.delivering))

        XCTAssertTrue(DeliveryMineStatusFilter.delivering.matches(.delivering))
        XCTAssertFalse(DeliveryMineStatusFilter.delivering.matches(.completed))

        XCTAssertTrue(DeliveryMineStatusFilter.completed.matches(.completed))
        XCTAssertFalse(DeliveryMineStatusFilter.completed.matches(.pending))
    }

    func testAllFunctionsLocalizationToneAcrossLocales() {
        withSelectedLocale("zh-CN") {
            XCTAssertEqual(HomeSection.study.title, "学业")
            XCTAssertEqual(HomeSection.lifeServices.title, "生活服务")
            XCTAssertEqual(HomeSection.campusSocial.title, "校园社交")
            XCTAssertEqual(localizedString("home.allFunctions.searchPlaceholder"), "搜索功能")
        }

        withSelectedLocale("zh-HK") {
            XCTAssertEqual(HomeSection.study.title, "學業")
            XCTAssertEqual(HomeSection.lifeServices.title, "生活服務")
            XCTAssertEqual(HomeSection.campusSocial.title, "校園社交")
            XCTAssertEqual(localizedString("home.allFunctions.searchPlaceholder"), "搵功能")
            XCTAssertEqual(localizedString("dataCenter.copiedToast"), "已經複製咗")
        }
    }
}

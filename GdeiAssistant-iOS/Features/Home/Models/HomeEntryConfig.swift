import Foundation

enum HomeSection: String, CaseIterable, Identifiable {
    case study
    case lifeServices
    case campusSocial

    var id: String { rawValue }

    var title: String {
        switch self {
        case .study:
            return localizedString("home.section.study")
        case .lifeServices:
            return localizedString("home.section.lifeServices")
        case .campusSocial:
            return localizedString("home.section.campusSocial")
        }
    }
}

struct HomeEntryConfig: Identifiable, Hashable {
    var id: String { destination.featureID }

    let title: String
    let subtitle: String
    let icon: String
    let destination: AppDestination
}

struct HomeEntrySection: Identifiable, Hashable {
    let section: HomeSection
    let entries: [HomeEntryConfig]

    var id: String { section.id }
}

extension HomeEntryConfig {
    init(destination: AppDestination, subtitleKey: String) {
        self.title = destination.title
        self.subtitle = localizedString(subtitleKey)
        self.icon = destination.icon
        self.destination = destination
    }

    static var study: [HomeEntryConfig] {
        [
            HomeEntryConfig(destination: .schedule, subtitleKey: "homeEntry.schedule.subtitle"),
            HomeEntryConfig(destination: .grade, subtitleKey: "homeEntry.grade.subtitle"),
            HomeEntryConfig(destination: .cet, subtitleKey: "homeEntry.cet.subtitle"),
            HomeEntryConfig(destination: .graduateExam, subtitleKey: "homeEntry.graduateExam.subtitle"),
            HomeEntryConfig(destination: .pe, subtitleKey: "homeEntry.pe.subtitle"),
            HomeEntryConfig(destination: .evaluate, subtitleKey: "homeEntry.evaluate.subtitle"),
            HomeEntryConfig(destination: .spare, subtitleKey: "homeEntry.spare.subtitle"),
            HomeEntryConfig(destination: .library, subtitleKey: "homeEntry.library.subtitle")
        ]
    }

    static var lifeServices: [HomeEntryConfig] {
        [
            HomeEntryConfig(destination: .card, subtitleKey: "homeEntry.card.subtitle"),
            HomeEntryConfig(destination: .dataCenter, subtitleKey: "homeEntry.dataCenter.subtitle"),
            HomeEntryConfig(destination: .delivery, subtitleKey: "homeEntry.delivery.subtitle"),
            HomeEntryConfig(destination: .marketplace, subtitleKey: "homeEntry.marketplace.subtitle"),
            HomeEntryConfig(destination: .lostFound, subtitleKey: "homeEntry.lostFound.subtitle")
        ]
    }

    static var campusSocial: [HomeEntryConfig] {
        [
            HomeEntryConfig(destination: .topic, subtitleKey: "homeEntry.topic.subtitle"),
            HomeEntryConfig(destination: .express, subtitleKey: "homeEntry.express.subtitle"),
            HomeEntryConfig(destination: .secret, subtitleKey: "homeEntry.secret.subtitle"),
            HomeEntryConfig(destination: .dating, subtitleKey: "homeEntry.dating.subtitle"),
            HomeEntryConfig(destination: .photograph, subtitleKey: "homeEntry.photograph.subtitle")
        ]
    }

    /// Retained for CommunityFeedView until the social phase is updated.
    static var campusLife: [HomeEntryConfig] {
        [
            HomeEntryConfig(destination: .marketplace, subtitleKey: "homeEntry.marketplace.subtitle"),
            HomeEntryConfig(destination: .delivery, subtitleKey: "homeEntry.delivery.subtitle"),
            HomeEntryConfig(destination: .lostFound, subtitleKey: "homeEntry.lostFound.subtitle"),
            HomeEntryConfig(destination: .secret, subtitleKey: "homeEntry.secret.subtitle"),
            HomeEntryConfig(destination: .dating, subtitleKey: "homeEntry.dating.subtitle"),
            HomeEntryConfig(destination: .express, subtitleKey: "homeEntry.express.subtitle"),
            HomeEntryConfig(destination: .topic, subtitleKey: "homeEntry.topic.subtitle"),
            HomeEntryConfig(destination: .photograph, subtitleKey: "homeEntry.photograph.subtitle")
        ]
    }

    static var allSections: [HomeEntrySection] {
        [
            HomeEntrySection(section: .study, entries: study),
            HomeEntrySection(section: .lifeServices, entries: lifeServices),
            HomeEntrySection(section: .campusSocial, entries: campusSocial)
        ]
    }

    static var allEntries: [HomeEntryConfig] {
        study + lifeServices + campusSocial
    }

    static func filteredSections(matching query: String, school: SchoolAccess = .gdei) -> [HomeEntrySection] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return allSections.compactMap { section in
            let wholeSection = keyword.isEmpty || section.section.title.localizedCaseInsensitiveContains(keyword)
            let matched = section.entries.filter { entry in
                school.allows(entry.destination) && (wholeSection
                    || entry.title.localizedCaseInsensitiveContains(keyword)
                    || entry.subtitle.localizedCaseInsensitiveContains(keyword))
            }
            guard !matched.isEmpty else { return nil }
            return HomeEntrySection(section: section.section, entries: matched)
        }
    }

    /// Page 4's common services; all existing destinations remain in All Functions.
    static var commonEntries: [HomeEntryConfig] {
        let destinations: [AppDestination] = [.card, .grade, .library, .delivery]
        return destinations.compactMap { destination in
            allEntries.first { $0.destination == destination }
        }
    }

    /// Six tiles shown in the v4 home 3x2 grid, preserving the audited common
    /// services order at the front and adding schedule and spare rooms.
    static var homeTileEntries: [HomeEntryConfig] {
        let destinations: [AppDestination] = [.card, .grade, .library, .delivery, .schedule, .spare]
        return destinations.compactMap { destination in
            allEntries.first { $0.destination == destination }
        }
    }
}

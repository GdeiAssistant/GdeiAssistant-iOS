#if DEBUG
import Foundation

enum MockLoginSchools {
    static let defaultUsername = "gdeiassistant"
    static let username = "samplelearner"
    static let password = "gdeiassistant"
    static let primary = LoginSchool(access: .gdei, name: "广东第二师范学院", experimental: false)
    static let second = LoginSchool(
        access: SchoolAccess(id: "example", capabilities: ["academic"]),
        name: "Example University",
        experimental: true
    )

    static var catalogue: [LoginSchool] {
        if AppRuntime.isRunningTests, ProcessInfo.processInfo.environment["GDEI_UI_SINGLE_SCHOOL"] == "1" {
            return [primary]
        }
        return [primary, second]
    }

    static var profile: UserProfile {
        UserProfile(
            id: "sample-learner", username: username, nickname: username,
            avatarURL: "", college: "", major: "", grade: "", bio: ""
        )
    }
}
#endif

import Foundation
import Combine

@MainActor
final class SessionState: ObservableObject {
    @Published private(set) var sessionGeneration = 0
    @Published var isLoggedIn = false
    @Published private(set) var school: SchoolAccess?
    @Published var currentUser: UserProfile?
    @Published var isRestoringSession = true
    @Published var authErrorMessage: String?

    // ARC releases the published state without actor-bound cleanup.
    nonisolated deinit {}

    func beginRestoringSession() {
        isRestoringSession = true
    }

    func markLoggedIn(user: UserProfile, school: SchoolAccess = .gdei) {
        self.school = school
        currentUser = user
        isLoggedIn = true
        isRestoringSession = false
        authErrorMessage = nil
    }

    func markLoggedOut(message: String? = nil) {
        sessionGeneration &+= 1
        school = nil
        currentUser = nil
        isLoggedIn = false
        isRestoringSession = false
        authErrorMessage = message
    }
}

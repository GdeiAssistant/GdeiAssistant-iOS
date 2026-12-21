import Foundation

@MainActor
protocol AuthRepository {
    func fetchSchools() async throws -> [LoginSchool]
    func login(request: LoginRequest) async throws -> LoginResponse
    func logout() async throws
    func fetchProfile(school: SchoolAccess) async throws -> UserProfile
}

import Foundation

struct LoginRequestDTO: Encodable {
    let username: String
    let password: String
    let schoolId: String?
    let campusCredentialConsent: Bool?
    let consentScene: String?
    let policyDate: String?
    let effectiveDate: String?
}

struct LoginResponseDTO: Decodable {
    let token: String
}

struct LoginSchoolDTO: Decodable {
    let id: String?
    let name: String?
    let capabilities: [String]?
    let isDefault: Bool?
    let experimental: Bool?
}

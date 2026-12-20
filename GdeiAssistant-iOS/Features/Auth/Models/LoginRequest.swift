import Foundation

struct LoginRequest: Codable {
    let username: String
    let password: String
    let schoolId: String?
    let campusCredentialConsent: Bool?
    let consentScene: String?
    let policyDate: String?
    let effectiveDate: String?

    init(
        username: String,
        password: String,
        school: SchoolAccess = .gdei,
        consentMetadata: CampusCredentialConsentMetadata? = nil
    ) {
        self.username = username
        self.password = password
        self.schoolId = school.loginID
        self.campusCredentialConsent = consentMetadata == nil ? nil : true
        self.consentScene = consentMetadata?.scene
        self.policyDate = consentMetadata?.policyDate
        self.effectiveDate = consentMetadata?.effectiveDate
    }
}

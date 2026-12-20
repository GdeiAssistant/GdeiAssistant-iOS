import Foundation

enum AuthRemoteMapper {
    static func mapLoginRequest(_ request: LoginRequest) -> LoginRequestDTO {
        LoginRequestDTO(
            username: request.username,
            password: request.password,
            schoolId: request.schoolId,
            campusCredentialConsent: request.campusCredentialConsent,
            consentScene: request.consentScene,
            policyDate: request.policyDate,
            effectiveDate: request.effectiveDate
        )
    }

    static func mapSchools(_ dtos: [LoginSchoolDTO]) -> [LoginSchool] {
        var seen = Set<String>()
        return dtos.compactMap { dto in
            guard let id = dto.id, !id.isEmpty, id != "demo",
                  id == id.trimmingCharacters(in: .whitespacesAndNewlines),
                  dto.isDefault != true || id == SchoolAccess.gdei.id,
                  seen.insert(id).inserted else { return nil }
            let name = dto.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return LoginSchool(
                access: SchoolAccess(id: id, capabilities: Set(dto.capabilities ?? [])),
                name: name.isEmpty ? id : name,
                experimental: dto.experimental ?? false
            )
        }
    }

    static func mapLoginResponse(_ dto: LoginResponseDTO) -> LoginResponse {
        LoginResponse(token: dto.token)
    }
}

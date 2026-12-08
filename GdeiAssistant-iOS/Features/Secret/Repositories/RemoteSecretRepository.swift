import Foundation

@MainActor
final class RemoteSecretRepository: SecretRepository {
    private let apiClient: APIClient

    init(apiClient: APIClient) {
        self.apiClient = apiClient
    }

    nonisolated deinit {}

    func fetchPosts() async throws -> [SecretPost] {
        let dtos: [SecretPostDTO] = try await apiClient.get("/secret/info/start/0/size/20", requiresAuth: true)
        return SecretRemoteMapper.mapPosts(dtos)
    }

    func fetchMyPosts(start: Int, size: Int) async throws -> [SecretPost] {
        let dtos: [SecretPostDTO] = try await apiClient.get("/secret/profile/start/\(start)/size/\(size)", requiresAuth: true)
        return SecretRemoteMapper.mapPosts(dtos)
    }

    func fetchDetail(postID: String) async throws -> SecretPostDetail {
        let detailDTO: SecretPostDTO = try await apiClient.get("/secret/\(postID)", requiresAuth: true)
        let embedded = detailDTO.secretCommentList ?? []
        do {
            let comments: [SecretCommentDTO] = try await apiClient.get("/secret/\(postID)/comments", requiresAuth: true)
            return SecretRemoteMapper.mapDetail(detailDTO, comments: comments.isEmpty ? embedded : comments)
        } catch {
            if error is CancellationError { throw error }
            // Embedded comments are still valid; otherwise surface the failure instead of "no comments".
            return SecretRemoteMapper.mapDetail(detailDTO, comments: embedded, commentsLoadFailed: embedded.isEmpty)
        }
    }

    func publish(draft: SecretDraft) async throws {
        let dto = SecretRemoteMapper.mapPublishDTO(draft)
        let fields = SecretRemoteMapper.mapPublishFields(dto)
        switch draft.mode {
        case .text:
            let _: EmptyPayload = try await apiClient.postForm(
                "/secret/info",
                fields: fields,
                requiresAuth: true
            )
        case .voice:
            guard let voice = draft.voice else {
                throw NetworkError.server(code: 400, message: localizedString("secret.voiceEmpty"))
            }
            let _: EmptyPayload = try await apiClient.postMultipart(
                "/secret/info",
                fields: fields,
                files: [
                    MultipartFormFile(
                        name: "voice",
                        fileName: voice.fileName,
                        mimeType: voice.mimeType,
                        data: voice.fileData
                    )
                ],
                requiresAuth: true
            )
        }
    }

    func submitComment(postID: String, content: String) async throws {
        let _: EmptyPayload = try await apiClient.post(
            "/secret/\(postID)/comment",
            queryItems: [URLQueryItem(name: "comment", value: content)],
            requiresAuth: true
        )
    }

    func setLike(postID: String, liked: Bool) async throws {
        let _: EmptyPayload = try await apiClient.post(
            "/secret/\(postID)/like",
            queryItems: [URLQueryItem(name: "like", value: liked ? "1" : "0")],
            requiresAuth: true
        )
    }
}

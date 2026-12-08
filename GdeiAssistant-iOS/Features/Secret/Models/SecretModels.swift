import Foundation

struct SecretPost: Codable, Identifiable, Hashable {
    let id: String
    let username: String
    let themeID: Int
    let title: String
    let summary: String
    let createdAt: String
    let likeCount: Int
    let commentCount: Int
    let isLiked: Bool
    let type: Int
    let timer: Int
    let state: Int
    let voiceURL: String?

    var isVoice: Bool { type != 0 }

    var timerText: String? {
        timer == 1 ? localizedString("secret.autoDelete") : nil
    }

    var stateText: String {
        switch state {
        case 1:
            return localizedString("secret.state.timedDelete")
        case 2:
            return localizedString("secret.state.adminDeleted")
        default:
            return localizedString("secret.state.published")
        }
    }
}

struct SecretPostDetail: Codable, Identifiable, Hashable {
    var id: String { post.id }

    let post: SecretPost
    let content: String
    let comments: [SecretComment]
    /// True when the separate comments request failed and no embedded comments were available.
    var commentsLoadFailed = false
}

enum SecretDraftMode: Int, Codable {
    case text = 0
    case voice = 1
}

struct SecretVoiceDraft: Codable, Hashable {
    let fileData: Data
    let fileName: String
    let mimeType: String
}

struct SecretDraft: Codable {
    let title: String
    let content: String?
    let themeID: Int
    let timerEnabled: Bool
    let mode: SecretDraftMode
    let voice: SecretVoiceDraft?
}

struct SecretComment: Codable, Identifiable, Hashable {
    let id: String
    let authorName: String
    let content: String
    let createdAt: String
    let avatarTheme: Int
}

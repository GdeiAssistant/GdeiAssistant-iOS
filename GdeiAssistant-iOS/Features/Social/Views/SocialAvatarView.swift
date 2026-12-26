import SwiftUI
import UIKit

/// Avatar loader for social surfaces: null stays placeholder; relative/same-host API paths use Bearer.
struct SocialAvatarView: View {
    let urlString: String?
    let size: CGFloat

    @EnvironmentObject private var container: AppContainer
    @State private var image: UIImage?

    init(urlString: String?, size: CGFloat = 44) {
        self.urlString = urlString
        self.size = size
    }

    /// Public avatar of a post's author; anonymous posts and accounts without one show the default.
    init(authorID: String?, size: CGFloat) {
        self.init(urlString: authorID.map { "/api/social/users/\($0)/avatar" }, size: size)
    }

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: urlString) {
            await reload()
        }
    }

    private var placeholder: some View {
        Image("avatar-default")
            .resizable()
    }

    private func reload() async {
        image = nil
        // Demo data has no pictures, and its token must never reach the server.
        guard RemoteMapperSupport.sanitizedText(urlString) != nil,
              container.environment.dataSourceMode == .remote else {
            return
        }
        let loaded = await container.authenticatedImageLoader.image(for: urlString)
        guard !Task.isCancelled else { return }
        image = loaded
    }
}

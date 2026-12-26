import SwiftUI

struct DSLoadingView: View {
    var text: String = localizedString("common.loading")

    var body: some View {
        VStack(spacing: DSSpacing.sm) {
            ProgressView()
                .tint(DSColor.primary)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(DSColor.subtitle)
        }
        .padding(.vertical, DSSpacing.xxl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .combine)
    }
}

import CoreImage
import SwiftUI
import UIKit

enum PEQRCodeGenerator {
    private static let context = CIContext()

    static func makeImage(from string: String) -> UIImage? {
        guard !string.isEmpty,
              let data = string.data(using: .utf8),
              let filter = CIFilter(name: "CIQRCodeGenerator") else {
            return nil
        }
        filter.setValue(data, forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")

        guard let outputImage = filter.outputImage,
              let cgImage = context.createCGImage(outputImage, from: outputImage.extent) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }
}

struct PEGuideView: View {
    let externalURLString: String

    @State private var qrImage: UIImage?
    @State private var showsCopiedToast = false
    @State private var toastDismissTask: Task<Void, Never>?

    init(externalURLString: String = AppConstants.PE.externalURLString) {
        self.externalURLString = externalURLString
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.md) {
                DSPageHeader(
                    eyebrow: localizedString("pe.eyebrow"),
                    title: localizedString("pe.title")
                )

                DSFlatCard(horizontalPadding: DSSpacing.md, verticalPadding: DSSpacing.md, spacing: 10) {
                    Text(localizedString("pe.headline"))
                        .font(.headline)
                        .foregroundStyle(DSColor.title)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(localizedString("pe.instructions"))
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .fixedSize(horizontal: false, vertical: true)

                    qrCodeSection
                        .frame(maxWidth: .infinity)
                        .padding(.top, 6)

                    Text(localizedString("pe.qrCaption"))
                        .font(.footnote)
                        .foregroundStyle(DSColor.subtitle)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)

                    DSButton(
                        title: localizedString("pe.copyLink"),
                        cornerRadius: DSRadius.tile,
                        accessibilityIdentifier: "pe.copyLink"
                    ) {
                        copyLink()
                    }
                    .padding(.top, 6)
                }

                Text(localizedString("pe.footnote"))
                    .font(.footnote)
                    .foregroundStyle(DSColor.subtitle)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, DSSpacing.lg)
            .padding(.vertical, DSSpacing.sm)
        }
        .background(DSColor.background.ignoresSafeArea())
        .navigationTitle(localizedString("pe.title"))
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .bottom) {
            if showsCopiedToast {
                copiedToast
                    .padding(.bottom, DSSpacing.xl)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .animation(.easeOut(duration: 0.2), value: showsCopiedToast)
        .onAppear {
            if qrImage == nil {
                qrImage = PEQRCodeGenerator.makeImage(from: externalURLString)
            }
        }
        .onDisappear {
            toastDismissTask?.cancel()
            toastDismissTask = nil
        }
    }

    @ViewBuilder
    private var qrCodeSection: some View {
        if let qrImage {
            Image(uiImage: qrImage)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .frame(width: 176, height: 176)
                .padding(12)
                .background(
                    Color.white,
                    in: RoundedRectangle(cornerRadius: DSRadius.control, style: .continuous)
                )
                .accessibilityLabel(localizedString("pe.qrAccessibility"))
                .accessibilityIdentifier("pe.qrCode")
        }
    }

    private var copiedToast: some View {
        Text(localizedString("pe.copiedToast"))
            .font(.subheadline.weight(.medium))
            .foregroundStyle(DSColor.onPrimary)
            .padding(.horizontal, DSSpacing.md)
            .padding(.vertical, 10)
            .background(DSColor.primary, in: Capsule())
            .accessibilityIdentifier("pe.copiedToast")
    }

    private func copyLink() {
        UIPasteboard.general.string = externalURLString
        showsCopiedToast = true
        toastDismissTask?.cancel()
        toastDismissTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            showsCopiedToast = false
        }
    }
}

#if DEBUG
#Preview {
    NavigationStack {
        PEGuideView()
    }
}
#endif

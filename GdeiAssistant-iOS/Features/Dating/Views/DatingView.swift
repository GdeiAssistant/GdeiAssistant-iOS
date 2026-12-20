import SwiftUI

struct DatingView: View {
    @StateObject private var viewModel: DatingHallViewModel
    @EnvironmentObject private var container: AppContainer
    @State private var isPublishPresented = false

    init(viewModel: DatingHallViewModel) {
        _viewModel = StateObject(wrappedValue: viewModel)
    }

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.md) {
                    DSPageHeader(
                        eyebrow: localizedString("dating.eyebrow"),
                        title: localizedString("dating.title")
                    )

                    DSUnderlineTabs(
                        tabs: DatingArea.allCases,
                        selected: areaBinding,
                        title: { $0.title }
                    )

                    if let errorMessage = viewModel.errorMessage, viewModel.displayState == .content {
                        DSInlineRetryBanner(message: errorMessage) {
                            Task { await viewModel.refresh() }
                        }
                    }

                    resultsContent
                }
                .padding(.horizontal, DSSpacing.lg)
                .padding(.top, DSSpacing.sm)
                .padding(.bottom, 88)
            }
            .background(DSColor.background.ignoresSafeArea())
            .refreshable {
                await viewModel.refresh()
            }

            // Publishing requires a faculty from the GDEI-only catalogue.
            if container.sessionState.school?.isDefault != false {
                DSPublishFloatingButton(
                    systemImage: "plus",
                    accessibilityLabel: localizedString("dating.publish"),
                    accessibilityIdentifier: "dating.publishEntry"
                ) {
                    isPublishPresented = true
                }
            }
        }
        .navigationTitle(localizedString("dating.title"))
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $isPublishPresented) {
            PublishDatingView(
                listViewModel: viewModel,
                viewModel: container.makePublishDatingViewModel()
            )
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(localizedString("dating.interactionCenter")) {
                    DatingCenterView(viewModel: container.makeDatingCenterViewModel())
                }
                .foregroundStyle(DSColor.primary)
            }
        }
        .task {
            await viewModel.loadIfNeeded()
        }
    }

    private var areaBinding: Binding<DatingArea> {
        Binding(
            get: { viewModel.selectedArea },
            set: { newValue in
                Task { await viewModel.updateArea(newValue) }
            }
        )
    }

    @ViewBuilder
    private var resultsContent: some View {
        switch viewModel.displayState {
        case .loading:
            DSLoadingView(text: localizedString("dating.loading"))
                .frame(maxWidth: .infinity, minHeight: 260)
        case .error(let message):
            DSErrorStateView(message: message) {
                Task { await viewModel.refresh() }
            }
            .frame(maxWidth: .infinity, minHeight: 280)
        case .empty:
            DSEmptyStateView(
                icon: "person.3",
                category: .community,
                title: localizedString("dating.noProfiles"),
                message: localizedString("dating.noProfilesMessage")
            )
            .frame(maxWidth: .infinity, minHeight: 280)
        case .content:
            DSHairlineList(viewModel.profiles, showsBottomDivider: true) { profile in
                NavigationLink {
                    DatingDetailView(
                        viewModel: viewModel,
                        profileID: profile.id,
                        loader: DatingDetailViewModel(profileID: profile.id) { id in
                            try await viewModel.fetchDetail(profileID: id)
                        }
                    )
                } label: {
                    DatingProfileRow(profile: profile)
                }
                .buttonStyle(DSPressableButtonStyle())
            }
        }
    }
}

private struct DatingProfileRow: View {
    let profile: DatingProfile

    var body: some View {
        DSHairlineRow(verticalPadding: 12) {
            HStack(alignment: .top, spacing: DSSpacing.sm) {
                DSRemoteImageView(
                    urlString: profile.imageURL,
                    cornerRadius: DSRadius.control,
                    fallbackSystemImage: "person.crop.rectangle",
                    accessibilityLabel: profile.nickname
                )
                .frame(width: 88, height: 112)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: DSSpacing.xs) {
                        Text(profile.nickname)
                            .font(DSTypography.headlineSerif)
                            .foregroundStyle(DSColor.title)
                            .lineLimit(1)

                        Spacer(minLength: 4)

                        Text(profile.area.title)
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(DSColor.primaryInk)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(DSColor.primarySoft, in: Capsule())
                    }

                    Text(profile.headline)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.subtitle)
                        .lineLimit(1)

                    Text(String(format: localizedString("dating.from"), profile.hometown))
                        .font(.caption)
                        .foregroundStyle(DSColor.tertiaryText)
                        .lineLimit(1)

                    Text(profile.bio)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.title)
                        .lineSpacing(3)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    NavigationStack {
        DatingView(viewModel: DatingHallViewModel(repository: MockDatingRepository()))
    }
    .environmentObject(container)
}
#endif

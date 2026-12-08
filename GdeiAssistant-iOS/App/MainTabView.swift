import SwiftUI
import Combine

struct MainTabView: View {
    @EnvironmentObject private var preferences: UserPreferences
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var sessionState: SessionState

    @StateObject private var homeViewModel: HomeViewModel
    @StateObject private var messagesViewModel: MessagesViewModel
    @StateObject private var profileViewModel: ProfileViewModel

    private let container: AppContainer

    init(container: AppContainer) {
        self.container = container
        _homeViewModel = StateObject(wrappedValue: container.makeHomeViewModel())
        _messagesViewModel = StateObject(wrappedValue: container.makeMessagesViewModel())
        _profileViewModel = StateObject(wrappedValue: container.makeProfileViewModel())
    }

    var body: some View {
        TabView(selection: $router.selectedTab) {
            HomeView(viewModel: homeViewModel, messagesViewModel: messagesViewModel)
                .tabItem {
                    Label("tab.home", systemImage: "house")
                }
                .tag(AppTab.home)

            MessagesView(viewModel: messagesViewModel)
                .tabItem {
                    Label("tab.info", systemImage: "bell")
                }
                .badge(messagesViewModel.totalUnreadCount)
                .tag(AppTab.messages)

            ProfileView(viewModel: profileViewModel)
                .tabItem {
                    Label("tab.profile", systemImage: "person")
                }
                .tag(AppTab.profile)
        }
        .task {
            messagesViewModel.currentAccountID = sessionState.currentUser?.id
            await messagesViewModel.refreshUnreadCounts()
        }
        .onChange(of: router.selectedTab) { _, tab in
            if tab == .messages {
                Task { await messagesViewModel.refreshUnreadCounts() }
            }
        }
        .onChange(of: sessionState.isLoggedIn) { _, isLoggedIn in
            if !isLoggedIn {
                messagesViewModel.currentAccountID = nil
                messagesViewModel.clearSessionState()
                profileViewModel.clearSessionState()
            }
        }
        .onChange(of: sessionState.currentUser?.id) { previousID, currentID in
            guard previousID != currentID else { return }
            messagesViewModel.currentAccountID = currentID
            messagesViewModel.clearSessionState()
            profileViewModel.clearSessionState()
            if currentID != nil {
                Task { await messagesViewModel.refreshUnreadCounts() }
            }
        }
        .onReceive(container.socialRealtimeManager.eventPublisher) { _ in
            guard sessionState.isLoggedIn else { return }
            Task { await messagesViewModel.refreshDirectMessageUnread() }
        }
        .onReceive(container.environment.$dataSourceMode.dropFirst().removeDuplicates()) { mode in
            homeViewModel.updateRepositories(
                scheduleRepository: container.campusServicesAssembly.scheduleRepository(for: mode),
                messagesRepository: container.profileAssembly.messagesRepository(for: mode),
                deliveryRepository: container.communityAssembly.deliveryRepository(for: mode)
            )
            messagesViewModel.updateRepositories(
                newsRepository: container.campusServicesAssembly.newsRepository(for: mode),
                messagesRepository: container.profileAssembly.messagesRepository(for: mode),
                socialRepository: container.socialAssembly.socialRepository(for: mode)
            )
            profileViewModel.updateRepository(
                container.profileAssembly.profileRepository(for: mode)
            )
        }
        .tint(DSColor.primary)
        .toolbarBackground(DSColor.background, for: .tabBar)
        .toolbarBackground(.visible, for: .tabBar)
    }
}

#if DEBUG
#Preview {
    let container = AppContainer.preview
    return MainTabView(container: container)
        .environmentObject(container)
        .environmentObject(container.userPreferences)
        .environmentObject(container.sessionState)
        .environmentObject(container.router)
}
#endif

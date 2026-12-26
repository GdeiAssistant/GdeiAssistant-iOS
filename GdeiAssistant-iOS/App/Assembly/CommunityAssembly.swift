import Foundation

/// Owns repository construction for community features:
/// topic, express, delivery, photograph, marketplace,
/// lost & found, secret, dating, and content reports.
@MainActor
struct CommunityAssembly {
    private let environment: AppEnvironment
    private let remoteTopicRepository: RemoteTopicRepository
    private let remoteExpressRepository: RemoteExpressRepository
    private let remoteDeliveryRepository: RemoteDeliveryRepository
    private let remotePhotographRepository: RemotePhotographRepository
    private let remoteMarketplaceRepository: RemoteMarketplaceRepository
    private let remoteLostFoundRepository: RemoteLostFoundRepository
    private let remoteSecretRepository: RemoteSecretRepository
    private let remoteDatingRepository: RemoteDatingRepository
    private let remoteModerationRepository: RemoteModerationRepository
    #if DEBUG
    private let mockTopicRepository: MockTopicRepository
    private let mockExpressRepository: MockExpressRepository
    private let mockDeliveryRepository: MockDeliveryRepository
    private let mockPhotographRepository: MockPhotographRepository
    private let mockMarketplaceRepository: MockMarketplaceRepository
    private let mockLostFoundRepository: MockLostFoundRepository
    private let mockSecretRepository: MockSecretRepository
    private let mockDatingRepository: MockDatingRepository
    private let mockModerationRepository: MockModerationRepository
    #endif

    var topicRepository: any TopicRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockTopicRepository : remoteTopicRepository
        #else
        return remoteTopicRepository
        #endif
    }
    var expressRepository: any ExpressRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockExpressRepository : remoteExpressRepository
        #else
        return remoteExpressRepository
        #endif
    }
    func deliveryRepository(for mode: DataSourceMode) -> any DeliveryRepository {
        #if DEBUG
        return mode == .mock ? mockDeliveryRepository : remoteDeliveryRepository
        #else
        return remoteDeliveryRepository
        #endif
    }

    var deliveryRepository: any DeliveryRepository {
        deliveryRepository(for: environment.dataSourceMode)
    }
    var photographRepository: any PhotographRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockPhotographRepository : remotePhotographRepository
        #else
        return remotePhotographRepository
        #endif
    }
    var marketplaceRepository: any MarketplaceRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockMarketplaceRepository : remoteMarketplaceRepository
        #else
        return remoteMarketplaceRepository
        #endif
    }
    var lostFoundRepository: any LostFoundRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockLostFoundRepository : remoteLostFoundRepository
        #else
        return remoteLostFoundRepository
        #endif
    }
    var secretRepository: any SecretRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockSecretRepository : remoteSecretRepository
        #else
        return remoteSecretRepository
        #endif
    }
    var datingRepository: any DatingRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockDatingRepository : remoteDatingRepository
        #else
        return remoteDatingRepository
        #endif
    }

    var moderationRepository: any ModerationRepository {
        #if DEBUG
        return environment.dataSourceMode == .mock ? mockModerationRepository : remoteModerationRepository
        #else
        return remoteModerationRepository
        #endif
    }

    init(apiClient: APIClient, environment: AppEnvironment) {
        self.environment = environment
        self.remoteTopicRepository = RemoteTopicRepository(apiClient: apiClient)
        self.remoteExpressRepository = RemoteExpressRepository(apiClient: apiClient)
        self.remoteDeliveryRepository = RemoteDeliveryRepository(apiClient: apiClient)
        self.remotePhotographRepository = RemotePhotographRepository(apiClient: apiClient)
        self.remoteMarketplaceRepository = RemoteMarketplaceRepository(apiClient: apiClient)
        self.remoteLostFoundRepository = RemoteLostFoundRepository(apiClient: apiClient)
        self.remoteSecretRepository = RemoteSecretRepository(apiClient: apiClient)
        self.remoteDatingRepository = RemoteDatingRepository(apiClient: apiClient)
        self.remoteModerationRepository = RemoteModerationRepository(apiClient: apiClient)
        #if DEBUG
        self.mockTopicRepository = MockTopicRepository()
        self.mockExpressRepository = MockExpressRepository()
        self.mockDeliveryRepository = MockDeliveryRepository()
        self.mockPhotographRepository = MockPhotographRepository()
        self.mockMarketplaceRepository = MockMarketplaceRepository()
        self.mockLostFoundRepository = MockLostFoundRepository()
        self.mockSecretRepository = MockSecretRepository()
        self.mockDatingRepository = MockDatingRepository()
        self.mockModerationRepository = MockModerationRepository()
        #endif
    }

    // MARK: - ViewModel Factories

    func makeTopicViewModel() -> TopicViewModel {
        TopicViewModel(repository: topicRepository)
    }

    func makePublishTopicViewModel() -> PublishTopicViewModel {
        PublishTopicViewModel(repository: topicRepository)
    }

    func makeExpressViewModel() -> ExpressViewModel {
        ExpressViewModel(repository: expressRepository)
    }

    func makePublishExpressViewModel() -> PublishExpressViewModel {
        PublishExpressViewModel(repository: expressRepository)
    }

    func makeDeliveryViewModel() -> DeliveryViewModel {
        DeliveryViewModel(repository: deliveryRepository)
    }

    func makePublishDeliveryViewModel() -> PublishDeliveryViewModel {
        PublishDeliveryViewModel(repository: deliveryRepository)
    }

    func makePhotographViewModel() -> PhotographViewModel {
        PhotographViewModel(repository: photographRepository)
    }

    func makePublishPhotographViewModel() -> PublishPhotographViewModel {
        PublishPhotographViewModel(repository: photographRepository)
    }

    func makeMarketplaceViewModel() -> MarketplaceViewModel {
        MarketplaceViewModel(repository: marketplaceRepository)
    }

    func makePublishMarketplaceViewModel() -> PublishMarketplaceViewModel {
        PublishMarketplaceViewModel()
    }

    func makeLostFoundViewModel() -> LostFoundViewModel {
        LostFoundViewModel(repository: lostFoundRepository)
    }

    func makePublishLostFoundViewModel() -> PublishLostFoundViewModel {
        PublishLostFoundViewModel()
    }

    func makeSecretViewModel() -> SecretViewModel {
        SecretViewModel(repository: secretRepository)
    }

    func makePublishSecretViewModel() -> PublishSecretViewModel {
        PublishSecretViewModel()
    }

    func makeDatingViewModel() -> DatingHallViewModel {
        DatingHallViewModel(repository: datingRepository)
    }

    func makePublishDatingViewModel(profileRepository: any ProfileRepository) -> PublishDatingViewModel {
        PublishDatingViewModel(profileRepository: profileRepository)
    }

    func makeDatingCenterViewModel(initialTab: DatingCenterTab = .received) -> DatingCenterViewModel {
        let viewModel = DatingCenterViewModel(repository: datingRepository)
        viewModel.selectedTab = initialTab
        return viewModel
    }
}

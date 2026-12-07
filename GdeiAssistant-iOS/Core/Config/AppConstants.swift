import Foundation

private final class AppBuildSettingsBundleToken: NSObject {}

private enum AppBuildSettings {
    private enum Keys {
        static let apiBaseURLDevelopment = "GDEIAPIBaseURLDevelopment"
        static let apiBaseURLStaging = "GDEIAPIBaseURLStaging"
        static let apiBaseURLProduction = "GDEIAPIBaseURLProduction"
        static let defaultNetworkEnvironment = "GDEIDefaultNetworkEnvironment"
        static let allowRuntimeDebugOptions = "GDEIAllowRuntimeDebugOptions"
        static let certificatePinsDevelopment = "GDEICertificatePinsDevelopment"
        static let certificatePinsStaging = "GDEICertificatePinsStaging"
        static let certificatePinsProduction = "GDEICertificatePinsProduction"
        static let peExternalURL = "GDEIPEExternalURL"
    }

    private static let configurationBundle: Bundle = {
        if let info = Bundle.main.infoDictionary,
           info[Keys.apiBaseURLDevelopment] != nil {
            return Bundle.main
        }
        return Bundle(for: AppBuildSettingsBundleToken.self)
    }()

    static func apiBaseURLDevelopment(default defaultValue: String) -> String {
        string(for: Keys.apiBaseURLDevelopment, default: defaultValue)
    }

    static func apiBaseURLStaging(default defaultValue: String) -> String {
        string(for: Keys.apiBaseURLStaging, default: defaultValue)
    }

    static func apiBaseURLProduction(default defaultValue: String) -> String {
        string(for: Keys.apiBaseURLProduction, default: defaultValue)
    }

    static func defaultNetworkEnvironment(default defaultValue: String) -> String {
        string(for: Keys.defaultNetworkEnvironment, default: defaultValue)
    }

    static func allowRuntimeDebugOptions(default defaultValue: Bool) -> Bool {
        bool(for: Keys.allowRuntimeDebugOptions, default: defaultValue)
    }

    static func certificatePinsDevelopment(default defaultValue: String) -> String {
        string(for: Keys.certificatePinsDevelopment, default: defaultValue)
    }

    static func certificatePinsStaging(default defaultValue: String) -> String {
        string(for: Keys.certificatePinsStaging, default: defaultValue)
    }

    static func certificatePinsProduction(default defaultValue: String) -> String {
        string(for: Keys.certificatePinsProduction, default: defaultValue)
    }

    static func peExternalURL(default defaultValue: String) -> String {
        string(for: Keys.peExternalURL, default: defaultValue)
    }

    private static func string(for key: String, default defaultValue: String) -> String {
        if let value = configurationBundle.object(forInfoDictionaryKey: key) as? String,
           !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return value
        }

        if let value = ProcessInfo.processInfo.environment[key],
           !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return value
        }

        return defaultValue
    }

    private static func bool(for key: String, default defaultValue: Bool) -> Bool {
        if let value = configurationBundle.object(forInfoDictionaryKey: key) as? Bool {
            return value
        }

        if let value = configurationBundle.object(forInfoDictionaryKey: key) as? String {
            return NSString(string: value).boolValue
        }

        if let value = ProcessInfo.processInfo.environment[key] {
            return NSString(string: value).boolValue
        }

        return defaultValue
    }
}

enum AppConstants {
    enum Brand {
        // 品牌名为专有名词（广东第二师范学院校名），保持原文不做本地化
        nonisolated static let displayName = "广东第二师范学院校园助手系统"
        nonisolated static let shortDisplayName = "校园助手系统"
    }

    enum Delivery {
        nonisolated static var defaultTaskName: String { localizedString("delivery.fallback.taskName") }
        nonisolated static let defaultPickupCode = "00000000000"
    }

    enum PE {
        nonisolated static let defaultExternalURLString = "https://open.weixin.qq.com/connect/oauth2/authorize?appid=wxa2d196aa4b8a7600&redirect_uri=http%3A%2F%2F5itsn.com%2FWeixin%2FOAuth2%2FUserInfoCallback&response_type=code&scope=snsapi_userinfo&state=TestUrlTestResult&connect_redirect=1#wechat_redirect"
        static let externalURLString = AppBuildSettings.peExternalURL(default: defaultExternalURLString)
    }

    enum API {
        static let devBaseURLString = AppBuildSettings.apiBaseURLDevelopment(default: "http://localhost:8080/api")
        static let stagingBaseURLString = AppBuildSettings.apiBaseURLStaging(
            default: "https://gdeiassistant.azurewebsites.net/api"
        )
        static let prodBaseURLString = AppBuildSettings.apiBaseURLProduction(default: "https://gdeiassistant.azurewebsites.net/api")
        static let defaultNetworkEnvironment = AppBuildSettings.defaultNetworkEnvironment(default: "prod")
        static let allowsRuntimeDebugOptions = AppBuildSettings.allowRuntimeDebugOptions(
            default: _isDebugAssertConfiguration()
        )
        static let devCertificatePins = AppBuildSettings.certificatePinsDevelopment(default: "")
        static let stagingCertificatePins = AppBuildSettings.certificatePinsStaging(default: "")
        static let prodCertificatePins = AppBuildSettings.certificatePinsProduction(default: "")

        static let authorizationHeader = "Authorization"
        static let clientTypeHeader = "X-Client-Type"
        static let contentTypeHeader = "Content-Type"
        static let acceptHeader = "Accept"
        static let jsonMimeType = "application/json"
        static let formURLEncodedMimeType = "application/x-www-form-urlencoded; charset=utf-8"
        static let clientType = "IOS"

        static let successCodes: Set<Int> = [0, 200]
        static let unauthorizedBusinessCodes: Set<Int> = [401, 40101, 100401, 1001]

        static var certificatePinsByHost: [String: Set<String>] {
            var pinsByHost: [String: Set<String>] = [:]
            addPins(from: devCertificatePins, baseURLString: devBaseURLString, to: &pinsByHost)
            addPins(from: stagingCertificatePins, baseURLString: stagingBaseURLString, to: &pinsByHost)
            addPins(from: prodCertificatePins, baseURLString: prodBaseURLString, to: &pinsByHost)
            return pinsByHost
        }

        private static func addPins(
            from rawPins: String,
            baseURLString: String,
            to pinsByHost: inout [String: Set<String>]
        ) {
            guard let host = URL(string: baseURLString)?.host?.lowercased() else { return }
            let pins = parseCertificatePins(rawPins)
            guard !pins.isEmpty else { return }
            pinsByHost[host, default: []].formUnion(pins)
        }

        private static func parseCertificatePins(_ rawPins: String) -> Set<String> {
            let placeholders: Set<String> = [
                "BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB=",
                "CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC="
            ]
            let separators = CharacterSet(charactersIn: ",; \n\t")
            return Set(
                rawPins.components(separatedBy: separators)
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .map { $0.hasPrefix("sha256/") ? String($0.dropFirst("sha256/".count)) : $0 }
                    .filter { !$0.isEmpty }
                    .filter { !placeholders.contains($0) }
            )
        }
    }

    enum UserDefaultsKeys {
        nonisolated static let useMockData = "use_mock_data"
        nonisolated static let networkEnvironment = "network_environment"
        nonisolated static let selectedLocale = "selected_locale"
        nonisolated static let selectedTheme = "selected_theme"
        nonisolated static let legacySelectedAccent = "gdei.theme.accent"
        nonisolated static let fontScaleStep = "font_scale_step"
    }
}

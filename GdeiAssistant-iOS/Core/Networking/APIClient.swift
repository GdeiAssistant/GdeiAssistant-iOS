import Foundation
import OSLog

@MainActor
final class APIClient {
    typealias UnauthorizedHandler = @MainActor () -> Void

    private let session: URLSession
    private let requestBuilder: RequestBuilder
    private let onUnauthorized: UnauthorizedHandler
    private let tokenProvider: @MainActor () -> String?
    private let isOtherSchool: @MainActor () -> Bool
    private let decoder = JSONDecoder()

    init(
        environment: AppEnvironment,
        session: URLSession = .shared,
        tokenProvider: @escaping @MainActor () -> String?,
        isOtherSchool: @escaping @MainActor () -> Bool = { false },
        onUnauthorized: @escaping UnauthorizedHandler
    ) {
        self.isOtherSchool = isOtherSchool
        self.tokenProvider = tokenProvider
        self.session = session
        self.requestBuilder = RequestBuilder(environment: environment, tokenProvider: tokenProvider)
        self.onUnauthorized = onUnauthorized
    }

    // No actor-bound cleanup. Avoid the iOS 26.2 MainActor isolated-deinit
    // back-deployment crash on synchronous release (swiftlang/swift#87316).
    nonisolated deinit {}

    func get<T: Decodable>(
        _ path: String,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> T {
        let request = APIRequest.get(path: path, queryItems: queryItems, requiresAuth: requiresAuth)
        return try await execute(request, responseType: T.self)
    }

    func post<Body: Encodable, T: Decodable>(
        _ path: String,
        body: Body,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> T {
        let request = try APIRequest.post(path: path, body: body, queryItems: queryItems, requiresAuth: requiresAuth)
        return try await execute(request, responseType: T.self)
    }

    func post<T: Decodable>(
        _ path: String,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> T {
        let request = APIRequest.post(path: path, queryItems: queryItems, requiresAuth: requiresAuth)
        return try await execute(request, responseType: T.self)
    }

    func postForm<T: Decodable>(
        _ path: String,
        fields: [FormFieldValue],
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true,
        headers: [String: String] = [:]
    ) async throws -> T {
        let request = APIRequest.postForm(
            path: path,
            fields: fields,
            queryItems: queryItems,
            requiresAuth: requiresAuth,
            headers: headers
        )
        return try await execute(request, responseType: T.self)
    }

    func postMultipart<T: Decodable>(
        _ path: String,
        fields: [FormFieldValue],
        files: [MultipartFormFile],
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> T {
        let payload = MultipartFormDataBuilder.build(fields: fields, files: files)
        let request = APIRequest.postMultipart(
            path: path,
            payload: payload,
            queryItems: queryItems,
            requiresAuth: requiresAuth
        )
        return try await execute(request, responseType: T.self)
    }

    func put<Body: Encodable, T: Decodable>(
        _ path: String,
        body: Body,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> T {
        let request = try APIRequest.put(path: path, body: body, queryItems: queryItems, requiresAuth: requiresAuth)
        return try await execute(request, responseType: T.self)
    }

    func put<T: Decodable>(
        _ path: String,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> T {
        let request = APIRequest.put(path: path, queryItems: queryItems, requiresAuth: requiresAuth)
        return try await execute(request, responseType: T.self)
    }

    func delete<T: Decodable>(
        _ path: String,
        queryItems: [URLQueryItem] = [],
        requiresAuth: Bool = true
    ) async throws -> T {
        let request = APIRequest.delete(path: path, queryItems: queryItems, requiresAuth: requiresAuth)
        return try await execute(request, responseType: T.self)
    }

    private func execute<T: Decodable>(
        _ request: APIRequest,
        responseType: T.Type
    ) async throws -> T {
        let page = PageTranslation.current
        let viewNumber = page?.viewNumber ?? 0
        do {
            let value = try await perform(request, responseType: responseType, page: page, viewNumber: viewNumber)
            page?.noteAnswer(viewNumber: viewNumber, path: request.path, succeeded: true)
            return value
        } catch {
            // A newer load of the same page cancels the earlier one; that is not a failure.
            if !Task.isCancelled { page?.noteAnswer(viewNumber: viewNumber, path: request.path, succeeded: false) }
            throw error
        }
    }

    private func perform<T: Decodable>(
        _ request: APIRequest,
        responseType: T.Type,
        page: PageTranslation?,
        viewNumber: Int
    ) async throws -> T {
        var urlRequest = try requestBuilder.build(from: request)
        if page?.showsOriginal == true, Self.readsContent(request) {
            // The server sends texts untranslated to Simplified Chinese readers.
            urlRequest.setValue(AppLanguage.simplifiedChinese.rawValue, forHTTPHeaderField: "Accept-Language")
        }
        let scoped = request.requiresAuth && isOtherSchool()
        let requestId = urlRequest.value(forHTTPHeaderField: "X-Request-ID") ?? "?"
        let method = urlRequest.httpMethod ?? "?"
        let path = urlRequest.url?.path ?? "?"
        let start = Date()

        let data: Data
        let response: URLResponse

        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch {
            let elapsed = Int(Date().timeIntervalSince(start) * 1000)
            AppLogger.network.warning("rid:\(requestId) | \(method) \(path) | FAILED | \(elapsed)ms | \(error.localizedDescription)")
            throw NetworkError.transport(error)
        }

        guard let httpResponse = response as? HTTPURLResponse else {
            throw NetworkError.invalidResponse
        }

        if httpResponse.value(forHTTPHeaderField: "X-Machine-Translated") == "true" {
            page?.noteTranslated(viewNumber: viewNumber, path: request.path)
        }

        let elapsed = Int(Date().timeIntervalSince(start) * 1000)
        let backendRid = httpResponse.value(forHTTPHeaderField: "X-Request-ID")
        if let backendRid {
            AppLogger.network.info("client-rid:\(requestId) backend-rid:\(backendRid) | \(method) \(path) | \(httpResponse.statusCode) | \(elapsed)ms")
        } else {
            AppLogger.network.info("rid:\(requestId) | \(method) \(path) | \(httpResponse.statusCode) | \(elapsed)ms")
        }

        if httpResponse.statusCode == 401 {
            handleUnauthorized(for: urlRequest)
            throw NetworkError.unauthorized
        }

        if !(200 ... 299).contains(httpResponse.statusCode) {
            let failure = parseFailure(from: data)
            if let errorCode = failure.errorCode {
                throw NetworkError.contract(
                    statusCode: httpResponse.statusCode,
                    message: failure.message,
                    errorCode: errorCode
                )
            }
            throw NetworkError.httpStatus(httpResponse.statusCode, failure.message)
        }

        if httpResponse.statusCode == 204 || data.isEmpty {
            if let empty = Self.emptyPayload(as: responseType) { return empty }
            throw NetworkError.noData
        }

        let apiResponse: APIResponse<T>
        do {
            apiResponse = try decoder.decode(APIResponse<T>.self, from: data)
        } catch {
            throw NetworkError.decoding(error)
        }

        if !apiResponse.isSuccess {
            if AppConstants.API.unauthorizedBusinessCodes.contains(apiResponse.code)
                || apiResponse.errorCode == SocialErrorCode.authRequired {
                handleUnauthorized(for: urlRequest)
                throw NetworkError.unauthorized
            }
            let isSchoolFailure = scoped && httpResponse.statusCode == 200 && apiResponse.success == false
            let isGradeQuery = request.method == .get && request.path == "/grade"
            if let errorCode = apiResponse.errorCode {
                if isSchoolFailure {
                    if errorCode == "FEATURE_NOT_ENABLED" {
                        throw NetworkError.schoolFeatureUnavailable
                    }
                    if isGradeQuery, errorCode == "ACADEMIC_YEAR_UNAVAILABLE" {
                        throw NetworkError.gradeYearUnavailable
                    }
                }
                throw NetworkError.contract(
                    statusCode: apiResponse.code,
                    message: apiResponse.message,
                    errorCode: errorCode
                )
            }
            // Older backends omit both codes. Match only their exact translations.
            if isSchoolFailure, apiResponse.code == -1 {
                for locale in AppLanguage.supportedLocaleIdentifiers {
                    if apiResponse.message == localizedString("network.featureDisabled", locale: locale) {
                        throw NetworkError.schoolFeatureUnavailable
                    }
                    if isGradeQuery,
                       apiResponse.message == localizedString("grade.currentYearUnavailable", locale: locale) {
                        throw NetworkError.gradeYearUnavailable
                    }
                }
            }
            throw NetworkError.server(code: apiResponse.code, message: apiResponse.message)
        }

        if let payload = apiResponse.data {
            return payload
        }

        if let empty = Self.emptyPayload(as: responseType) {
            return empty
        }

        throw NetworkError.noData
    }

    /// Writes keep the messages of their answer in the user's language; the card query is a POST that only reads.
    private static func readsContent(_ request: APIRequest) -> Bool {
        request.method == .get || request.path == "/card/query"
    }

    private static func emptyPayload<T>(as responseType: T.Type) -> T? {
        guard responseType == EmptyPayload.self else { return nil }
        return EmptyPayload() as? T
    }

    private func handleUnauthorized(for request: URLRequest) {
        guard let token = tokenProvider(), !token.isEmpty,
              request.value(forHTTPHeaderField: "Authorization") == "Bearer \(token)" else { return }
        onUnauthorized()
    }

    private func parseFailure(from data: Data) -> (message: String, errorCode: String?) {
        if let response = try? decoder.decode(APIResponse<EmptyPayload>.self, from: data) {
            return (response.message, response.errorCode)
        }

        return ("", nil)
    }
}

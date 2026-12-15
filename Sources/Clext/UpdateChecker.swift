import Foundation

struct GitHubRelease: Decodable {
    let tagName: String
    let htmlURL: URL

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case htmlURL = "html_url"
    }
}

enum UpdateCheckResult {
    case current(String)
    case available(version: String, releaseURL: URL)
}

enum UpdateChecker {
    static func checkForUpdates() async throws -> UpdateCheckResult {
        let currentVersion = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let endpoint = URL(string: "https://api.github.com/repos/xuxiaoooo/Clext/releases/latest")!
        var request = URLRequest(url: endpoint)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 12
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Clext/\(currentVersion)", forHTTPHeaderField: "User-Agent")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 12
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        let (data, response) = try await session.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse, httpResponse.statusCode == 200 else {
            throw UpdateCheckerError.invalidResponse
        }

        let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
        let latestVersion = normalizedVersion(release.tagName)
        if isVersion(latestVersion, newerThan: currentVersion) {
            return .available(version: latestVersion, releaseURL: release.htmlURL)
        }
        return .current(currentVersion)
    }

    private static func normalizedVersion(_ version: String) -> String {
        version.hasPrefix("v") ? String(version.dropFirst()) : version
    }

    private static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let candidateParts = normalizedVersion(candidate).split(separator: ".").map { Int($0) ?? 0 }
        let currentParts = normalizedVersion(current).split(separator: ".").map { Int($0) ?? 0 }
        let count = max(candidateParts.count, currentParts.count)

        for index in 0..<count {
            let candidatePart = index < candidateParts.count ? candidateParts[index] : 0
            let currentPart = index < currentParts.count ? currentParts[index] : 0
            if candidatePart != currentPart {
                return candidatePart > currentPart
            }
        }
        return false
    }
}

enum UpdateCheckerError: Error {
    case invalidResponse
}

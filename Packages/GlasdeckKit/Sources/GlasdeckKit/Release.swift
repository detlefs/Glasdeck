import Foundation

/// A newer version on GitHub. The app only reports it; it never updates itself.
public struct Release: Equatable, Sendable {
    public var version: String
    public var page: URL

    public static func newest(than current: String, repository: String, session: URLSession = .shared) async throws -> Release? {
        struct Answer: Decodable { var tag_name: String, html_url: URL }
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!, timeoutInterval: 20)
        request.setValue("Glasdeck", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        // No release yet, or the repository is private.
        if (response as? HTTPURLResponse)?.statusCode == 404 { return nil }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        let answer = try JSONDecoder().decode(Answer.self, from: data)
        let version = answer.tag_name.hasPrefix("v") ? String(answer.tag_name.dropFirst()) : answer.tag_name
        guard version.compare(current, options: .numeric) == .orderedDescending, answer.html_url.host() == "github.com" else { return nil }
        return Release(version: version, page: answer.html_url)
    }
}

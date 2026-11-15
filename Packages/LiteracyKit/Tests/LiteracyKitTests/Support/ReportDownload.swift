import Foundation

/// Copies the word reports the server holds and this Mac lacks into the inbox, with their images
/// (008-recognition-quality Story 3). Mac only: it lives in the test target, never in the app.
/// It talks to the owner-only routes `GET /v1/word-reports` and `GET /v1/word-reports/<id>` with the owner's key.
struct ReportDownload {
    struct Outcome: Equatable {
        /// The reports copied this run.
        var copied: [UUID] = []
        /// Why nothing (or not everything) was copied; never contains the key.
        var problem: String?
    }

    let server: URL
    let key: String
    /// Ephemeral: no disk cache, so a report's image is never kept outside the inbox.
    var session = URLSession(configuration: .ephemeral)

    private static let pageLimit = 50
    private static let timeout: TimeInterval = 30

    /// The server and key from `LITERACY_API_URL` and `LITERACY_OWNER_KEY`, or nil with the missing name.
    static func fromEnvironment(_ environment: [String: String] = ProcessInfo.processInfo.environment) -> (ReportDownload?, why: String?) {
        guard let url = environment["LITERACY_API_URL"].flatMap(URL.init(string:)), url.scheme != nil else {
            return (nil, "LITERACY_API_URL is not set")
        }
        guard let key = environment["LITERACY_OWNER_KEY"], !key.isEmpty else { return (nil, "LITERACY_OWNER_KEY is not set") }
        return (ReportDownload(server: url, key: key), nil)
    }

    /// Copies every listed report whose `<id>.json` is not in `folder`. An unreachable server or a refused key stops it
    /// with `problem` set and leaves what was already there; a report is written image first, JSON last, so a
    /// half-copied report is never a case.
    func copyMissing(into folder: URL) async -> Outcome {
        var outcome = Outcome()
        do {
            let have = Set(((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
                .filter { $0.pathExtension == "json" }.map { $0.deletingPathExtension().lastPathComponent.lowercased() })
            let wanted = try await listing().filter { !have.contains($0.uuidString.lowercased()) }
            for id in wanted {
                let (data, response) = try await fetch(path: "v1/word-reports/\(id.uuidString.lowercased())")
                try Self.check(response)
                let parts = Self.parts(of: data, contentType: response.value(forHTTPHeaderField: "Content-Type") ?? "")
                guard let report = parts["report"] else { throw Problem("report \(id.uuidString.prefix(8)) came back without its JSON") }
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                if let image = parts["original"] { try image.write(to: folder.appending(path: "\(id.uuidString).png"), options: .atomic) }
                try report.write(to: folder.appending(path: "\(id.uuidString).json"), options: .atomic)
                outcome.copied.append(id)
            }
        } catch {
            outcome.problem = (error as? Problem)?.message ?? "the server is unreachable (\((error as? URLError)?.code.rawValue ?? 0))"
        }
        return outcome
    }

    private struct Problem: Error {
        let message: String
        init(_ message: String) { self.message = message }
    }

    /// Every listed id, paging by receipt date while the server says there are more.
    private func listing() async throws -> [UUID] {
        var ids: [UUID] = []
        var since: String?
        for _ in 0..<Self.pageLimit {
            let (data, response) = try await fetch(path: "v1/word-reports", since: since)
            try Self.check(response)
            struct Page: Decodable {
                struct Entry: Decodable { let id: String; let receivedAt: String }
                let reports: [Entry]
                let truncated: Bool
            }
            guard let page = try? JSONDecoder().decode(Page.self, from: data) else { throw Problem("the report list was not understood") }
            let fresh = page.reports.compactMap { UUID(uuidString: $0.id) }.filter { !ids.contains($0) }
            ids += fresh
            guard page.truncated, let last = page.reports.last else { return ids }
            guard !fresh.isEmpty else { throw Problem("the server's list did not advance; the copy is incomplete") }
            since = last.receivedAt
        }
        throw Problem("the server's list is longer than \(Self.pageLimit) pages; the copy is incomplete")
    }

    private func fetch(path: String, since: String? = nil) async throws -> (Data, HTTPURLResponse) {
        var components = URLComponents(url: server.appending(path: path), resolvingAgainstBaseURL: false)
        if let since { components?.queryItems = [URLQueryItem(name: "since", value: since)] }
        guard let url = components?.url else { throw Problem("LITERACY_API_URL is not a usable address") }
        var request = URLRequest(url: url, timeoutInterval: Self.timeout)
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw Problem("the server's answer was not HTTP") }
        return (data, http)
    }

    private static func check(_ response: HTTPURLResponse) throws {
        switch response.statusCode {
        case 200: return
        case 401: throw Problem("the server refused the owner key (401)")
        default: throw Problem("the server answered \(response.statusCode)")
        }
    }

    /// The named parts of a `multipart/form-data` body.
    static func parts(of body: Data, contentType: String) -> [String: Data] {
        guard let range = contentType.range(of: "boundary=") else { return [:] }
        let boundary = String(contentType[range.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: "\" ;"))
        let delimiter = Data("--\(boundary)".utf8)
        let headerEnd = Data("\r\n\r\n".utf8)
        var out: [String: Data] = [:]
        var cursor = body.range(of: delimiter)?.upperBound
        while let start = cursor, let next = body.range(of: delimiter, in: start..<body.endIndex) {
            let part = body[start..<next.lowerBound]
            cursor = next.upperBound
            guard let split = part.range(of: headerEnd) else { continue }
            let head = String(decoding: part[part.startIndex..<split.lowerBound], as: UTF8.self)
            guard let name = head.range(of: #"name="([^"]+)""#, options: .regularExpression)
                .map({ String(head[$0].dropFirst(6).dropLast()) }) else { continue }
            var content = part[split.upperBound...]
            if content.suffix(2) == Data("\r\n".utf8) { content = content.dropLast(2) }
            out[name] = Data(content)
        }
        return out
    }
}

import Foundation

/// Sends requests through one background `URLSession`, so the system holds a request until the network returns and
/// finishes it with the app closed (007-telemetry-logging R7). Each body is written to a file first, because a
/// background session uploads only from files. Force-quit cancels the tasks; the queue asks `inFlight()` at launch
/// and sends again whatever is unsent and not in flight.
public final class BackgroundTransport: NSObject, DeliveryTransport, URLSessionDataDelegate, @unchecked Sendable {
    public static let sessionIdentifier = "com.davidshi.literacy.delivery"

    private let bodyFolder: URL
    private let onReply: @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void
    private let lock = NSLock()
    private var replyBodies: [Int: Data] = [:]
    private var launchCompletion: (@Sendable () -> Void)?
    private var _session: URLSession?

    /// `onReply` receives what a request carried and how it ended; wire it to `DeliveryQueue.complete`.
    public init(identifier: String = sessionIdentifier,
                bodyFolder: URL = URL.cachesDirectory.appending(path: "Delivery"),
                onReply: @escaping @Sendable (DeliveryItem.Payload, DeliveryReply) -> Void) {
        self.identifier = identifier
        self.bodyFolder = bodyFolder
        self.onReply = onReply
        super.init()
    }

    private let identifier: String

    static func configuration(identifier: String) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.background(withIdentifier: identifier)
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        return configuration
    }

    static func request(to server: InstallIdentity.Server, installID: UUID, appVersion: String,
                        path: String = "/v1/telemetry", contentType: String = "application/json") -> URLRequest {
        var request = URLRequest(url: server.url.appending(path: path))
        request.httpMethod = "POST"
        request.setValue("Bearer \(server.key)", forHTTPHeaderField: "Authorization")
        request.setValue(installID.uuidString, forHTTPHeaderField: "X-Install-ID")
        request.setValue(appVersion, forHTTPHeaderField: "X-App-Version")
        request.setValue(contentType, forHTTPHeaderField: "Content-Type")
        return request
    }

    /// `<batch id>|<kind:id,…>` or `<batch id>|report:<id>`: the body file's name and what the request carried.
    static func description(for item: DeliveryItem) -> String { "\(item.id.uuidString)|\(item.taskDescription)" }

    static func parse(_ description: String) -> (batch: UUID, payload: DeliveryItem.Payload)? {
        let parts = description.split(separator: "|", maxSplits: 1)
        guard parts.count == 2, let batch = UUID(uuidString: String(parts[0])),
              let payload = DeliveryItem.payload(fromTaskDescription: String(parts[1])) else { return nil }
        return (batch, payload)
    }

    private var session: URLSession {
        lock.withLock {
            if let _session { return _session }
            let made = URLSession(configuration: Self.configuration(identifier: identifier), delegate: self, delegateQueue: nil)
            _session = made
            return made
        }
    }

    public func send(_ item: DeliveryItem, to server: InstallIdentity.Server, installID: UUID, appVersion: String) {
        let file = bodyFolder.appending(path: item.id.uuidString)
        do {
            try FileManager.default.createDirectory(at: bodyFolder, withIntermediateDirectories: true)
            try item.body.write(to: file, options: .atomic)
        } catch {
            return   // nothing was handed over; the entries stay unsent and go on the next trigger
        }
        let request = Self.request(to: server, installID: installID, appVersion: appVersion, path: item.path,
                                   contentType: item.contentType)
        let task = session.uploadTask(with: request, fromFile: file)
        task.taskDescription = Self.description(for: item)
        task.resume()
    }

    public func inFlight() async -> Set<UUID> {
        let tasks = await session.allTasks
        return Set(tasks.compactMap { $0.taskDescription.flatMap(Self.parse) }.flatMap { parsed in
            switch parsed.payload {
            case .telemetry(let entries): entries.map(\.id)
            case .report(let id): [id]
            }
        })
    }

    public func cancel(report: UUID) async {
        for task in await session.allTasks {
            if case .report(report)? = task.taskDescription.flatMap(Self.parse)?.payload { task.cancel() }
        }
    }

    /// The app delegate's `handleEventsForBackgroundURLSession` completion, called once the session has delivered
    /// every event that woke the app.
    public func handleEvents(completion: @escaping @Sendable () -> Void) {
        lock.withLock { launchCompletion = completion }
        _ = session
    }

    /// A task has ended: tell the queue and delete its body file.
    func finish(description: String, status: Int?, body: Data?) {
        guard let parsed = Self.parse(description) else { return }
        try? FileManager.default.removeItem(at: bodyFolder.appending(path: parsed.batch.uuidString))
        var text: String?
        if let body, let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any] {
            text = object["error"] as? String
        }
        onReply(parsed.payload, DeliveryReply(status: status, errorText: text))
    }

    // MARK: URLSession delegate

    public func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.withLock { replyBodies[dataTask.taskIdentifier, default: Data()].append(data) }
    }

    public func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let body = lock.withLock { replyBodies.removeValue(forKey: task.taskIdentifier) }
        let status = error == nil ? (task.response as? HTTPURLResponse)?.statusCode : nil
        finish(description: task.taskDescription ?? "", status: status, body: body)
    }

    public func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        let completion = lock.withLock { () -> (@Sendable () -> Void)? in
            defer { launchCompletion = nil }
            return launchCompletion
        }
        completion?()
    }
}

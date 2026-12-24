import Foundation
import Network

/// Lightweight loopback HTTP proxy (`127.0.0.1:<ephemeral>`) powered by `URLSession` + `NWListener`.
///
/// Gives `AVPlayer` a clean standard `.m4a` HTTP URL with `206 Partial Content` byte-range support
/// while `URLSession` handles `googlevideo.com` TLS/headers (eliminates iOS 15 `mediaserverd` `-1` errors).
///
/// Strictly iOS 15.0+ and Swift 6 concurrency-safe (synchronous `NSLock` helpers, no `withLock`).
nonisolated final class KanyonLocalAudioProxy: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    nonisolated static let shared = KanyonLocalAudioProxy()

    private struct StreamTarget: Sendable {
        let remoteURL: URL
        let userAgent: String
        let contentType: String
    }

    private final class RelayState: @unchecked Sendable {
        let connection: NWConnection
        let isHead: Bool
        var sentHeaders = false
        var finished = false
        weak var task: URLSessionDataTask?

        nonisolated init(connection: NWConnection, isHead: Bool) {
            self.connection = connection
            self.isHead = isHead
        }
    }

    private let lock = NSLock()
    private let queue = DispatchQueue(label: "com.kanyonsix.play.localproxy")
    private var listener: NWListener?
    private var port: UInt16 = 0
    private var targets: [String: StreamTarget] = [:]
    private var relays: [Int: RelayState] = [:]
    private var session: URLSession?

    nonisolated private override init() {
        super.init()
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 6
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 120
        self.session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        startIfNeeded()
    }

    /// Starts the `127.0.0.1` listener on an ephemeral port if not already running.
    nonisolated func startIfNeeded() {
        lock.lock()
        let alreadyRunning = listener != nil && port != 0
        lock.unlock()
        if alreadyRunning { return }

        do {
            let params = NWParameters.tcp
            params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: .any)
            let newListener = try NWListener(using: params)

            newListener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                if case .ready = state, let bound = newListener.port?.rawValue {
                    self.writePort(bound)
                    AppDiagnosticsLog.shared.log("Proxy", "Listening on http://127.0.0.1:\(bound)")
                } else if case .failed(let err) = state {
                    AppDiagnosticsLog.shared.log("Proxy", "Listener failed: \(err.localizedDescription)")
                    self.writePort(0)
                }
            }

            newListener.newConnectionHandler = { [weak self] connection in
                self?.handleConnection(connection)
            }

            lock.lock()
            self.listener = newListener
            lock.unlock()
            newListener.start(queue: queue)
        } catch {
            AppDiagnosticsLog.shared.log("Proxy", "Failed to create NWListener: \(error.localizedDescription)")
        }
    }

    /// Registers a remote `googlevideo.com` URL and returns a local `http://127.0.0.1:<port>/stream/<token>.m4a` URL.
    nonisolated func registerStream(url: URL, userAgent: String, contentType: String = "audio/mp4") -> URL? {
        startIfNeeded()
        // Wait briefly (up to 300ms) for ephemeral port binding on very first cold call.
        var currentPort = readPort()
        var spins = 0
        while currentPort == 0 && spins < 30 {
            usleep(10_000)
            currentPort = readPort()
            spins += 1
        }
        guard currentPort != 0 else {
            AppDiagnosticsLog.shared.log("Proxy", "Port still 0 after waiting")
            return nil
        }

        let token = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        let ext = contentType.contains("video") ? "mp4" : "m4a"
        storeTarget(token: token, target: StreamTarget(remoteURL: url, userAgent: userAgent, contentType: contentType))
        return URL(string: "http://127.0.0.1:\(currentPort)/stream/\(token).\(ext)")
    }

    // MARK: - Synchronous NSLock Helpers (iOS 15.0+ safe)

    nonisolated private func readPort() -> UInt16 {
        lock.lock()
        defer { lock.unlock() }
        return port
    }

    nonisolated private func writePort(_ p: UInt16) {
        lock.lock()
        port = p
        lock.unlock()
    }

    nonisolated private func storeTarget(token: String, target: StreamTarget) {
        lock.lock()
        targets[token] = target
        // Keep memory bounded.
        if targets.count > 24 {
            if let oldest = targets.keys.first { targets.removeValue(forKey: oldest) }
        }
        lock.unlock()
    }

    nonisolated private func readTarget(token: String) -> StreamTarget? {
        lock.lock()
        defer { lock.unlock() }
        return targets[token]
    }

    nonisolated private func storeRelay(taskId: Int, relay: RelayState) {
        lock.lock()
        relays[taskId] = relay
        lock.unlock()
    }

    nonisolated private func readRelay(taskId: Int) -> RelayState? {
        lock.lock()
        defer { lock.unlock() }
        return relays[taskId]
    }

    nonisolated private func removeRelay(taskId: Int) -> RelayState? {
        lock.lock()
        defer { lock.unlock() }
        return relays.removeValue(forKey: taskId)
    }

    // MARK: - HTTP Connection Handling

    nonisolated private func handleConnection(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 16_384) { [weak self] data, _, _, error in
            guard let self, error == nil, let data, let raw = String(data: data, encoding: .utf8) else {
                connection.cancel()
                return
            }
            self.processHTTPRequest(raw, on: connection)
        }
    }

    nonisolated private func processHTTPRequest(_ raw: String, on connection: NWConnection) {
        let lines = raw.components(separatedBy: "\r\n")
        guard let requestLine = lines.first else {
            sendSimpleStatus(400, reason: "Bad Request", on: connection)
            return
        }
        let parts = requestLine.split(separator: " ")
        guard parts.count >= 2 else {
            sendSimpleStatus(400, reason: "Bad Request", on: connection)
            return
        }
        let method = String(parts[0]).uppercased()
        let path = String(parts[1])

        // Extract token from /stream/<token>.m4a
        guard let lastComponent = path.split(separator: "/").last,
              let token = lastComponent.split(separator: ".").first.map(String.init),
              let target = readTarget(token: token),
              let session = self.session else {
            sendSimpleStatus(404, reason: "Not Found", on: connection)
            return
        }

        var rangeHeader: String?
        for line in lines.dropFirst() {
            if line.lowercased().hasPrefix("range:") {
                rangeHeader = line.dropFirst(6).trimmingCharacters(in: .whitespaces)
                break
            }
        }

        var req = URLRequest(url: target.remoteURL)
        req.httpMethod = method == "HEAD" ? "HEAD" : "GET"
        req.setValue(target.userAgent, forHTTPHeaderField: "User-Agent")
        if let rangeHeader, !rangeHeader.isEmpty {
            req.setValue(rangeHeader, forHTTPHeaderField: "Range")
        }

        let relay = RelayState(connection: connection, isHead: method == "HEAD")
        let task = session.dataTask(with: req)
        relay.task = task
        storeRelay(taskId: task.taskIdentifier, relay: relay)

        connection.stateUpdateHandler = { [weak task] connState in
            switch connState {
            case .cancelled, .failed:
                task?.cancel()
            default:
                break
            }
        }
        task.resume()
    }

    nonisolated private func sendSimpleStatus(_ code: Int, reason: String, on connection: NWConnection) {
        let resp = "HTTP/1.1 \(code) \(reason)\r\nContent-Length: 0\r\nConnection: close\r\n\r\n"
        connection.send(content: Data(resp.utf8), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    // MARK: - URLSessionDataDelegate

    nonisolated func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let relay = readRelay(taskId: dataTask.taskIdentifier) else {
            completionHandler(.cancel)
            return
        }

        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 200
        let reason = status == 206 ? "Partial Content" : HTTPURLResponse.localizedString(forStatusCode: status).capitalized
        let ct = http?.value(forHTTPHeaderField: "Content-Type") ?? "audio/mp4"
        let cr = http?.value(forHTTPHeaderField: "Content-Range")
        let cl = http?.value(forHTTPHeaderField: "Content-Length")

        AppDiagnosticsLog.shared.log("Proxy", "Upstream HTTP \(status) ct=\(ct) cl=\(cl ?? "?") cr=\(cr ?? "-")")

        var headers = "HTTP/1.1 \(status) \(reason)\r\n"
        headers += "Content-Type: \(ct)\r\n"
        headers += "Accept-Ranges: bytes\r\n"
        if let cr { headers += "Content-Range: \(cr)\r\n" }
        if let cl { headers += "Content-Length: \(cl)\r\n" }
        headers += "Connection: close\r\n\r\n"

        relay.sentHeaders = true
        relay.connection.send(content: Data(headers.utf8), completion: .contentProcessed { _ in })

        if relay.isHead {
            completionHandler(.cancel)
            relay.connection.cancel()
        } else {
            completionHandler(.allow)
        }
    }

    nonisolated func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let relay = readRelay(taskId: dataTask.taskIdentifier), !relay.finished else { return }
        relay.connection.send(content: data, completion: .contentProcessed { _ in })
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let relay = removeRelay(taskId: task.taskIdentifier) else { return }
        relay.finished = true
        if let error, (error as NSError).code != NSURLErrorCancelled {
            AppDiagnosticsLog.shared.log("Proxy", "Relay error: \(error.localizedDescription)")
        }
        relay.connection.send(content: nil, contentContext: .finalMessage, isComplete: true, completion: .contentProcessed { _ in
            relay.connection.cancel()
        })
    }
}

import Foundation
import AVFoundation
import UniformTypeIdentifiers

/// Bridges `googlevideo.com` direct MP4 streams into `AVPlayer` over `URLSession` using a custom
/// `kanyon-stream://` scheme so `AVFoundation`'s internal media daemon never hits `-1` / `403` errors.
///
/// Strictly iOS 15.0+ and Swift 6 concurrency-safe (synchronous `NSLock` helpers, no `withLock`).
nonisolated final class KanyonStreamResourceLoader: NSObject, AVAssetResourceLoaderDelegate, URLSessionDataDelegate, @unchecked Sendable {
    static let customScheme = "kanyon-stream"

    let originalURL: URL
    let headers: [String: String]
    let isAudioOnly: Bool
    let queue: DispatchQueue

    private let lock = NSLock()
    private var activeTasks: [Int: (request: AVAssetResourceLoadingRequest, task: URLSessionDataTask)] = [:]
    private var session: URLSession?
    private var knownContentLength: Int64 = 0

    nonisolated init(originalURL: URL, headers: [String: String], isAudioOnly: Bool) {
        self.originalURL = originalURL
        self.headers = headers
        self.isAudioOnly = isAudioOnly
        self.queue = DispatchQueue(label: "com.kanyonsix.play.streamloader.\(UUID().uuidString)")
        super.init()
        let config = URLSessionConfiguration.ephemeral
        config.httpMaximumConnectionsPerHost = 4
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 120
        self.session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    /// Rewrites an `https://` URL to `kanyon-stream://` so `AVURLAsset` invokes this delegate.
    nonisolated static func customURL(from url: URL) -> URL? {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
        components.scheme = customScheme
        return components.url
    }

    nonisolated func cancelAll() {
        let pairs = drainAllTasks()
        for pair in pairs {
            pair.task.cancel()
            if !pair.request.isFinished && !pair.request.isCancelled {
                pair.request.finishLoading()
            }
        }
        session?.invalidateAndCancel()
        session = nil
    }

    // MARK: - Synchronous NSLock Helpers (iOS 15.0+ safe)

    nonisolated private func storeTask(taskId: Int, request: AVAssetResourceLoadingRequest, task: URLSessionDataTask) {
        lock.lock()
        activeTasks[taskId] = (request, task)
        lock.unlock()
    }

    nonisolated private func entry(for taskId: Int) -> (request: AVAssetResourceLoadingRequest, task: URLSessionDataTask)? {
        lock.lock()
        defer { lock.unlock() }
        return activeTasks[taskId]
    }

    nonisolated private func removeEntry(for taskId: Int) -> (request: AVAssetResourceLoadingRequest, task: URLSessionDataTask)? {
        lock.lock()
        defer { lock.unlock() }
        return activeTasks.removeValue(forKey: taskId)
    }

    nonisolated private func removeEntry(matching request: AVAssetResourceLoadingRequest) -> URLSessionDataTask? {
        lock.lock()
        defer { lock.unlock() }
        if let key = activeTasks.first(where: { $0.value.request === request })?.key {
            return activeTasks.removeValue(forKey: key)?.task
        }
        return nil
    }

    nonisolated private func drainAllTasks() -> [(request: AVAssetResourceLoadingRequest, task: URLSessionDataTask)] {
        lock.lock()
        defer { lock.unlock() }
        let values = Array(activeTasks.values)
        activeTasks.removeAll()
        return values
    }

    nonisolated private func readContentLength() -> Int64 {
        lock.lock()
        defer { lock.unlock() }
        return knownContentLength
    }

    nonisolated private func writeContentLength(_ length: Int64) {
        guard length > 0 else { return }
        lock.lock()
        knownContentLength = length
        lock.unlock()
    }

    // MARK: - AVAssetResourceLoaderDelegate

    nonisolated func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        shouldWaitForLoadingOfRequestedResource loadingRequest: AVAssetResourceLoadingRequest
    ) -> Bool {
        guard let session else { return false }

        var req = URLRequest(url: originalURL)
        req.httpMethod = "GET"
        if let ua = headers["User-Agent"], !ua.isEmpty {
            req.setValue(ua, forHTTPHeaderField: "User-Agent")
        }

        if let dataRequest = loadingRequest.dataRequest {
            let startOffset = dataRequest.requestedOffset
            let currentOffset = dataRequest.currentOffset
            let offset = max(startOffset, currentOffset)
            if dataRequest.requestsAllDataToEndOfResource {
                req.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
            } else {
                let end = startOffset + Int64(dataRequest.requestedLength) - 1
                if end >= offset {
                    req.setValue("bytes=\(offset)-\(end)", forHTTPHeaderField: "Range")
                } else {
                    req.setValue("bytes=\(offset)-", forHTTPHeaderField: "Range")
                }
            }
        }

        let task = session.dataTask(with: req)
        storeTask(taskId: task.taskIdentifier, request: loadingRequest, task: task)
        task.resume()
        return true
    }

    nonisolated func resourceLoader(
        _ resourceLoader: AVAssetResourceLoader,
        didCancel loadingRequest: AVAssetResourceLoadingRequest
    ) {
        if let task = removeEntry(matching: loadingRequest) {
            task.cancel()
        }
    }

    // MARK: - URLSessionDataDelegate

    nonisolated func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        guard let pair = entry(for: dataTask.taskIdentifier) else {
            completionHandler(.cancel)
            return
        }

        if let http = response as? HTTPURLResponse {
            guard http.statusCode == 200 || http.statusCode == 206 else {
                let err = NSError(
                    domain: NSURLErrorDomain,
                    code: http.statusCode,
                    userInfo: [NSLocalizedDescriptionKey: "Stream HTTP \(http.statusCode)"]
                )
                AppDiagnosticsLog.shared.log("Loader", "HTTP \(http.statusCode) for \(originalURL.host ?? "googlevideo")")
                _ = removeEntry(for: dataTask.taskIdentifier)
                if !pair.request.isFinished && !pair.request.isCancelled {
                    pair.request.finishLoading(with: err)
                }
                completionHandler(.cancel)
                return
            }

            if let infoRequest = pair.request.contentInformationRequest {
                infoRequest.isByteRangeAccessSupported = true
                infoRequest.contentType = isAudioOnly ? UTType.mpeg4Audio.identifier : UTType.mpeg4Movie.identifier

                if let rangeHeader = http.value(forHTTPHeaderField: "Content-Range"),
                   let slashIdx = rangeHeader.lastIndex(of: "/"),
                   let total = Int64(rangeHeader[rangeHeader.index(after: slashIdx)...].trimmingCharacters(in: .whitespaces)),
                   total > 0 {
                    infoRequest.contentLength = total
                    writeContentLength(total)
                } else if response.expectedContentLength > 0 {
                    infoRequest.contentLength = response.expectedContentLength
                    writeContentLength(response.expectedContentLength)
                } else {
                    let cached = readContentLength()
                    if cached > 0 {
                        infoRequest.contentLength = cached
                    }
                }
            }
        }

        completionHandler(.allow)
    }

    nonisolated func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        guard let pair = entry(for: dataTask.taskIdentifier),
              !pair.request.isFinished,
              !pair.request.isCancelled else {
            return
        }
        pair.request.dataRequest?.respond(with: data)
    }

    nonisolated func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard let pair = removeEntry(for: task.taskIdentifier) else { return }
        guard !pair.request.isFinished && !pair.request.isCancelled else { return }
        if let error {
            let nsErr = error as NSError
            if nsErr.code != NSURLErrorCancelled {
                AppDiagnosticsLog.shared.log("Loader", "Task error domain=\(nsErr.domain) code=\(nsErr.code) msg=\(nsErr.localizedDescription)")
                pair.request.finishLoading(with: error)
            }
        } else {
            pair.request.finishLoading()
        }
    }
}

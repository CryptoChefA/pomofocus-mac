import Foundation
import os

private let relayLog = Logger(subsystem: "org.pomodorononna.app", category: "GroupRelay")

/// The line to Pomofocus's relay for one online study group. The relay passes each message
/// to everyone else in the same room and keeps nothing; the messages are sealed before they
/// get here (see `GroupCode`). Open only while you're in an online group.
@MainActor
final class RelayConnection: NSObject {
    enum Event {
        case connected
        case message(Data)
        /// The line dropped; it tries again on its own.
        case dropped
        /// The room already has the most people it takes.
        case full
    }

    /// The relay, a Cloudflare Worker (its code is in Relay/ in the repository). The
    /// `groupRelay` default points it somewhere else, for testing.
    static var base: URL {
        if let custom = UserDefaults.standard.string(forKey: "groupRelay"), let url = URL(string: custom) { return url }
        return URL(string: "wss://pomofocus-relay.pomofocus.workers.dev")!
    }

    private let url: URL
    private let onEvent: @MainActor (Event) -> Void
    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private var retries = 0
    private var retryTimer: Timer?
    private var stopped = false

    init(room: String, onEvent: @escaping @MainActor (Event) -> Void) {
        url = Self.base.appendingPathComponent("v1/room/\(room)")
        self.onEvent = onEvent
        super.init()
    }

    func start() {
        stopped = false
        connect()
    }

    private func connect() {
        guard !stopped else { return }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.waitsForConnectivity = true
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: .main)
        let task = session.webSocketTask(with: url)
        task.maximumMessageSize = 16 * 1024
        self.session = session
        self.task = task
        task.resume()
        receive(on: task)
    }

    func send(_ data: Data, then done: (@MainActor @Sendable () -> Void)? = nil) {
        guard let task else { done?(); return }
        task.send(.data(data)) { error in
            if let error { relayLog.error("send failed: \(error.localizedDescription, privacy: .public)") }
            if let done { Task { @MainActor in done() } }
        }
    }

    /// Keeps a quiet line open. The relay answers "pong" without waking the room.
    func ping() {
        task?.send(.string("ping")) { _ in }
    }

    /// Closes the line for good.
    func stop() {
        stopped = true
        retryTimer?.invalidate()
        retryTimer = nil
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        session?.finishTasksAndInvalidate()
        session = nil
    }

    private func receive(on task: URLSessionWebSocketTask) {
        task.receive { [weak self] result in
            Task { @MainActor in
                guard let self, self.task === task else { return }
                switch result {
                case let .success(.data(data)):
                    self.onEvent(.message(data))
                    self.receive(on: task)
                case let .success(.string(text)):
                    // The relay's own words, in plain text: only "full" so far.
                    if text == "full" {
                        self.stop()
                        self.onEvent(.full)
                    } else {
                        self.receive(on: task)
                    }
                case .success:
                    self.receive(on: task)
                case let .failure(error):
                    relayLog.notice("line dropped: \(error.localizedDescription, privacy: .public)")
                    self.dropped()
                }
            }
        }
    }

    private func dropped() {
        task = nil
        session?.invalidateAndCancel()
        session = nil
        guard !stopped else { return }
        onEvent(.dropped)
        // Back off, so a relay that's down isn't hammered: 1, 2, 4 … up to 30 seconds.
        let wait = min(30, pow(2, Double(retries)))
        retries += 1
        let timer = Timer(timeInterval: wait, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated { self?.connect() }
        }
        RunLoop.main.add(timer, forMode: .common)
        retryTimer = timer
    }

    fileprivate func opened(_ task: URLSessionWebSocketTask) {
        guard self.task === task else { return }
        retries = 0
        onEvent(.connected)
    }
}

extension RelayConnection: URLSessionWebSocketDelegate {
    nonisolated func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        MainActor.assumeIsolated { self.opened(webSocketTask) }
    }
}

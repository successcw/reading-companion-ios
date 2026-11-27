import Foundation
import Network

final class NetworkChangeWatcher {
    private let monitor = NWPathMonitor()
    private let queue = DispatchQueue(label: "com.cg.readingcompanion.network")
    private var started = false
    var onChange: (() -> Void)?

    func start() {
        guard !started else { return }
        started = true
        monitor.pathUpdateHandler = { [weak self] _ in
            DispatchQueue.main.async { self?.onChange?() }
        }
        monitor.start(queue: queue)
    }

    func stop() {
        guard started else { return }
        started = false
        monitor.cancel()
    }
}

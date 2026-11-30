import Foundation
import Network

/// Responds to the Kindle plugin's LAN discovery broadcast with the current
/// HTTP endpoint. The address is selected from the same subnet as the sender,
/// so a phone that also has Personal Hotspot enabled still answers with the
/// home Wi-Fi address when Kindle is on home Wi-Fi.
final class DiscoveryResponder {
    private let serverPort: UInt16
    private let queue = DispatchQueue(label: "com.cg.readingcompanion.discovery")
    private var listener: NWListener?
    private let request = "READING_COMPANION_DISCOVER_V1"

    init(serverPort: UInt16) {
        self.serverPort = serverPort
    }

    func start() {
        stop()
#if targetEnvironment(simulator)
        // A simulator shares the Mac's network. Answering discovery from the
        // Mac would make Kindle send page data to the Mac instead of the phone.
        print("Discovery: disabled in simulator")
        return
#else
        guard let port = NWEndpoint.Port(rawValue: 8791) else { return }
        do {
            let parameters = NWParameters.udp
            parameters.allowLocalEndpointReuse = true
            let listener = try NWListener(using: parameters, on: port)
            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                switch state {
                case .failed, .waiting:
                    // Restart if the system drops the socket or cannot bind yet.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                        guard let self, self.listener === listener else { return }
                        self.start()
                    }
                default:
                    break
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        } catch {
            print("Discovery: listener failed \(error)")
        }
#endif
    }

    func stop() {
        listener?.cancel()
        listener = nil
    }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 1024) { [weak self] data, _, _, _ in
            guard let self,
                  let data,
                  let text = String(data: data, encoding: .utf8),
                  text.trimmingCharacters(in: .whitespacesAndNewlines) == self.request else {
                connection.cancel()
                return
            }
            let remote = Self.remoteIP(connection) ?? ""
            let ip = LocalNetwork.address(matching: remote)
            let payload = #"{"service":"reading-companion","url":"http://\#(ip):\#(self.serverPort)/context"}"#
            connection.send(content: Data(payload.utf8), completion: .contentProcessed { _ in
                connection.cancel()
            })
        }
    }

    private static func remoteIP(_ connection: NWConnection) -> String? {
        guard case let .hostPort(host, _) = connection.endpoint else { return nil }
        switch host {
        case let .ipv4(address):
            return "\(address)"
        case let .ipv6(address):
            return "\(address)"
        case let .name(name, _):
            return name
        @unknown default:
            return nil
        }
    }
}

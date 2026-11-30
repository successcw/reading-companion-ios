import Darwin
import Foundation

/// Tells the Kindle plugin that the phone app is active (or that its network
/// changed), so the Kindle sends the current page at once.
///
/// The packet goes out on every local interface separately, each time with
/// the phone's address on that interface. A single 255.255.255.255 broadcast
/// only leaves through the default route, which is the cellular link when the
/// phone is sharing its hotspot, and it would carry one address for all
/// networks. The Kindle that last synced is also addressed directly, which
/// works even where broadcasts are filtered.
enum WakeBroadcaster {
    private static let port: UInt16 = 8792
    private static let clientKey = "last_kindle_ip"

    /// Address of the Kindle that last posted a page.
    static var lastClientIP: String? {
        get { UserDefaults.standard.string(forKey: clientKey) }
        set { UserDefaults.standard.set(newValue, forKey: clientKey) }
    }

    static func send(serverPort: UInt16) {
        let client = lastClientIP.flatMap { LocalNetwork.number(from: $0) }
        for interface in LocalNetwork.interfaces() where interface.canBroadcast {
            let message = "READING_COMPANION_WAKE_V1|http://\(interface.address):\(serverPort)/context"
            var targets = [interface.broadcast, "255.255.255.255"]
            if let client, interface.contains(client), let ip = lastClientIP {
                targets.insert(ip, at: 0)
            }
            for target in targets {
                send(message, to: target, via: interface.name)
            }
        }
    }

    private static func send(_ message: String, to host: String, via interface: String) {
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        guard fd >= 0 else { return }
        defer { close(fd) }

        var yes: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &yes, socklen_t(MemoryLayout<Int32>.size))
        var index = if_nametoindex(interface)
        if index != 0 {
            setsockopt(fd, IPPROTO_IP, IP_BOUND_IF, &index, socklen_t(MemoryLayout<UInt32>.size))
        }

        var address = sockaddr_in()
        address.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &address.sin_addr) == 1 else { return }

        let bytes = Array(message.utf8)
        let result = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { sockaddrPointer in
                bytes.withUnsafeBytes { buffer in
                    sendto(fd, buffer.baseAddress, buffer.count, 0, sockaddrPointer,
                           socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }
        if result < 0 {
            print("Wake: \(host) via \(interface) failed errno \(errno)")
        }
    }
}

import Foundation
import Security

struct ReadingContext: Codable, Equatable {
    var book: String = ""
    var chapter: String = ""
    var page: Int = 0
    var progress: Double = 0
    var text: String = ""
    var updatedAt: TimeInterval = 0

    static let empty = ReadingContext()

    var pageLabel: String {
        guard page > 0 else { return "未连接" }
        return "第 \(page) 页"
    }
}

struct ChatTurn: Identifiable, Equatable {
    enum Role: String, Codable {
        case user
        case assistant
    }

    let id = UUID()
    var role: Role
    var text: String
}

enum KeychainStore {
    private static let service = "com.cg.readingcompanion"

    static func read(_ key: String) -> String {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data,
              let value = String(data: data, encoding: .utf8) else {
            return ""
        }
        return value
    }

    static func save(_ value: String, for key: String) {
        let data = Data(value.utf8)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: key
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var add = query
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }
}

enum LocalNetwork {
    static func ipv4Addresses() -> [String] {
        var results: [String] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return results }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            guard let sa = interface.ifa_addr else { continue }
            let family = sa.pointee.sa_family
            guard family == AF_INET else { continue }
            let name = String(cString: interface.ifa_name)
            guard name != "lo0" else { continue }
            var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            let result = getnameinfo(
                interface.ifa_addr,
                socklen_t(interface.ifa_addr.pointee.sa_len),
                &hostname,
                socklen_t(hostname.count),
                nil,
                0,
                NI_NUMERICHOST
            )
            if result == 0 {
                let address = String(cString: hostname)
                if !results.contains(address) {
                    results.append(address)
                }
            }
        }
        return results
    }

    struct Interface {
        let name: String
        let address: String
        let addr: UInt32      // host byte order
        let mask: UInt32      // host byte order
        let canBroadcast: Bool
        var broadcast: String { LocalNetwork.string(from: addr | ~mask) }
        func contains(_ other: UInt32) -> Bool { mask != 0 && (other & mask) == (addr & mask) }
    }

    static func string(from value: UInt32) -> String {
        "\((value >> 24) & 255).\((value >> 16) & 255).\((value >> 8) & 255).\(value & 255)"
    }

    static func number(from ip: String) -> UInt32? {
        let parts = ip.split(separator: ".").compactMap { UInt32($0) }
        guard parts.count == 4, parts.allSatisfy({ $0 <= 255 }) else { return nil }
        return (parts[0] << 24) | (parts[1] << 16) | (parts[2] << 8) | parts[3]
    }

    /// "::ffff:192.168.1.5%en0" -> "192.168.1.5"
    static func normalize(_ remote: String) -> String {
        var text = remote
        if let percent = text.firstIndex(of: "%") { text = String(text[..<percent]) }
        if let range = text.range(of: "::ffff:", options: [.caseInsensitive, .anchored]) {
            text = String(text[range.upperBound...])
        }
        return text
    }

    /// Up, non-loopback IPv4 interfaces with their netmask. Home Wi-Fi is
    /// usually en0; Personal Hotspot is a bridge interface on 172.20.10.1/28.
    static func interfaces() -> [Interface] {
        var results: [Interface] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return results }
        defer { freeifaddrs(ifaddr) }
        for ptr in sequence(first: first, next: { $0.pointee.ifa_next }) {
            let entry = ptr.pointee
            guard let sa = entry.ifa_addr, sa.pointee.sa_family == sa_family_t(AF_INET),
                  let maskSA = entry.ifa_netmask else { continue }
            let flags = Int32(entry.ifa_flags)
            guard flags & IFF_UP != 0, flags & IFF_LOOPBACK == 0 else { continue }
            let addr = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
            }
            let mask = maskSA.withMemoryRebound(to: sockaddr_in.self, capacity: 1) {
                UInt32(bigEndian: $0.pointee.sin_addr.s_addr)
            }
            guard addr != 0 else { continue }
            results.append(Interface(
                name: String(cString: entry.ifa_name),
                address: string(from: addr),
                addr: addr,
                mask: mask,
                canBroadcast: flags & IFF_BROADCAST != 0 && flags & IFF_POINTOPOINT == 0
            ))
        }
        return results
    }

    /// The phone's address on the network the remote device is on.
    static func address(matching remote: String) -> String {
        let clean = normalize(remote)
        if let value = number(from: clean),
           let match = interfaces().first(where: { $0.canBroadcast && $0.contains(value) }) {
            return match.address
        }
        let prefix = clean.split(separator: ".").prefix(3).joined(separator: ".")
        if !prefix.isEmpty,
           let sameSubnet = ipv4Addresses().first(where: { $0.hasPrefix(prefix + ".") }) {
            return sameSubnet
        }
        return bestAddress()
    }

    /// Address shown in the app: the network the Kindle last synced on,
    /// otherwise the hotspot, otherwise home Wi-Fi.
    static func bestAddress() -> String {
        if let client = WakeBroadcaster.lastClientIP, let value = number(from: client),
           let match = interfaces().first(where: { $0.canBroadcast && $0.contains(value) }) {
            return match.address
        }
        let addresses = ipv4Addresses()
        if let hotspot = addresses.first(where: { $0.hasPrefix("172.20.10.") }) {
            return hotspot
        }
        if let wifi = addresses.first(where: { $0.hasPrefix("192.168.") }) {
            return wifi
        }
        return addresses.first ?? "127.0.0.1"
    }
}

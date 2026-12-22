import Foundation

/// Finds bulbs whose address changed by trying every address near the phone's own.
///
/// Bulbs also announce themselves by broadcast, but receiving broadcasts can need an entitlement
/// that Apple grants on request. Ordinary connections only need the local network permission.
enum BulbFinder {
    private static let maximumParallel = 32

    static func find(_ bulbs: [TuyaBulb], skipping inUse: Set<String>) async -> [TuyaBulb.ID: String] {
        guard let own = wifiAddress() else { return [:] }
        var remaining = neighbors(of: own).filter { !inUse.contains($0) }.makeIterator()

        return await withTaskGroup(of: (TuyaBulb.ID, String)?.self) { group in
            func addNext() {
                guard let address = remaining.next() else { return }
                group.addTask { await identify(address, among: bulbs).map { ($0, address) } }
            }
            for _ in 0..<maximumParallel { addNext() }

            var found: [TuyaBulb.ID: String] = [:]
            for await match in group {
                if let match { found[match.0] = match.1 }
                if found.count == bulbs.count {
                    group.cancelAll()
                    break
                }
                addNext()
            }
            return found
        }
    }

    /// Only the right key completes the handshake, so a handshake that works identifies the bulb.
    private static func identify(_ address: String, among bulbs: [TuyaBulb]) async -> TuyaBulb.ID? {
        for bulb in bulbs where !Task.isCancelled {
            do {
                try await TuyaSession.open(
                    address: address, localKey: bulb.localKey, timeout: .milliseconds(1500)
                ).close()
                return bulb.id
            } catch TuyaError.cannotConnect {
                return nil
            } catch {
                continue
            }
        }
        return nil
    }

    /// The other addresses that share the first three numbers, which covers most home networks.
    static func neighbors(of address: String) -> [String] {
        let parts = address.split(separator: ".")
        guard parts.count == 4, let own = Int(parts[3]) else { return [] }
        let network = parts.dropLast().joined(separator: ".")
        return (1...254).filter { $0 != own }.map { "\(network).\($0)" }
    }

    private static func wifiAddress() -> String? {
        var first: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&first) == 0 else { return nil }
        defer { freeifaddrs(first) }

        for interface in sequence(first: first, next: { $0?.pointee.ifa_next }) {
            guard let interface = interface?.pointee,
                  String(cString: interface.ifa_name) == "en0",
                  let address = interface.ifa_addr, address.pointee.sa_family == UInt8(AF_INET)
            else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(
                address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST
            ) == 0 else { continue }
            return String(cString: text)
        }
        return nil
    }
}

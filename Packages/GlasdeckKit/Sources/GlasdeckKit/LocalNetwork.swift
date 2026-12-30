import Foundation

/// Tells addresses of this Mac and the home network from those on the internet.
public enum LocalNetwork {
    /// Names that public servers cannot have, and private addresses written out. The user sees them in the manifest.
    public static func isLocal(name: String) -> Bool {
        let name = name.lowercased()
        if bytes(name) != nil { return isLocal(address: name) }
        guard name.first?.isLetter == true else { return false }
        return !name.contains(".") || [".local", ".localhost", ".lan", ".internal", ".home.arpa"].contains { name.hasSuffix($0) }
    }

    /// Loopback, private, link-local and multicast addresses. An unreadable one counts as local.
    /// 198.18.0.0/15 does not: some VPN apps stand in for every server with it.
    public static func isLocal(address: String) -> Bool {
        guard let b = bytes(address) else { return true }
        if b.count == 4 {
            return switch (b[0], b[1]) {
            case (0, _), (10, _), (127, _), (169, 254), (192, 168), (172, 16...31), (100, 64...127), (224..., _): true
            case (192, 0): b[2] == 0
            default: false
            }
        }
        // IPv4 inside of IPv6: mapped, compatible (with :: and ::1), NAT64 and 6to4.
        if b[..<10].allSatisfy({ $0 == 0 }), b[10...11] == [0, 0] || b[10...11] == [255, 255] { return isLocal(address: text(b[12...])) }
        if Array(b[..<12]) == [0, 0x64, 0xFF, 0x9B, 0, 0, 0, 0, 0, 0, 0, 0] { return isLocal(address: text(b[12...])) }
        if b[0] == 0x20, b[1] == 0x02 { return isLocal(address: text(b[2..<6])) }
        return b[0] & 0xFE == 0xFC || b[0] == 0xFE && b[1] >= 0x80 || b[0] == 0xFF
    }

    /// Whether any address of a name is local. A name that is not found is not: the request fails anyway.
    @concurrent static func resolvesToLocal(_ name: String) async -> Bool {
        var hints = addrinfo(), list: UnsafeMutablePointer<addrinfo>?
        hints.ai_socktype = SOCK_STREAM
        guard getaddrinfo(name, nil, &hints, &list) == 0 else { return false }
        defer { freeaddrinfo(list) }
        for entry in sequence(first: list, next: { $0?.pointee.ai_next }) {
            guard let info = entry?.pointee, let address = info.ai_addr else { break }
            var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, info.ai_addrlen, &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 else { return true }
            if isLocal(address: String(decoding: host.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)) { return true }
        }
        return false
    }

    private static func text(_ bytes: ArraySlice<UInt8>) -> String { bytes.map(String.init).joined(separator: ".") }

    /// 4 or 16 bytes. Short forms such as 127.1 are no address here, so they are looked up like a name.
    private static func bytes(_ address: String) -> [UInt8]? {
        let address = String(address.prefix { $0 != "%" })
        var four = [UInt8](repeating: 0, count: 4), sixteen = [UInt8](repeating: 0, count: 16)
        if inet_pton(AF_INET, address, &four) == 1 { return four }
        return inet_pton(AF_INET6, address, &sixteen) == 1 ? sixteen : nil
    }
}

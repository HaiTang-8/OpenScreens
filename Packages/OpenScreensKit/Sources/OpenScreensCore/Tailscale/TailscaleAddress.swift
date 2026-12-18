import Foundation
import Network

/// Telling an address Tailscale hands out from any other.
public enum TailscaleAddress {
    /// Whether `host` is a Tailscale address, in 100.64.0.0/10 or
    /// fd7a:115c:a1e0::/48, or a MagicDNS name.
    ///
    /// A session to such an address goes through Tailscale on both ends. At
    /// home that is a detour: on an iPhone or iPad every packet of the
    /// picture also passes through Tailscale's network extension, which costs
    /// smoothness the local network does not. The statistics say which way a
    /// session went.
    public static func contains(_ host: String) -> Bool {
        var trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if trimmed.hasPrefix("["), trimmed.hasSuffix("]") {
            trimmed = String(trimmed.dropFirst().dropLast())
        }
        while trimmed.hasSuffix(".") { trimmed.removeLast() }
        if trimmed.hasSuffix(".ts.net") { return true }
        if let address = IPv4Address(trimmed) {
            let bytes = [UInt8](address.rawValue)
            return bytes[0] == 100 && bytes[1] & 0xC0 == 64
        }
        if let address = IPv6Address(trimmed) {
            let bytes = [UInt8](address.rawValue)
            return Array(bytes.prefix(6)) == [0xFD, 0x7A, 0x11, 0x5C, 0xA1, 0xE0]
        }
        return false
    }
}

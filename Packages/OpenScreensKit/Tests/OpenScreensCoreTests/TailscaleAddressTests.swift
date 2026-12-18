import Testing
@testable import OpenScreensCore

@Suite("Tailscale addresses")
struct TailscaleAddressTests {
    @Test(arguments: [
        "100.64.0.1", "100.101.102.103", "100.127.255.254", "fd7a:115c:a1e0::1234:abcd",
        "[fd7a:115c:a1e0::1]", "studio.example-tailnet.ts.net", "Studio.Tail-Net.TS.NET.",
    ])
    func tailscaleAddressesAreRecognised(host: String) {
        #expect(TailscaleAddress.contains(host))
    }

    @Test(arguments: [
        "100.63.255.255", "100.128.0.1", "192.168.0.20", "10.0.0.1", "fe80::1c2b:3a4d:5e6f:7081",
        "fd7a:115c:a1e1::1", "studio.local", "example.net", "ts.net.example.com", "",
    ])
    func otherAddressesAreNot(host: String) {
        #expect(!TailscaleAddress.contains(host))
    }
}

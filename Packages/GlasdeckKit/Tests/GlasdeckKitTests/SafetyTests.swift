import Foundation
import Testing
@testable import GlasdeckKit

struct SafetyTests {
    @Test func localAddresses() {
        for address in ["127.0.0.1", "10.1.2.3", "172.16.0.1", "172.31.9.9", "192.168.1.1", "169.254.1.1", "100.64.0.1", "0.0.0.0", "224.0.0.1", "255.255.255.255",
                        "::1", "::", "fe80::1%en0", "fd00::1", "ff02::1", "::ffff:192.168.1.1", "::ffff:7f00:1", "64:ff9b::a00:1", "2002:c0a8:101::1", "nonsense"] {
            #expect(LocalNetwork.isLocal(address: address), "\(address)")
        }
        for address in ["1.1.1.1", "172.32.0.1", "100.128.0.1", "192.0.2.1", "198.18.0.5", "2606:4700::1111", "::ffff:1.1.1.1", "64:ff9b::101:101"] {
            #expect(!LocalNetwork.isLocal(address: address), "\(address)")
        }
    }

    @Test func localNames() {
        #expect(["localhost", "nas", "homeassistant.local", "nas.lan", "pve.home.arpa", "192.168.1.5", "127.0.0.1"].allSatisfy { LocalNetwork.isLocal(name: $0) })
        #expect(["example.com", "127.1", "2130706433", "0x7f000001", "local.example.com", "1.1.1.1", "notlocal"  + ".com"].allSatisfy { !LocalNetwork.isLocal(name: $0) })
    }

    @Test func hiddenText() {
        #expect(VisibleText.show("if a; then\n    b\nfi\n\nc") == "if a; then\n    b\nfi\n\nc")
        #expect(VisibleText.show("ls\n\n \n\t\n\nrm x") == "ls\n⟨4 × U+000A⟩\nrm x")
        #expect(VisibleText.show("ls" + String(repeating: " ", count: 300) + "; rm x") == "ls⟨300 × U+0020⟩; rm x")
        #expect(VisibleText.show("a\u{202E}b\u{200B}c\r\nd\u{A0}\u{1B}\u{3164}ü") == "a⟨U+202E⟩b⟨U+200B⟩c⟨U+000D⟩\nd⟨U+00A0⟩⟨U+001B⟩⟨U+3164⟩ü")
    }

    @Test func proxmoxNumbersOutOfRange() throws {
        let data = Data(#"{"data": [{"type": "node", "node": "a", "status": "online", "cpu": 1e300, "mem": 1e300, "maxmem": 1e-300}, {"type": "node", "node": "b", "status": "online", "cpu": -5, "mem": 1, "maxmem": 2}]}"#.utf8)
        #expect(try ConnectionClient.proxmox(data).map(\.value) == ["100 %", "0 %", "50 %"])
    }

    @Test(arguments: ["inf", "1e300", "nan", "-5"]) func songLengthOutOfRange(_ length: String) throws {
        let data = Data(#"{"song": [{"title": "a", "artist": "b", "duration": "\#(length)", "play_time": 1000000000}]}"#.utf8)
        let song = try #require(try RadioParadise.song(from: data, now: Date(timeIntervalSince1970: 1_000_010)))
        #expect(song.duration == nil && song.start == nil)
    }

    @Test func localPermission() throws {
        func manifest(_ extra: String) throws -> WebManifest { try JSONDecoder().decode(WebManifest.self, from: Data(#"{"id": "a", "name": "A", "permissions": {"hosts": ["example.com", "nas.local"]\#(extra)}}"#.utf8)) }
        let plain = try manifest(""), local = try manifest(#", "local": true"#)
        #expect(plain.approvalKey == "a\nlinks false\nexample.com\nnas.local" && local.approvalKey != plain.approvalKey)
        #expect(!plain.permissions.allowsLocal("example.com") && plain.permissions.allowsLocal("nas.local") && local.permissions.allowsLocal("example.com"))
    }
}

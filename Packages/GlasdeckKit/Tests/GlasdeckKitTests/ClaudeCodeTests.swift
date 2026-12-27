import Foundation
import Testing
@testable import GlasdeckKit

@Suite struct ClaudeCodeTests {
    @Test func sessions() throws {
        let sessions = try ClaudeSession.decode(Data(#"""
        [{"pid": 1, "cwd": "/a/one", "kind": "interactive", "startedAt": 1, "sessionId": "s1", "name": "b", "status": "idle"},
         {"pid": 2, "cwd": "/a/two", "kind": "interactive", "startedAt": 1, "sessionId": "s2", "status": "busy"},
         {"pid": 3, "cwd": "/a/three", "kind": "interactive", "startedAt": 1, "sessionId": "s3", "name": "c", "status": "waiting", "waitingFor": "input needed"},
         {"id": "x", "cwd": "/a/four", "kind": "background", "startedAt": 1, "state": "done"}]
        """#.utf8))
        #expect(sessions.map(\.id) == ["s3", "s2", "s1"])
        #expect(sessions.map(\.status) == [.waiting, .busy, .idle])
        #expect(sessions[1].name == "two")
        #expect(throws: (any Error).self) { try ClaudeSession.decode(Data("oops".utf8)) }
    }

    /// Runs the real script the way Claude Code does, behind a command with quotes and a pipe.
    @Test func statusLineScript() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "glasdeck it's \(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let script = folder.appending(path: ClaudeLimits.scriptName), file = folder.appending(path: ClaudeLimits.fileName)
        try Data(ClaudeLimits.script.utf8).write(to: script)

        func run(_ input: String, before: String? = nil) throws -> String {
            let process = Process(), stdin = Pipe(), stdout = Pipe()
            process.executableURL = URL(filePath: "/bin/sh")
            process.arguments = ["-c", ClaudeLimits.command(script: script.path, before: before)]
            process.standardInput = stdin
            process.standardOutput = stdout
            try process.run()
            try stdin.fileHandleForWriting.write(contentsOf: Data(input.utf8))
            try stdin.fileHandleForWriting.close()
            let output = try stdout.fileHandleForReading.readToEnd() ?? Data()
            process.waitUntilExit()
            return String(decoding: output, as: UTF8.self)
        }
        func limits() throws -> ClaudeLimits { try JSONDecoder().decode(ClaudeLimits.self, from: Data(contentsOf: file)) }

        let first = #"{"cwd": "/secret", "x": null, "rate_limits": {"five_hour": {"used_percentage": 42.5, "resets_at": 2000}, "seven_day": {"used_percentage": 10, "resets_at": 9000}}}"#
        #expect(try run(first, before: "cat | tr -d '\\n' | sed 's/42/43/'") == first.replacing("42", with: "43"))
        #expect(try limits().fiveHours?.used == 0.425)
        #expect(try !String(contentsOf: file, encoding: .utf8).contains("secret"))

        // An older session reports less, and only one window.
        #expect(try run(#"{"rate_limits": {"five_hour": {"used_percentage": 20, "resets_at": 2000}}}"#) == "")
        #expect(try limits().fiveHours?.used == 0.425 && limits().sevenDays?.used == 0.1)
        // Before the first answer there are no limits.
        _ = try run(#"{"cwd": "/"}"#)
        #expect(try limits().fiveHours?.used == 0.425)
        // The next window starts low again.
        _ = try run(#"{"rate_limits": {"five_hour": {"used_percentage": 3, "resets_at": 3000}}}"#)
        #expect(try limits().fiveHours?.used == 0.03)
        // A damaged file heals.
        try Data("{oops".utf8).write(to: file)
        _ = try run(first)
        _ = try run(first)
        #expect(try limits().sevenDays?.used == 0.1)

        let current = try limits().current(at: Date(timeIntervalSince1970: 5000))
        #expect(current.fiveHours == nil && current.sevenDays != nil)
        #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path).count == 2)
    }
}

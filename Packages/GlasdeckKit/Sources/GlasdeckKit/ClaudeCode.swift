import Foundation

/// A running Claude Code session, from `claude agents --json`
/// (https://code.claude.com/docs/en/agent-view).
public struct ClaudeSession: Equatable, Sendable, Identifiable {
    /// In the order in which they need attention.
    public enum Status: Int, Sendable { case waiting, busy, idle }

    public let id: String
    public let name: String
    public let folder: String
    public let status: Status

    private struct Entry: Decodable {
        var id: String?
        var sessionId: String?
        var pid: Int?
        var name: String?
        var cwd: String
        var status: String?
        var state: String?
    }

    /// Sessions that wait for the user come first.
    public static func decode(_ data: Data) throws -> [ClaudeSession] {
        try JSONDecoder().decode([Entry].self, from: data).compactMap { entry -> ClaudeSession? in
            // Background sessions have a state, all living processes a status.
            let status: Status
            switch (entry.state, entry.status) {
            case ("done", _), ("failed", _), ("stopped", _): return nil
            case ("blocked", _), (_, "waiting"): status = .waiting
            case ("working", _), (_, "busy"): status = .busy
            default: status = .idle
            }
            let folder = URL(filePath: entry.cwd).lastPathComponent
            let name = entry.name.flatMap { $0.isEmpty ? nil : $0 } ?? folder
            return ClaudeSession(id: entry.sessionId ?? entry.id ?? entry.pid.map(String.init) ?? entry.cwd, name: name, folder: folder, status: status)
        }
        .sorted { ($0.status.rawValue, $0.name) < ($1.status.rawValue, $1.name) }
    }
}

/// Usage limits of a Claude subscription. Claude Code hands them to its status line only
/// (https://code.claude.com/docs/en/statusline), so a small script stores them on the way.
public struct ClaudeLimits: Equatable, Sendable, Decodable {
    public struct Window: Equatable, Sendable, Decodable {
        /// 0...1
        public let used: Double
        public let resets: Date

        private enum CodingKeys: String, CodingKey { case used = "used_percentage", resets = "resets_at" }

        public init(from decoder: any Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            used = min(max(try c.decode(Double.self, forKey: .used) / 100, 0), 1)
            resets = Date(timeIntervalSince1970: try c.decode(Double.self, forKey: .resets))
        }
    }

    public var fiveHours: Window?
    public var sevenDays: Window?

    private enum CodingKeys: String, CodingKey { case fiveHours = "five_hour", sevenDays = "seven_day" }

    /// Without the windows that have ended; nothing is known about the new ones yet.
    public func current(at now: Date) -> ClaudeLimits {
        var limits = self
        if let end = fiveHours?.resets, end <= now { limits.fiveHours = nil }
        if let end = sevenDays?.resets, end <= now { limits.sevenDays = nil }
        return limits
    }

    public static let fileName = "claude-limits.json"
    public static let scriptName = "claude-statusline.sh"

    /// Stores only the limits, then runs the status line the user had before.
    /// Every open session reports what it saw last, so the newer window and the higher value win.
    // ponytail: a limit that Anthropic resets early shows the old value until its window ends.
    public static let script = #"""
    #!/bin/sh
    # Written by Glasdeck. Stores the usage limits that Claude Code hands to its status line
    # and passes the input on to the command given as arguments.
    umask 077
    input=$(cat)
    file="$(dirname "$0")/claude-limits.json"
    [ -f "$file" ] || : > "$file"
    if printf '%s' "$input" | /usr/bin/jq -c --slurpfile old "$file" '
        .rate_limits // empty | [$old[0] // {}, .] as $all | {five_hour, seven_day}
        | with_entries(.key as $k | .value = ([$all[][$k] | select(. != null)] | max_by([.resets_at, .used_percentage])))
    ' > "$file.$$" 2>/dev/null; then
        [ -s "$file.$$" ] && mv -f "$file.$$" "$file"
    else
        : > "$file"
    fi
    rm -f "$file.$$"
    [ $# -eq 0 ] || printf '%s' "$input" | "$@"

    """#

    /// Command for the status line that keeps the one the user has.
    public static func command(script: String, before: String?) -> String {
        func quoted(_ text: String) -> String { "'" + text.replacing("'", with: #"'\''"#) + "'" }
        let own = "sh " + quoted(script)
        guard let before, !before.isEmpty else { return own }
        return own + " sh -c " + quoted(before)
    }
}

import Foundation

/// The public list of what Radio Paradise plays.
public enum RadioParadise {
    /// Numbers of the channels by their names in the menu of the Mac app.
    public static let channels = ["Main Mix": 0, "Mellow Mix": 1, "RockIt!": 2, "The Globe": 3, "Beyond...": 5, "Serenity": 42, "KFAT": 945, "Radio 2050": 2050]

    public struct Song: Equatable, Sendable {
        public let title: String, artist: String, album: String
        public let cover: URL?
        /// nil if the server has no usable time, as for Radio 2050.
        public let start: Date?
        public let duration: Double?
    }

    public static func url(channel: Int) -> URL {
        URL(string: "https://api.radioparadise.com/api/nowplaying_list_v2022?chan=\(channel)&list_num=1")!
    }

    public static func song(from data: Data, now: Date = .now) throws -> Song? {
        struct Answer: Decodable {
            struct Entry: Decodable {
                let title: String, artist: String
                let album: String?, cover: String?, duration: String?
                let play_time: Double?
            }
            let song: [Entry]
        }
        guard let entry = try JSONDecoder().decode(Answer.self, from: data).song.first else { return nil }
        let start = entry.play_time.map { Date(timeIntervalSince1970: $0 / 1000) }, duration = entry.duration.flatMap(Double.init).map { $0 / 1000 }.flatMap { $0 > 0 && $0 < 86400 ? $0 : nil }
        // The stream runs a little behind the list.
        let isCurrent = if let start, let duration { start < now.addingTimeInterval(60) && now < start.addingTimeInterval(duration + 60) } else { false }
        // Only the path comes from the answer, so the picture is always loaded from this server.
        let cover = entry.cover.flatMap { $0.hasPrefix("covers/") ? URL(string: "https://img.radioparadise.com/" + $0) : nil }
        return Song(title: entry.title, artist: entry.artist, album: entry.album ?? "", cover: cover, start: isCurrent ? start : nil, duration: isCurrent ? duration : nil)
    }
}

import Foundation

/// A day in the contribution calendar of GitHub.
public struct Contribution: Equatable, Sendable {
    /// Start of the day in GMT. GitHub sends days, not times.
    public var day: Date
    public var count: Int
    /// 0 (none) to 4, set by GitHub in relation to the other days.
    public var level: Int

    public init(day: Date, count: Int, level: Int) {
        self.day = day
        self.count = count
        self.level = level
    }

    public static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .gmt
        return calendar
    }()

    /// Columns of seven days, oldest first; days outside the period are nil.
    /// - Parameter firstWeekday: 1 is Sunday, as in `Calendar`.
    public static func weeks(_ days: [Contribution], firstWeekday: Int) -> [[Contribution?]] {
        var weeks: [[Contribution?]] = []
        for day in days {
            let row = (calendar.component(.weekday, from: day.day) - firstWeekday + 7) % 7
            if row == 0 || weeks.isEmpty { weeks.append(Array(repeating: nil, count: 7)) }
            weeks[weeks.count - 1][row] = day
        }
        return weeks
    }

    // MARK: - GitHub

    /// Name of the reading, next to those of `GitHubEntry`.
    public static let reading = "contributions"

    static let query = "{viewer{login contributionsCollection{contributionCalendar{totalContributions weeks{contributionDays{date contributionCount contributionLevel}}}}}}"

    static func parse(_ data: Data) throws -> Reading {
        struct Answer: Decodable {
            struct Failure: Decodable { var type: String? }
            struct Content: Decodable { var viewer: Viewer }
            struct Viewer: Decodable { var login: String, contributionsCollection: Collection }
            struct Collection: Decodable { var contributionCalendar: Year }
            struct Year: Decodable { var totalContributions: Int, weeks: [Week] }
            struct Week: Decodable { var contributionDays: [Day] }
            struct Day: Decodable { var date: String, contributionCount: Int, contributionLevel: String }
            var data: Content?
            var errors: [Failure]?
        }
        guard let answer = try? JSONDecoder().decode(Answer.self, from: data) else { throw ConnectionError.unexpectedAnswer }
        // GraphQL reports errors with status 200.
        if answer.errors?.contains(where: { $0.type == "RATE_LIMITED" }) == true { throw ConnectionError.busy }
        guard let viewer = answer.data?.viewer else { throw ConnectionError.unexpectedAnswer }
        let year = viewer.contributionsCollection.contributionCalendar
        let levels = ["NONE", "FIRST_QUARTILE", "SECOND_QUARTILE", "THIRD_QUARTILE", "FOURTH_QUARTILE"]
        var reading = Reading(id: Self.reading, label: Self.reading, value: "\(year.totalContributions)", link: URL(string: "https://github.com")?.appending(path: viewer.login))
        reading.days = try year.weeks.flatMap(\.contributionDays).map { day in
            guard let date = try? Date(day.date, strategy: .iso8601.year().month().day()) else { throw ConnectionError.unexpectedAnswer }
            return Contribution(day: date, count: day.contributionCount, level: levels.firstIndex(of: day.contributionLevel) ?? 0)
        }
        return reading
    }
}

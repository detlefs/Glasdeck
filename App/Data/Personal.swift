import AppKit
import EventKit
import GlasdeckKit
import os

/// Events and reminders. Access is only asked for by a button in the settings.
@Observable @MainActor
final class CalendarFeed {
    struct Event: Identifiable, Equatable {
        let id: String, title: String, list: String, start: Date, end: Date, allDay: Bool
        let color: HexColor
    }

    struct Task: Identifiable, Equatable {
        let id: String, title: String, list: String, due: Date?
        let color: HexColor
    }

    private(set) var events: [Event] = []
    private(set) var tasks: [Task] = []
    private(set) var lists: [EKEntityType: [String]] = [:]
    private(set) var access: [EKEntityType: EKAuthorizationStatus] = [:]

    @ObservationIgnored private var store = EKEventStore()
    @ObservationIgnored private var loop: _Concurrency.Task<Void, Never>?
    @ObservationIgnored private var observer: (any NSObjectProtocol)?
    @ObservationIgnored private let log = Logger(subsystem: "de.feltedred.glasdeck", category: "calendar")

    init() { readAccess() }

    private func readAccess() {
        access = [.event: EKEventStore.authorizationStatus(for: .event), .reminder: EKEventStore.authorizationStatus(for: .reminder)]
    }

    func request(_ type: EKEntityType) async {
        do { _ = type == .event ? try await store.requestFullAccessToEvents() : try await store.requestFullAccessToReminders() } catch {
            log.error("access: \(error.localizedDescription, privacy: .public)")
        }
        store = EKEventStore() // the old one keeps its state from before the permission
        readAccess()
        await load()
    }

    var needed: Set<EKEntityType> = [] {
        didSet {
            guard needed != oldValue else { return }
            loop?.cancel()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = nil
            guard !needed.isEmpty else { return }
            observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: nil, queue: .main) { [weak self] _ in
                _ = _Concurrency.Task { await self?.load() }
            }
            loop = _Concurrency.Task { [weak self] in
                while !_Concurrency.Task.isCancelled {
                    await self?.load()
                    try? await _Concurrency.Task.sleep(for: .seconds(300), tolerance: .seconds(10))
                }
            }
        }
    }

    private func load() async {
        readAccess()
        if needed.contains(.event), access[.event] == .fullAccess {
            lists[.event] = store.calendars(for: .event).map(\.title).sorted()
            let predicate = store.predicateForEvents(withStart: .now, end: .now + 14 * 86400, calendars: nil)
            events = store.events(matching: predicate).filter { $0.status != .canceled }.sorted { $0.startDate < $1.startDate }.prefix(60).map {
                Event(id: "\($0.eventIdentifier ?? "")\($0.startDate.timeIntervalSince1970)", title: $0.title ?? "", list: $0.calendar.title, start: $0.startDate, end: $0.endDate, allDay: $0.isAllDay, color: Self.color($0.calendar))
            }
        }
        if needed.contains(.reminder), access[.reminder] == .fullAccess {
            lists[.reminder] = store.calendars(for: .reminder).map(\.title).sorted()
            let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
            tasks = await withCheckedContinuation { done in
                store.fetchReminders(matching: predicate) { @Sendable found in
                    done.resume(returning: (found ?? []).map {
                        Task(id: $0.calendarItemIdentifier, title: $0.title ?? "", list: $0.calendar.title, due: $0.dueDateComponents?.date ?? $0.dueDateComponents.flatMap(Calendar.current.date(from:)), color: Self.color($0.calendar))
                    })
                }
            }.sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) }
        }
    }

    func complete(_ task: Task) {
        guard let reminder = store.calendarItem(withIdentifier: task.id) as? EKReminder else { return }
        reminder.isCompleted = true
        do {
            try store.save(reminder, commit: true)
            tasks.removeAll { $0.id == task.id }
        } catch { log.error("complete: \(error.localizedDescription, privacy: .public)") }
    }

    nonisolated private static func color(_ calendar: EKCalendar) -> HexColor {
        guard let rgb = calendar.color.usingColorSpace(.sRGB) else { return HexColor(0x7DBEFF) }
        func byte(_ value: CGFloat) -> UInt32 { UInt32((min(max(value, 0), 1) * 255).rounded()) }
        return HexColor(byte(rgb.redComponent) << 16 | byte(rgb.greenComponent) << 8 | byte(rgb.blueComponent))
    }
}

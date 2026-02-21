import EventKit
import Foundation

@MainActor @Observable
class CalendarService {
    private let eventStore = EKEventStore()
    private(set) var events: [[String: Any]] = []

    private static let isoFormatter = ISO8601DateFormatter()

    func requestAccessAndFetch(api: APIService) {
        Task {
            do {
                let granted = try await eventStore.requestFullAccessToEvents()
                guard granted else {
                    print("[calendar] Access denied")
                    return
                }
                print("[calendar] Access granted")
                await fetchEvents(api: api)
            } catch {
                print("[calendar] Access error: \(error.localizedDescription)")
            }
        }
    }

    private func fetchEvents(api: APIService) async {
        let calendars = eventStore.calendars(for: .event)
        let now = Date()
        guard let twoWeeksOut = Calendar.current.date(byAdding: .day, value: 14, to: now) else { return }

        let predicate = eventStore.predicateForEvents(withStart: now, end: twoWeeksOut, calendars: calendars)
        let matchedEvents = eventStore.events(matching: predicate)

        let eventData = matchedEvents.prefix(20).map { event -> [String: Any] in
            [
                "title": event.title ?? "Untitled",
                "startDate": Self.isoFormatter.string(from: event.startDate),
                "endDate": Self.isoFormatter.string(from: event.endDate),
                "isAllDay": event.isAllDay,
                "calendar": event.calendar.title,
            ]
        }

        self.events = eventData
        print("[calendar] Loaded \(eventData.count) events")

        do {
            try await api.patchState(body: ["calendar_events": eventData])
            print("[calendar] Sent \(eventData.count) events to backend")
        } catch {
            print("[calendar] Failed to send events: \(error.localizedDescription)")
        }
    }
}

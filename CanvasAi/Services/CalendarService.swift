import EventKit
import Foundation

@Observable
class CalendarService {
    private let eventStore = EKEventStore()
    private(set) var events: [[String: Any]] = []

    func requestAccessAndFetch(api: APIService) {
        eventStore.requestFullAccessToEvents { [weak self] granted, error in
            guard let self, granted else {
                print("[calendar] Access denied: \(error?.localizedDescription ?? "unknown")")
                return
            }
            print("[calendar] Access granted")
            self.fetchEvents(api: api)
        }
    }

    private func fetchEvents(api: APIService) {
        let calendars = eventStore.calendars(for: .event)
        let now = Date()
        guard let twoWeeksOut = Calendar.current.date(byAdding: .day, value: 14, to: now) else { return }

        let predicate = eventStore.predicateForEvents(withStart: now, end: twoWeeksOut, calendars: calendars)
        let matchedEvents = eventStore.events(matching: predicate)

        let eventData = matchedEvents.prefix(20).map { event -> [String: Any] in
            [
                "title": event.title ?? "Untitled",
                "startDate": ISO8601DateFormatter().string(from: event.startDate),
                "endDate": ISO8601DateFormatter().string(from: event.endDate),
                "isAllDay": event.isAllDay,
                "calendar": event.calendar.title,
            ]
        }

        self.events = eventData
        print("[calendar] Loaded \(eventData.count) events")

        // Send to backend
        Task {
            do {
                try await api.patchState(body: ["calendar_events": eventData])
                print("[calendar] Sent \(eventData.count) events to backend")
            } catch {
                print("[calendar] Failed to send events: \(error.localizedDescription)")
            }
        }
    }
}

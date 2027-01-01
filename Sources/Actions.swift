import UIKit
import EventKit
import Contacts
import CoreLocation
import UserNotifications

final class Actions {
    let events = EKEventStore()
    let location = CLLocationManager()
    static func tool(_ n: String, _ d: String, _ keys: String...) -> [String: Any] {
        var t: [String: Any] = ["name": n, "description": d]
        if !keys.isEmpty {
            let props = Dictionary(uniqueKeysWithValues: keys.map { ($0, ["type": "string"]) })
            t["parameters"] = ["type": "object", "properties": props, "required": keys] as [String: Any]
        }
        return t
    }
    static var tools: [[String: Any]] { [
        tool("add_reminder", "Create a reminder. due is local yyyy-MM-ddTHH:mm", "title", "due"),
        tool("add_event", "Create a calendar event. Times are local yyyy-MM-ddTHH:mm", "title", "start", "end"),
        tool("read_agenda", "Read events and open reminders. Times are local yyyy-MM-ddTHH:mm", "start", "end"),
        tool("schedule_alert", "Notification at a local yyyy-MM-ddTHH:mm time. Not a Clock alarm.", "title", "at"),
        tool("find_contact", "Look up phone numbers by name", "name"),
        tool("get_weather", "Weather and forecast at the user's current location"),
        tool("open_url", "Open a website or app. To search the web use https://www.google.com/search?q=. Use https:, tel:, sms:NUMBER&body=, maps://?daddr= for navigation, shortcuts://run-shortcut?name= for the user's Shortcuts (smart home, alarms, notes), or an app URL scheme. Percent-encode values.", "url"),
        tool("remember", "Save a lasting preference the user wants remembered", "fact"),
    ] }
}

extension Jarvis {
    func run(_ name: String, _ input: [String: Any]) async throws -> String {
        func a(_ k: String) -> String { input[k] as? String ?? "" }
        func date(_ k: String) throws -> Date {
            let f = DateFormatter()
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd'T'HH:mm"
            guard let d = f.date(from: a(k)) else { throw fail("Invalid date") }
            return d
        }
        let store = actions.events
        let parts: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute]
        switch name {
        case "add_reminder":
            guard try await store.requestFullAccessToReminders() else { throw fail("Reminders access denied") }
            let r = EKReminder(eventStore: store)
            let due = try date("due")
            r.title = a("title")
            r.calendar = store.defaultCalendarForNewReminders()
            r.dueDateComponents = Calendar.current.dateComponents(parts, from: due)
            r.addAlarm(EKAlarm(absoluteDate: due))
            try store.save(r, commit: true)
            return "Reminder saved"
        case "add_event":
            guard try await store.requestFullAccessToEvents() else { throw fail("Calendar access denied") }
            let e = EKEvent(eventStore: store)
            e.title = a("title")
            e.startDate = try date("start")
            e.endDate = try date("end")
            e.calendar = store.defaultCalendarForNewEvents
            try store.save(e, span: .thisEvent)
            return "Event saved"
        case "read_agenda":
            guard try await store.requestFullAccessToEvents(), try await store.requestFullAccessToReminders() else { throw fail("Access denied") }
            let s = try date("start"), e = try date("end")
            let ev = store.events(matching: store.predicateForEvents(withStart: s, end: e, calendars: nil))
                .map { "\($0.title ?? "") at \($0.startDate.formatted())" }
            let p = store.predicateForIncompleteReminders(withDueDateStarting: s, ending: e, calendars: nil)
            let rem: [String] = await withCheckedContinuation { c in
                _ = store.fetchReminders(matching: p) { c.resume(returning: ($0 ?? []).map { $0.title ?? "" }) }
            }
            return "Events: \(ev.isEmpty ? "none" : ev.joined(separator: ", ")). Reminders: \(rem.isEmpty ? "none" : rem.joined(separator: ", "))."
        case "schedule_alert":
            let n = UNUserNotificationCenter.current()
            guard try await n.requestAuthorization(options: [.alert, .sound]) else { throw fail("Notifications denied") }
            let at = try date("at")
            guard at > .now else { throw fail("That time has passed") }
            let c = UNMutableNotificationContent()
            c.title = "JARVIS"; c.body = a("title"); c.sound = .default
            let t = UNCalendarNotificationTrigger(dateMatching: Calendar.current.dateComponents(parts, from: at), repeats: false)
            try await n.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: t))
            return "Notification scheduled"
        case "find_contact":
            let s = CNContactStore()
            guard try await s.requestAccess(for: .contacts) else { throw fail("Contacts access denied") }
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
            let found = try s.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: a("name")), keysToFetch: keys)
            return found.map { "\($0.givenName) \($0.familyName): \($0.phoneNumbers.map { $0.value.stringValue })" }.joined(separator: "; ")
        case "get_weather":
            actions.location.requestWhenInUseAuthorization()
            for try await u in CLLocationUpdate.liveUpdates() {
                if u.authorizationDenied { break }
                guard let c = u.location?.coordinate else { continue }
                let url = URL(string: "https://api.open-meteo.com/v1/forecast?latitude=\(c.latitude)&longitude=\(c.longitude)&current=temperature_2m,weather_code,wind_speed_10m&daily=temperature_2m_max,temperature_2m_min,precipitation_probability_max&timezone=auto")!
                return String(decoding: try await URLSession.shared.data(from: url).0, as: UTF8.self)
            }
            throw fail("Location unavailable")
        case "open_url":
            guard let u = URL(string: a("url")) else { throw fail("Invalid URL") }
            if !["https", "maps"].contains(u.scheme ?? "") {
                guard await ask("Open \(a("url").removingPercentEncoding ?? a("url"))?") else { throw fail("User cancelled") }
            }
            guard await UIApplication.shared.open(u) else { throw fail("Could not open it") }
            return "Opened. Any call or message still needs the user to confirm and send; a Shortcut's outcome is unknown."
        case "remember":
            guard keeps else { throw fail("Memory is turned off") }
            let old = UserDefaults.standard.stringArray(forKey: "facts") ?? []
            UserDefaults.standard.set(old + [a("fact")], forKey: "facts")
            return "Remembered"
        default:
            throw fail("Unknown tool")
        }
    }
}

import SwiftUI
import Contacts

enum Mode: String {
    case idle = "Online", listening = "Listening", thinking = "Processing", speaking = "Speaking", executing = "Executing", error = "Error"
    var color: Color {
        switch self { case .idle: .cyan; case .listening: .mint; case .thinking: .blue; case .speaking: .teal; case .executing: .orange; case .error: .red }
    }
}
struct Msg: Codable, Identifiable { var id = UUID(); let role: String; let content: String }

@MainActor @Observable final class Jarvis {
    var mode = Mode.idle
    var log: [Msg] = UserDefaults.standard.data(forKey: "log").flatMap { try? JSONDecoder().decode([Msg].self, from: $0) } ?? []
    var pending: String?
    private var confirm: CheckedContinuation<Bool, Never>?
    let voice = Voice()
    let actions = Actions()
    var busy: Bool { mode == .thinking || mode == .executing }
    var keeps: Bool { UserDefaults.standard.object(forKey: "keepHistory") as? Bool ?? true }

    func tapMic() {
        if mode == .listening { voice.finish() } else { listen() }
    }
    func listen() {
        guard !busy, mode != .listening else { return }
        voice.stopSpeaking()
        mode = .listening
        voice.listen { text in
            guard let text else { self.mode = .error; return }
            if text.isEmpty { self.mode = .idle } else { Task { await self.send(text) } }
        }
    }
    var waiting: (title: String, day: Date)?
    func send(_ text: String) async {
        guard !busy, !text.isEmpty else { return }
        voice.stopSpeaking()
        mode = .executing
        log.append(Msg(role: "user", content: text))
        var reply: String
        do { reply = try await handle(text) } catch { reply = "Sorry. \(error.localizedDescription)" }
        add(reply)
        mode = .speaking
        voice.speak(reply) {
            self.mode = .idle
            if reply == "Yes, master?" || UserDefaults.standard.bool(forKey: "handsFree") { self.listen() }
        }
    }
    func handle(_ input: String) async throws -> String {
        let t = input.replacingOccurrences(of: #"(?i)^((hey|ok|okay) )?(jarvis|jervis)[,.!? ]*"#, with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " .?!"))
        let l = t.lowercased().replacingOccurrences(of: "’", with: "'")
        let cal = Calendar.current
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy-MM-dd'T'HH:mm"
        func after(_ prefixes: String...) -> String? {
            for p in prefixes where l.hasPrefix(p) { return String(t.dropFirst(p.count)) }
            return nil
        }
        func link(_ url: String, _ say: String) async throws -> String {
            _ = try await run("open_url", ["url": url])
            return say
        }
        func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "" }
        func save(_ title: String, _ due: Date) async throws -> String {
            _ = try await run("add_reminder", ["title": title, "due": stamp.string(from: due)])
            return "Reminder set: \(title), \(due.formatted(date: .abbreviated, time: .shortened))."
        }
        if let w = waiting {
            waiting = nil
            guard let time = when("at " + t)?.date else { return "I didn't get a time, so no reminder was set." }
            let c = cal.dateComponents([.hour, .minute], from: time)
            var due = cal.date(bySettingHour: c.hour ?? 9, minute: c.minute ?? 0, second: 0, of: w.day) ?? time
            if due < .now { due = cal.date(byAdding: .day, value: 1, to: due) ?? due }
            return try await save(w.title, due)
        }
        let isCommand = ["remind me", "set a reminder", "schedule ", "add ", "call ", "text ", "message ", "search", "google ", "directions", "navigate", "take me", "run "].contains { l.hasPrefix($0) }
        if !isCommand, let r = try await extra(t, l) { return r }
        if l.hasPrefix("remind me") || l.hasPrefix("set a reminder") {
            let found = when(t)
            var title = t
            var timed = false
            if let f = found {
                timed = String(t[f.range]).lowercased().range(of: #"\d|noon|midnight|tonight|morning|evening|afternoon"#, options: .regularExpression) != nil
                title.removeSubrange(f.range)
            }
            title = title.replacingOccurrences(of: #"(?i)^(remind me|set a reminder)\s*|\s+(at|on|for)\s*$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"(?i)^\s*to "#, with: "", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces)
            if title.isEmpty { return "Say what to remind you about." }
            if let f = found, timed {
                return try await save(title, f.date > .now ? f.date : f.date.addingTimeInterval(86400))
            }
            waiting = (title, found?.date ?? .now)
            return "What time?"
        }
        if let rest = after("schedule ", "add an event ", "add event ") {
            guard let f = when(rest) else { return "Include a day and time, like: schedule dentist Friday at 2 PM." }
            var title = rest
            title.removeSubrange(f.range)
            title = title.replacingOccurrences(of: #"\s+(at|on|for)\s*$"#, with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            if title.isEmpty { title = "Event" }
            _ = try await run("add_event", ["title": title, "start": stamp.string(from: f.date), "end": stamp.string(from: f.date.addingTimeInterval(3600))])
            return "Added \(title), \(f.date.formatted(date: .abbreviated, time: .shortened))."
        }
        if let name = after("call ") {
            let n = try await number(name)
            return try await link("tel:" + n, "Calling \(name).")
        }
        if let rest = after("text ", "message ") {
            let p = rest.components(separatedBy: " saying ")
            let n = try await number(p[0])
            let body = enc(p.dropFirst().joined(separator: " saying "))
            return try await link("sms:\(n)&body=\(body)", "Your message to \(p[0]) is ready to send.")
        }
        if let q = after("directions to ", "navigate to ", "take me to ") { return try await link("maps://?daddr=" + enc(q), "Opening directions to \(q).") }
        if let q = after("search for ", "search ", "google ") { return try await link("https://www.google.com/search?q=" + enc(q), "Searching for \(q).") }
        if let app = after("open ") {
            let n = app.lowercased().replacingOccurrences(of: " ", with: "")
            let url = n == "maps" ? "maps://" : n == "music" ? "https://music.apple.com" : "https://" + (n.contains(".") ? n : n + ".com")
            return try await link(url, "Opening \(app).")
        }
        if let s = after("run ") { return try await link("shortcuts://run-shortcut?name=" + enc(s), "Running \(s).") }
        if l.contains("weather") {
            let raw = try await run("get_weather", [:])
            let json = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any]
            let now = json?["current"] as? [String: Any]
            let day = json?["daily"] as? [String: Any]
            let us = Locale.current.measurementSystem == .us
            func temp(_ x: Any?) -> String {
                guard let v = (x as? Double) ?? (x as? [Double])?.first else { return "unknown" }
                return "\(Int((us ? v * 9 / 5 + 32 : v).rounded())) degrees"
            }
            return "It's \(temp(now?["temperature_2m"])). Today's high is \(temp(day?["temperature_2m_max"])) and the low is \(temp(day?["temperature_2m_min"]))."
        }
        if l.contains("what time") { return "It's \(Date.now.formatted(date: .omitted, time: .shortened))." }
        if ["my day", "calendar", "schedule", "today", "tomorrow"].contains(where: { l.contains($0) }) {
            let start = cal.startOfDay(for: l.contains("tomorrow") ? Date.now.addingTimeInterval(86400) : Date.now)
            return try await run("read_agenda", ["start": stamp.string(from: start), "end": stamp.string(from: start.addingTimeInterval(86399))])
        }
        return try await lookup(t)
    }
    private func when(_ s: String) -> (date: Date, range: Range<String.Index>)? {
        if let r = s.range(of: #"in \d+ (minute|hour)s?"#, options: [.regularExpression, .caseInsensitive]) {
            let w = s[r].lowercased().split(separator: " ")
            return (Date.now.addingTimeInterval((Double(w[1]) ?? 0) * (w[2].hasPrefix("hour") ? 3600 : 60)), r)
        }
        let d = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
        guard let m = d?.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let date = m.date, let r = Range(m.range, in: s) else { return nil }
        return (date, r)
    }
    private func number(_ name: String) async throws -> String {
        let store = CNContactStore()
        guard try await store.requestAccess(for: .contacts) else { throw fail("Contacts access denied") }
        let found = try store.unifiedContacts(matching: CNContact.predicateForContacts(matchingName: name), keysToFetch: [CNContactPhoneNumbersKey as CNKeyDescriptor])
        guard let n = found.first?.phoneNumbers.first?.value.stringValue else { throw fail("I couldn't find a number for \(name).") }
        return n.filter { "+0123456789".contains($0) }
    }
    private func add(_ s: String) {
        log.append(Msg(role: "assistant", content: s))
        if keeps { UserDefaults.standard.set(try? JSONEncoder().encode(log), forKey: "log") }
        else { UserDefaults.standard.removeObject(forKey: "log") }
    }
    func clear() {
        log = []
        ["log", "facts"].forEach { UserDefaults.standard.removeObject(forKey: $0) }
    }
    func ask(_ q: String) async -> Bool {
        await withCheckedContinuation { c in confirm = c; pending = q }
    }
    func answer(_ ok: Bool) { pending = nil; confirm?.resume(returning: ok); confirm = nil }
}

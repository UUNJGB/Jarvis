import SwiftUI
import AVFoundation
import UserNotifications

final class Banner: NSObject, UNUserNotificationCenterDelegate {
    static let shared = Banner()
    func userNotificationCenter(_ c: UNUserNotificationCenter, willPresent n: UNNotification) async -> UNNotificationPresentationOptions { [.banner, .sound] }
}
extension Jarvis {
    func greet(_ line: String, thenListen: Bool = false) {
        guard !busy, mode != .listening else { return }
        voice.stopSpeaking()
        mode = .speaking
        voice.speak(line) {
            self.mode = .idle
            if thenListen { self.listen() }
        }
    }
    func extra(_ t: String, _ l: String) async throws -> String? {
        let d = UserDefaults.standard
        func has(_ words: String...) -> Bool { words.contains { l.contains($0) } }
        func match(_ p: String) -> Bool { l.range(of: p, options: .regularExpression) != nil }
        if l.isEmpty { return "Yes, master?" }
        if match("^(hi|hello|hey)$") { return "Hello, master. How may I help?" }
        if match("^good (morning|afternoon|evening|night)") { return l.capitalized + ", master." }
        if match("^how are you") { return "All systems are operational, master." }
        if has("who are you", "your name") { return "I am Jarvis, your personal assistant, master." }
        if match("^(thanks|thank you)") { return "Always a pleasure, master." }
        if match("^(stop|never ?mind|cancel|be quiet)$") { return "Very well, master." }
        if has("tell me a joke", "another joke") {
            return ["Why did the phone wear glasses? It lost its contacts.", "I would tell you a UDP joke, but you might not get it.", "Why do programmers prefer dark mode? Light attracts bugs."].randomElement()
        }
        if has("flip a coin") { return Bool.random() ? "Heads, master." : "Tails, master." }
        if has("roll a die", "roll a dice", "roll the dice") { return "You rolled a \(Int.random(in: 1...6)), master." }
        if has("random number") { return "\(Int.random(in: 1...100)), master." }
        if has("what's the date", "what is the date", "what day") { return "Today is \(Date.now.formatted(date: .complete, time: .omitted))." }
        if has("battery") {
            UIDevice.current.isBatteryMonitoringEnabled = true
            return "Power is at \(Int(UIDevice.current.batteryLevel * 100)) percent, master."
        }
        if has("flashlight", "torch") {
            guard let light = AVCaptureDevice.default(for: .video), light.hasTorch else { throw fail("No flashlight found") }
            try light.lockForConfiguration()
            let off = has("off")
            light.torchMode = off ? .off : .on
            light.unlockForConfiguration()
            return off ? "Flashlight off." : "Flashlight on."
        }
        if has("brightness") {
            let low = has("down", "low", "dim")
            UIScreen.main.brightness = low ? 0.2 : 1
            return low ? "Dimming the display." : "Display at full brightness."
        }
        if has("timer"), let r = l.range(of: #"\d+ (second|minute|hour)"#, options: .regularExpression) {
            let parts = l[r].split(separator: " ")
            let amount = Double(parts[0]) ?? 0
            let unit: Double = parts[1] == "hour" ? 3600 : parts[1] == "minute" ? 60 : 1
            guard amount > 0 else { return "The timer needs to be longer than zero." }
            let center = UNUserNotificationCenter.current()
            guard try await center.requestAuthorization(options: [.alert, .sound]) else { throw fail("Notifications are off") }
            center.delegate = Banner.shared
            let c = UNMutableNotificationContent()
            c.title = "Jarvis"; c.body = "Your timer is done, master."; c.sound = .default
            try await center.add(UNNotificationRequest(identifier: UUID().uuidString, content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: amount * unit, repeats: false)))
            return "Timer set for \(l[r])s. It will notify you."
        }
        var notes = d.stringArray(forKey: "notes") ?? []
        for p in ["take a note ", "note that ", "remember that ", "remember "] where l.hasPrefix(p) {
            notes.append(String(t.dropFirst(p.count)))
            d.set(notes, forKey: "notes")
            return "Noted, master."
        }
        if has("clear my notes", "delete my notes") { d.removeObject(forKey: "notes"); return "Notes cleared." }
        if has("my notes", "what do you remember") { return notes.isEmpty ? "You have no notes, master." : notes.joined(separator: ". ") }
        let sum = l.replacingOccurrences(of: #"^(what's|what is|calculate) "#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "plus", with: "+").replacingOccurrences(of: "minus", with: "-")
            .replacingOccurrences(of: "times", with: "*").replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "divided by", with: "/").replacingOccurrences(of: "÷", with: "/")
            .replacingOccurrences(of: " ", with: "")
        if sum.range(of: #"^\d+(\.\d+)?[+\-*/x]\d+(\.\d+)?$"#, options: .regularExpression) != nil,
           let i = sum.firstIndex(where: { "+-*/x".contains($0) }),
           let a = Double(sum[..<i]), let b = Double(sum[sum.index(after: i)...]) {
            let op = sum[i]
            if op == "/" && b == 0 { return "I can't divide by zero, master." }
            let v = op == "+" ? a + b : op == "-" ? a - b : op == "/" ? a / b : a * b
            return "That's \(v.formatted()), master."
        }
        if has("what can you do") || l == "help" {
            return "Reminders, events, timers, notes, calls, texts, directions, apps, weather, math, flashlight, and questions like who is or what is."
        }
        return nil
    }
    func lookup(_ t: String) async throws -> String {
        let topic = t.replacingOccurrences(of: #"(?i)^(who|what|where)('s| is| are| was| were) (a |an |the )?|^(tell me about|define) (a |an |the )?"#, with: "", options: .regularExpression)
        if topic != t {
            var c = URLComponents(string: "https://en.wikipedia.org/w/api.php")!
            c.queryItems = [("action", "query"), ("format", "json"), ("generator", "search"), ("gsrsearch", topic), ("gsrlimit", "1"), ("prop", "extracts"), ("exintro", "1"), ("explaintext", "1"), ("exsentences", "2")].map { URLQueryItem(name: $0.0, value: $0.1) }
            let data = try await URLSession.shared.data(from: c.url!).0
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
            let pages = (json?["query"] as? [String: Any])?["pages"] as? [String: Any]
            if let text = (pages?.values.first as? [String: Any])?["extract"] as? String, !text.isEmpty {
                return "According to Wikipedia: " + text
            }
        }
        guard UIApplication.shared.applicationState == .active else { return "That one needs the app, master." }
        var s = URLComponents(string: "https://www.google.com/search")!
        s.queryItems = [URLQueryItem(name: "q", value: t)]
        _ = try await run("open_url", ["url": s.url!.absoluteString])
        return "I've searched that for you, master."
    }
}
struct Backdrop: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { t in
            Canvas { g, size in
                let w = Double(size.width), h = Double(size.height)
                g.fill(Path(CGRect(x: 0, y: 0, width: w, height: h)), with: .color(Color(red: 0.01, green: 0.04, blue: 0.10)))
                var grid = Path()
                for x in stride(from: 0.0, through: w, by: 32) {
                    grid.move(to: CGPoint(x: x, y: 0)); grid.addLine(to: CGPoint(x: x, y: h))
                }
                for y in stride(from: 0.0, through: h, by: 32) {
                    grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: w, y: y))
                }
                g.stroke(grid, with: .color(Color.cyan.opacity(0.08)), lineWidth: 1)
                let scan = (t.date.timeIntervalSinceReferenceDate * 90).truncatingRemainder(dividingBy: max(h, 1))
                g.fill(Path(CGRect(x: 0, y: scan, width: w, height: 2)), with: .color(Color.cyan.opacity(0.35)))
            }
        }
        .ignoresSafeArea()
    }
}

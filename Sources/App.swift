import SwiftUI
import AppIntents

@main struct JarvisApp: App {
    var body: some Scene { WindowGroup { ContentView().preferredColorScheme(.dark) } }
}
struct TalkIntent: AppIntent {
    static var title: LocalizedStringResource = "Talk to Jarvis"
    static var openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "listenNow")
        return .result()
    }
}
struct AskIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask Jarvis"
    @Parameter(title: "Command", requestValueDialog: "Yes, master?") var command: String
    @Parameter(title: "Time") var time: String?
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        let l = command.lowercased()
        let opens = ["call ", "text ", "message ", "open ", "run ", "directions", "navigate", "take me", "search", "google"].contains { l.hasPrefix($0) }
        let weather = l.contains("weather") && !l.hasPrefix("remind") && !l.hasPrefix("schedule")
        if opens || weather { return .result(dialog: "That one needs the app. Say: Talk to Jarvis.") }
        let j = Jarvis()
        var reply = try await j.handle(command)
        if j.waiting != nil {
            guard let time else { throw $time.needsValueError("What time?") }
            reply = try await j.handle(time)
        }
        return .result(dialog: "\(reply)")
    }
}
struct JarvisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: AskIntent(), phrases: ["Ask \(.applicationName)"], shortTitle: "Ask", systemImageName: "waveform")
        AppShortcut(intent: TalkIntent(), phrases: ["Talk to \(.applicationName)", "Hey \(.applicationName)"], shortTitle: "Talk", systemImageName: "mic")
    }
}
func fail(_ m: String) -> NSError { NSError(domain: "Jarvis", code: 1, userInfo: [NSLocalizedDescriptionKey: m]) }

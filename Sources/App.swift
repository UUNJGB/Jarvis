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
struct JarvisShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: TalkIntent(), phrases: ["Talk to \(.applicationName)", "Hey \(.applicationName)"], shortTitle: "Talk", systemImageName: "mic")
    }
}
func fail(_ m: String) -> NSError { NSError(domain: "Jarvis", code: 1, userInfo: [NSLocalizedDescriptionKey: m]) }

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
enum Key {
    static let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: "anthropic"]
    static func save(_ s: String) {
        SecItemDelete(q as CFDictionary)
        var a = q; a[kSecValueData as String] = Data(s.utf8)
        SecItemAdd(a as CFDictionary, nil)
    }
    static func load() -> String {
        var a = q; a[kSecReturnData as String] = true
        var r: CFTypeRef?
        SecItemCopyMatching(a as CFDictionary, &r)
        return (r as? Data).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }
}
func fail(_ m: String) -> NSError { NSError(domain: "Jarvis", code: 1, userInfo: [NSLocalizedDescriptionKey: m]) }

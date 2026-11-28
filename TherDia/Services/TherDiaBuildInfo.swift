import Foundation

enum TherDiaBuildInfo {
    static var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
    }
    static var build: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
    }

    /// The release workflow embeds only changes since the previous successful
    /// TestFlight upload. An absent value must never be shown as invented news.
    static var currentHighlights: [String] {
        let raw = Bundle.main.object(forInfoDictionaryKey: "TherDiaBuildHighlights") as? String ?? ""
        if raw.contains("$(") { return [] }
        return raw.split(separator: "|").map(String.init).filter { !$0.isEmpty }
    }
}

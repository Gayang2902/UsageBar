import Foundation

struct UsageWindow: Identifiable {
    let id: String
    let label: String
    let percent: Double
    let resetsAt: Date?
}

struct ProviderUsage {
    let plan: String?
    let windows: [UsageWindow]

    /// The tightest window — what actually limits you next.
    var peak: Double { windows.map(\.percent).max() ?? 0 }
}

enum LoadState {
    case loading
    case loaded(ProviderUsage)
    /// `last` is the previous good reading, kept so a transient error doesn't blank the UI.
    case failed(String, last: ProviderUsage?)

    /// What to display: the current reading, or the last good one after a failure.
    var usage: ProviderUsage? {
        switch self {
        case .loaded(let usage): usage
        case .failed(_, let last): last
        case .loading: nil
        }
    }

    /// Only a reading from the latest fetch — for history and notifications.
    var fresh: ProviderUsage? {
        if case .loaded(let usage) = self { return usage }
        return nil
    }
}

enum ProviderKind: String, CaseIterable {
    case claude, codex

    var title: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        }
    }

    var selectionTitle: String {
        switch self {
        case .claude: "Anthropic · Claude"
        case .codex: "OpenAI · Codex"
        }
    }
}

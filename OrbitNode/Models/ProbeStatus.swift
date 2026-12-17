import SwiftUI

enum ProbeState: Equatable, Sendable {
    case unknown
    case probing
    case online(latencyMs: Int)
    case offline(reason: String?)

    var isOnline: Bool {
        if case .online = self { return true }
        return false
    }

    var isOffline: Bool {
        if case .offline = self { return true }
        return false
    }

    var isProbing: Bool {
        if case .probing = self { return true }
        return false
    }

    var latencyMs: Int? {
        if case .online(let ms) = self { return ms }
        return nil
    }

    var statusLabel: String {
        switch self {
        case .unknown: return L10n.tr("probe.unknown")
        case .probing: return L10n.tr("probe.probing")
        case .online: return L10n.tr("probe.online")
        case .offline: return L10n.tr("probe.offline_full")
        }
    }

    var badgeText: String {
        switch self {
        case .unknown: return L10n.tr("probe.unknown")
        case .probing: return L10n.tr("probe.probing_dots")
        case .online(let ms): return "\(ms) ms"
        case .offline: return L10n.tr("probe.offline_short")
        }
    }

    var statusColor: Color {
        switch self {
        case .unknown: return Color(red: 0.70, green: 0.75, blue: 0.82)
        case .probing: return Color(red: 0.43, green: 0.78, blue: 1.00)
        case .online: return .accentColor
        case .offline: return Color(red: 1.00, green: 0.43, blue: 0.45)
        }
    }
}

struct ProbeRecord: Equatable, Sendable {
    let state: ProbeState
    let checkedAt: Date?

    static let initial = ProbeRecord(state: .unknown, checkedAt: nil)
}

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
        case .unknown: return Color(red: 0.58, green: 0.64, blue: 0.72)
        case .probing: return Color(red: 0.22, green: 0.74, blue: 0.97)
        case .online: return Color(red: 0.13, green: 0.80, blue: 0.45)
        case .offline: return Color(red: 0.95, green: 0.29, blue: 0.34)
        }
    }
}

struct ProbeRecord: Equatable, Sendable {
    let state: ProbeState
    let checkedAt: Date?

    static let initial = ProbeRecord(state: .unknown, checkedAt: nil)
}

package com.orbitnode.app.models

import androidx.compose.ui.graphics.Color
import com.orbitnode.app.services.L10n

sealed class ProbeState {
    data object Unknown : ProbeState()
    data object Probing : ProbeState()
    data class Online(override val latencyMs: Int) : ProbeState()
    data class Offline(val reason: String? = null) : ProbeState()

    val isOnline: Boolean get() = this is Online
    val isOffline: Boolean get() = this is Offline
    val isProbing: Boolean get() = this is Probing
    open val latencyMs: Int? get() = null

    val statusLabel: String
        get() = when (this) {
            Unknown -> L10n.tr("probe.unknown")
            Probing -> L10n.tr("probe.probing")
            is Online -> L10n.tr("probe.online")
            is Offline -> L10n.tr("probe.offline_full")
        }

    val badgeText: String
        get() = when (this) {
            Unknown -> L10n.tr("probe.unknown")
            Probing -> L10n.tr("probe.probing_dots")
            is Online -> "$latencyMs ms"
            is Offline -> L10n.tr("probe.offline_short")
        }

    val statusColor: Color
        get() = when (this) {
            Unknown -> Color(0.70f, 0.75f, 0.82f)
            Probing -> Color(0.43f, 0.78f, 1.00f)
            is Online -> Color(0.302f, 0.906f, 0.761f) // Accent Mint #4DE7C2
            is Offline -> Color(1.00f, 0.43f, 0.45f)
        }
}

data class ProbeRecord(
    val state: ProbeState = ProbeState.Unknown,
    val checkedAtMillis: Long? = null
) {
    companion object {
        val INITIAL = ProbeRecord()
    }
}

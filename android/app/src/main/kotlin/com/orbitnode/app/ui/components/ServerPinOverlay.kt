package com.orbitnode.app.ui.components

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.MonitorHeart
import androidx.compose.material.icons.rounded.MyLocation
import androidx.compose.material.icons.rounded.Public
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.models.ProbeState
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.L10n
import com.orbitnode.app.services.UserLocationSnapshot
import com.orbitnode.app.services.UserLocationSource
import com.orbitnode.app.ui.theme.OrbitStyle

object PinAnchorMetrics {
    const val SERVER_DOT_FRAME_DP = 32f
    const val LABEL_SPACING_DP = 2f
    const val LABEL_HEIGHT_DP = 22f
    const val SERVER_TOTAL_HEIGHT_DP = SERVER_DOT_FRAME_DP + LABEL_SPACING_DP + LABEL_HEIGHT_DP
    val SERVER_DOT_ANCHOR_Y: Float = (SERVER_DOT_FRAME_DP / 2f) / SERVER_TOTAL_HEIGHT_DP

    const val USER_DOT_FRAME_DP = 34f
    const val USER_TOTAL_HEIGHT_DP = USER_DOT_FRAME_DP + LABEL_SPACING_DP + LABEL_HEIGHT_DP
    val USER_DOT_ANCHOR_Y: Float = (USER_DOT_FRAME_DP / 2f) / USER_TOTAL_HEIGHT_DP
}

@Composable
fun ServerPinOverlay(
    server: ServerNode,
    probeState: ProbeState,
    isSelected: Boolean,
    screenX: Float,
    screenY: Float,
    horizonAlpha: Float,
    reduceMotion: Boolean,
    density: Density,
    onTap: () -> Unit
) {
    val statusColor = probeState.statusColor
    var measuredWidth by remember { mutableIntStateOf(0) }
    val dotCenterPx = with(density) { (PinAnchorMetrics.SERVER_DOT_FRAME_DP / 2f).dp.toPx() }

    val selectedScale by animateFloatAsState(
        targetValue = if (isSelected) 1.08f else 1.0f,
        animationSpec = spring(dampingRatio = 0.75f, stiffness = Spring.StiffnessMedium),
        label = "pinScale"
    )

    val pulseProgress = if (!reduceMotion) {
        val transition = rememberInfiniteTransition(label = "serverPulse_${server.id}")
        val duration = if (probeState.isProbing) 1050 else 2200
        transition.animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = duration, easing = LinearEasing),
                repeatMode = RepeatMode.Restart
            ),
            label = "pulse"
        ).value
    } else {
        0f
    }

    val labelShape = RoundedCornerShape(8.dp)
    val a11yText = "${server.name}, ${probeState.badgeText}"

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(PinAnchorMetrics.LABEL_SPACING_DP.dp),
        modifier = Modifier
            .onSizeChanged { measuredWidth = it.width }
            .graphicsLayer {
                translationX = screenX - measuredWidth / 2f
                translationY = screenY - dotCenterPx
                scaleX = selectedScale
                scaleY = selectedScale
                transformOrigin = TransformOrigin(0.5f, PinAnchorMetrics.SERVER_DOT_ANCHOR_Y)
                alpha = horizonAlpha
            }
            .height(PinAnchorMetrics.SERVER_TOTAL_HEIGHT_DP.dp)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                role = Role.Button,
                onClick = onTap
            )
            .semantics { contentDescription = a11yText }
    ) {
        // Exact 32dp dot frame whose center aligns with exact geographic (lat, lon)
        Box(
            modifier = Modifier.size(PinAnchorMetrics.SERVER_DOT_FRAME_DP.dp),
            contentAlignment = Alignment.Center
        ) {
            if (!reduceMotion) {
                val ringScale = 1.6f + 0.6f * pulseProgress
                val ringAlpha = 0.65f * (1f - pulseProgress)
                Box(
                    modifier = Modifier
                        .size(14.dp)
                        .graphicsLayer {
                            scaleX = ringScale
                            scaleY = ringScale
                            alpha = ringAlpha
                        }
                        .clip(CircleShape)
                        .background(statusColor.copy(alpha = 0.45f))
                )
            }

            Box(
                modifier = Modifier
                    .size(22.dp)
                    .border(1.dp, statusColor.copy(alpha = 0.65f), CircleShape)
            )

            if (isSelected) {
                Box(
                    modifier = Modifier
                        .size(18.dp)
                        .border(1.6.dp, Color.White.copy(alpha = 0.92f), CircleShape)
                )
            }

            Box(
                modifier = Modifier
                    .size(12.dp)
                    .shadow(6.dp, CircleShape, ambientColor = statusColor, spotColor = statusColor)
                    .clip(CircleShape)
                    .background(statusColor)
                    .border(1.4.dp, Color.White.copy(alpha = 0.92f), CircleShape)
            )
        }

        // Compact label pill
        Row(
            modifier = Modifier
                .widthIn(max = 172.dp)
                .height(PinAnchorMetrics.LABEL_HEIGHT_DP.dp)
                .clip(labelShape)
                .background(OrbitStyle.ink.copy(alpha = 0.90f))
                .border(
                    width = if (isSelected) 1.2.dp else 0.7.dp,
                    color = if (isSelected) statusColor.copy(alpha = 0.95f) else Color.White.copy(alpha = 0.22f),
                    shape = labelShape
                )
                .padding(horizontal = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp)
        ) {
            Text(
                text = server.name,
                color = Color.White,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false)
            )
            val ms = probeState.latencyMs
            if (ms != null) {
                Text(
                    text = "${ms}ms",
                    color = statusColor,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Medium,
                    fontFamily = FontFamily.Monospace,
                    maxLines = 1
                )
            } else if (probeState.isProbing) {
                Icon(
                    imageVector = Icons.Rounded.MonitorHeart,
                    contentDescription = null,
                    tint = statusColor,
                    modifier = Modifier.size(11.dp)
                )
            }
        }
    }
}

@Composable
fun UserLocationPinOverlay(
    snapshot: UserLocationSnapshot,
    screenX: Float,
    screenY: Float,
    horizonAlpha: Float,
    reduceMotion: Boolean,
    density: Density,
    onTap: () -> Unit
) {
    val beaconBlue = OrbitStyle.beaconBlue
    var measuredWidth by remember { mutableIntStateOf(0) }
    val dotCenterPx = with(density) { (PinAnchorMetrics.USER_DOT_FRAME_DP / 2f).dp.toPx() }

    val pulseProgress = if (!reduceMotion) {
        val transition = rememberInfiniteTransition(label = "userLocPulse")
        transition.animateFloat(
            initialValue = 0f,
            targetValue = 1f,
            animationSpec = infiniteRepeatable(
                animation = tween(durationMillis = 2100, easing = LinearEasing),
                repeatMode = RepeatMode.Restart
            ),
            label = "userPulse"
        ).value
    } else {
        0f
    }

    val labelShape = RoundedCornerShape(8.dp)
    val a11yText = L10n.tr("location.a11y.pin", snapshot.localizedRegionName)

    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(PinAnchorMetrics.LABEL_SPACING_DP.dp),
        modifier = Modifier
            .onSizeChanged { measuredWidth = it.width }
            .graphicsLayer {
                translationX = screenX - measuredWidth / 2f
                translationY = screenY - dotCenterPx
                transformOrigin = TransformOrigin(0.5f, PinAnchorMetrics.USER_DOT_ANCHOR_Y)
                alpha = horizonAlpha
            }
            .height(PinAnchorMetrics.USER_TOTAL_HEIGHT_DP.dp)
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                role = Role.Button,
                onClick = onTap
            )
            .semantics { contentDescription = a11yText }
    ) {
        Box(
            modifier = Modifier.size(PinAnchorMetrics.USER_DOT_FRAME_DP.dp),
            contentAlignment = Alignment.Center
        ) {
            if (!reduceMotion) {
                val scale = 1.1f + 1.25f * pulseProgress
                val alpha = 0.72f * (1f - pulseProgress)
                Box(
                    modifier = Modifier
                        .size(16.dp)
                        .graphicsLayer {
                            scaleX = scale
                            scaleY = scale
                            this.alpha = alpha
                        }
                        .clip(CircleShape)
                        .background(beaconBlue.copy(alpha = 0.42f))
                )
            }

            Box(
                modifier = Modifier
                    .size(24.dp)
                    .clip(CircleShape)
                    .background(beaconBlue.copy(alpha = 0.18f))
            )

            Box(
                modifier = Modifier
                    .size(14.dp)
                    .shadow(7.dp, CircleShape, ambientColor = beaconBlue, spotColor = beaconBlue)
                    .clip(CircleShape)
                    .background(beaconBlue)
                    .border(2.2.dp, Color.White, CircleShape)
            )
        }

        Row(
            modifier = Modifier
                .widthIn(max = 160.dp)
                .height(PinAnchorMetrics.LABEL_HEIGHT_DP.dp)
                .clip(labelShape)
                .background(OrbitStyle.ink.copy(alpha = 0.92f))
                .border(1.1.dp, beaconBlue.copy(alpha = 0.85f), labelShape)
                .padding(horizontal = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Icon(
                imageVector = if (snapshot.source == UserLocationSource.DEVICE_GPS) Icons.Rounded.MyLocation else Icons.Rounded.Public,
                contentDescription = null,
                tint = beaconBlue,
                modifier = Modifier.size(11.dp)
            )
            Text(
                text = snapshot.shortPinLabel,
                color = Color.White,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

package com.orbitnode.app.ui.components

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CreditCard
import androidx.compose.material.icons.rounded.Settings
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.orbitnode.app.services.HapticService
import com.orbitnode.app.services.L10n
import com.orbitnode.app.ui.theme.OrbitMark
import com.orbitnode.app.ui.theme.OrbitStyle
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

@Composable
fun TopStatusBar(
    onlineCount: Int,
    totalCount: Int,
    expiringSoonCount: Int,
    isProbingAll: Boolean,
    isLoading: Boolean,
    isLaunching: Boolean,
    reduceMotion: Boolean,
    onMarkBoundsChanged: (Rect) -> Unit,
    onProbeAll: () -> Unit,
    onOpenBilling: () -> Unit,
    onOpenSettings: () -> Unit,
    modifier: Modifier = Modifier
) {
    val view = LocalView.current
    Row(
        modifier = modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(11.dp)
    ) {
        StatusMark(
            isLoading = isLoading,
            isLaunching = isLaunching,
            reduceMotion = reduceMotion,
            onBoundsChanged = onMarkBoundsChanged,
            onTap = {
                HapticService.impact(view)
                onProbeAll()
            }
        )

        Column(
            modifier = Modifier.weight(1f),
            verticalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            Text(
                text = "OrbitNode",
                color = Color.White,
                fontSize = 21.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.5).sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )

            when {
                isProbingAll -> {
                    Text(
                        text = L10n.tr("hud.probing_all"),
                        color = OrbitStyle.accent,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
                expiringSoonCount > 0 -> {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                    ) {
                        OnlineSummaryDot(onlineCount = onlineCount, totalCount = totalCount)
                        Text(text = "·", color = OrbitStyle.muted, fontSize = 12.sp)
                        Text(
                            text = L10n.tr("hud.expiring_soon", expiringSoonCount),
                            color = OrbitStyle.warning,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
                else -> {
                    OnlineSummaryDot(onlineCount = onlineCount, totalCount = totalCount)
                }
            }
        }

        // Top-right horizontal pill: Billing + Settings
        Row(
            modifier = Modifier
                .clip(CircleShape)
                .background(OrbitStyle.panel.copy(alpha = 0.78f))
                .border(1.dp, OrbitStyle.line, CircleShape)
                .padding(horizontal = 3.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            val billingLabel = L10n.tr("hud.a11y.billing")
            Box(
                modifier = Modifier
                    .size(width = 46.dp, height = 44.dp)
                    .clip(CircleShape)
                    .clickable(role = Role.Button) {
                        HapticService.light(view)
                        onOpenBilling()
                    }
                    .semantics { contentDescription = billingLabel },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Rounded.CreditCard,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(20.dp)
                )
            }

            Box(
                modifier = Modifier
                    .width(1.dp)
                    .height(18.dp)
                    .background(OrbitStyle.line)
            )

            val settingsLabel = L10n.tr("hud.a11y.settings")
            Box(
                modifier = Modifier
                    .size(width = 46.dp, height = 44.dp)
                    .clip(CircleShape)
                    .clickable(role = Role.Button) {
                        HapticService.light(view)
                        onOpenSettings()
                    }
                    .semantics { contentDescription = settingsLabel },
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    imageVector = Icons.Rounded.Settings,
                    contentDescription = null,
                    tint = Color.White,
                    modifier = Modifier.size(20.dp)
                )
            }
        }
    }
}

@Composable
private fun OnlineSummaryDot(onlineCount: Int, totalCount: Int) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp)
    ) {
        Box(
            modifier = Modifier
                .size(6.dp)
                .clip(CircleShape)
                .background(if (onlineCount == 0) OrbitStyle.muted else OrbitStyle.accent)
        )
        Text(
            text = L10n.tr("hud.online_summary", onlineCount, totalCount),
            color = Color.White.copy(alpha = 0.86f),
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            maxLines = 1
        )
    }
}

@Composable
private fun StatusMark(
    isLoading: Boolean,
    isLaunching: Boolean,
    reduceMotion: Boolean,
    onBoundsChanged: (Rect) -> Unit,
    onTap: () -> Unit
) {
    val shouldSpin = isLoading && !isLaunching && !reduceMotion
    val rotationAnim = remember { Animatable(0f) }
    var currentTurns by remember { mutableFloatStateOf(0f) }

    // Spin smoothly while active, then settle clockwise to the next full revolution
    LaunchedEffect(shouldSpin) {
        if (shouldSpin) {
            var lastNs = 0L
            while (true) {
                val nowNs = withFrameNanos { it }
                if (lastNs != 0L) {
                    val dt = (nowNs - lastNs) / 1_000_000_000f
                    currentTurns += dt
                    rotationAnim.snapTo(currentTurns * 360f)
                }
                lastNs = nowNs
            }
        } else {
            val targetTurns = ceil(currentTurns.toDouble()).toFloat()
            val remaining = max(0f, targetTurns - currentTurns)
            if (remaining > 0.001f) {
                val durationMs = (min(0.36f, remaining * 1.5f) * 1000f).toInt().coerceAtLeast(80)
                rotationAnim.animateTo(
                    targetValue = targetTurns * 360f,
                    animationSpec = tween(durationMillis = durationMs, easing = FastOutSlowInEasing)
                )
                currentTurns = 0f
                rotationAnim.snapTo(0f)
            }
        }
    }

    val scope = rememberCoroutineScope()
    val interactionSource = remember { MutableInteractionSource() }
    val isPressed by interactionSource.collectIsPressedAsState()

    val rippleProgress = remember { Animatable(0f) }
    var pulseTrigger by remember { mutableIntStateOf(0) }
    val bounceScale = remember { Animatable(1f) }

    val pressScale by animateFloatAsState(
        targetValue = if (!reduceMotion && isPressed) 0.85f else 1f,
        animationSpec = spring(dampingRatio = 0.65f, stiffness = Spring.StiffnessMedium),
        label = "logoPress"
    )

    val a11yLabel = L10n.tr("hud.a11y.probe_all")
    Box(
        modifier = Modifier
            .size(39.dp)
            .onGloballyPositioned { coords ->
                onBoundsChanged(coords.boundsInRoot())
            }
            .alpha(if (isLaunching) 0f else 1f)
            .clickable(
                enabled = !isLaunching,
                interactionSource = interactionSource,
                indication = null,
                role = Role.Button
            ) {
                if (!reduceMotion) {
                    pulseTrigger += 1
                    scope.launch {
                        rippleProgress.snapTo(0f)
                        rippleProgress.animateTo(1f, tween(durationMillis = 480, easing = FastOutSlowInEasing))
                    }
                    scope.launch {
                        bounceScale.animateTo(1.12f, spring(dampingRatio = 0.52f, stiffness = Spring.StiffnessMedium))
                        delay(80)
                        bounceScale.animateTo(1.0f, spring(dampingRatio = 0.68f, stiffness = Spring.StiffnessMedium))
                    }
                }
                onTap()
            }
            .semantics { contentDescription = a11yLabel },
        contentAlignment = Alignment.Center
    ) {
        if (!reduceMotion && pulseTrigger > 0 && rippleProgress.value < 0.99f) {
            val p = rippleProgress.value
            Canvas(modifier = Modifier.size(39.dp)) {
                val radius = (size.minDimension / 2f) * (0.94f + (1.72f - 0.94f) * p)
                val stroke = 2.0f.dp.toPx() * (1f - 0.6f * p)
                drawCircle(
                    color = OrbitStyle.accent.copy(alpha = 0.78f * (1f - p)),
                    radius = radius,
                    style = Stroke(width = stroke)
                )
            }
        }

        OrbitMark(
            size = 39.dp,
            rotationDegrees = rotationAnim.value,
            isLoading = isLoading,
            reduceMotion = reduceMotion,
            modifier = Modifier.graphicsLayer {
                val s = pressScale * bounceScale.value
                scaleX = s
                scaleY = s
            }
        )
    }
}

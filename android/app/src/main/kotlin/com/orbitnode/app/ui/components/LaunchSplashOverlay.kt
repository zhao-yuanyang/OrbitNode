package com.orbitnode.app.ui.components

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.dp
import com.orbitnode.app.ui.theme.OrbitStyle
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin

/**
 * Pure frame math for the OrbitNode cold-launch reveal animation (ported directly from iOS v1.1.1).
 * On cold launch, a mint dot traces the orbit ring, then the complete mark shrinks and arcs
 * cleanly into its exact HUD slot in the top bar while the 3D satellite globe emerges.
 */
data class LaunchFrame(
    val progress: Double,
    val reduceMotion: Boolean
) {
    val orbit: Double
    val sky: Double
    val flight: Double
    val opacity: Double

    init {
        fun ease(start: Double, end: Double): Double {
            val t = min(1.0, max(0.0, (progress - start) / (end - start)))
            return t * t * (3.0 - 2.0 * t)
        }

        orbit = if (reduceMotion) 0.0 else ease(0.03, 0.46)
        sky = if (reduceMotion) 0.0 else ease(0.0, 0.25) * (1.0 - ease(0.53, 0.74))
        flight = if (reduceMotion) 0.0 else ease(0.52, 1.0)
        opacity = 1.0 - (if (reduceMotion) ease(0.18, 1.0) else ease(0.59, 0.97))
    }

    fun markRect(
        canvasWidth: Float,
        canvasHeight: Float,
        initialSide: Float,
        destination: Rect
    ): Rect {
        val f = flight.toFloat()
        val side = initialSide + (destination.width - initialSide) * f
        val x = canvasWidth / 2f
        val y = canvasHeight / 2f
        val bend = (x - destination.center.x) * 0.8f * f * (1f - f)
        val cx = x + (destination.center.x - x) * f - bend
        val cy = y + (destination.center.y - y) * f
        return Rect(cx - side / 2f, cy - side / 2f, cx + side / 2f, cy + side / 2f)
    }

    companion object {
        const val DURATION_SEC = 0.92
        const val REDUCED_DURATION_SEC = 0.32
    }
}

@Composable
fun LaunchSplashOverlay(
    destinationRect: Rect?,
    reduceMotion: Boolean,
    onFinished: () -> Unit
) {
    var progress by remember { mutableDoubleStateOf(0.0) }
    val density = LocalDensity.current
    val initialSidePx = with(density) { 104.dp.toPx() }
    val defaultDestSide = with(density) { 39.dp.toPx() }
    val defaultDestLeft = with(density) { 20.dp.toPx() }
    val defaultDestTop = with(density) { 54.dp.toPx() }

    LaunchedEffect(destinationRect != null, reduceMotion) {
        if (destinationRect == null) return@LaunchedEffect
        val durationSec = if (reduceMotion) LaunchFrame.REDUCED_DURATION_SEC else LaunchFrame.DURATION_SEC
        val durationNs = (durationSec * 1_000_000_000.0).toLong()
        var startNs = 0L
        while (true) {
            val nowNs = withFrameNanos { it }
            if (startNs == 0L) startNs = nowNs
            val t = ((nowNs - startNs).toDouble() / durationNs.toDouble()).coerceIn(0.0, 1.0)
            progress = t
            if (t >= 1.0) break
        }
        onFinished()
    }

    val frame = LaunchFrame(progress = progress, reduceMotion = reduceMotion)
    val target = destinationRect ?: Rect(
        defaultDestLeft,
        defaultDestTop,
        defaultDestLeft + defaultDestSide,
        defaultDestTop + defaultDestSide
    )

    Canvas(modifier = Modifier.fillMaxSize()) {
        val w = size.width
        val h = size.height
        val cx = w / 2f
        val cy = h / 2f

        // Background ink fade
        drawRect(color = OrbitStyle.ink.copy(alpha = frame.opacity.toFloat()))

        if (reduceMotion) {
            val side = initialSidePx
            translate(left = cx - side / 2f, top = cy - side / 2f) {
                drawStaticMark(side, frame.opacity.toFloat())
            }
            return@Canvas
        }

        // Deep-space radial glow, fixed stars, and twin tilted orbits
        if (frame.sky > 0.001) {
            val skyAlpha = frame.sky.toFloat()
            val extent = w * 0.62f
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(
                        OrbitStyle.accent.copy(alpha = 0.17f * skyAlpha),
                        Color(0xFF2B6EF2).copy(alpha = 0.09f * skyAlpha),
                        Color.Transparent
                    ),
                    center = Offset(cx, cy),
                    radius = extent
                ),
                radius = extent,
                center = Offset(cx, cy)
            )

            for (i in 1..84) {
                val sx = (((i * 47) % 89) / 89f - 0.5f) * w
                val sy = (((i * i * 31) % 181) / 181f - 0.5f) * h
                if (hypot(sx.toDouble(), sy.toDouble()) <= 70.0) continue
                val r = if (i % 5 == 0) 2.2f else 1.3f
                drawCircle(
                    color = Color.White.copy(alpha = 0.42f * skyAlpha),
                    radius = r,
                    center = Offset(cx + sx, cy + sy)
                )
            }

            rotate(degrees = -28f, pivot = Offset(cx, cy)) {
                for (index in 0..1) {
                    val a = extent * (if (index == 0) 0.74f else 1.18f)
                    val b = a * 0.45f
                    val angle = if (index == 0) 3.6 + progress * 1.7 else 1.5 - progress * 1.2
                    val pt = Offset(cx + (a * cos(angle)).toFloat(), cy + (b * sin(angle)).toFloat())
                    drawOval(
                        brush = Brush.radialGradient(
                            colors = listOf(
                                OrbitStyle.accent.copy(alpha = 0.52f * skyAlpha),
                                Color.White.copy(alpha = 0.08f * skyAlpha),
                                Color.Transparent
                            ),
                            center = pt,
                            radius = a * 1.9f
                        ),
                        topLeft = Offset(cx - a, cy - b),
                        size = Size(a * 2f, b * 2f),
                        style = Stroke(width = 1.6f)
                    )
                    drawCircle(
                        color = Color.White.copy(alpha = 0.85f * skyAlpha),
                        radius = 4.5f,
                        center = pt
                    )
                }
            }
        }

        val mark = frame.markRect(w, h, initialSidePx, target)
        val mCenter = mark.center
        val side = mark.width

        // Contrast halo while flying over map tiles
        if (frame.flight > 0.001) {
            val strength = (4.0 * frame.flight * (1.0 - frame.flight)).toFloat()
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(OrbitStyle.ink.copy(alpha = 0.65f * strength), Color.Transparent),
                    center = mCenter,
                    radius = side
                ),
                radius = side,
                center = mCenter
            )
        }

        // Tracing orbit mark
        val radius = side * 0.45f
        val angleDeg = -44.6 + 360.0 * frame.orbit
        val angleRad = Math.toRadians(angleDeg)
        val node = Offset(
            mCenter.x + (radius * cos(angleRad)).toFloat(),
            mCenter.y + (radius * sin(angleRad)).toFloat()
        )
        val strokeWidth = side * 0.079f
        val dotRadius = side * 0.0595f
        val startDeg = -32.0
        val endDeg = angleDeg - 12.6

        if (frame.orbit < 1.0) {
            drawArc(
                color = Color(0xFF384756),
                startAngle = startDeg.toFloat(),
                sweepAngle = (302.8 - startDeg).toFloat(),
                useCenter = false,
                topLeft = Offset(mCenter.x - radius, mCenter.y - radius),
                size = Size(radius * 2f, radius * 2f),
                style = Stroke(width = strokeWidth, cap = StrokeCap.Round)
            )
        }
        if (endDeg > startDeg) {
            val gradRadius = max(2f, ((48.0 * (1.0 - frame.orbit) + 12.0) * (1.0 - frame.flight)).toFloat() * 2.5f)
            drawArc(
                brush = Brush.radialGradient(
                    colors = listOf(OrbitStyle.accent, Color.White),
                    center = node,
                    radius = gradRadius
                ),
                startAngle = startDeg.toFloat(),
                sweepAngle = (endDeg - startDeg).toFloat(),
                useCenter = false,
                topLeft = Offset(mCenter.x - radius, mCenter.y - radius),
                size = Size(radius * 2f, radius * 2f),
                style = Stroke(width = strokeWidth, cap = StrokeCap.Round)
            )
        }

        // Letter N
        translate(left = mCenter.x - side / 2f, top = mCenter.y - side / 2f) {
            val letterPath = Path().apply {
                moveTo(side * 0.20f, side * 0.834f)
                quadraticTo(side * 0.28f, side * 0.83f, side * 0.28f, side * 0.72f)
                lineTo(side * 0.28f, side * 0.26f)
                lineTo(side * 0.72f, side * 0.74f)
                lineTo(side * 0.72f, side * 0.26f)
            }
            drawPath(
                path = letterPath,
                color = Color.White,
                style = Stroke(width = side * 0.089f, cap = StrokeCap.Round, join = StrokeJoin.Round)
            )
        }

        // Glowing mint dot
        if (frame.sky > 0.001) {
            drawCircle(
                brush = Brush.radialGradient(
                    colors = listOf(OrbitStyle.accent.copy(alpha = 0.48f * frame.sky.toFloat()), Color.Transparent),
                    center = node,
                    radius = 90f
                ),
                radius = 90f,
                center = node
            )
        }
        drawCircle(
            color = OrbitStyle.accent,
            radius = dotRadius,
            center = node
        )
    }
}

private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawStaticMark(side: Float, alpha: Float) {
    val radius = side * 0.45f
    val c = Offset(side / 2f, side / 2f)
    drawArc(
        color = Color.White.copy(alpha = alpha),
        startAngle = -32f,
        sweepAngle = 334.8f,
        useCenter = false,
        topLeft = Offset(c.x - radius, c.y - radius),
        size = Size(radius * 2f, radius * 2f),
        style = Stroke(width = side * 0.079f, cap = StrokeCap.Round)
    )
    val letterPath = Path().apply {
        moveTo(side * 0.20f, side * 0.834f)
        quadraticTo(side * 0.28f, side * 0.83f, side * 0.28f, side * 0.72f)
        lineTo(side * 0.28f, side * 0.26f)
        lineTo(side * 0.72f, side * 0.74f)
        lineTo(side * 0.72f, side * 0.26f)
    }
    drawPath(
        path = letterPath,
        color = Color.White.copy(alpha = alpha),
        style = Stroke(width = side * 0.089f, cap = StrokeCap.Round, join = StrokeJoin.Round)
    )
    drawCircle(
        color = OrbitStyle.accent.copy(alpha = alpha),
        radius = side * 0.0595f,
        center = Offset(c.x + side * 0.32f, c.y - side * 0.316f)
    )
}

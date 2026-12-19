package com.orbitnode.app.globe

import android.opengl.GLSurfaceView
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.calculateCentroidSize
import androidx.compose.foundation.gestures.calculatePan
import androidx.compose.foundation.gestures.calculateZoom
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.input.pointer.positionChanged
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.orbitnode.app.models.ProbeState
import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.UserLocationSnapshot
import com.orbitnode.app.ui.components.ServerPinOverlay
import com.orbitnode.app.ui.components.UserLocationPinOverlay
import kotlin.math.abs
import kotlin.math.atan
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min

/**
 * Interactive OpenGL ES 3.0 3D satellite globe with Compose exact dot-center projected overlays.
 * Supports smooth single-finger rotation with inertia, pinch zoom, double-tap zoom, and
 * cross-dateline shortest-path cinematic camera flights.
 */
@Composable
fun OrbitGlobeView(
    camera: GlobeCamera,
    activeFlight: GlobeFlight?,
    reduceMotion: Boolean,
    servers: List<ServerNode>,
    probeStateFor: (String) -> ProbeState,
    selectedServerId: String?,
    userLocation: UserLocationSnapshot?,
    onServerTap: (ServerNode) -> Unit,
    onUserLocationTap: () -> Unit,
    onCameraChanged: (GlobeCamera) -> Unit,
    onCameraSettled: (GlobeCamera) -> Unit,
    onFlightFinished: (GlobeFlight) -> Unit,
    modifier: Modifier = Modifier
) {
    val context = LocalContext.current
    val lifecycleOwner = LocalLifecycleOwner.current
    val density = LocalDensity.current

    var viewportW by remember { mutableIntStateOf(1) }
    var viewportH by remember { mutableIntStateOf(1) }
    var renderCamera by remember { mutableStateOf(camera) }

    // Coasting inertia velocities (deg/sec)
    var velLat by remember { mutableDoubleStateOf(0.0) }
    var velLon by remember { mutableDoubleStateOf(0.0) }
    var isDragging by remember { mutableStateOf(false) }

    val latestCameraChanged by rememberUpdatedState(onCameraChanged)
    val latestCameraSettled by rememberUpdatedState(onCameraSettled)
    val latestFlightFinished by rememberUpdatedState(onFlightFinished)

    var glViewRef by remember { mutableStateOf<GLSurfaceView?>(null) }
    val renderer = remember {
        GlobeRenderer(context, camera) {
            glViewRef?.requestRender()
        }
    }

    fun applyCamera(next: GlobeCamera, notify: Boolean = true) {
        val clamped = next.clamped()
        renderCamera = clamped
        renderer.updateCamera(clamped)
        glViewRef?.requestRender()
        if (notify) latestCameraChanged(clamped)
    }

    // Keep external camera sync (e.g. initial restore)
    LaunchedEffect(camera) {
        if (activeFlight == null && !isDragging && abs(velLat) < 0.01 && abs(velLon) < 0.01) {
            if (camera != renderCamera) {
                applyCamera(camera, notify = false)
            }
        }
    }

    // Lifecycle pause/resume for GLSurfaceView
    DisposableEffect(lifecycleOwner, glViewRef) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> glViewRef?.onResume()
                Lifecycle.Event.ON_PAUSE -> glViewRef?.onPause()
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
        }
    }

    // Smooth cinematic flight animator (cross-dateline shortest path + altitude arc + tilt)
    LaunchedEffect(activeFlight?.id) {
        val flight = activeFlight ?: return@LaunchedEffect
        velLat = 0.0
        velLon = 0.0
        if (reduceMotion || flight.durationSec <= 0.01) {
            applyCamera(flight.framedTarget)
            latestCameraSettled(flight.framedTarget)
            latestFlightFinished(flight)
            return@LaunchedEffect
        }
        val startCam = renderCamera
        val durationNs = (flight.durationSec * 1_000_000_000.0).toLong().coerceAtLeast(1L)
        var startNs = 0L
        while (true) {
            val nowNs = withFrameNanos { it }
            if (startNs == 0L) startNs = nowNs
            val elapsed = nowNs - startNs
            val t = (elapsed.toDouble() / durationNs.toDouble()).coerceIn(0.0, 1.0)
            val interpolated = GlobeFlight.interpolate(startCam, flight, t)
            applyCamera(interpolated)
            if (t >= 1.0) break
        }
        val finalCam = flight.framedTarget.clamped()
        applyCamera(finalCam)
        latestCameraSettled(finalCam)
        latestFlightFinished(flight)
    }

    // Smooth inertial coasting after user drag release
    LaunchedEffect(isDragging) {
        if (isDragging) return@LaunchedEffect
        if (abs(velLat) < 0.5 && abs(velLon) < 0.5) return@LaunchedEffect
        var lastNs = 0L
        while (!isDragging && activeFlight == null && (abs(velLat) > 0.3 || abs(velLon) > 0.3)) {
            val nowNs = withFrameNanos { it }
            if (lastNs == 0L) {
                lastNs = nowNs
                continue
            }
            val dt = ((nowNs - lastNs) / 1_000_000_000.0).coerceIn(0.001, 0.05)
            lastNs = nowNs
            val next = renderCamera.copy(
                latitude = (renderCamera.latitude + velLat * dt).coerceIn(-85.0, 85.0),
                longitude = GlobeCamera.normalizeLongitude(renderCamera.longitude + velLon * dt)
            )
            applyCamera(next)
            val decay = kotlin.math.exp(-5.8 * dt)
            velLat *= decay
            velLon *= decay
        }
        velLat = 0.0
        velLon = 0.0
        latestCameraSettled(renderCamera)
    }

    // Double-tap tracking
    var lastTapTimeMs by remember { mutableStateOf(0L) }
    var lastTapX by remember { mutableStateOf(0f) }
    var lastTapY by remember { mutableStateOf(0f) }

    Box(
        modifier = modifier
            .fillMaxSize()
            .onSizeChanged { size ->
                viewportW = max(1, size.width)
                viewportH = max(1, size.height)
                glViewRef?.requestRender()
            }
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    val downTime = System.currentTimeMillis()
                    val downPos = down.position
                    var movedTotal = 0f
                    var multiTouch = false
                    var lastMoveNs = System.nanoTime()
                    velLat = 0.0
                    velLon = 0.0

                    do {
                        val event = awaitPointerEvent()
                        val pressed = event.changes.filter { it.pressed }
                        if (pressed.isEmpty()) break

                        if (pressed.size >= 2) {
                            multiTouch = true
                            isDragging = true
                            val zoom = event.calculateZoom()
                            val pan = event.calculatePan()
                            val centroidSize = event.calculateCentroidSize(useCurrent = false)
                            if (zoom != 1f && centroidSize > 1f) {
                                val nextDist = (renderCamera.distance / zoom.toDouble())
                                    .coerceIn(GlobeCamera.MIN_DISTANCE, GlobeCamera.MAX_DISTANCE)
                                // Flatten pitch smoothly when zooming out to global scale
                                val maxPitchAtDist = if (nextDist > 12_000_000.0) {
                                    0.0
                                } else {
                                    GlobeCamera.MAX_PITCH_DEGREES * (1.0 - (nextDist / 12_000_000.0)).coerceIn(0.0, 1.0)
                                }
                                val nextPitch = min(renderCamera.pitch, maxPitchAtDist)
                                applyCamera(renderCamera.copy(distance = nextDist, pitch = nextPitch))
                            }
                            if (pan.x != 0f || pan.y != 0f) {
                                val degPerPx = degreesPerPixel(renderCamera.distance, viewportW)
                                val cosLat = max(0.22, cos(Math.toRadians(renderCamera.latitude)))
                                val next = renderCamera.copy(
                                    latitude = (renderCamera.latitude + pan.y * degPerPx).coerceIn(-85.0, 85.0),
                                    longitude = GlobeCamera.normalizeLongitude(renderCamera.longitude - (pan.x * degPerPx) / cosLat)
                                )
                                applyCamera(next)
                            }
                            event.changes.forEach { if (it.positionChanged()) it.consume() }
                        } else {
                            val pan = event.calculatePan()
                            val delta = kotlin.math.hypot(pan.x.toDouble(), pan.y.toDouble()).toFloat()
                            movedTotal += delta
                            if (delta > 0.3f) {
                                isDragging = true
                                val nowNs = System.nanoTime()
                                val dt = max(0.004, (nowNs - lastMoveNs) / 1_000_000_000.0)
                                lastMoveNs = nowNs

                                val degPerPx = degreesPerPixel(renderCamera.distance, viewportW)
                                val cosLat = max(0.22, cos(Math.toRadians(renderCamera.latitude)))
                                val dLat = pan.y * degPerPx
                                val dLon = -(pan.x * degPerPx) / cosLat

                                velLat = velLat * 0.45 + (dLat / dt).coerceIn(-220.0, 220.0) * 0.55
                                velLon = velLon * 0.45 + (dLon / dt).coerceIn(-320.0, 320.0) * 0.55

                                applyCamera(
                                    renderCamera.copy(
                                        latitude = (renderCamera.latitude + dLat).coerceIn(-85.0, 85.0),
                                        longitude = GlobeCamera.normalizeLongitude(renderCamera.longitude + dLon)
                                    )
                                )
                                event.changes.forEach { if (it.positionChanged()) it.consume() }
                            }
                        }
                    } while (event.changes.any { it.pressed })

                    if (isDragging) {
                        isDragging = false
                        if (multiTouch || (abs(velLat) < 0.8 && abs(velLon) < 0.8)) {
                            velLat = 0.0
                            velLon = 0.0
                            latestCameraSettled(renderCamera)
                        }
                    } else if (!multiTouch && movedTotal < 16f) {
                        val now = System.currentTimeMillis()
                        val distSq = (downPos.x - lastTapX) * (downPos.x - lastTapX) +
                            (downPos.y - lastTapY) * (downPos.y - lastTapY)
                        if (now - lastTapTimeMs < 300L && distSq < 80f * 80f) {
                            // Double-tap smooth zoom in
                            val zoomed = renderCamera.copy(
                                distance = (renderCamera.distance * 0.48)
                                    .coerceIn(GlobeCamera.MIN_DISTANCE, GlobeCamera.MAX_DISTANCE)
                            )
                            applyCamera(zoomed)
                            latestCameraSettled(zoomed)
                            lastTapTimeMs = 0L
                        } else if (now - downTime < 280L) {
                            lastTapTimeMs = now
                            lastTapX = downPos.x
                            lastTapY = downPos.y
                        }
                    }
                }
            }
    ) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { ctx ->
                GLSurfaceView(ctx).apply {
                    setEGLContextClientVersion(3)
                    setEGLConfigChooser(8, 8, 8, 8, 16, 0)
                    setRenderer(renderer)
                    renderMode = GLSurfaceView.RENDERMODE_WHEN_DIRTY
                    preserveEGLContextOnPause = true
                    glViewRef = this
                }
            }
        )

        // Exact 3D-to-2D projected native Compose pins (locked to exact coordinates!)
        val matrices = GlobeMath.buildCameraMatrices(renderCamera, viewportW, viewportH)

        // Draw far-to-near so closer pins sit cleanly on top (and selected pin always on top)
        val projectedServers = servers.mapNotNull { server ->
            val p = GlobeMath.projectToScreen(server.latitude, server.longitude, matrices, viewportW, viewportH)
            if (p.visible) server to p else null
        }.sortedWith(
            compareBy<Pair<ServerNode, ProjectedPoint>> { it.first.id == selectedServerId }
                .thenByDescending { it.second.depth }
        )

        for ((server, proj) in projectedServers) {
            ServerPinOverlay(
                server = server,
                probeState = probeStateFor(server.id),
                isSelected = server.id == selectedServerId,
                screenX = proj.xPx,
                screenY = proj.yPx,
                horizonAlpha = proj.horizonAlpha,
                reduceMotion = reduceMotion,
                density = density,
                onTap = { onServerTap(server) }
            )
        }

        if (userLocation != null && userLocation.isValid) {
            val proj = GlobeMath.projectToScreen(
                userLocation.latitude,
                userLocation.longitude,
                matrices,
                viewportW,
                viewportH
            )
            if (proj.visible) {
                UserLocationPinOverlay(
                    snapshot = userLocation,
                    screenX = proj.xPx,
                    screenY = proj.yPx,
                    horizonAlpha = proj.horizonAlpha,
                    reduceMotion = reduceMotion,
                    density = density,
                    onTap = onUserLocationTap
                )
            }
        }
    }
}

private fun degreesPerPixel(distanceMeters: Double, viewportWidthPx: Int): Double {
    val width = max(320, viewportWidthPx).toDouble()
    val rAlt = distanceMeters / GlobeCamera.EARTH_RADIUS_METERS
    val visibleArcDeg = Math.toDegrees(atan(rAlt * 0.42)) * 2.2
    return (visibleArcDeg / width).coerceIn(0.002, 0.34)
}

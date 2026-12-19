package com.orbitnode.app.globe

import com.orbitnode.app.models.ServerNode
import com.orbitnode.app.services.UserLocationSnapshot
import kotlinx.serialization.Serializable
import java.util.UUID
import kotlin.math.abs
import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sqrt

@Serializable
data class GlobeCamera(
    val latitude: Double = 12.0,
    val longitude: Double = 115.0,
    val distance: Double = FULL_GLOBE_DISTANCE,
    val heading: Double = 0.0,
    val pitch: Double = 0.0
) {
    val isValid: Boolean
        get() = latitude.isFinite() && longitude.isFinite() &&
            distance.isFinite() && heading.isFinite() && pitch.isFinite() &&
            latitude in -90.0..90.0 && longitude in -180.0..180.0 &&
            distance >= 500.0

    fun clamped(): GlobeCamera = copy(
        latitude = latitude.coerceIn(-85.0, 85.0),
        longitude = normalizeLongitude(longitude),
        distance = distance.coerceIn(MIN_DISTANCE, MAX_DISTANCE),
        heading = normalizeAngle360(heading),
        pitch = pitch.coerceIn(0.0, MAX_PITCH_DEGREES)
    )

    companion object {
        const val EARTH_RADIUS_METERS = 6_371_000.0
        const val FULL_GLOBE_DISTANCE = 32_000_000.0
        const val MIN_OVERVIEW_DISTANCE = 8_000_000.0
        const val MIN_DISTANCE = 180_000.0
        const val MAX_DISTANCE = 44_000_000.0
        const val MAX_PITCH_DEGREES = 52.0

        val DEFAULT = GlobeCamera(
            latitude = 12.0,
            longitude = 115.0,
            distance = FULL_GLOBE_DISTANCE,
            heading = 0.0,
            pitch = 0.0
        )

        fun normalizeLongitude(lon: Double): Double {
            var v = lon % 360.0
            if (v > 180.0) v -= 360.0
            if (v < -180.0) v += 360.0
            return v
        }

        fun normalizeAngle360(angle: Double): Double {
            var v = angle % 360.0
            if (v < 0.0) v += 360.0
            return v
        }

        fun nearestAngle(target: Double, from: Double): Double {
            var diff = (target - from) % 360.0
            if (diff > 180.0) diff -= 360.0
            if (diff < -180.0) diff += 360.0
            return from + diff
        }

        /**
         * Computes the optimal 3D globe camera framing the maximum number of servers comfortably
         * inside the portrait viewport (spherical centroid & visibility search, ported from iOS v1.0.1).
         */
        fun makeOverviewCamera(
            nodes: List<ServerNode>,
            viewportAspectRatio: Double = 393.0 / 852.0
        ): GlobeCamera {
            if (nodes.isEmpty()) return DEFAULT
            if (nodes.size == 1) {
                val only = nodes.first()
                return GlobeCamera(
                    latitude = only.latitude,
                    longitude = only.longitude,
                    distance = 10_000_000.0,
                    heading = 0.0,
                    pitch = 0.0
                )
            }

            data class Vec3(val x: Double, val y: Double, val z: Double) {
                val norm: Double get() = sqrt(x * x + y * y + z * z)
                fun normalized(): Vec3? {
                    val n = norm
                    return if (n > 1e-7) Vec3(x / n, y / n, z / n) else null
                }
                fun dot(o: Vec3): Double = x * o.x + y * o.y + z * o.z
                fun sub(o: Vec3): Vec3 = Vec3(x - o.x, y - o.y, z - o.z)
                fun cross(o: Vec3): Vec3 = Vec3(
                    y * o.z - z * o.y,
                    z * o.x - x * o.z,
                    x * o.y - y * o.x
                )
                fun neg(): Vec3 = Vec3(-x, -y, -z)
            }

            data class WeightedGroup(val vec: Vec3, var weight: Int)

            val mergeCosThreshold = cos(Math.toRadians(0.1))
            val groups = mutableListOf<WeightedGroup>()
            for (node in nodes) {
                val latRad = Math.toRadians(node.latitude)
                val lonRad = Math.toRadians(node.longitude)
                val cosLat = cos(latRad)
                val v = Vec3(cosLat * cos(lonRad), cosLat * sin(lonRad), sin(latRad))
                val existing = groups.firstOrNull { it.vec.dot(v) >= mergeCosThreshold }
                if (existing != null) existing.weight += 1
                else groups.add(WeightedGroup(v, 1))
            }

            if (groups.size == 1) {
                val only = groups.first().vec
                val lat = Math.toDegrees(asin(only.z.coerceIn(-1.0, 1.0)))
                val lon = Math.toDegrees(atan2(only.y, only.x))
                return GlobeCamera(lat, lon, 10_000_000.0, 0.0, 0.0)
            }

            val candidates = mutableListOf<Vec3>()
            groups.forEach { candidates.add(it.vec) }

            val pairLimit = min(groups.size, 40)
            for (i in 0 until pairLimit) {
                for (j in (i + 1) until pairLimit) {
                    Vec3(
                        groups[i].vec.x + groups[j].vec.x,
                        groups[i].vec.y + groups[j].vec.y,
                        groups[i].vec.z + groups[j].vec.z
                    ).normalized()?.let { candidates.add(it) }
                }
            }

            val tripleLimit = min(groups.size, 25)
            for (i in 0 until tripleLimit) {
                for (j in (i + 1) until tripleLimit) {
                    for (k in (j + 1) until tripleLimit) {
                        val e1 = groups[j].vec.sub(groups[i].vec)
                        val e2 = groups[k].vec.sub(groups[i].vec)
                        e1.cross(e2).normalized()?.let { normal ->
                            candidates.add(if (normal.dot(groups[i].vec) >= 0) normal else normal.neg())
                        }
                    }
                }
            }

            var lonDeg = -180.0
            while (lonDeg < 180.0) {
                val lonRad = Math.toRadians(lonDeg)
                val cosLon = cos(lonRad)
                val sinLon = sin(lonRad)
                for (latDeg in doubleArrayOf(-25.0, -15.0, -5.0, 0.0, 5.0, 15.0, 25.0, 35.0, 45.0)) {
                    val latRad = Math.toRadians(latDeg)
                    val cosLat = cos(latRad)
                    candidates.add(Vec3(cosLat * cosLon, cosLat * sinLon, sin(latRad)))
                }
                lonDeg += 6.0
            }

            val safeAspect = viewportAspectRatio.coerceIn(0.35, 1.0)
            val fovHalfTanV = kotlin.math.tan(Math.toRadians(GlobeMath.FOV_Y_DEGREES / 2.0))
            val fovHalfTanH = fovHalfTanV * safeAspect
            val screenHalfTanH = fovHalfTanH * 0.86
            val screenHalfTanV = fovHalfTanV * 0.68
            val usableHalfTanH = fovHalfTanH * 0.72
            val usableHalfTanV = fovHalfTanV * 0.56
            val visibleCosThreshold = cos(Math.toRadians(72.0))

            var bestLat = 12.0
            var bestLon = 115.0
            var bestDistance = FULL_GLOBE_DISTANCE
            var bestInScreenCount = 0
            var bestPenalty = Double.POSITIVE_INFINITY

            for (candidate in candidates) {
                val centerLatRad = asin(candidate.z.coerceIn(-1.0, 1.0))
                val centerLat = Math.toDegrees(centerLatRad)
                if (abs(centerLat) > 62.0) continue

                val centerLonRad = atan2(candidate.y, candidate.x)
                val centerLon = Math.toDegrees(centerLonRad)
                val maxAchievableDist = FULL_GLOBE_DISTANCE

                val eastAxis = Vec3(-sin(centerLonRad), cos(centerLonRad), 0.0)
                val northAxis = Vec3(
                    -sin(centerLatRad) * cos(centerLonRad),
                    -sin(centerLatRad) * sin(centerLonRad),
                    cos(centerLatRad)
                )

                var inScreenCount = 0
                var maxNormErr = 0.0
                var maxAngle = 0.0
                var requiredDist = MIN_OVERVIEW_DISTANCE

                for (group in groups) {
                    val d = group.vec.dot(candidate).coerceIn(-1.0, 1.0)
                    if (d < visibleCosThreshold) continue

                    val xMeters = abs(group.vec.dot(eastAxis)) * EARTH_RADIUS_METERS
                    val yMeters = abs(group.vec.dot(northAxis)) * EARTH_RADIUS_METERS
                    val sagitta = (1.0 - d) * EARTH_RADIUS_METERS

                    val normX = xMeters / ((maxAchievableDist + sagitta) * screenHalfTanH)
                    val normY = yMeters / ((maxAchievableDist + sagitta) * screenHalfTanV)
                    if (normX <= 1.0 && normY <= 1.0) {
                        inScreenCount += group.weight
                        maxNormErr = maxOf(maxNormErr, normX, normY)
                        maxAngle = max(maxAngle, acos(d))

                        val distH = xMeters / usableHalfTanH - sagitta
                        val distV = yMeters / usableHalfTanV - sagitta
                        requiredDist = maxOf(requiredDist, distH, distV)
                    }
                }

                if (inScreenCount <= 0) continue

                val chosenDistance = if (inScreenCount < nodes.size) {
                    maxAchievableDist
                } else {
                    requiredDist.coerceIn(MIN_OVERVIEW_DISTANCE, maxAchievableDist)
                }

                val penalty = maxNormErr + 0.65 * (maxAngle / Math.PI)
                if (inScreenCount > bestInScreenCount ||
                    (inScreenCount == bestInScreenCount && penalty < bestPenalty)
                ) {
                    bestLat = centerLat
                    bestLon = centerLon
                    bestDistance = chosenDistance
                    bestInScreenCount = inScreenCount
                    bestPenalty = penalty
                }
            }

            return GlobeCamera(bestLat, bestLon, bestDistance, 0.0, 0.0)
        }
    }
}

sealed class GlobeDetail {
    data class Server(val serverId: String) : GlobeDetail()
    data object UserLocation : GlobeDetail()
}

data class GlobeFlight(
    val id: String = UUID.randomUUID().toString(),
    val target: GlobeCamera,
    val durationSec: Double,
    val detail: GlobeDetail? = null
) {
    /**
     * When presenting a half-screen detail sheet, frame the target slightly south so the focused
     * node sits centered cleanly in the visible globe area above the half sheet.
     */
    val framedTarget: GlobeCamera
        get() {
            if (detail == null) return target
            val southOffset = min(5.0, target.distance / 1_350_000.0)
            val framedLat = max(-85.0, target.latitude - southOffset)
            return target.copy(latitude = framedLat)
        }

    companion object {
        fun peakDistance(from: GlobeCamera, to: GlobeCamera): Double {
            val greatCircleMeters = UserLocationSnapshot.haversineKilometers(
                from.latitude, from.longitude,
                to.latitude, to.longitude
            ) * 1000.0
            val lift = min(26_000_000.0, greatCircleMeters * 1.8)
            return maxOf(from.distance, to.distance, lift)
        }

        fun nearestAngle(target: Double, from: Double): Double =
            GlobeCamera.nearestAngle(target, from)

        /**
         * Evaluates the smooth cinematic flight curve at normalized progress t in [0, 1],
         * taking the shortest path across the date line with an altitude lift arc and tilt settle.
         */
        fun interpolate(start: GlobeCamera, flight: GlobeFlight, rawT: Double): GlobeCamera {
            val t = rawT.coerceIn(0.0, 1.0)
            val target = flight.framedTarget
            val peak = peakDistance(start, target)
            val zoomingOut = peak == target.distance
            val cruising = peak > max(start.distance, target.distance)
            val ascent = if (cruising) 0.40 else if (zoomingOut) 0.87 else 0.06

            fun easeInOut(u: Double): Double {
                val c = u.coerceIn(0.0, 1.0)
                return c * c * (3.0 - 2.0 * c)
            }

            fun cubicBezierY(u: Double, x1: Double, x2: Double): Double {
                // Smooth approximation matching iOS early/late turn curves
                val c = u.coerceIn(0.0, 1.0)
                val bias = if (x1 < 0.5) (1.0 - (1.0 - c) * (1.0 - c) * (1.0 - c)) else (c * c * c)
                return easeInOut(c) * 0.65 + bias * 0.35
            }

            val centerT = when {
                cruising -> easeInOut(t)
                zoomingOut -> cubicBezierY(t, 0.65, 0.72)
                else -> cubicBezierY(t, 0.30, 0.40)
            }

            val targetLon = nearestAngle(target.longitude, start.longitude)
            val lat = start.latitude + (target.latitude - start.latitude) * centerT
            val lon = GlobeCamera.normalizeLongitude(start.longitude + (targetLon - start.longitude) * centerT)

            val dist = if (t <= ascent && ascent > 0.001) {
                val u = easeInOut(t / ascent)
                start.distance + (peak - start.distance) * u
            } else {
                val u = easeInOut((t - ascent) / max(0.001, 1.0 - ascent))
                peak + (target.distance - peak) * u
            }

            val targetHeading = nearestAngle(target.heading, start.heading)
            val heading = GlobeCamera.normalizeAngle360(start.heading + (targetHeading - start.heading) * easeInOut(t))

            val midPitch = if (cruising) 0.0 else min(start.pitch, target.pitch)
            val pitch = if (t <= 0.55) {
                val u = easeInOut(t / 0.55)
                start.pitch + (midPitch - start.pitch) * u
            } else {
                val u = easeInOut((t - 0.55) / 0.45)
                midPitch + (target.pitch - midPitch) * u
            }

            return GlobeCamera(lat, lon, dist, heading, pitch).clamped()
        }
    }
}

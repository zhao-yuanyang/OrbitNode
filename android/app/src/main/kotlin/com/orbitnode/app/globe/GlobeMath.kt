package com.orbitnode.app.globe

import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.atan
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.ln
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.sinh
import kotlin.math.sqrt
import kotlin.math.tan

data class Vec3f(val x: Float, val y: Float, val z: Float) {
    fun dot(o: Vec3f): Float = x * o.x + y * o.y + z * o.z
    operator fun plus(o: Vec3f): Vec3f = Vec3f(x + o.x, y + o.y, z + o.z)
    operator fun minus(o: Vec3f): Vec3f = Vec3f(x - o.x, y - o.y, z - o.z)
    operator fun times(s: Float): Vec3f = Vec3f(x * s, y * s, z * s)
    fun length(): Float = sqrt(x * x + y * y + z * z)
    fun normalized(): Vec3f {
        val len = length()
        return if (len > 1e-6f) Vec3f(x / len, y / len, z / len) else Vec3f(0f, 1f, 0f)
    }
    fun cross(o: Vec3f): Vec3f = Vec3f(
        y * o.z - z * o.y,
        z * o.x - x * o.z,
        x * o.y - y * o.x
    )
}

data class ProjectedPoint(
    val xPx: Float,
    val yPx: Float,
    val visible: Boolean,
    val horizonAlpha: Float,
    val depth: Float
)

data class CameraMatrices(
    val eye: Vec3f,
    val view: FloatArray,
    val projection: FloatArray,
    val viewProjection: FloatArray
)

/**
 * Pure JVM + OpenGL ES 3.0 3D sphere, camera matrix, Web Mercator tile math, and exact screen projection.
 * No dependency on android.opengl.Matrix so it runs identically in JVM unit tests and on Android GPUs.
 */
object GlobeMath {
    const val FOV_Y_DEGREES = 42.0

    fun latLonToSphere(latDeg: Double, lonDeg: Double, radius: Double = 1.0): Vec3f {
        val lat = Math.toRadians(latDeg)
        val lon = Math.toRadians(lonDeg)
        val cosLat = cos(lat)
        return Vec3f(
            x = (radius * cosLat * sin(lon)).toFloat(),
            y = (radius * sin(lat)).toFloat(),
            z = (radius * cosLat * cos(lon)).toFloat()
        )
    }

    fun buildCameraMatrices(
        camera: GlobeCamera,
        viewportWidthPx: Int,
        viewportHeightPx: Int
    ): CameraMatrices {
        val width = max(1, viewportWidthPx)
        val height = max(1, viewportHeightPx)
        val aspect = width.toFloat() / height.toFloat()

        val latRad = Math.toRadians(camera.latitude)
        val lonRad = Math.toRadians(camera.longitude)
        val headingRad = Math.toRadians(camera.heading)
        val pitchRad = Math.toRadians(camera.pitch)

        val target = latLonToSphere(camera.latitude, camera.longitude, 1.0)
        val upNormal = target
        val east = Vec3f(cos(lonRad).toFloat(), 0f, (-sin(lonRad)).toFloat()).normalized()
        val north = upNormal.cross(east).normalized()

        val cosH = cos(headingRad).toFloat()
        val sinH = sin(headingRad).toFloat()
        val forwardGround = (north * cosH + east * sinH).normalized()

        val rAlt = (camera.distance / GlobeCamera.EARTH_RADIUS_METERS).toFloat()
        val cosP = cos(pitchRad).toFloat()
        val sinP = sin(pitchRad).toFloat()

        val eye = target + (upNormal * cosP - forwardGround * sinP) * rAlt
        val camUp = (forwardGround * cosP + upNormal * sinP).normalized()

        val view = makeLookAtMatrix(eye, target, camUp)

        val near = max(0.005f, rAlt * 0.08f)
        val far = max(12.0f, eye.length() + 4.5f)
        val projection = makePerspectiveMatrix(FOV_Y_DEGREES.toFloat(), aspect, near, far)
        val vp = multiplyMat4(projection, view)

        return CameraMatrices(eye, view, projection, vp)
    }

    fun projectToScreen(
        latDeg: Double,
        lonDeg: Double,
        matrices: CameraMatrices,
        viewportWidthPx: Int,
        viewportHeightPx: Int
    ): ProjectedPoint {
        val point = latLonToSphere(latDeg, lonDeg, 1.001)
        // Exact geometric horizon test on unit sphere: P · eye >= 1.0
        val horizonDot = point.dot(matrices.eye)
        if (horizonDot < 0.995f) {
            return ProjectedPoint(-1000f, -1000f, visible = false, horizonAlpha = 0f, depth = 1f)
        }

        val m = matrices.viewProjection
        val cx = m[0] * point.x + m[4] * point.y + m[8] * point.z + m[12]
        val cy = m[1] * point.x + m[5] * point.y + m[9] * point.z + m[13]
        val cz = m[2] * point.x + m[6] * point.y + m[10] * point.z + m[14]
        val cw = m[3] * point.x + m[7] * point.y + m[11] * point.z + m[15]

        if (cw <= 0.0001f) {
            return ProjectedPoint(-1000f, -1000f, visible = false, horizonAlpha = 0f, depth = 1f)
        }

        val ndcX = cx / cw
        val ndcY = cy / cw
        val ndcZ = cz / cw

        val xPx = (ndcX * 0.5f + 0.5f) * viewportWidthPx.toFloat()
        val yPx = (1.0f - (ndcY * 0.5f + 0.5f)) * viewportHeightPx.toFloat()

        // Smooth fade right near the Earth's limb
        val fadeMargin = ((horizonDot - 1.0f) / 0.10f).coerceIn(0f, 1f)
        val onScreen = xPx in -160f..(viewportWidthPx + 160f) && yPx in -120f..(viewportHeightPx + 120f)
        return ProjectedPoint(
            xPx = xPx,
            yPx = yPx,
            visible = onScreen && fadeMargin > 0.01f && ndcZ in -1.0f..1.0f,
            horizonAlpha = fadeMargin,
            depth = ndcZ
        )
    }

    /** Selects the appropriate satellite tile zoom level for the current camera altitude. */
    fun desiredTileZoom(distanceMeters: Double): Int {
        return when {
            distanceMeters > 22_000_000.0 -> 2
            distanceMeters > 11_000_000.0 -> 3
            distanceMeters > 5_200_000.0 -> 4
            distanceMeters > 2_400_000.0 -> 5
            distanceMeters > 1_100_000.0 -> 6
            distanceMeters > 520_000.0 -> 7
            distanceMeters > 250_000.0 -> 8
            else -> 9
        }
    }

    fun mercatorYToLatDeg(normY: Double): Double {
        val n = PI * (1.0 - 2.0 * normY)
        return Math.toDegrees(atan(sinh(n)))
    }

    fun latDegToMercatorY(latDeg: Double): Double {
        val clamped = latDeg.coerceIn(-85.05112878, 85.05112878)
        val latRad = Math.toRadians(clamped)
        return (1.0 - ln(tan(latRad) + 1.0 / cos(latRad)) / PI) / 2.0
    }

    fun tileLonRange(z: Int, x: Int): Pair<Double, Double> {
        val n = (1 shl z).toDouble()
        val lon0 = (x.toDouble() / n) * 360.0 - 180.0
        val lon1 = ((x + 1).toDouble() / n) * 360.0 - 180.0
        return lon0 to lon1
    }

    fun tileLatRange(z: Int, y: Int): Pair<Double, Double> {
        val n = (1 shl z).toDouble()
        val northLat = mercatorYToLatDeg(y.toDouble() / n)
        val southLat = mercatorYToLatDeg((y + 1).toDouble() / n)
        return southLat to northLat
    }

    /** Returns visible tile coordinates (z, x, y) for the current camera matrices. */
    fun visibleTiles(
        z: Int,
        matrices: CameraMatrices,
        viewportWidthPx: Int,
        viewportHeightPx: Int
    ): List<TileId> {
        val n = 1 shl z
        if (z <= 2) {
            val all = ArrayList<TileId>(n * n)
            for (x in 0 until n) {
                for (y in 0 until n) {
                    all.add(TileId(z, x, y))
                }
            }
            return all
        }

        val result = mutableListOf<TileId>()
        // Determine visible latitude/longitude cone from eye position
        val eyeLen = matrices.eye.length().toDouble()
        val horizonHalfAngleDeg = Math.toDegrees(kotlin.math.acos((1.0 / max(1.001, eyeLen)).coerceIn(-1.0, 1.0))) + 8.0
        val camLat = Math.toDegrees(kotlin.math.asin((matrices.eye.y / max(1e-4f, matrices.eye.length())).toDouble().coerceIn(-1.0, 1.0)))
        val camLon = Math.toDegrees(kotlin.math.atan2(matrices.eye.x.toDouble(), matrices.eye.z.toDouble()))

        val minLat = (camLat - horizonHalfAngleDeg).coerceIn(-85.0, 85.0)
        val maxLat = (camLat + horizonHalfAngleDeg).coerceIn(-85.0, 85.0)
        val yMin = floor(latDegToMercatorY(maxLat) * n).toInt().coerceIn(0, n - 1)
        val yMax = floor(latDegToMercatorY(minLat) * n).toInt().coerceIn(0, n - 1)

        // Check tiles within the latitude band via 5-point screen & horizon test
        val eyeUnit = matrices.eye.normalized()
        val centerTileX = floor(((camLon + 180.0) / 360.0) * n).toInt()
        val lonSpanDeg = min(180.0, horizonHalfAngleDeg / max(0.25, cos(Math.toRadians(camLat))))
        val halfTilesX = min(n / 2, floor(lonSpanDeg / (360.0 / n)).toInt() + 2)

        val xCandidates = if (halfTilesX * 2 + 1 >= n) {
            (0 until n).toList()
        } else {
            (-halfTilesX..halfTilesX).map { ((centerTileX + it) % n + n) % n }.distinct()
        }

        for (x in xCandidates) {
            val (lon0, lon1) = tileLonRange(z, x)
            val lonMid = (lon0 + lon1) * 0.5
            for (y in yMin..yMax) {
                val (latS, latN) = tileLatRange(z, y)
                val latMid = (latS + latN) * 0.5

                // Fast angular cull against eye direction + test 5 sample points (center + 4 corners)
                val centerPt = latLonToSphere(latMid, lonMid)
                val tileAngRadius = max(abs(latN - latS), abs(lon1 - lon0)) * 0.8
                val maxDotThreshold = cos(Math.toRadians(horizonHalfAngleDeg + tileAngRadius)).toFloat()
                if (centerPt.dot(eyeUnit) < maxDotThreshold) continue

                val samplePoints = arrayOf(
                    latMid to lonMid,
                    latN to lon0,
                    latN to lon1,
                    latS to lon0,
                    latS to lon1
                )
                var inView = false
                for ((sLat, sLon) in samplePoints) {
                    val p = projectToScreen(sLat, sLon, matrices, viewportWidthPx, viewportHeightPx)
                    if (p.visible) {
                        inView = true
                        break
                    }
                }
                if (inView) {
                    result.add(TileId(z, x, y))
                }
            }
        }
        return result
    }

    /** Generates interleaved (pos.xyz, uv.st) vertices + triangle indices for one spherical tile patch. */
    fun buildTileMesh(z: Int, x: Int, y: Int, gridSteps: Int = 8, radius: Double = 1.0005): Pair<FloatArray, ShortArray> {
        val n = (1 shl z).toDouble()
        val lon0 = (x.toDouble() / n) * 360.0 - 180.0
        val lon1 = ((x + 1).toDouble() / n) * 360.0 - 180.0
        val ty0 = y.toDouble() / n
        val ty1 = (y + 1).toDouble() / n

        val stride = gridSteps + 1
        val vertices = FloatArray(stride * stride * 5)
        var vIdx = 0
        for (row in 0..gridSteps) {
            val v = row.toDouble() / gridSteps.toDouble()
            val latDeg = mercatorYToLatDeg(ty0 + (ty1 - ty0) * v)
            val latRad = Math.toRadians(latDeg)
            val cosLat = cos(latRad)
            val sinLat = sin(latRad)
            for (col in 0..gridSteps) {
                val u = col.toDouble() / gridSteps.toDouble()
                val lonRad = Math.toRadians(lon0 + (lon1 - lon0) * u)
                vertices[vIdx++] = (radius * cosLat * sin(lonRad)).toFloat()
                vertices[vIdx++] = (radius * sinLat).toFloat()
                vertices[vIdx++] = (radius * cosLat * cos(lonRad)).toFloat()
                vertices[vIdx++] = u.toFloat()
                vertices[vIdx++] = v.toFloat()
            }
        }

        val indices = ShortArray(gridSteps * gridSteps * 6)
        var iIdx = 0
        for (row in 0 until gridSteps) {
            for (col in 0 until gridSteps) {
                val tl = (row * stride + col).toShort()
                val tr = (row * stride + col + 1).toShort()
                val bl = ((row + 1) * stride + col).toShort()
                val br = ((row + 1) * stride + col + 1).toShort()
                indices[iIdx++] = tl
                indices[iIdx++] = bl
                indices[iIdx++] = tr
                indices[iIdx++] = tr
                indices[iIdx++] = bl
                indices[iIdx++] = br
            }
        }
        return vertices to indices
    }

    /** Generates full unit UV sphere mesh for the offline base Earth texture and atmosphere shell. */
    fun buildSphereMesh(latBands: Int = 48, lonBands: Int = 72, radius: Float = 1.0f): Pair<FloatArray, ShortArray> {
        val stride = lonBands + 1
        val vertices = FloatArray((latBands + 1) * stride * 5)
        var vIdx = 0
        for (latIdx in 0..latBands) {
            val v = latIdx.toDouble() / latBands.toDouble()
            val latRad = (0.5 - v) * PI
            val cosLat = cos(latRad)
            val sinLat = sin(latRad)
            for (lonIdx in 0..lonBands) {
                val u = lonIdx.toDouble() / lonBands.toDouble()
                val lonRad = (u - 0.5) * 2.0 * PI
                vertices[vIdx++] = (radius * cosLat * sin(lonRad)).toFloat()
                vertices[vIdx++] = (radius * sinLat).toFloat()
                vertices[vIdx++] = (radius * cosLat * cos(lonRad)).toFloat()
                vertices[vIdx++] = u.toFloat()
                vertices[vIdx++] = v.toFloat()
            }
        }
        val indices = ShortArray(latBands * lonBands * 6)
        var iIdx = 0
        for (latIdx in 0 until latBands) {
            for (lonIdx in 0 until lonBands) {
                val tl = (latIdx * stride + lonIdx).toShort()
                val tr = (latIdx * stride + lonIdx + 1).toShort()
                val bl = ((latIdx + 1) * stride + lonIdx).toShort()
                val br = ((latIdx + 1) * stride + lonIdx + 1).toShort()
                indices[iIdx++] = tl
                indices[iIdx++] = bl
                indices[iIdx++] = tr
                indices[iIdx++] = tr
                indices[iIdx++] = bl
                indices[iIdx++] = br
            }
        }
        return vertices to indices
    }

    fun makeLookAtMatrix(eye: Vec3f, center: Vec3f, up: Vec3f): FloatArray {
        val f = (center - eye).normalized()
        val s = f.cross(up).normalized()
        val u = s.cross(f)
        return floatArrayOf(
            s.x, u.x, -f.x, 0f,
            s.y, u.y, -f.y, 0f,
            s.z, u.z, -f.z, 0f,
            -s.dot(eye), -u.dot(eye), f.dot(eye), 1f
        )
    }

    fun makePerspectiveMatrix(fovYDeg: Float, aspect: Float, near: Float, far: Float): FloatArray {
        val f = (1.0 / tan(Math.toRadians(fovYDeg.toDouble()) / 2.0)).toFloat()
        val nf = 1.0f / (near - far)
        return floatArrayOf(
            f / aspect, 0f, 0f, 0f,
            0f, f, 0f, 0f,
            0f, 0f, (far + near) * nf, -1f,
            0f, 0f, 2f * far * near * nf, 0f
        )
    }

    fun multiplyMat4(a: FloatArray, b: FloatArray): FloatArray {
        val out = FloatArray(16)
        for (col in 0..3) {
            for (row in 0..3) {
                out[col * 4 + row] =
                    a[0 * 4 + row] * b[col * 4 + 0] +
                    a[1 * 4 + row] * b[col * 4 + 1] +
                    a[2 * 4 + row] * b[col * 4 + 2] +
                    a[3 * 4 + row] * b[col * 4 + 3]
            }
        }
        return out
    }
}

data class TileId(val z: Int, val x: Int, val y: Int) {
    fun parent(): TileId? = if (z > 0) TileId(z - 1, x shr 1, y shr 1) else null
}

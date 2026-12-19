package com.orbitnode.app.globe

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.Shader
import android.util.LruCache
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ConcurrentLinkedQueue

/**
 * Streams zero-key Esri World Imagery satellite tiles with in-memory LRU + persistent disk caching,
 * plus a crisp procedural dark-tech Earth texture so the 3D globe renders immediately even offline.
 */
class TileCacheManager(
    context: Context,
    private val onTileReady: () -> Unit
) {
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val cacheDir = File(context.cacheDir, "orbitnode_globe_tiles").apply { mkdirs() }
    private val memoryCache = LruCache<TileId, Bitmap>(96)
    private val inFlight = ConcurrentHashMap.newKeySet<TileId>()
    private val failedUntil = ConcurrentHashMap<TileId, Long>()
    private val readyQueue = ConcurrentLinkedQueue<Pair<TileId, Bitmap>>()
    private val networkGate = Semaphore(6)

    fun getCachedBitmap(tileId: TileId): Bitmap? = memoryCache.get(tileId)

    fun drainReadyTiles(maxCount: Int = 6): List<Pair<TileId, Bitmap>> {
        val result = mutableListOf<Pair<TileId, Bitmap>>()
        repeat(maxCount) {
            val next = readyQueue.poll() ?: return result
            result.add(next)
        }
        return result
    }

    fun requestTile(tileId: TileId) {
        if (memoryCache.get(tileId) != null) return
        val retryAfter = failedUntil[tileId]
        if (retryAfter != null && System.currentTimeMillis() < retryAfter) return
        if (!inFlight.add(tileId)) return

        scope.launch {
            try {
                val diskFile = File(cacheDir, "${tileId.z}_${tileId.x}_${tileId.y}.jpg")
                var bitmap: Bitmap? = null
                if (diskFile.exists() && diskFile.length() > 128) {
                    bitmap = BitmapFactory.decodeFile(diskFile.absolutePath)
                }
                if (bitmap == null) {
                    bitmap = networkGate.withPermit { downloadTile(tileId, diskFile) }
                }
                if (bitmap != null) {
                    memoryCache.put(tileId, bitmap)
                    readyQueue.add(tileId to bitmap)
                    onTileReady()
                } else {
                    failedUntil[tileId] = System.currentTimeMillis() + 20_000L
                }
            } finally {
                inFlight.remove(tileId)
            }
        }
    }

    private fun downloadTile(tileId: TileId, diskFile: File): Bitmap? {
        // Esri World Imagery: free public satellite tiles, zero API key, z/y/x ordering
        val urlStr =
            "https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/${tileId.z}/${tileId.y}/${tileId.x}"
        val conn = (URL(urlStr).openConnection() as? HttpURLConnection) ?: return null
        return try {
            conn.requestMethod = "GET"
            conn.connectTimeout = 6_000
            conn.readTimeout = 8_000
            conn.setRequestProperty("User-Agent", "OrbitNode-Android/1.1.2")
            if (conn.responseCode in 200..299) {
                val bytes = conn.inputStream.use { it.readBytes() }
                if (bytes.size > 128) {
                    runCatching { diskFile.writeBytes(bytes) }
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
                } else {
                    null
                }
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            conn.disconnect()
        }
    }

    companion object {
        /**
         * Generates a crisp offline equirectangular Earth texture (1024x512) with realistic deep-ocean
         * bathymetry, continent silhouettes, and subtle orbital latitude/longitude graticule.
         */
        fun generateOfflineEarthBitmap(): Bitmap {
            val w = 1024
            val h = 512
            val bmp = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bmp)

            // Deep oceanic gradient with Arctic ocean & Antarctic ice sheet caps matching Esri satellite imagery
            val oceanPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(
                    0f, 0f, 0f, h.toFloat(),
                    intArrayOf(
                        Color.rgb(24, 72, 98),
                        Color.rgb(20, 62, 88),
                        Color.rgb(10, 29, 58),
                        Color.rgb(8, 24, 52),
                        Color.rgb(10, 29, 58),
                        Color.rgb(185, 204, 218),
                        Color.rgb(218, 228, 236)
                    ),
                    floatArrayOf(0f, 0.045f, 0.14f, 0.5f, 0.86f, 0.955f, 1f),
                    Shader.TileMode.CLAMP
                )
            }
            canvas.drawRect(0f, 0f, w.toFloat(), h.toFloat(), oceanPaint)

            // Subtle lat/lon graticule
            val gridPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(24, 77, 231, 194)
                strokeWidth = 1f
                style = Paint.Style.STROKE
            }
            for (lat in -60..60 step 30) {
                val y = ((90.0 - lat) / 180.0 * h).toFloat()
                canvas.drawLine(0f, y, w.toFloat(), y, gridPaint)
            }
            for (lon in -150..180 step 30) {
                val x = ((lon + 180.0) / 360.0 * w).toFloat()
                canvas.drawLine(x, 0f, x, h.toFloat(), gridPaint)
            }

            fun toX(lon: Float): Float = ((lon + 180f) / 360f) * w
            fun toY(lat: Float): Float = ((90f - lat) / 180f) * h

            val landFill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.rgb(29, 58, 54)
                style = Paint.Style.FILL
            }
            val landStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = Color.argb(120, 77, 231, 194)
                strokeWidth = 1.4f
                style = Paint.Style.STROKE
            }

            val polygons: List<FloatArray> = listOf(
                // North America
                floatArrayOf(
                    -168f, 66f, -142f, 70f, -120f, 69f, -95f, 69f, -80f, 63f, -64f, 59f,
                    -55f, 51f, -67f, 44f, -75f, 38f, -81f, 25f, -88f, 30f, -97f, 26f,
                    -97f, 19f, -87f, 15f, -82f, 9f, -92f, 15f, -106f, 20f, -117f, 32f,
                    -124f, 42f, -125f, 49f, -138f, 58f, -155f, 58f, -165f, 61f
                ),
                // Greenland
                floatArrayOf(-52f, 60f, -43f, 60f, -20f, 72f, -24f, 82f, -52f, 82f, -68f, 76f, -56f, 67f),
                // South America
                floatArrayOf(
                    -80f, 9f, -70f, 12f, -60f, 8f, -50f, 1f, -35f, -6f, -39f, -18f,
                    -48f, -26f, -55f, -35f, -65f, -44f, -68f, -54f, -74f, -51f, -72f, -35f,
                    -71f, -18f, -81f, -5f
                ),
                // Europe
                floatArrayOf(
                    -9f, 37f, -9f, 43f, -2f, 48f, 4f, 52f, 10f, 57f, 6f, 61f, 15f, 69f,
                    30f, 70f, 44f, 67f, 58f, 68f, 60f, 55f, 48f, 47f, 38f, 45f, 29f, 41f,
                    22f, 37f, 14f, 41f, 9f, 44f, 3f, 42f, -5f, 36f
                ),
                // UK & Ireland
                floatArrayOf(-6f, 50f, 2f, 51f, -2f, 58f, -6f, 57f),
                // Africa
                floatArrayOf(
                    -17f, 15f, -12f, 28f, -5f, 36f, 10f, 37f, 25f, 32f, 33f, 31f,
                    43f, 12f, 51f, 11f, 41f, -2f, 35f, -24f, 28f, -33f, 18f, -34f,
                    12f, -18f, 9f, 4f, -7f, 5f
                ),
                // Madagascar
                floatArrayOf(44f, -25f, 47f, -25f, 50f, -13f, 47f, -14f),
                // Asia
                floatArrayOf(
                    27f, 41f, 40f, 42f, 50f, 45f, 60f, 55f, 62f, 69f, 90f, 73f, 125f, 72f,
                    165f, 68f, 178f, 66f, 162f, 58f, 142f, 54f, 136f, 43f, 128f, 35f,
                    121f, 38f, 122f, 31f, 114f, 22f, 108f, 16f, 104f, 1f, 98f, 16f,
                    90f, 22f, 80f, 8f, 72f, 20f, 62f, 25f, 52f, 25f, 44f, 13f, 35f, 30f
                ),
                // Japan
                floatArrayOf(130f, 31f, 136f, 34f, 141f, 38f, 145f, 44f, 141f, 45f, 137f, 37f, 131f, 34f),
                // Taiwan & Philippines & Indonesia
                floatArrayOf(120f, 22f, 122f, 25f, 121.5f, 25.3f, 120.2f, 22.8f),
                floatArrayOf(120f, 14f, 123f, 18f, 126f, 8f, 122f, 7f),
                floatArrayOf(96f, 5f, 105f, -5f, 118f, -8f, 116f, -6f, 104f, -1f),
                // Australia
                floatArrayOf(
                    114f, -22f, 122f, -17f, 131f, -12f, 136f, -13f, 142f, -11f, 150f, -22f,
                    153f, -28f, 149f, -37f, 141f, -38f, 135f, -34f, 125f, -33f, 115f, -34f, 113f, -26f
                ),
                // New Zealand
                floatArrayOf(167f, -46f, 173f, -41f, 178f, -37f, 174f, -35f, 170f, -43f),
                // Antarctica rim
                floatArrayOf(
                    -180f, -72f, -120f, -74f, -60f, -65f, 0f, -70f, 60f, -68f, 120f, -67f,
                    180f, -72f, 180f, -90f, -180f, -90f
                )
            )

            for (poly in polygons) {
                val path = Path()
                path.moveTo(toX(poly[0]), toY(poly[1]))
                var i = 2
                while (i + 1 < poly.size) {
                    path.lineTo(toX(poly[i]), toY(poly[i + 1]))
                    i += 2
                }
                path.close()
                canvas.drawPath(path, landFill)
                canvas.drawPath(path, landStroke)
            }

            return bmp
        }
    }
}

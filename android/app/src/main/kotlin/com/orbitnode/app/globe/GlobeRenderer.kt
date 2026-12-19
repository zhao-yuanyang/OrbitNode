package com.orbitnode.app.globe

import android.content.Context
import android.graphics.Bitmap
import android.opengl.GLES30
import android.opengl.GLSurfaceView
import android.opengl.GLUtils
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import java.nio.ShortBuffer
import javax.microedition.khronos.egl.EGLConfig
import javax.microedition.khronos.opengles.GL10
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

class GlobeRenderer(
    context: Context,
    initialCamera: GlobeCamera,
    private val onRequestRender: () -> Unit
) : GLSurfaceView.Renderer {

    private val tileCache = TileCacheManager(context) { onRequestRender() }

    @Volatile
    private var camera: GlobeCamera = initialCamera

    @Volatile
    private var viewportWidth: Int = 1

    @Volatile
    private var viewportHeight: Int = 1

    private var earthProgram = 0
    private var atmosphereProgram = 0
    private var starProgram = 0

    private var baseSphereVbo = 0
    private var baseSphereIbo = 0
    private var baseSphereIndexCount = 0
    private var baseEarthTextureId = 0

    private var atmoSphereVbo = 0
    private var atmoSphereIbo = 0
    private var atmoSphereIndexCount = 0

    private var starVbo = 0
    private var starVertexCount = 0

    private data class TileMesh(
        val vertexBuffer: FloatBuffer,
        val indexBuffer: ShortBuffer,
        val indexCount: Int
    )

    private val glTileTextures = object : LinkedHashMap<TileId, Int>(128, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<TileId, Int>?): Boolean {
            if (size > 96 && eldest != null) {
                pendingDeleteTextures.add(eldest.value)
                return true
            }
            return false
        }
    }

    private val pendingDeleteTextures = ArrayList<Int>()

    private val tileMeshCache = object : LinkedHashMap<TileId, TileMesh>(128, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<TileId, TileMesh>?): Boolean = size > 128
    }

    fun updateCamera(newCamera: GlobeCamera) {
        camera = newCamera
    }

    override fun onSurfaceCreated(gl: GL10?, config: EGLConfig?) {
        GLES30.glClearColor(0.026f, 0.047f, 0.082f, 1.0f) // OrbitStyle.ink #070C15
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthFunc(GLES30.GL_LEQUAL)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glCullFace(GLES30.GL_BACK)

        glTileTextures.clear()
        pendingDeleteTextures.clear()

        earthProgram = createProgram(EARTH_VERTEX_SHADER, EARTH_FRAGMENT_SHADER)
        atmosphereProgram = createProgram(ATMO_VERTEX_SHADER, ATMO_FRAGMENT_SHADER)
        starProgram = createProgram(STAR_VERTEX_SHADER, STAR_FRAGMENT_SHADER)

        uploadBaseSphere()
        uploadAtmosphereSphere()
        uploadStarfield()

        val offlineBmp = TileCacheManager.generateOfflineEarthBitmap()
        baseEarthTextureId = uploadBitmapTexture(offlineBmp, repeatX = true)
        offlineBmp.recycle()

        // Warm low-zoom level-2 satellite tiles immediately
        for (x in 0 until 4) {
            for (y in 0 until 4) {
                tileCache.requestTile(TileId(2, x, y))
            }
        }
    }

    override fun onSurfaceChanged(gl: GL10?, width: Int, height: Int) {
        viewportWidth = width.coerceAtLeast(1)
        viewportHeight = height.coerceAtLeast(1)
        GLES30.glViewport(0, 0, viewportWidth, viewportHeight)
    }

    override fun onDrawFrame(gl: GL10?) {
        GLES30.glClear(GLES30.GL_COLOR_BUFFER_BIT or GLES30.GL_DEPTH_BUFFER_BIT)

        // Upload newly arrived satellite tiles to GPU textures (bounded per frame for 60fps smoothness)
        val newlyReady = tileCache.drainReadyTiles(maxCount = 4)
        for ((tileId, bmp) in newlyReady) {
            if (!glTileTextures.containsKey(tileId)) {
                val texId = uploadBitmapTexture(bmp, repeatX = false)
                if (texId != 0) {
                    glTileTextures[tileId] = texId
                }
            }
        }
        if (pendingDeleteTextures.isNotEmpty()) {
            val arr = pendingDeleteTextures.toIntArray()
            GLES30.glDeleteTextures(arr.size, arr, 0)
            pendingDeleteTextures.clear()
        }
        if (newlyReady.size == 4) {
            // More tiles may still be waiting in queue
            onRequestRender()
        }

        val currentCam = camera
        val matrices = GlobeMath.buildCameraMatrices(currentCam, viewportWidth, viewportHeight)

        // 1. Deep-space starfield
        drawStars(matrices)

        // 2. Base Earth sphere (offline fallback + polar caps).
        // Depth write disabled on this convex back-face-culled sphere so streaming
        // satellite tiles drawn on top can never z-fight on 16-bit depth buffers.
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthMask(false)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glCullFace(GLES30.GL_BACK)
        drawBaseEarth(matrices)

        // 3. Streaming Esri World Imagery satellite tiles over the 3D sphere
        GLES30.glDepthMask(true)
        drawSatelliteTiles(currentCam, matrices)

        // 4. Atmospheric Fresnel limb glow
        drawAtmosphere(matrices)
    }

    private fun drawStars(matrices: CameraMatrices) {
        if (starProgram == 0 || starVbo == 0) return
        GLES30.glDisable(GLES30.GL_DEPTH_TEST)
        GLES30.glDepthMask(false)
        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE)

        GLES30.glUseProgram(starProgram)
        val uMvp = GLES30.glGetUniformLocation(starProgram, "uMVP")
        // Remove camera translation so stars stay infinitely distant
        val rotView = matrices.view.copyOf()
        rotView[12] = 0f
        rotView[13] = 0f
        rotView[14] = 0f
        val starVp = GlobeMath.multiplyMat4(matrices.projection, rotView)
        GLES30.glUniformMatrix4fv(uMvp, 1, false, starVp, 0)

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, starVbo)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 20, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, 20, 12)
        GLES30.glDrawArrays(GLES30.GL_POINTS, 0, starVertexCount)
        GLES30.glDisableVertexAttribArray(0)
        GLES30.glDisableVertexAttribArray(1)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)

        GLES30.glDisable(GLES30.GL_BLEND)
        GLES30.glDepthMask(true)
        GLES30.glEnable(GLES30.GL_DEPTH_TEST)
    }

    private fun drawBaseEarth(matrices: CameraMatrices) {
        if (earthProgram == 0 || baseSphereVbo == 0 || baseEarthTextureId == 0) return

        GLES30.glUseProgram(earthProgram)
        GLES30.glUniformMatrix4fv(GLES30.glGetUniformLocation(earthProgram, "uMVP"), 1, false, matrices.viewProjection, 0)
        GLES30.glUniform3f(GLES30.glGetUniformLocation(earthProgram, "uEyePos"), matrices.eye.x, matrices.eye.y, matrices.eye.z)
        GLES30.glUniform4f(GLES30.glGetUniformLocation(earthProgram, "uUvRect"), 0f, 0f, 1f, 1f)
        GLES30.glUniform1f(GLES30.glGetUniformLocation(earthProgram, "uAtmosphereStrength"), 0.36f)

        GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, baseEarthTextureId)
        GLES30.glUniform1i(GLES30.glGetUniformLocation(earthProgram, "uTex"), 0)

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, baseSphereVbo)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, baseSphereIbo)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 20, 0)
        GLES30.glEnableVertexAttribArray(1)
        GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, 20, 12)

        GLES30.glDrawElements(GLES30.GL_TRIANGLES, baseSphereIndexCount, GLES30.GL_UNSIGNED_SHORT, 0)

        GLES30.glDisableVertexAttribArray(0)
        GLES30.glDisableVertexAttribArray(1)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)
    }

    private fun drawSatelliteTiles(currentCam: GlobeCamera, matrices: CameraMatrices) {
        if (earthProgram == 0) return

        val targetZoom = GlobeMath.desiredTileZoom(currentCam.distance)
        val visible = GlobeMath.visibleTiles(targetZoom, matrices, viewportWidth, viewportHeight)
        if (visible.isEmpty()) return

        GLES30.glUseProgram(earthProgram)
        GLES30.glUniformMatrix4fv(GLES30.glGetUniformLocation(earthProgram, "uMVP"), 1, false, matrices.viewProjection, 0)
        GLES30.glUniform3f(GLES30.glGetUniformLocation(earthProgram, "uEyePos"), matrices.eye.x, matrices.eye.y, matrices.eye.z)
        GLES30.glUniform1f(GLES30.glGetUniformLocation(earthProgram, "uAtmosphereStrength"), 0.38f)
        GLES30.glUniform1i(GLES30.glGetUniformLocation(earthProgram, "uTex"), 0)

        val uUvRect = GLES30.glGetUniformLocation(earthProgram, "uUvRect")

        GLES30.glEnable(GLES30.GL_POLYGON_OFFSET_FILL)
        GLES30.glPolygonOffset(-1.5f, -1.5f)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glEnableVertexAttribArray(1)

        var requestsIssued = 0
        for (tile in visible) {
            var texId = resolveLoadedTexture(tile)
            var uOff = 0f
            var vOff = 0f
            var scale = 1f

            if (texId == 0) {
                if (requestsIssued < 12) {
                    tileCache.requestTile(tile)
                    requestsIssued += 1
                }
                // Walk up ancestors to find sharpest cached parent tile so there are zero blank squares
                var ancestor = tile.parent()
                var dz = 1
                while (ancestor != null && texId == 0) {
                    val found = resolveLoadedTexture(ancestor)
                    if (found != 0) {
                        texId = found
                        val factor = 1 shl dz
                        scale = 1f / factor.toFloat()
                        uOff = (tile.x % factor).toFloat() * scale
                        vOff = (tile.y % factor).toFloat() * scale
                    } else {
                        if (ancestor.z == 2 && requestsIssued < 14) {
                            tileCache.requestTile(ancestor)
                            requestsIssued += 1
                        }
                        ancestor = ancestor.parent()
                        dz += 1
                    }
                }
            }

            if (texId == 0) continue

            val mesh = getOrCreateTileMesh(tile)
            GLES30.glUniform4f(uUvRect, uOff, vOff, scale, scale)
            GLES30.glActiveTexture(GLES30.GL_TEXTURE0)
            GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)

            mesh.vertexBuffer.position(0)
            GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 20, mesh.vertexBuffer)
            mesh.vertexBuffer.position(3)
            GLES30.glVertexAttribPointer(1, 2, GLES30.GL_FLOAT, false, 20, mesh.vertexBuffer)
            mesh.indexBuffer.position(0)
            GLES30.glDrawElements(GLES30.GL_TRIANGLES, mesh.indexCount, GLES30.GL_UNSIGNED_SHORT, mesh.indexBuffer)
        }

        GLES30.glDisableVertexAttribArray(0)
        GLES30.glDisableVertexAttribArray(1)
        GLES30.glDisable(GLES30.GL_POLYGON_OFFSET_FILL)
    }

    private fun resolveLoadedTexture(tile: TileId): Int {
        glTileTextures[tile]?.let { return it }
        val cachedBmp = tileCache.getCachedBitmap(tile) ?: return 0
        val texId = uploadBitmapTexture(cachedBmp, repeatX = false)
        if (texId != 0) {
            glTileTextures[tile] = texId
        }
        return texId
    }

    private fun getOrCreateTileMesh(tile: TileId): TileMesh {
        tileMeshCache[tile]?.let { return it }
        val steps = when {
            tile.z <= 2 -> 20
            tile.z == 3 -> 14
            else -> 8
        }
        val (verts, idx) = GlobeMath.buildTileMesh(tile.z, tile.x, tile.y, gridSteps = steps, radius = 1.0)
        val vb = ByteBuffer.allocateDirect(verts.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
            .apply { put(verts); position(0) }
        val ib = ByteBuffer.allocateDirect(idx.size * 2).order(ByteOrder.nativeOrder()).asShortBuffer()
            .apply { put(idx); position(0) }
        return TileMesh(vb, ib, idx.size).also { tileMeshCache[tile] = it }
    }

    private fun drawAtmosphere(matrices: CameraMatrices) {
        if (atmosphereProgram == 0 || atmoSphereVbo == 0) return

        GLES30.glEnable(GLES30.GL_BLEND)
        GLES30.glBlendFunc(GLES30.GL_SRC_ALPHA, GLES30.GL_ONE)
        GLES30.glDepthMask(false)
        GLES30.glEnable(GLES30.GL_CULL_FACE)
        GLES30.glCullFace(GLES30.GL_FRONT)

        GLES30.glUseProgram(atmosphereProgram)
        GLES30.glUniformMatrix4fv(GLES30.glGetUniformLocation(atmosphereProgram, "uMVP"), 1, false, matrices.viewProjection, 0)
        GLES30.glUniform3f(GLES30.glGetUniformLocation(atmosphereProgram, "uEyePos"), matrices.eye.x, matrices.eye.y, matrices.eye.z)

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, atmoSphereVbo)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, atmoSphereIbo)
        GLES30.glEnableVertexAttribArray(0)
        GLES30.glVertexAttribPointer(0, 3, GLES30.GL_FLOAT, false, 20, 0)
        GLES30.glDrawElements(GLES30.GL_TRIANGLES, atmoSphereIndexCount, GLES30.GL_UNSIGNED_SHORT, 0)
        GLES30.glDisableVertexAttribArray(0)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)

        GLES30.glCullFace(GLES30.GL_BACK)
        GLES30.glDepthMask(true)
        GLES30.glDisable(GLES30.GL_BLEND)
    }

    private fun uploadBaseSphere() {
        val (verts, indices) = GlobeMath.buildSphereMesh(latBands = 48, lonBands = 72, radius = 1.0f)
        baseSphereIndexCount = indices.size
        val buffers = IntArray(2)
        GLES30.glGenBuffers(2, buffers, 0)
        baseSphereVbo = buffers[0]
        baseSphereIbo = buffers[1]

        val vb = ByteBuffer.allocateDirect(verts.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
            .apply { put(verts); position(0) }
        val ib = ByteBuffer.allocateDirect(indices.size * 2).order(ByteOrder.nativeOrder()).asShortBuffer()
            .apply { put(indices); position(0) }

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, baseSphereVbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, verts.size * 4, vb, GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, baseSphereIbo)
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, indices.size * 2, ib, GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)
    }

    private fun uploadAtmosphereSphere() {
        val (verts, indices) = GlobeMath.buildSphereMesh(latBands = 36, lonBands = 48, radius = 1.062f)
        atmoSphereIndexCount = indices.size
        val buffers = IntArray(2)
        GLES30.glGenBuffers(2, buffers, 0)
        atmoSphereVbo = buffers[0]
        atmoSphereIbo = buffers[1]

        val vb = ByteBuffer.allocateDirect(verts.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
            .apply { put(verts); position(0) }
        val ib = ByteBuffer.allocateDirect(indices.size * 2).order(ByteOrder.nativeOrder()).asShortBuffer()
            .apply { put(indices); position(0) }

        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, atmoSphereVbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, verts.size * 4, vb, GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, atmoSphereIbo)
        GLES30.glBufferData(GLES30.GL_ELEMENT_ARRAY_BUFFER, indices.size * 2, ib, GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
        GLES30.glBindBuffer(GLES30.GL_ELEMENT_ARRAY_BUFFER, 0)
    }

    private fun uploadStarfield() {
        val count = 380
        starVertexCount = count
        val rng = Random(20261218)
        val data = FloatArray(count * 5)
        var idx = 0
        for (i in 0 until count) {
            val u = rng.nextDouble()
            val v = rng.nextDouble()
            val theta = u * 2.0 * Math.PI
            val phi = kotlin.math.acos(2.0 * v - 1.0)
            val r = 16.0
            data[idx++] = (r * sin(phi) * cos(theta)).toFloat()
            data[idx++] = (r * cos(phi)).toFloat()
            data[idx++] = (r * sin(phi) * sin(theta)).toFloat()
            data[idx++] = (1.6f + rng.nextFloat() * 2.4f) // point size
            data[idx++] = (0.20f + rng.nextFloat() * 0.55f) // alpha
        }
        val bufs = IntArray(1)
        GLES30.glGenBuffers(1, bufs, 0)
        starVbo = bufs[0]
        val vb = ByteBuffer.allocateDirect(data.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer()
            .apply { put(data); position(0) }
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, starVbo)
        GLES30.glBufferData(GLES30.GL_ARRAY_BUFFER, data.size * 4, vb, GLES30.GL_STATIC_DRAW)
        GLES30.glBindBuffer(GLES30.GL_ARRAY_BUFFER, 0)
    }

    private fun uploadBitmapTexture(bitmap: Bitmap, repeatX: Boolean): Int {
        val ids = IntArray(1)
        GLES30.glGenTextures(1, ids, 0)
        val texId = ids[0]
        if (texId == 0) return 0
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, texId)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MIN_FILTER, GLES30.GL_LINEAR_MIPMAP_LINEAR)
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_MAG_FILTER, GLES30.GL_LINEAR)
        GLES30.glTexParameteri(
            GLES30.GL_TEXTURE_2D,
            GLES30.GL_TEXTURE_WRAP_S,
            if (repeatX) GLES30.GL_REPEAT else GLES30.GL_CLAMP_TO_EDGE
        )
        GLES30.glTexParameteri(GLES30.GL_TEXTURE_2D, GLES30.GL_TEXTURE_WRAP_T, GLES30.GL_CLAMP_TO_EDGE)
        GLUtils.texImage2D(GLES30.GL_TEXTURE_2D, 0, bitmap, 0)
        GLES30.glGenerateMipmap(GLES30.GL_TEXTURE_2D)
        GLES30.glBindTexture(GLES30.GL_TEXTURE_2D, 0)
        return texId
    }

    private fun createProgram(vertexSrc: String, fragmentSrc: String): Int {
        val vs = compileShader(GLES30.GL_VERTEX_SHADER, vertexSrc)
        val fs = compileShader(GLES30.GL_FRAGMENT_SHADER, fragmentSrc)
        val program = GLES30.glCreateProgram()
        GLES30.glAttachShader(program, vs)
        GLES30.glAttachShader(program, fs)
        GLES30.glLinkProgram(program)
        GLES30.glDeleteShader(vs)
        GLES30.glDeleteShader(fs)
        return program
    }

    private fun compileShader(type: Int, src: String): Int {
        val shader = GLES30.glCreateShader(type)
        GLES30.glShaderSource(shader, src)
        GLES30.glCompileShader(shader)
        return shader
    }

    companion object {
        private const val EARTH_VERTEX_SHADER = """#version 300 es
layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec2 aTexCoord;
uniform mat4 uMVP;
uniform vec4 uUvRect;
out vec3 vNormal;
out vec3 vWorldPos;
out vec2 vUv;
void main() {
    vWorldPos = aPosition;
    vNormal = normalize(aPosition);
    vUv = uUvRect.xy + aTexCoord * uUvRect.zw;
    gl_Position = uMVP * vec4(aPosition, 1.0);
}
"""

        private const val EARTH_FRAGMENT_SHADER = """#version 300 es
precision highp float;
in vec3 vNormal;
in vec3 vWorldPos;
in vec2 vUv;
uniform sampler2D uTex;
uniform vec3 uEyePos;
uniform float uAtmosphereStrength;
out vec4 fragColor;
void main() {
    vec3 N = normalize(vNormal);
    vec3 V = normalize(uEyePos - vWorldPos);
    float ndotv = clamp(dot(N, V), 0.0, 1.0);
    vec3 texColor = texture(uTex, vUv).rgb;
    float shade = 0.80 + 0.22 * pow(ndotv, 0.45);
    vec3 base = texColor * shade;
    float rim = pow(1.0 - ndotv, 3.0);
    vec3 atmoColor = mix(vec3(0.18, 0.56, 0.92), vec3(0.30, 0.91, 0.76), 0.28);
    vec3 finalColor = mix(base, atmoColor, rim * uAtmosphereStrength);
    fragColor = vec4(finalColor, 1.0);
}
"""

        private const val ATMO_VERTEX_SHADER = """#version 300 es
layout(location = 0) in vec3 aPosition;
uniform mat4 uMVP;
out vec3 vWorldPos;
out vec3 vNormal;
void main() {
    vWorldPos = aPosition;
    vNormal = normalize(aPosition);
    gl_Position = uMVP * vec4(aPosition, 1.0);
}
"""

        private const val ATMO_FRAGMENT_SHADER = """#version 300 es
precision highp float;
in vec3 vWorldPos;
in vec3 vNormal;
uniform vec3 uEyePos;
out vec4 fragColor;
void main() {
    vec3 N = normalize(vNormal);
    vec3 V = normalize(uEyePos - vWorldPos);
    float intensity = pow(clamp(0.64 - dot(-N, V), 0.0, 1.0), 3.4);
    vec3 glow = mix(vec3(0.16, 0.52, 0.95), vec3(0.30, 0.91, 0.76), 0.32);
    fragColor = vec4(glow, intensity * 0.55);
}
"""

        private const val STAR_VERTEX_SHADER = """#version 300 es
layout(location = 0) in vec3 aPosition;
layout(location = 1) in vec2 aMeta;
uniform mat4 uMVP;
out float vAlpha;
void main() {
    vAlpha = aMeta.y;
    gl_PointSize = aMeta.x;
    gl_Position = uMVP * vec4(aPosition, 1.0);
}
"""

        private const val STAR_FRAGMENT_SHADER = """#version 300 es
precision mediump float;
in float vAlpha;
out vec4 fragColor;
void main() {
    vec2 c = gl_PointCoord - vec2(0.5);
    float dist = length(c);
    if (dist > 0.5) discard;
    float soft = smoothstep(0.5, 0.08, dist);
    fragColor = vec4(0.86, 0.94, 1.0, soft * vAlpha);
}
"""
    }
}

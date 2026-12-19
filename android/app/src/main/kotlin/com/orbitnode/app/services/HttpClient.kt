package com.orbitnode.app.services

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL

data class HttpRequestSpec(
    val url: String,
    val method: String = "GET",
    val headers: Map<String, String> = emptyMap(),
    val body: ByteArray? = null,
    val timeoutMs: Int = 15_000,
    val bypassCache: Boolean = true
)

data class HttpResponseData(
    val statusCode: Int,
    val body: ByteArray,
    val headers: Map<String, List<String>> = emptyMap()
) {
    val bodyString: String get() = String(body, Charsets.UTF_8)
}

interface HttpTransport {
    suspend fun execute(request: HttpRequestSpec): HttpResponseData
}

object DefaultHttpTransport : HttpTransport {
    override suspend fun execute(request: HttpRequestSpec): HttpResponseData = withContext(Dispatchers.IO) {
        val connection = (URL(request.url).openConnection() as HttpURLConnection)
        try {
            connection.requestMethod = request.method
            connection.connectTimeout = request.timeoutMs
            connection.readTimeout = request.timeoutMs
            connection.useCaches = !request.bypassCache
            connection.instanceFollowRedirects = true
            if (request.bypassCache) {
                connection.setRequestProperty("Cache-Control", "no-cache")
            }
            for ((k, v) in request.headers) {
                connection.setRequestProperty(k, v)
            }
            if (request.body != null) {
                connection.doOutput = true
                connection.outputStream.use { out ->
                    out.write(request.body)
                }
            }
            val statusCode = connection.responseCode
            val stream = if (statusCode in 200..299) {
                connection.inputStream
            } else {
                connection.errorStream ?: connection.inputStream
            }
            val bytes = if (stream != null) {
                stream.use { input ->
                    val buffer = ByteArrayOutputStream()
                    val chunk = ByteArray(8192)
                    while (true) {
                        val read = input.read(chunk)
                        if (read <= 0) break
                        buffer.write(chunk, 0, read)
                    }
                    buffer.toByteArray()
                }
            } else {
                ByteArray(0)
            }
            val respHeaders = connection.headerFields.filterKeys { it != null }
            HttpResponseData(statusCode = statusCode, body = bytes, headers = respHeaders)
        } finally {
            connection.disconnect()
        }
    }
}

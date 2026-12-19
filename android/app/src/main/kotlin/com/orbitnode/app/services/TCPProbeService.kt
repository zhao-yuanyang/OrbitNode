package com.orbitnode.app.services

import com.orbitnode.app.models.ProbeState
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.net.InetSocketAddress
import java.net.Socket
import java.net.SocketTimeoutException
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume
import kotlin.math.max
import kotlin.math.roundToInt

interface TCPProbing {
    suspend fun probe(host: String, port: Int, timeoutMs: Int = TCPProbeService.DEFAULT_TIMEOUT_MS): ProbeState
}

class TCPProbeService : TCPProbing {
    override suspend fun probe(host: String, port: Int, timeoutMs: Int): ProbeState {
        val trimmedHost = host.trim()
        if (trimmedHost.isEmpty()) {
            return ProbeState.Offline(L10n.tr("probe.err.invalid_host"))
        }
        if (port !in 1..65535) {
            return ProbeState.Offline(L10n.tr("probe.err.invalid_port"))
        }

        val effectiveTimeout = max(500, timeoutMs)

        return withContext(Dispatchers.IO) {
            suspendCancellableCoroutine { cont ->
                val socket = Socket()
                val completed = AtomicBoolean(false)

                cont.invokeOnCancellation {
                    if (completed.compareAndSet(false, true)) {
                        runCatching { socket.close() }
                    }
                }

                val worker = Thread({
                    val startNs = System.nanoTime()
                    try {
                        socket.connect(InetSocketAddress(trimmedHost, port), effectiveTimeout)
                        val elapsedMs = ((System.nanoTime() - startNs) / 1_000_000.0).roundToInt()
                        if (completed.compareAndSet(false, true)) {
                            cont.resume(ProbeState.Online(max(1, elapsedMs)))
                        }
                    } catch (_: SocketTimeoutException) {
                        if (completed.compareAndSet(false, true)) {
                            cont.resume(ProbeState.Offline(L10n.tr("probe.err.timeout")))
                        }
                    } catch (e: CancellationException) {
                        if (completed.compareAndSet(false, true)) {
                            cont.resume(ProbeState.Offline(L10n.tr("probe.err.cancelled")))
                        }
                    } catch (e: Exception) {
                        if (completed.compareAndSet(false, true)) {
                            val reason = if (socket.isClosed) {
                                L10n.tr("probe.err.conn_cancelled")
                            } else {
                                e.message ?: L10n.tr("probe.err.timeout")
                            }
                            cont.resume(ProbeState.Offline(reason))
                        }
                    } finally {
                        runCatching { socket.close() }
                    }
                }, "orbitnode-tcp-probe")
                worker.isDaemon = true
                worker.start()
            }
        }
    }

    companion object {
        const val DEFAULT_TIMEOUT_MS = 3_000
    }
}

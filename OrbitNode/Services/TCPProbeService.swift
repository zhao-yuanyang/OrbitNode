import Foundation
import Network
import os

protocol TCPProbing: Sendable {
    func probe(host: String, port: Int, timeout: TimeInterval) async -> ProbeState
}

struct TCPProbeService: TCPProbing, Sendable {
    static let defaultTimeout: TimeInterval = 3.0

    func probe(
        host: String,
        port: Int,
        timeout: TimeInterval = TCPProbeService.defaultTimeout
    ) async -> ProbeState {
        let trimmedHost = host.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedHost.isEmpty else {
            return .offline(reason: L10n.tr("probe.err.invalid_host"))
        }
        guard (1...65535).contains(port), let nwPort = NWEndpoint.Port(rawValue: UInt16(port)) else {
            return .offline(reason: L10n.tr("probe.err.invalid_port"))
        }

        let probeTask = SingleShotTCPProbe(
            host: NWEndpoint.Host(trimmedHost),
            port: nwPort,
            timeout: max(0.5, timeout)
        )

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                probeTask.start(continuation: continuation)
            }
        } onCancel: {
            probeTask.cancel()
        }
    }
}

private final class SingleShotTCPProbe: @unchecked Sendable {
    private struct State {
        var finished = false
        var cancelledBeforeStart = false
        var continuation: CheckedContinuation<ProbeState, Never>?
        var connection: NWConnection?
        var timeoutItem: DispatchWorkItem?
    }

    private let host: NWEndpoint.Host
    private let port: NWEndpoint.Port
    private let timeout: TimeInterval
    private let queue = DispatchQueue(label: "com.orbitnode.tcp-probe", qos: .userInitiated)
    private let lock = OSAllocatedUnfairLock(initialState: State())
    private let clock = ContinuousClock()

    init(host: NWEndpoint.Host, port: NWEndpoint.Port, timeout: TimeInterval) {
        self.host = host
        self.port = port
        self.timeout = timeout
    }

    func start(continuation: CheckedContinuation<ProbeState, Never>) {
        let alreadyCancelled: Bool = lock.withLock { state in
            if state.cancelledBeforeStart || state.finished {
                state.finished = true
                return true
            }
            state.continuation = continuation
            return false
        }

        if alreadyCancelled {
            continuation.resume(returning: .offline(reason: L10n.tr("probe.err.cancelled")))
            return
        }

        let parameters = NWParameters.tcp
        parameters.prohibitExpensivePaths = false
        parameters.prohibitConstrainedPaths = false

        let connection = NWConnection(host: host, port: port, using: parameters)
        let startInstant = clock.now

        let timeoutItem = DispatchWorkItem { [weak self] in
            self?.finish(with: .offline(reason: L10n.tr("probe.err.timeout")))
        }

        let shouldProceed: Bool = lock.withLock { state in
            guard !state.finished else { return false }
            state.connection = connection
            state.timeoutItem = timeoutItem
            return true
        }

        guard shouldProceed else {
            connection.cancel()
            return
        }

        connection.stateUpdateHandler = { [weak self] newState in
            guard let self else { return }
            switch newState {
            case .ready:
                let elapsed = self.clock.now - startInstant
                let milliseconds = Int(
                    (Double(elapsed.components.seconds) * 1_000.0
                        + Double(elapsed.components.attoseconds) / 1_000_000_000_000_000.0)
                    .rounded()
                )
                self.finish(with: .online(latencyMs: max(1, milliseconds)))

            case .failed(let error):
                self.finish(with: .offline(reason: error.localizedDescription))

            case .waiting(let error):
                // 某些网络下端口拒绝连接或无路由会先进入 waiting；
                // 若是明确的 POSIX 拒绝（如 ECONNREFUSED），直接判定离线以加快响应，其余交由 3 秒超时处理。
                if case .posix(let code) = error,
                   code == .ECONNREFUSED || code == .EHOSTUNREACH || code == .ENETUNREACH {
                    self.finish(with: .offline(reason: error.localizedDescription))
                }

            case .cancelled:
                self.finish(with: .offline(reason: L10n.tr("probe.err.conn_cancelled")))

            default:
                break
            }
        }

        queue.asyncAfter(deadline: .now() + timeout, execute: timeoutItem)
        connection.start(queue: queue)
    }

    func cancel() {
        let shouldFinish: Bool = lock.withLock { state in
            if state.continuation == nil && !state.finished {
                state.cancelledBeforeStart = true
                return false
            }
            return !state.finished
        }
        if shouldFinish {
            finish(with: .offline(reason: L10n.tr("probe.err.cancelled")))
        }
    }

    private func finish(with result: ProbeState) {
        let resources: (
            continuation: CheckedContinuation<ProbeState, Never>?,
            connection: NWConnection?,
            timeoutItem: DispatchWorkItem?
        ) = lock.withLock { state in
            guard !state.finished else { return (nil, nil, nil) }
            state.finished = true
            let captured = (state.continuation, state.connection, state.timeoutItem)
            state.continuation = nil
            state.connection = nil
            state.timeoutItem = nil
            return captured
        }

        resources.timeoutItem?.cancel()
        if let connection = resources.connection {
            connection.stateUpdateHandler = nil
            connection.cancel()
        }
        resources.continuation?.resume(returning: result)
    }
}

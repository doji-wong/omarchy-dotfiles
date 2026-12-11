import Foundation
import Network

struct RuntimeEndpointState {
    let baseURL: URL
    let lanURL: URL?
    let allowsLANAccess: Bool
    let startedAt: Date
}

final class LoopbackServer: @unchecked Sendable {
    private let queue = DispatchQueue(
        label: "ASPI.LoopbackServer",
        qos: .userInitiated,
        attributes: .concurrent
    )
    private let router = Router()
    private var listener: NWListener?

    private(set) var baseURL: URL?
    private(set) var lanURL: URL?
    private(set) var allowsLANAccess = RuntimeNetworkSettings.shared.allowsLANAccess
    private(set) var startedAt: Date?

    func start() async throws -> RuntimeEndpointState {
        if let baseURL, let startedAt {
            return RuntimeEndpointState(
                baseURL: baseURL,
                lanURL: lanURL,
                allowsLANAccess: allowsLANAccess,
                startedAt: startedAt
            )
        }

        return try await start(allowsLANAccess: RuntimeNetworkSettings.shared.allowsLANAccess, port: .any)
    }

    func setLANAccessAllowed(_ allowed: Bool) async throws -> RuntimeEndpointState {
        RuntimeNetworkSettings.shared.setAllowsLANAccess(allowed)
        let port = listener?.port ?? .any
        listener?.cancel()
        listener = nil
        baseURL = nil
        lanURL = nil
        startedAt = nil
        return try await start(allowsLANAccess: allowed, port: port)
    }

    private func start(allowsLANAccess: Bool, port: NWEndpoint.Port) async throws -> RuntimeEndpointState {
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        if allowsLANAccess == false, let host = IPv4Address("127.0.0.1") {
            parameters.requiredLocalEndpoint = .hostPort(host: .ipv4(host), port: port)
        }

        let listener = try NWListener(using: parameters, on: port)
        self.listener = listener
        self.allowsLANAccess = allowsLANAccess

        return try await withCheckedThrowingContinuation { continuation in
            let gate = ResumeGate()

            listener.newConnectionHandler = { [weak self] connection in
                self?.handle(connection: connection)
            }

            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }

                switch state {
                case .ready:
                    guard let port = listener.port else { return }
                    let baseURL = URL(string: "http://127.0.0.1:\(port.rawValue)")!
                    let lanURL = allowsLANAccess ? Self.localNetworkBaseURL(port: port.rawValue) : nil
                    let startedAt = Date()
                    self.baseURL = baseURL
                    self.lanURL = lanURL
                    self.startedAt = startedAt
                    gate.resumeIfNeeded {
                        continuation.resume(
                            returning: RuntimeEndpointState(
                                baseURL: baseURL,
                                lanURL: lanURL,
                                allowsLANAccess: allowsLANAccess,
                                startedAt: startedAt
                            )
                        )
                    }

                case .failed(let error):
                    self.baseURL = nil
                    self.lanURL = nil
                    self.startedAt = nil
                    gate.resumeIfNeeded {
                        continuation.resume(throwing: error)
                    }

                case .cancelled:
                    self.baseURL = nil
                    self.lanURL = nil
                    self.startedAt = nil

                default:
                    break
                }
            }

            listener.start(queue: queue)
        }
    }

    private func handle(connection: NWConnection) {
        let connectionQueue = DispatchQueue(
            label: "ASPI.LoopbackServer.Connection.\(UUID().uuidString)",
            qos: .userInitiated
        )
        connection.start(queue: connectionQueue)
        receiveRequest(on: connection, buffer: Data())
    }

    private func receiveRequest(
        on connection: NWConnection,
        buffer: Data
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] data, _, isComplete, error in
            guard let self else {
                connection.cancel()
                return
            }

            var updatedBuffer = buffer
            if let data {
                updatedBuffer.append(data)
            }

            if error != nil {
                self.sendBadRequest(
                    on: connection,
                    message: "Connection failed while reading the HTTP request."
                )
                return
            }

            switch HTTPRequest.parse(updatedBuffer) {
            case .complete(let request):
                let response = self.router.response(
                    for: request,
                    context: RouterContext(
                        baseURL: self.baseURL,
                        lanURL: self.lanURL,
                        startedAt: self.startedAt
                    )
                )
                self.send(response, on: connection)

            case .incomplete:
                guard isComplete == false else {
                    self.sendBadRequest(
                        on: connection,
                        message: "The HTTP request ended before the full payload arrived."
                    )
                    return
                }
                self.receiveRequest(on: connection, buffer: updatedBuffer)

            case .invalid:
                self.sendBadRequest(
                    on: connection,
                    message: "Unable to parse the incoming HTTP request."
                )
            }
        }
    }

    private func send(_ response: HTTPResponse, on connection: NWConnection) {
        connection.send(content: response.serialized(), completion: .contentProcessed { _ in
            connection.cancel()
        })
    }

    private func sendBadRequest(on connection: NWConnection, message: String) {
        let response = HTTPResponse.json(
            ErrorResponse(
                error: "bad_request",
                message: message,
                requestID: UUID().uuidString,
                recovery: [
                    "Send a complete HTTP/1.1 request with a valid request line, headers, and Content-Length.",
                    "For POST routes, send Content-Type: application/json and a JSON object body."
                ]
            ),
            statusCode: 400,
            reasonPhrase: "Bad Request"
        )
        connection.send(content: response.serialized(), completion: .contentProcessed { _ in
                connection.cancel()
        })
    }

    private static func localNetworkBaseURL(port: UInt16) -> URL? {
        for address in LocalNetworkAddressProvider.ipv4Addresses() {
            if let url = URL(string: "http://\(address):\(port)") {
                return url
            }
        }
        return nil
    }
}

private final class ResumeGate: @unchecked Sendable {
    private let lock = NSLock()
    private var resumed = false

    func resumeIfNeeded(_ body: () -> Void) {
        lock.lock()
        defer { lock.unlock() }

        guard resumed == false else { return }
        resumed = true
        body()
    }
}

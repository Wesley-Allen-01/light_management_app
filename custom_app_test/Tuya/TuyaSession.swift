import CryptoKit
import Foundation
import Network

/// An open, encrypted connection to one bulb.
final class TuyaSession {
    private static let port: NWEndpoint.Port = 6668

    private let connection: NWConnection
    private var key: SymmetricKey
    private var sequence: UInt32 = 1

    /// Connects and agrees on a session key. Fails if the device at `address` has a different local key.
    static func open(address: String, localKey: String, timeout: Duration = .seconds(3)) async throws -> TuyaSession {
        let session = TuyaSession(address: address, localKey: localKey)
        do {
            try await session.withDeadline(timeout) {
                try await session.connect()
                try await session.agreeOnKey()
            }
            return session
        } catch {
            session.close()
            throw error
        }
    }

    private init(address: String, localKey: String) {
        key = SymmetricKey(data: Data(localKey.utf8))
        connection = NWConnection(host: NWEndpoint.Host(address), port: Self.port, using: .tcp)
    }

    deinit { connection.cancel() }

    func close() { connection.cancel() }

    /// Sends a message and returns the payload of the bulb's answer to it.
    func request(_ command: TuyaFrame.Command, payload: Data) async throws -> Data {
        try await withDeadline(.seconds(3)) {
            try await send(command, payload: payload)
            return try await receive(command.rawValue)
        }
    }

    private func connect() async throws {
        let (states, continuation) = AsyncStream.makeStream(of: NWConnection.State.self)
        connection.stateUpdateHandler = { continuation.yield($0) }
        defer { connection.stateUpdateHandler = nil }
        connection.start(queue: .main)
        for await state in states {
            switch state {
            case .ready: return
            case .failed, .cancelled: throw TuyaError.cannotConnect
            // Includes waiting while iOS asks for permission to use the local network.
            default: continue
            }
        }
        throw TuyaError.cannotConnect
    }

    private func agreeOnKey() async throws {
        let localKey = key
        let ourNonce = Data((0..<16).map { _ in UInt8.random(in: .min ... .max) })
        try await send(.sessionStart, payload: ourNonce)

        let answer = try await receive(TuyaFrame.Command.sessionResponse.rawValue)
        guard answer.count >= 48 else { throw TuyaError.badResponse }
        let theirNonce = Data(answer.prefix(16))
        guard HMAC<SHA256>.isValidAuthenticationCode(
            answer.dropFirst(16).prefix(32), authenticating: ourNonce, using: localKey
        ) else { throw TuyaError.badResponse }

        let proof = Data(HMAC<SHA256>.authenticationCode(for: theirNonce, using: localKey))
        try await send(.sessionFinish, payload: proof)
        key = try Self.sessionKey(localKey: localKey, ourNonce: ourNonce, theirNonce: theirNonce)
    }

    static func sessionKey(localKey: SymmetricKey, ourNonce: Data, theirNonce: Data) throws -> SymmetricKey {
        let mixed = Data(zip(ourNonce, theirNonce).map { $0 ^ $1 })
        let nonce = try AES.GCM.Nonce(data: ourNonce.prefix(12))
        return SymmetricKey(data: try AES.GCM.seal(mixed, using: localKey, nonce: nonce).ciphertext)
    }

    private func send(_ command: TuyaFrame.Command, payload: Data) async throws {
        let data = try TuyaFrame.encode(command, payload: payload, sequence: sequence, key: key)
        sequence += 1
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            connection.send(content: data, completion: .contentProcessed { error in
                if let error { continuation.resume(throwing: error) } else { continuation.resume() }
            })
        }
    }

    /// Reads until the wanted message arrives. Bulbs also send status reports nobody asked for.
    private func receive(_ command: UInt32) async throws -> Data {
        while true {
            let header = try await read(TuyaFrame.headerLength)
            let body = try await read(TuyaFrame.bodyLength(header: header))
            let frame = try TuyaFrame.decode(header: header, body: body, key: key)
            if frame.command == command { return frame.payload }
        }
    }

    private func read(_ count: Int) async throws -> Data {
        try await withCheckedThrowingContinuation { continuation in
            connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                if let data, data.count == count {
                    continuation.resume(returning: data)
                } else {
                    continuation.resume(throwing: error ?? TuyaError.cannotConnect)
                }
            }
        }
    }

    /// Closes the connection when time runs out, which makes any pending read or send fail.
    private func withDeadline<T>(_ timeout: Duration, _ work: () async throws -> T) async throws -> T {
        let connection = connection
        let watchdog = Task {
            try await Task.sleep(for: timeout)
            connection.cancel()
        }
        defer { watchdog.cancel() }
        return try await work()
    }
}

import CryptoKit
import Foundation

/// One message in version 3.5 of Tuya's local protocol. The layout and the pairing steps follow
/// the open-source tinytuya project (https://github.com/jasonacox/tinytuya).
///
///     prefix 4 | zero 2 | sequence 4 | command 4 | length 4 | nonce 12 | ciphertext | tag 16 | suffix 4
///
/// The payload is sealed with AES-GCM, which also authenticates the header after the prefix.
struct TuyaFrame {
    enum Command: UInt32 {
        case sessionStart = 3
        case sessionResponse = 4
        case sessionFinish = 5
        case control = 13
        case query = 16
    }

    static let headerLength = 18
    private static let prefix = Data([0x00, 0x00, 0x66, 0x99])
    private static let suffix = Data([0x00, 0x00, 0x99, 0x66])
    private static let sealOverhead = 12 + 16
    /// Far above any real message. Stops a corrupt length from asking for a huge read.
    private static let maximumLength = 8192

    let command: UInt32
    let payload: Data

    static func encode(
        _ command: Command, payload: Data, sequence: UInt32, key: SymmetricKey, nonce: AES.GCM.Nonce = .init()
    ) throws -> Data {
        var header = Data([0, 0])
        header.append(bigEndian: sequence)
        header.append(bigEndian: command.rawValue)
        header.append(bigEndian: UInt32(payload.count + sealOverhead))
        let box = try AES.GCM.seal(payload, using: key, nonce: nonce, authenticating: header)
        return prefix + header + Data(nonce) + box.ciphertext + box.tag + suffix
    }

    /// How many bytes follow the header, including the suffix.
    static func bodyLength(header: Data) throws -> Int {
        let header = Data(header)
        guard header.count == headerLength, header.prefix(4) == prefix else { throw TuyaError.badResponse }
        let length = Int(header.bigEndianUInt32(at: 14))
        guard length >= sealOverhead, length <= maximumLength else { throw TuyaError.badResponse }
        return length + suffix.count
    }

    /// Opens a message from a bulb. Throws if the bulb reports an error or used a different key.
    static func decode(header: Data, body: Data, key: SymmetricKey) throws -> TuyaFrame {
        let header = Data(header)
        guard body.count == (try bodyLength(header: header)), body.suffix(4) == suffix else {
            throw TuyaError.badResponse
        }
        let box = try AES.GCM.SealedBox(combined: body.dropLast(4))
        let opened = Data(try AES.GCM.open(box, using: key, authenticating: header.dropFirst(4)))
        // Bulbs put a four-byte result code first. Zero means success.
        guard opened.count >= 4 else { throw TuyaError.badResponse }
        guard opened.bigEndianUInt32(at: 0) == 0 else { throw TuyaError.refused }
        return TuyaFrame(command: header.bigEndianUInt32(at: 10), payload: Data(opened.dropFirst(4)))
    }
}

enum TuyaError: Error {
    case cannotConnect
    case badResponse
    case refused
}

extension Data {
    fileprivate mutating func append(bigEndian value: UInt32) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }

    fileprivate func bigEndianUInt32(at offset: Int) -> UInt32 {
        dropFirst(offset).prefix(4).reduce(0) { $0 << 8 | UInt32($1) }
    }
}

import CommonCrypto
import CryptoKit
import Foundation

/// The code friends share to study together online, and the keys that come from it.
///
/// Everything a group sends is sealed on the Mac with a key made from the code, so the relay
/// only ever passes along bytes it can't read. The relay learns a room number made from the
/// code too, never the code itself. Both come out of a slow key derivation, so working
/// backwards from a room number to its code means billions of slow guesses.
enum GroupCode {
    /// Letters and digits without I, L, O and U, so a code read aloud or typed by hand survives.
    static let alphabet = Array("0123456789ABCDEFGHJKMNPQRSTVWXYZ")
    /// 8 characters of 32 kinds: about a trillion codes.
    static let length = 8
    static let rounds: UInt32 = 120_000

    struct Keys {
        /// What the relay calls the room: 64 hex characters.
        let room: String
        let key: SymmetricKey
    }

    /// A fresh code, shown as XXXX-XXXX.
    static func generate() -> String {
        var generator = SystemRandomNumberGenerator()
        let characters = (0..<length).map { _ in alphabet[Int(generator.next(upperBound: UInt32(alphabet.count)))] }
        return format(String(characters))
    }

    /// A typed code, tidied: case, spaces and dashes don't matter, and O, I and L read as
    /// 0, 1 and 1. Nil unless it comes to 8 good characters.
    static func normalize(_ typed: String) -> String? {
        var characters: [Character] = []
        for character in typed.uppercased() {
            switch character {
            case " ", "-", "\t", "\n": continue
            case "O": characters.append("0")
            case "I", "L": characters.append("1")
            default:
                guard alphabet.contains(character) else { return nil }
                characters.append(character)
            }
        }
        guard characters.count == length else { return nil }
        return format(String(characters))
    }

    private static func format(_ bare: String) -> String {
        "\(bare.prefix(length / 2))-\(bare.suffix(length / 2))"
    }

    /// What a code opens. The same code makes a different room and key for each, so a crew
    /// and a study group never share a room.
    enum Purpose: String, Sendable {
        case group = "pomofocus-group-v1"
        case crew = "pomofocus-crew-v1"
    }

    /// The room and key for a code from `normalize` or `generate`. Takes a moment on purpose.
    static func keys(for code: String, purpose: Purpose = .group) -> Keys {
        let password = Array(code.replacingOccurrences(of: "-", with: "").utf8)
        let salt = Array(purpose.rawValue.utf8)
        var derived = [UInt8](repeating: 0, count: 64)
        let status = password.withUnsafeBufferPointer { passwordBytes in
            passwordBytes.withMemoryRebound(to: Int8.self) { passwordChars in
                CCKeyDerivationPBKDF(
                    CCPBKDFAlgorithm(kCCPBKDF2), passwordChars.baseAddress, passwordChars.count,
                    salt, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), rounds,
                    &derived, derived.count
                )
            }
        }
        precondition(status == kCCSuccess, "key derivation failed")
        let key = SymmetricKey(data: derived[0..<32])
        let room = SHA256.hash(data: derived[32..<64]).map { String(format: "%02x", $0) }.joined()
        return Keys(room: room, key: key)
    }

    static func seal(_ plain: Data, with key: SymmetricKey) throws -> Data {
        guard let combined = try AES.GCM.seal(plain, using: key).combined else { throw CryptoKitError.incorrectParameterSize }
        return combined
    }

    static func open(_ sealed: Data, with key: SymmetricKey) throws -> Data {
        try AES.GCM.open(AES.GCM.SealedBox(combined: sealed), using: key)
    }
}

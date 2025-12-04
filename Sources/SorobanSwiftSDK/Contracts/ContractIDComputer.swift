//
//  ContractIDComputer.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation
import CryptoKit

// MARK: - Base32 Alphabet (RFC4648)
private let base32Alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
private let base32Lookup: [Character: UInt8] = {
    var dict = [Character: UInt8]()
    for (i, c) in base32Alphabet.enumerated() { dict[c] = UInt8(i) }
    return dict
}()

// MARK: - Bit-perfect Base32 Decoder for Stellar StrKey
private func base32DecodeStellar(_ str: String) -> Data? {
    let chars = Array(str.uppercased().filter { $0 != "=" && !$0.isWhitespace })
    var bits: UInt64 = 0
    var bitCount = 0
    var output = Data()
    for c in chars {
        guard let val = base32Lookup[c] else { return nil }
        bits = (bits << 5) | UInt64(val)
        bitCount += 5
        while bitCount >= 8 {
            bitCount -= 8
            output.append(UInt8((bits >> UInt64(bitCount)) & 0xFF))
        }
    }
    // Stellar drops leftover bits — do not append incomplete byte
    return output
}

// MARK: - Base32 Encoder
private func base32Encode(_ data: Data) -> String {
    var out = ""
    var buffer: UInt64 = 0
    var bitsLeft = 0
    for b in data {
        buffer = (buffer << 8) | UInt64(b)
        bitsLeft += 8
        while bitsLeft >= 5 {
            bitsLeft -= 5
            out.append(base32Alphabet[Int((buffer >> UInt64(bitsLeft)) & 0x1F)])
        }
    }
    if bitsLeft > 0 {
        out.append(base32Alphabet[Int((buffer << UInt64(5 - bitsLeft)) & 0x1F)])
    }
    return out
}

// MARK: - CRC16-XModem (little-endian storage)
private func crc16XModem(_ data: Data) -> UInt16 {
    var crc: UInt16 = 0x0000
    for byte in data {
        crc ^= UInt16(byte) << 8
        for _ in 0..<8 {
            crc = (crc & 0x8000 != 0) ? (crc << 1) ^ 0x1021 : (crc << 1)
        }
    }
    return crc & 0xFFFF
}

private func appendChecksum(_ payload: Data) -> Data {
    let crc = crc16XModem(payload)
    var d = payload
    d.append(UInt8(crc & 0xFF))       // low byte first (little-endian)
    d.append(UInt8((crc >> 8) & 0xFF))
    return d
}

// ============================================================
// IMPORTANT: StrKey version bytes are stored *shifted left by 3*
// ============================================================
fileprivate enum StrKeyVersion: UInt8 {
    case ed25519PublicKey = 48      // 6 << 3 -> 0x30
    case ed25519SecretSeed = 144    // 18 << 3 -> 0x90
    case contractID = 16            // 2 << 3 -> 0x10
}

// MARK: - StrKey Decoder
public struct StrKeyDecoder {
    /// Decode a Stellar public key ("G...") -> 32-byte ed25519 public key.
    public static func decodeStellarAccountPublicKey(_ str: String) -> Data? {
        guard let raw = base32DecodeStellar(str), raw.count == 35 else { return nil }

        // Version byte check — must use shifted value (e.g. 6 << 3 == 0x30)
        guard raw[0] == StrKeyVersion.ed25519PublicKey.rawValue else { return nil }

        let key = raw[1..<33]
        let crcStored = UInt16(raw[33]) | (UInt16(raw[34]) << 8) // little-endian
        guard crc16XModem(raw[0..<33]) == crcStored else { return nil }

        return Data(key)
    }

    /// Decode a Stellar secret seed ("S...") -> 32-byte seed.
    public static func decodeStellarSecretSeed(_ str: String) -> Data? {
        guard let raw = base32DecodeStellar(str), raw.count == 35 else { return nil }
        guard raw[0] == StrKeyVersion.ed25519SecretSeed.rawValue else { return nil }

        let seed = raw[1..<33]
        let crcStored = UInt16(raw[33]) | (UInt16(raw[34]) << 8)
        guard crc16XModem(raw[0..<33]) == crcStored else { return nil }

        return Data(seed)
    }

    /// Decode a StrKey contract ID ("AL...") -> 32-byte contract id.
    public static func decodeContractID(_ str: String) -> Data? {
        guard let raw = base32DecodeStellar(str), raw.count == 35 else { return nil }
        guard raw[0] == StrKeyVersion.contractID.rawValue else { return nil }

        let cid = raw[1..<33]
        let crcStored = UInt16(raw[33]) | (UInt16(raw[34]) << 8)
        guard crc16XModem(raw[0..<33]) == crcStored else { return nil }

        return Data(cid)
    }
}

// MARK: - StrKey Encoder
public struct StrKeyEncoder {
    public static func encodeAccountPublicKey(_ pub32: Data) -> String {
        precondition(pub32.count == 32)
        let payload = Data([StrKeyVersion.ed25519PublicKey.rawValue]) + pub32
        return base32Encode(appendChecksum(payload))
    }

    public static func encodeSecretSeed(_ seed32: Data) -> String {
        precondition(seed32.count == 32)
        let payload = Data([StrKeyVersion.ed25519SecretSeed.rawValue]) + seed32
        return base32Encode(appendChecksum(payload))
    }

    public static func encodeContractID(_ cid32: Data) -> String {
        precondition(cid32.count == 32)
        let payload = Data([StrKeyVersion.contractID.rawValue]) + cid32
        return base32Encode(appendChecksum(payload))
    }
}

// MARK: - ContractID Computer
public struct ContractIDComputer {
    public static func computeSaltedContractID(creatorPublicKey: Data, salt: Data) -> Data {
        precondition(creatorPublicKey.count == 32 && salt.count == 32)
        var buffer = Data([0x00])
        buffer.append(creatorPublicKey)
        buffer.append(salt)
        return Data(SHA256.hash(data: buffer))
    }

    public static func encodeToStrKey(_ contractID: Data) -> String {
        return StrKeyEncoder.encodeContractID(contractID)
    }
}


/* Quick example for how to integrate with your TransactionBuilder (pseudo):

// 1) ask your TransactionBuilder to produce the transaction hash (32 bytes)
// let txHash = builder.computeTransactionHash(tx, networkPassphrase: "Test SDF Network ; September 2015")

// 2) sign using the seed (decoded earlier)
// let signature = try Ed25519Signer.sign(message: txHash, seed: secretKeyData)

// 3) compute hint from public key
// let pub = Ed25519Signer.publicKey(fromSeed: secretKeyData)!
// let hint = Ed25519Signer.signatureHint(fromPublicKey: pub)

// 4) construct DecoratedSignature with `hint` and `signature` and append to envelope.signatures

// 5) encode the envelope to XDR (base64) and submit
*/


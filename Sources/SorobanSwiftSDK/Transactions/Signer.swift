//
//  Signer.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/18/25.
//

import Foundation
import CryptoKit

/// Lightweight Ed25519 helper (wraps the signing/key derivation).
/// Implementation uses CryptoKit's Curve25519.Signing.PrivateKey currently;
/// if you later swap to a different Ed25519 implementation, update this struct.
public struct Ed25519Signer {
    public init() {}

    /// Derive a 32-byte public key from a 32-byte seed.
    /// Returns nil if seed length is not 32 or key construction fails.
    public static func publicKey(fromSeed seed32: Data) -> Data? {
        guard seed32.count == 32 else { return nil }
        // CryptoKit's Curve25519.Signing.PrivateKey accepts a 32-byte rawRepresentation.
        // Note: keep this wrapper so you can later replace with a pure Ed25519 lib.
        guard let priv = try? Curve25519.Signing.PrivateKey(rawRepresentation: seed32) else { return nil }
        return priv.publicKey.rawRepresentation
    }

    /// Sign a message with a 32-byte seed. Returns 64-byte signature.
    public static func sign(message: Data, seed seed32: Data) throws -> Data {
        guard seed32.count == 32 else { throw SigningError.invalidSeedLength }
        let priv = try Curve25519.Signing.PrivateKey(rawRepresentation: seed32)
        let sig = try priv.signature(for: message)
        return sig
    }

    public static func signatureHint(fromPublicKey pub32: Data) -> Data {
        if pub32.count >= 4 {
            return pub32.suffix(4)
        } else {
            return Data(repeating: 0, count: 4)
        }
    }

    public enum SigningError: Error {
        case invalidSeedLength
    }
}

public struct Signer {

public init() {}

/// Sign a transaction using a raw 32-byte Ed25519 private key (seed).
/// Produces a properly encoded TransactionEnvelope XDR (base64).
public func sign(
    transaction: Transaction,
    privateKey: Data,
    publicKey: Data,
    networkPassphrase: String = "Test SDF Network ; September 2015"
) throws -> String {

    precondition(privateKey.count == 32, "Private key must be 32-byte Ed25519 seed")
    precondition(publicKey.count == 32, "Public key must be 32 bytes")

    // 1️⃣ Compute networkId (SHA256 of passphrase)
    let networkId = SHA256Helper.hash(Data(networkPassphrase.utf8))

    // 2️⃣ XDR-encode the Transaction itself (no TaggedTransaction)
    let writer = XDRWriter()
    try transaction.xdrEncode(to: writer)
    let txXDR = writer.data

    // 3️⃣ Payload: networkId + txXDR
    var payload = Data()
    payload.append(networkId)
    payload.append(txXDR)

    // 4️⃣ SHA256(payload)
    let txHash = SHA256Helper.hash(payload)

    // 5️⃣ Ed25519 sign the txHash
    let signature = try Ed25519Signer.sign(
        message: txHash,
        seed: privateKey
    )

    // 6️⃣ Signature hint (last 4 bytes of public key)
    let hint = Data(publicKey.suffix(4))

    let decorated = DecoratedSignature(
        hint: hint,
        signature: signature
    )

    // 7️⃣ Use YOUR helper to encode a V1 envelope
    let envelopeData = try TransactionEnvelope.encodeV1Envelope(
        tx: transaction,
        signatures: [decorated]
    )

    // 8️⃣ Return base64
    return envelopeData.base64EncodedString()
}

}

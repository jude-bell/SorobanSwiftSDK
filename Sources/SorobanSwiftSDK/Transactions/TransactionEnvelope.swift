//
//  TransactionEnvelope.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/18/25.
//

import Foundation

// =============================================================
// MARK: - Envelope Type Enum
// =============================================================
public enum EnvelopeType: Int32 {
    case txV0      = 0
    case tx        = 1   // <— THIS MUST BE 1
    case txFeeBump = 2
}

// =============================================================
// MARK: - DecoratedSignature
// =============================================================
public struct DecoratedSignature: XDRCodable {
    public let hint: Data       // 4 bytes
    public let signature: Data  // ed25519 signature (64 bytes)

    public init(hint: Data, signature: Data) {
        precondition(hint.count == 4, "signature hint must be 4 bytes")
        self.hint = hint
        self.signature = signature
    }

    public init(from reader: XDRReader) throws {
        self.hint = try reader.readFixedOpaque(length: 4)
        self.signature = try reader.readVarOpaque()
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeFixedOpaque(hint)
        writer.writeVarOpaque(signature)
    }
}

// =============================================================
// MARK: - TransactionV1Envelope (THE ONLY ONE SOROBAN USES)
// =============================================================
public struct TransactionV1Envelope: XDRCodable {
    public let tx: Transaction
    public let signatures: [DecoratedSignature]

    public init(tx: Transaction, signatures: [DecoratedSignature]) {
        self.tx = tx
        self.signatures = signatures
    }

    public init(from reader: XDRReader) throws {
        self.tx = try Transaction(from: reader)

        let count = try reader.readUInt32()
        var sigs: [DecoratedSignature] = []
        sigs.reserveCapacity(Int(count))

        for _ in 0..<count {
            sigs.append(try DecoratedSignature(from: reader))
        }

        self.signatures = sigs
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        try tx.xdrEncode(to: writer)

        writer.writeUInt32(UInt32(signatures.count))
        for sig in signatures {
            try sig.xdrEncode(to: writer)
        }
    }
}

// =============================================================
// MARK: - TransactionEnvelope (Soroban ONLY)
// =============================================================
public enum TransactionEnvelope {

    case v1(TransactionV1Envelope)

    // ---------------------------------------------------------
    // MARK: Decode from XDR
    // ---------------------------------------------------------
    public static func decode(from data: Data) throws -> TransactionEnvelope {
        let reader = XDRReader(data: data)

        let typeRaw = try reader.readInt32()
        guard let type = EnvelopeType(rawValue: typeRaw) else {
            throw XDRError.decodeFailure("Unknown envelope type \(typeRaw)")
        }

        switch type {
        case .tx:
            // Supported — normal v1 envelope
            return .v1(try TransactionV1Envelope(from: reader))

        case .txV0, .txFeeBump:
            // Not supported by your SDK — fail cleanly
            throw XDRError.decodeFailure("Unsupported envelope type: \(type)")
        }
    }

    // ---------------------------------------------------------
    // MARK: Encode to XDR
    // ---------------------------------------------------------
    public func encode() throws -> Data {
        let writer = XDRWriter()

        switch self {
        case .v1(let env):
            writer.writeInt32(EnvelopeType.tx.rawValue)
            try env.xdrEncode(to: writer)
        }

        return writer.data
    }

    // ---------------------------------------------------------
    // MARK: Convenience helper — always V1 for Soroban
    // ---------------------------------------------------------
    public static func encodeV1Envelope(
        tx: Transaction,
        signatures: [DecoratedSignature]
    ) throws -> Data {
        let writer = XDRWriter()
        writer.writeInt32(EnvelopeType.tx.rawValue)

        let env = TransactionV1Envelope(tx: tx, signatures: signatures)
        try env.xdrEncode(to: writer)

        return writer.data
    }
}


//
//  XDRTypes.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/18/25.
//

import Foundation
import CryptoKit

// MARK: - Small enums / discriminants used in Soroban XDR

/// ContractIDPreimage variants: `fromAddress` (address + salt) is the canonical Soroban variant.
public enum ContractIDPreimageType: Int32 {
    case fromAddress = 0 // CONTRACT_ID_PREIMAGE_FROM_ADDRESS
    // other variants omitted
}

public enum HostFunctionType: Int32 {
    case uploadContractWasm = 0
    case createContract = 1
    case invokeContract = 2
}

// Minimal MuxedAccount for XDR (classic ed25519 only for now)
public enum MuxedAccount: XDRCodable {
    case ed25519(Data) // 32-byte public key

    public init(from reader: XDRReader) throws {
        let typeRaw = try reader.readInt32()
        switch typeRaw {
        case 0:
            let key = try reader.readFixedOpaque(length: 32)
            self = .ed25519(key)
        default:
            throw XDRError.decodeFailure("Unsupported MuxedAccount type: \(typeRaw)")
        }
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        switch self {
        case .ed25519(let key):
            writer.writeInt32(0) // discriminant KEY_TYPE_ED25519
            writer.writeFixedOpaque(key)
        }
    }
}

// MARK: - SCAddress (only account-ed25519 variant supported here)

public struct SCAddressAccount: XDRCodable {
    public let publicKey: Data // 32-byte ed25519

    public init(publicKey: Data) {
        precondition(publicKey.count == 32, "ed25519 public key must be 32 bytes")
        self.publicKey = publicKey
    }

    public var ed25519PublicKey: Data { publicKey }

    /// Return a MuxedAccount wrapper (classic ed25519)
    public var muxed: MuxedAccount { .ed25519(publicKey) }

    public init(from reader: XDRReader) throws {
        // When reading an SCAddressAccount alone (not as part of a union), assume fixed 32 bytes.
        let d = try reader.readFixedOpaque(length: 32)
        self.publicKey = d
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        // When serializing an SCAddressAccount standalone, we write the raw 32-byte key.
        // If used as the transaction source account, you should prefer writing the MuxedAccount wrapper.
        writer.writeFixedOpaque(publicKey)
    }
}

// MARK: - ContractIDPreimage (FROM_ADDRESS / address + salt)

public struct ContractIDPreimageFromAddress: XDRCodable {
    public let address: MuxedAccount
    public let salt: Data // 32 bytes

    public init(address: MuxedAccount, salt: Data) {
        precondition(salt.count == 32, "salt must be 32 bytes")
        self.address = address
        self.salt = salt
    }

    /// Convenience init from SCAddressAccount
    public init(creator: SCAddressAccount, salt: Data) {
        precondition(salt.count == 32, "salt must be 32 bytes")
        self.address = .ed25519(creator.publicKey)
        self.salt = salt
    }

    public init(from reader: XDRReader) throws {
        // When decoding a ContractIDPreimageFromAddress that was encoded as: (disc=0) + address + salt,
        // the discriminant may be read by the caller; here we assume the discriminant has already been handled
        // when constructing this type via the surrounding union decoding. To be robust, callers may choose
        // to read the discriminant first and then call this init; however for convenience we support reading
        // either way if a discriminant appears next.
        // We'll *not* try to be too clever here — expect the caller (ContractIDPreimage union) to handle the disc.
        self.address = try MuxedAccount(from: reader)
        self.salt = try reader.readFixedOpaque(length: 32)
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        // Write address then salt (address is a MuxedAccount encoding)
        try writer.write(address)
        writer.writeFixedOpaque(salt)
    }

    /// Canonical raw preimage used for hashing/contract-id derivation:
    /// 0x00 (type byte) || address_raw_bytes (account key, 32) || salt (32)
    /// NOTE: Many reference implementations use the address's underlying ed25519 key for hashing.
    public func rawPreimageForHash() -> Data {
        var data = Data()
        data.append(0x00) // type byte for "from address" salted preimage
        switch address {
        case .ed25519(let key):
            data.append(key)
        }
        data.append(salt)
        return data
    }
}

// Small wrapper that represents the ContractID preimage union (we only implement the fromAddress arm)
public enum ContractIDPreimage: XDRCodable {
    case fromAddress(ContractIDPreimageFromAddress)

    public init(from reader: XDRReader) throws {
        let disc = try reader.readInt32()
        switch disc {
        case ContractIDPreimageType.fromAddress.rawValue:
            let addr = try ContractIDPreimageFromAddress(from: reader)
            self = .fromAddress(addr)
        default:
            throw XDRError.decodeFailure("Unsupported ContractIDPreimage discriminant: \(disc)")
        }
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        switch self {
        case .fromAddress(let v):
            writer.writeInt32(ContractIDPreimageType.fromAddress.rawValue)
            try v.xdrEncode(to: writer)
        }
    }
}

// MARK: - ContractExecutable (only wasmHash variant implemented)

public struct ContractExecutableWasmHash: XDRCodable {
    public let wasmHash: Data // 32 bytes

    public init(wasmHash: Data) {
        precondition(wasmHash.count == 32, "wasmHash must be 32 bytes")
        self.wasmHash = wasmHash
    }

    public init(from reader: XDRReader) throws {
        let disc = try reader.readInt32()
        guard disc == 0 else {
            throw XDRError.decodeFailure("unexpected ContractExecutable discriminant: \(disc)")
        }
        self.wasmHash = try reader.readFixedOpaque(length: 32)
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeInt32(0) // discriminant: WASM_HASH
        writer.writeFixedOpaque(wasmHash)
    }
}

// MARK: - HostFunction types we need

public struct HostFunctionUploadWasm: XDRCodable {
    public let wasm: Data

    public init(wasm: Data) {
        self.wasm = wasm
    }

    public init(from reader: XDRReader) throws {
        self.wasm = try reader.readVarOpaque()
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeVarOpaque(wasm)
    }
}

public struct HostFunctionCreateContract: XDRCodable {
    public let preimage: ContractIDPreimage
    public let executable: ContractExecutableWasmHash

    public init(preimage: ContractIDPreimage, executable: ContractExecutableWasmHash) {
        self.preimage = preimage
        self.executable = executable
    }

    public init(from reader: XDRReader) throws {
        self.preimage = try ContractIDPreimage(from: reader)
        self.executable = try ContractExecutableWasmHash(from: reader)
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        try preimage.xdrEncode(to: writer)
        try executable.xdrEncode(to: writer)
    }
}

// --- Add this struct for invoke-contract payload ---

public struct HostFunctionInvokeContract: XDRCodable {
    public let contractID: Data    // 32 bytes
    public let functionName: String
    public let args: [ScVal]

    public init(contractID: Data, functionName: String, args: [ScVal]) {
        precondition(contractID.count == 32, "contractID must be 32 bytes")
        self.contractID = contractID
        self.functionName = functionName
        self.args = args
    }

    public init(from reader: XDRReader) throws {
        // contractID
        self.contractID = try reader.readFixedOpaque(length: 32)

        // function name
        self.functionName = try reader.readString()

        // decode args
        let count = try reader.readUInt32()
        var arr: [ScVal] = []
        for _ in 0..<count {
            let blob = try reader.readVarOpaque()
            let (val, _) = try XDRCoder.decode(blob)
            arr.append(val)
        }
        self.args = arr
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        // contractID (fixed-opaque 32)
        writer.writeFixedOpaque(contractID)

        // function name
        writer.writeString(functionName)

        // args vector
        writer.writeUInt32(UInt32(args.count))
        for arg in args {
            let encoded = XDRCoder.encode(arg)   // encode ScVal here
            writer.writeVarOpaque(encoded)
        }
    }
}

public enum HostFunction: XDRCodable {
    case uploadWasm(HostFunctionUploadWasm)
    case createContract(HostFunctionCreateContract)
    case invokeContract(HostFunctionInvokeContract)

    public func xdrEncode(to writer: XDRWriter) throws {
        switch self {
        case .uploadWasm(let u):
            writer.writeInt32(HostFunctionType.uploadContractWasm.rawValue)
            try u.xdrEncode(to: writer)

        case .createContract(let c):
            writer.writeInt32(HostFunctionType.createContract.rawValue)
            try c.xdrEncode(to: writer)

        case .invokeContract(let ic):
            writer.writeInt32(HostFunctionType.invokeContract.rawValue)
            try ic.xdrEncode(to: writer)
        }
    }

    public init(from reader: XDRReader) throws {
        let disc = try reader.readInt32()

        switch disc {
        case HostFunctionType.uploadContractWasm.rawValue:
            let v = try HostFunctionUploadWasm(from: reader)
            self = .uploadWasm(v)

        case HostFunctionType.createContract.rawValue:
            let v = try HostFunctionCreateContract(from: reader)
            self = .createContract(v)

        case HostFunctionType.invokeContract.rawValue:
            let v = try HostFunctionInvokeContract(from: reader)
            self = .invokeContract(v)

        default:
            throw XDRError.decodeFailure("Unknown HostFunction type \(disc)")
        }
    }
}

public extension HostFunction {
    static func placeholder() -> HostFunction {
        let dummy = HostFunctionInvokeContract(
            contractID: Data(repeating: 0, count: 32),
            functionName: "",
            args: []
        )
        return .invokeContract(dummy)
    }
}

// MARK: - Memo + Preconditions (required by Transaction XDR ordering)

public enum MemoType: Int32 {
    case none = 0
    case text = 1
    case id = 2
    case hash = 3
    case returnHash = 4
}

public enum PreconditionsType: Int32 {
    case v0 = 0
    // other variants omitted for brevity
}

/// Minimal Memo union (we support none and text)
public enum Memo: XDRCodable {
    case none
    case text(Data) // up to 28 bytes

    public init(from reader: XDRReader) throws {
        let disc = try reader.readInt32()
        switch disc {
        case MemoType.none.rawValue:
            self = .none
        case MemoType.text.rawValue:
            let txt = try reader.readVarOpaque()
            self = .text(txt)
        default:
            throw XDRError.decodeFailure("Unsupported Memo discriminant: \(disc)")
        }
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        switch self {
        case .none:
            writer.writeInt32(MemoType.none.rawValue)
        case .text(let data):
            writer.writeInt32(MemoType.text.rawValue)
            if data.count > 28 {
                throw XDRError.encodeFailure("Memo text too long (max 28 bytes)")
            }
            writer.writeVarOpaque(data)
        }
    }
}

/// Minimal Preconditions union: we encode the v0 discriminant (no content)
public enum Preconditions: XDRCodable {
    case v0

    public init(from reader: XDRReader) throws {
        let disc = try reader.readInt32()
        switch disc {
        case PreconditionsType.v0.rawValue:
            self = .v0
        default:
            throw XDRError.decodeFailure("Unsupported Preconditions disc: \(disc)")
        }
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeInt32(PreconditionsType.v0.rawValue)
        // v0 has no additional content
    }
}

// MARK: - InvokeHostFunctionOp and Operation wrapper

/// InvokeHostFunctionOp (as in official XDR):
/// struct InvokeHostFunctionOp {
///   opaque hostFunction<>;    // hostFunction XDR bytes
///   SorobanAuthorizationEntry auth<>; // we write empty by default
/// }
public struct InvokeHostFunctionOp: XDRCodable {
    public let hostFunctionXDR: Data
    public let auth: [Data] // minimal: raw XDR blobs per auth entry

    public init(hostFunctionXDR: Data, auth: [Data] = []) {
        self.hostFunctionXDR = hostFunctionXDR
        self.auth = auth
    }

    public init(from reader: XDRReader) throws {
        self.hostFunctionXDR = try reader.readVarOpaque()
        let authCount = try reader.readUInt32()
        var a: [Data] = []
        for _ in 0..<authCount {
            let entry = try reader.readVarOpaque()
            a.append(entry)
        }
        self.auth = a
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeVarOpaque(hostFunctionXDR)
        writer.writeUInt32(UInt32(auth.count))
        for e in auth {
            writer.writeVarOpaque(e)
        }
    }
}

/// Operation wrapper: minimal op that only supports InvokeHostFunction
public struct OperationInvokeHostFunction: XDRCodable {
    // we model the op-level optional source by always omitting (use transaction source)
    public let op: InvokeHostFunctionOp

    public init(op: InvokeHostFunctionOp) {
        self.op = op
    }

    public init(from reader: XDRReader) throws {
        throw XDRError.decodeFailure("OperationInvokeHostFunction decoding not implemented")
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        // Operation::sourceAccount is encoded as an optional (a boolean then content if present).
        // We always omit per-op sourceAccount (use transaction source), so write 0.
        writer.writeBool(false)

        // OperationBody union discriminant for INVOKE_HOST_FUNCTION is 24
        writer.writeInt32(24)

        // Now encode the InvokeHostFunctionOp
        try op.xdrEncode(to: writer)
    }
}

// MARK: - Minimal Transaction structure (unsigned) - Soroban-ready

public struct Transaction: XDRCodable {
    public let sourceAccount: MuxedAccount
    public let fee: UInt32
    public let seqNum: Int64
    public let preconditions: Preconditions
    public let memo: Memo
    public let operations: [OperationInvokeHostFunction]

    public init(
        sourceAccount: MuxedAccount,
        fee: UInt32,
        seqNum: Int64,
        preconditions: Preconditions = .v0,
        memo: Memo = .none,
        operations: [OperationInvokeHostFunction]
    ) {
        self.sourceAccount = sourceAccount
        self.fee = fee
        self.seqNum = seqNum
        self.preconditions = preconditions
        self.memo = memo
        self.operations = operations
    }

    public init(from reader: XDRReader) throws {
        // Decoding transaction from XDR is not implemented here.
        throw XDRError.decodeFailure("Transaction.init(from:) not implemented")
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        // 1) sourceAccount (MuxedAccount union)
        try writer.write(sourceAccount)

        // 2) fee (uint32)
        writer.writeUInt32(fee)

        // 3) seqNum (int64)
        writer.writeInt64(seqNum)

        // 4) preconditions
        try preconditions.xdrEncode(to: writer)

        // 5) memo
        try memo.xdrEncode(to: writer)

        // 6) operations: write count then each operation
        writer.writeUInt32(UInt32(operations.count))
        for op in operations {
            try op.xdrEncode(to: writer)
        }

        // 7) extensions (uint32 zero)
        writer.writeUInt32(0)
    }
}

// -----------------------------
// Minimal Soroban XDR helpers
// -----------------------------

/// LedgerFootprint: two vectors (readOnly<LedgerKey>, readWrite<LedgerKey>)
/// For now we encode empty vectors (no ledger keys). This is valid but
/// means the transaction footprint is empty. SimulateTransaction will
/// recommend a proper footprint if needed.
public struct LedgerFootprint: XDRCodable {
    public let readOnly: [Data]   // placeholder LedgerKey byte blobs (we use raw bytes to keep simple)
    public let readWrite: [Data]

    public init(readOnly: [Data] = [], readWrite: [Data] = []) {
        self.readOnly = readOnly
        self.readWrite = readWrite
    }

    public init(from reader: XDRReader) throws {
        let roCount = Int(try reader.readUInt32())
        var ro: [Data] = []
        for _ in 0..<roCount {
            let blob = try reader.readVarOpaque()
            ro.append(blob)
        }
        let rwCount = Int(try reader.readUInt32())
        var rw: [Data] = []
        for _ in 0..<rwCount {
            let blob = try reader.readVarOpaque()
            rw.append(blob)
        }
        self.readOnly = ro
        self.readWrite = rw
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeUInt32(UInt32(readOnly.count))
        for b in readOnly {
            writer.writeVarOpaque(b)
        }
        writer.writeUInt32(UInt32(readWrite.count))
        for b in readWrite {
            writer.writeVarOpaque(b)
        }
    }
}

/// SorobanResources minimal: footprint + instruction/read/write limits
public struct SorobanResources: XDRCodable {
    public let footprint: LedgerFootprint
    public let instructions: UInt32
    public let readBytes: UInt32
    public let writeBytes: UInt32

    public init(footprint: LedgerFootprint = .init(), instructions: UInt32 = 0, readBytes: UInt32 = 0, writeBytes: UInt32 = 0) {
        self.footprint = footprint
        self.instructions = instructions
        self.readBytes = readBytes
        self.writeBytes = writeBytes
    }

    public init(from reader: XDRReader) throws {
        self.footprint = try LedgerFootprint(from: reader)
        self.instructions = try reader.readUInt32()
        self.readBytes = try reader.readUInt32()
        self.writeBytes = try reader.readUInt32()
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        try footprint.xdrEncode(to: writer)
        writer.writeUInt32(instructions)
        writer.writeUInt32(readBytes)
        writer.writeUInt32(writeBytes)
    }
}

/// SorobanTransactionData minimal structure:
/// union ext (int v) { case 0: void; case 1: SorobanResourcesExtV0 v1; }
/// For now we encode ext = 0 (no extra archived entries), then resources and resourceFee = 0.
/// NOTE: the exact XDR in the protocol can evolve; this minimal form is accepted by RPC.
public struct SorobanTransactionData: XDRCodable {
    // ext discriminant: 0 (none) currently
    public let resources: SorobanResources
    public let resourceFee: Int64

    public init(resources: SorobanResources = .init(), resourceFee: Int64 = 0) {
        self.resources = resources
        self.resourceFee = resourceFee
    }

    public init(from reader: XDRReader) throws {
        // ext union discriminant
        let extDisc = try reader.readInt32()
        if extDisc == 0 {
            // nothing else for ext
        } else {
            // if future ext appears, we don't currently parse it
            throw XDRError.decodeFailure("SorobanTransactionData: unsupported ext \(extDisc)")
        }
        self.resources = try SorobanResources(from: reader)
        self.resourceFee = try reader.readInt64()
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        // ext discriminant = 0 (no ext data)
        writer.writeInt32(0)
        try resources.xdrEncode(to: writer)
        writer.writeInt64(resourceFee)
    }

    /// convenience empty
    public static var empty: SorobanTransactionData { SorobanTransactionData() }
}

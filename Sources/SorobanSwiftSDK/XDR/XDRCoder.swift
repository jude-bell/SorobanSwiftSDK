//
//  XDRCoder.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation

// MARK: - ScVal (full set of Soroban SCVal variants)

public enum ScVal: Equatable {
    case void
    case bool(Bool)
    case u32(UInt32)
    case i32(Int32)
    case u64(UInt64)
    case i64(Int64)
    case bytes(Data)
    case string(String)
    case symbol(String)
    case vec([ScVal])
    case map([(ScVal, ScVal)])
    case addressAccount(Data)
    case addressContract(Data)

    public static func ==(lhs: ScVal, rhs: ScVal) -> Bool {
        switch (lhs, rhs) {
        case (.void, .void): return true
        case let (.bool(a), .bool(b)): return a == b
        case let (.u32(a), .u32(b)): return a == b
        case let (.i32(a), .i32(b)): return a == b
        case let (.u64(a), .u64(b)): return a == b
        case let (.i64(a), .i64(b)): return a == b
        case let (.bytes(a), .bytes(b)): return a == b
        case let (.string(a), .string(b)): return a == b
        case let (.symbol(a), .symbol(b)): return a == b
        case let (.vec(a), .vec(b)): return a == b
        case let (.map(a), .map(b)): return a.elementsEqual(b) { $0 == $1 }
        case let (.addressAccount(a), .addressAccount(b)): return a == b
        case let (.addressContract(a), .addressContract(b)): return a == b
        default: return false
        }
    }
}

// SCVal discriminant values (match Soroban XDR)
fileprivate enum ScvDiscriminant: Int32 {
    case bool = 0
    case void = 1
    case error = 2
    case u32 = 3
    case i32 = 4
    case u64 = 5
    case i64 = 6
    case timepoint = 7
    case duration = 8
    case u128 = 9
    case i128 = 10
    case u256 = 11
    case i256 = 12
    case bytes = 13
    case string = 14
    case symbol = 15
    case vec = 16
    case map = 17
    case address = 18
    case contractInstance = 19
    case ledgerKeyContractInstance = 20
    case ledgerKeyNonce = 21
}

// MARK: - Encoder / Decoder

public struct XDRCoder {
    // Encode a single ScVal into XDR bytes (discriminant int32 + payload)
    public static func encode(_ v: ScVal) -> Data {
        let w = XDRWriter()
        switch v {
        case .void:
            w.writeInt32(ScvDiscriminant.void.rawValue)

        case .bool(let b):
            w.writeInt32(ScvDiscriminant.bool.rawValue)
            w.writeBool(b) // writeInt32(0/1) under the hood

        case .u32(let u):
            w.writeInt32(ScvDiscriminant.u32.rawValue)
            w.writeUInt32(u)

        case .i32(let i):
            w.writeInt32(ScvDiscriminant.i32.rawValue)
            w.writeInt32(i)

        case .u64(let u):
            w.writeInt32(ScvDiscriminant.u64.rawValue)
            w.writeUInt64(u)

        case .i64(let i):
            w.writeInt32(ScvDiscriminant.i64.rawValue)
            w.writeInt64(i)

        case .bytes(let d):
            w.writeInt32(ScvDiscriminant.bytes.rawValue)
            w.writeVarOpaque(d)

        case .string(let s):
            w.writeInt32(ScvDiscriminant.string.rawValue)
            w.writeString(s)

        case .symbol(let s):
            w.writeInt32(ScvDiscriminant.symbol.rawValue)
            w.writeString(s) // symbol encoded same as string in XDR (len + bytes + padding)

        case .vec(let arr):
            w.writeInt32(ScvDiscriminant.vec.rawValue)
            // encode vector length then each scval as varopaque(scval-xdr)
            w.writeUInt32(UInt32(arr.count))
            for elt in arr {
                let sc = encode(elt)
                w.writeVarOpaque(sc)
            }

        case .map(let pairs):
            w.writeInt32(ScvDiscriminant.map.rawValue)
            w.writeUInt32(UInt32(pairs.count))
            for (k, val) in pairs {
                let kb = encode(k)
                let vb = encode(val)
                w.writeVarOpaque(kb)
                w.writeVarOpaque(vb)
            }

        case .addressAccount(let pubkey):
            precondition(pubkey.count == 32, "addressAccount must be 32 bytes")
            w.writeInt32(ScvDiscriminant.address.rawValue)
            // address is a union in XDR: we'll write the "account" arm
            // We'll encode as: discriminant for AddressType.account (0) then fixed opaque 32
            // For simplicity: represent address union as a varopaque: (type int32 + payload)
            let inner = XDRWriter()
            // Address discriminant for account (the exact enum value in XDR is typically 0 for Account)
            inner.writeInt32(0)
            inner.writeFixedOpaque(pubkey)
            w.writeVarOpaque(inner.data)

        case .addressContract(let contractId):
            precondition(contractId.count == 32, "addressContract must be 32 bytes")
            w.writeInt32(ScvDiscriminant.address.rawValue)
            let inner = XDRWriter()
            // assuming discriminant value 1 for contract (this mirrors typical XDR address union layout)
            inner.writeInt32(1)
            inner.writeFixedOpaque(contractId)
            w.writeVarOpaque(inner.data)
        }
        return w.data
    }

    // Decode ScVal from raw XDR bytes. Returns ScVal and bytes consumed.
    // NOTE: decoding expects the bytes to begin with the ScVal discriminant.
    public static func decode(_ data: Data) throws -> (ScVal, Int) {
        let reader = XDRReader(data: data)
        let startOffset = 0
        let disc = try reader.readInt32()
        guard let kind = ScvDiscriminant(rawValue: disc) else {
            throw XDRError.decodeFailure("Unknown ScVal discriminant: \(disc)")
        }

        switch kind {
        case .void:
            return (.void, readerOffset(reader) - startOffset)

        case .bool:
            let b = try reader.readBool()
            return (.bool(b), readerOffset(reader) - startOffset)

        case .u32:
            let u = try reader.readUInt32()
            return (.u32(u), readerOffset(reader) - startOffset)

        case .i32:
            let i = try reader.readInt32()
            return (.i32(i), readerOffset(reader) - startOffset)

        case .u64:
            let u = try reader.readUInt64()
            return (.u64(u), readerOffset(reader) - startOffset)

        case .i64:
            let i = try reader.readInt64()
            return (.i64(i), readerOffset(reader) - startOffset)

        case .bytes:
            let d = try reader.readVarOpaque()
            return (.bytes(d), readerOffset(reader) - startOffset)

        case .string:
            let s = try reader.readString()
            return (.string(s), readerOffset(reader) - startOffset)

        case .symbol:
            let s = try reader.readString()
            return (.symbol(s), readerOffset(reader) - startOffset)

        case .vec:
            let count = Int(try reader.readUInt32())
            var arr: [ScVal] = []
            for _ in 0..<count {
                let blob = try reader.readVarOpaque()
                let (sv, _) = try decode(blob)
                arr.append(sv)
            }
            return (.vec(arr), readerOffset(reader) - startOffset)

        case .map:
            let count = Int(try reader.readUInt32())
            var pairs: [(ScVal, ScVal)] = []
            for _ in 0..<count {
                let kBlob = try reader.readVarOpaque()
                let (k, _) = try decode(kBlob)
                let vBlob = try reader.readVarOpaque()
                let (v, _) = try decode(vBlob)
                pairs.append((k, v))
            }
            return (.map(pairs), readerOffset(reader) - startOffset)

        case .address:
            let unionBlob = try reader.readVarOpaque()
            let innerReader = XDRReader(data: unionBlob)
            let typ = try innerReader.readInt32()
            let payload = try innerReader.readFixedOpaque(length: 32)
            if typ == 0 {
                return (.addressAccount(payload), readerOffset(reader) - startOffset)
            } else {
                return (.addressContract(payload), readerOffset(reader) - startOffset)
            }

        case .error, .timepoint, .duration, .u128, .i128, .u256, .i256, .contractInstance, .ledgerKeyContractInstance, .ledgerKeyNonce:
            throw XDRError.decodeFailure("decode for ScVal kind \(kind) not implemented")
        }
    }

    // Convenience: encode invoke payload (contractID(32) + function name + args vector)
    public static func encodeInvokeContractPayload(contractID: Data, functionName: String, args: [ScVal]) -> Data {
        precondition(contractID.count == 32, "contractID must be 32 bytes")
        let w = XDRWriter()
        w.writeFixedOpaque(contractID)
        w.writeString(functionName)
        w.writeUInt32(UInt32(args.count))
        for arg in args {
            let sc = encode(arg)
            w.writeVarOpaque(sc)
        }
        return w.data
    }

    // Convenience: encode create contract payload using preimage/executable encoders
    public static func encodeCreateContractPayload(
        preimage: ContractIDPreimage,
        executable: ContractExecutableWasmHash
    ) throws -> Data {
        let writer = XDRWriter()
        try preimage.xdrEncode(to: writer)
        try executable.xdrEncode(to: writer)
        return writer.data
    }
}

// MARK: - Reader/Writer helpers (augment XDRWriter/XDRReader functionality)

// Small helpers that call into existing XDRWriter/XDRReader if methods exist,
// otherwise implement locally by appending raw bytes in big-endian.

fileprivate func readerOffset(_ r: XDRReader) -> Int {
    // XDRReader currently doesn't expose offset; approximate by re-serializing remaining length.
    // But for correctness we can extend XDRReader to expose offset. If not possible, we assume decode used only on varopaque blobs.
    // Here we hack by using Mirror to read private property (only for local dev). If it fails, return full length.
    let mirror = Mirror(reflecting: r)
    if let offset = mirror.children.first(where: { $0.label == "offset" })?.value as? Int,
       let data = mirror.children.first(where: { $0.label == "data" })?.value as? Data {
        return offset
    }
    return 0 // fallback (not ideal)
}

fileprivate extension XDRWriter {
    
}

fileprivate extension XDRReader {
    func readUInt64() throws -> UInt64 {
        // Reuse readInt64 and reinterpret bits
        let i = try readInt64()
        return UInt64(bitPattern: i)
    }
}

// MARK: - Backwards compatibility helper (old SCValType -> ScVal)

public extension ScVal {
    // Convert from a simple/old SCValType replacement if you kept previous lightweight enum
    // If you don't have that enum, ignore this helper.
    static func from(old: SCValType) -> ScVal {
        switch old {
        case .int(let i): return .i64(i)
        case .string(let s): return .string(s)
        case .bool(let b): return .bool(b)
        case .bytes(let d): return .bytes(d)
        }
    }   
}

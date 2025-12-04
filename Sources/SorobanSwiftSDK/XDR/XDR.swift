//
//  XRD.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/18/25.
//

import Foundation
import CryptoKit

public enum XDRError: Error {
    case outOfBounds
    case invalidUTF8
    case invalidLength
    case decodeFailure(String)
    case encodeFailure(String)   
}

/// Protocol types implement to encode/decode themselves via XDRWriter/XDRReader
public protocol XDRCodable {
    func xdrEncode(to writer: XDRWriter) throws
    init(from reader: XDRReader) throws
}

// MARK: - XDRWriter (encoding)

public final class XDRWriter {
    private(set) public var data = Data()

    public init() {}

    // Write 4-byte unsigned integer (big-endian)
    public func writeUInt32(_ value: UInt32) {
        var be = value.bigEndian
        withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
    }
    
    func writeUInt64(_ v: UInt64) {
        var be = v.bigEndian
        Swift.withUnsafeBytes(of: &be) { rawBuffer in
            data.append(contentsOf: rawBuffer)
        }
    }

    // Write 8-byte signed integer (big-endian)
    public func writeInt64(_ value: Int64) {
        var be = value.bigEndian
        withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
    }

    // Write 4-byte signed int32
    public func writeInt32(_ value: Int32) {
        var be = value.bigEndian
        withUnsafeBytes(of: &be) { data.append(contentsOf: $0) }
    }

    // Write fixed-length opaque bytes (no length prefix). Pad to 4 bytes.
    public func writeFixedOpaque(_ bytes: Data) {
        data.append(bytes)
        padToFour()
    }

    // Write variable-length opaque bytes: uint32 length + data + padding
    public func writeVarOpaque(_ bytes: Data) {
        writeUInt32(UInt32(bytes.count))
        data.append(bytes)
        padToFour()
    }

    // Write string as variable opaque (UTF8 bytes prefixed with uint32 length)
    public func writeString(_ string: String) {
        let utf8 = Data(string.utf8)
        writeVarOpaque(utf8)
    }

    // Write boolean as int (4 bytes, 0 or 1)
    public func writeBool(_ value: Bool) {
        writeInt32(value ? 1 : 0)
    }

    // Write a data blob (raw)
    public func write(data: Data) {
        self.data.append(data)
    }

    // Helper: pad Data to 4-byte boundary with zero bytes
    private func padToFour() {
        let pad = (4 - (data.count % 4)) % 4
        if pad > 0 {
            data.append(Data(repeating: 0, count: pad))
        }
    }

    // Convenience: encode an XDRCodable object
    public func write<T: XDRCodable>(_ value: T) throws {
        try value.xdrEncode(to: self)
    }
}

// MARK: - XDRReader (decoding)

public final class XDRReader {
    private let data: Data
    private var offset: Int = 0

    public init(data: Data) {
        self.data = data
    }

    private func ensureAvailable(_ count: Int) throws {
        if offset + count > data.count {
            throw XDRError.outOfBounds
        }
    }

    public func readUInt32() throws -> UInt32 {
        try ensureAvailable(4)
        let slice = data[offset..<offset+4]
        offset += 4
        return UInt32(bigEndian: slice.withUnsafeBytes { $0.load(as: UInt32.self) })
    }

    public func readInt32() throws -> Int32 {
        try ensureAvailable(4)
        let slice = data[offset..<offset+4]
        offset += 4
        return Int32(bigEndian: slice.withUnsafeBytes { $0.load(as: Int32.self) })
    }

    public func readInt64() throws -> Int64 {
        try ensureAvailable(8)
        let slice = data[offset..<offset+8]
        offset += 8
        return Int64(bigEndian: slice.withUnsafeBytes { $0.load(as: Int64.self) })
    }

    // Read fixed-length opaque bytes (length must be provided externally)
    public func readFixedOpaque(length: Int) throws -> Data {
        try ensureAvailable(length)
        let out = data[offset..<offset+length]
        offset += length
        // skip padding
        let pad = (4 - (length % 4)) % 4
        if pad > 0 {
            try ensureAvailable(pad)
            offset += pad
        }
        return Data(out)
    }

    // Read variable-length opaque: uint32 length + data + padding
    public func readVarOpaque() throws -> Data {
        let length = Int(try readUInt32())
        try ensureAvailable(length)
        let out = data[offset..<offset+length]
        offset += length
        // skip padding
        let pad = (4 - (length % 4)) % 4
        if pad > 0 {
            try ensureAvailable(pad)
            offset += pad
        }
        return Data(out)
    }

    // Read string stored as var opaque (UTF8)
    public func readString() throws -> String {
        let d = try readVarOpaque()
        guard let s = String(data: d, encoding: .utf8) else {
            throw XDRError.invalidUTF8
        }
        return s
    }

    // Read boolean encoded as int32
    public func readBool() throws -> Bool {
        return try readInt32() != 0
    }

    // Read the rest of bytes
    public func readRemaining() -> Data {
        let out = data[offset..<data.count]
        offset = data.count
        return Data(out)
    }
}

// MARK: - Small helpers

extension Data {
    /// Append a 4-byte big-endian UInt32
    mutating func appendUInt32BE(_ value: UInt32) {
        var be = value.bigEndian
        Swift.withUnsafeBytes(of: &be) { rawBuffer in
            append(contentsOf: rawBuffer)
        }
    }
}

// MARK: - Example: small XDR types

// Example: fixed-size opaque 32 (Hash)
public struct XDRHash32: XDRCodable {
    public let bytes: Data // must be 32 bytes

    public init(bytes: Data) {
        precondition(bytes.count == 32, "Hash32 requires 32 bytes")
        self.bytes = bytes
    }

    public init(from reader: XDRReader) throws {
        let data = try reader.readFixedOpaque(length: 32)
        self.bytes = data
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeFixedOpaque(bytes)
    }
}

// Example: variable length bytes wrapper
public struct XDRVarOpaque: XDRCodable {
    public let bytes: Data

    public init(bytes: Data) {
        self.bytes = bytes
    }

    public init(from reader: XDRReader) throws {
        self.bytes = try reader.readVarOpaque()
    }

    public func xdrEncode(to writer: XDRWriter) throws {
        writer.writeVarOpaque(bytes)
    }
}

// Example usage (commented):
/*
 let writer = XDRWriter()
 writer.writeUInt32(123)
 writer.writeString("hello")
 let out = writer.data

 let reader = XDRReader(data: out)
 let n = try reader.readUInt32()
 let s = try reader.readString()
 */

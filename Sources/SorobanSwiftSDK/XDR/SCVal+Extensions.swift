//
//  SCVal+Extensions.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation

public enum SCValType {
    case int(Int64)
    case string(String)
    case bool(Bool)
    case bytes(Data)
}

public extension SCValType {

    func encode() -> Data {
        switch self {
        case .int(let i):
            var data = Data()
            data.appendInt64BE(i)
            return data

        case .string(let s):
            return Data(s.utf8)

        case .bool(let b):
            let value: UInt8 = b ? 1 : 0  // ✅ use 'let' instead of 'var'
            return Data([value])

        case .bytes(let d):
            return d
        }
    }
}

public extension Data {
    mutating func appendInt64BE(_ value: Int64) {
        var be = value.bigEndian
        Swift.withUnsafeBytes(of: &be) { rawBuffer in
            self.append(contentsOf: rawBuffer)
        }
    }

    mutating func appendInt32BE(_ value: Int32) {
        var be = value.bigEndian
        Swift.withUnsafeBytes(of: &be) { rawBuffer in
            self.append(contentsOf: rawBuffer)
        }
    }
}


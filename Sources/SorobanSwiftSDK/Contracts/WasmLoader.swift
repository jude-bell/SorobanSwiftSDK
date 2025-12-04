//
//  WasmLoader.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation

public struct WasmLoader {

    public init() {}

    /// Load WASM file from a given file URL
    public func load(from url: URL) throws -> Data {
        return try Data(contentsOf: url)
    }

    /// Load WASM file from app bundle
    public func loadFromBundle(named name: String, withExtension ext: String = "wasm") throws -> Data {
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) else {
            throw NSError(domain: "WasmLoader", code: 1, userInfo: [NSLocalizedDescriptionKey: "WASM file not found in bundle"])
        }
        return try Data(contentsOf: url)
    }
}

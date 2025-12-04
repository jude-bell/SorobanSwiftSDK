//
//  HostFunctionEncoder.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation

/// Encodes Soroban HostFunction structures into XDR `Data`.
/// Matches your SDK types: HostFunction + HostFunctionUploadWasm + HostFunctionCreateContract + HostFunctionInvokeContract.
public struct HostFunctionEncoder {
    public init() {}

    // ------------------------------------------------------------
    // MARK: - Helpers
    // ------------------------------------------------------------

    /// Encode any HostFunction by calling its xdrEncode(to:) into a fresh XDRWriter.
    private func encodeHostFunctionToData(_ hf: HostFunction) throws -> Data {
        let writer = XDRWriter()
        try hf.xdrEncode(to: writer)
        return writer.data
    }

    // ------------------------------------------------------------
    // MARK: INVOKE CONTRACT
    // ------------------------------------------------------------

    /// Build a `HostFunction.invokeContract` XDR as Data
    public func encodeInvokeContract(
        contractID: Data,
        functionName: String,
        args: [ScVal]
    ) throws -> Data {
        precondition(contractID.count == 32, "contractID must be 32 bytes")

        // Build your HostFunctionInvokeContract payload (uses your ScVal model)
        let invokePayload = HostFunctionInvokeContract(
            contractID: contractID,
            functionName: functionName,
            args: args
        )

        let hf = HostFunction.invokeContract(invokePayload)

        // Encode HostFunction -> XDR bytes
        return try encodeHostFunctionToData(hf)
    }

    // ------------------------------------------------------------
    // MARK: UPLOAD WASM
    // ------------------------------------------------------------

    /// Build a `HostFunction.uploadWasm` XDR as Data
    public func encodeUploadWasm(wasm: Data) throws -> Data {
        let upload = HostFunctionUploadWasm(wasm: wasm)
        let hf = HostFunction.uploadWasm(upload)
        return try encodeHostFunctionToData(hf)
    }

    // ------------------------------------------------------------
    // MARK: CREATE CONTRACT
    // ------------------------------------------------------------

    /// Build a `HostFunction.createContract` XDR as Data
    /// Uses your existing types: ContractIDPreimage and ContractExecutableWasmHash
    public func encodeCreateContract(
        preimage: ContractIDPreimage,
        executable: ContractExecutableWasmHash
    ) throws -> Data {
        let createPayload = HostFunctionCreateContract(
            preimage: preimage,
            executable: executable
        )
        let hf = HostFunction.createContract(createPayload)
        return try encodeHostFunctionToData(hf)
    }
}

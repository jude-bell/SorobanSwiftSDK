//
//  TransactionBuilder.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation
import CryptoKit

public struct TransactionBuilder {

    public init() {}

    // ---------------------------------------------------------
    // MARK: - UTILITIES
    // ---------------------------------------------------------

    public func sha256(data: Data) -> Data {
        Data(SHA256.hash(data: data))
    }

    public func randomSalt() -> Data {
        Data((0..<32).map { _ in UInt8.random(in: 0...255) })
    }

    // ---------------------------------------------------------
    // MARK: - OBJECT BUILDERS (WASM / CREATE / INVOKE)
    // ---------------------------------------------------------

    // 1) Upload WASM
    public func makeUploadWasmTransaction(
        sourceAccount: SCAddressAccount,
        wasm: Data,
        fee: UInt32,
        seqNum: Int64
    ) -> Transaction {

        let encoder = HostFunctionEncoder()

        let hfBytes: Data
        do {
            hfBytes = try encoder.encodeUploadWasm(wasm: wasm)
        } catch {
            fatalError("Failed to encode uploadWasm host function: \(error)")
        }

        let invoke = InvokeHostFunctionOp(
            hostFunctionXDR: hfBytes,
            auth: []
        )

        let op = OperationInvokeHostFunction(op: invoke)

        return Transaction(
            sourceAccount: sourceAccount.muxed,
            fee: fee,
            seqNum: seqNum,
            operations: [op]
        )
    }

    // 2) Create Contract
    public func makeCreateContractTransaction(
    sourceAccount: SCAddressAccount,
    creator: SCAddressAccount,
    salt: Data,
    wasmHash: Data,
    fee: UInt32,
    seqNum: Int64
    ) -> Transaction {

    
    print("🧂 Salt (\(salt.count) bytes): \(salt.base64EncodedString())")
    print("🔑 Creator public key (\(creator.publicKey.count) bytes): \(creator.publicKey.base64EncodedString())")
    print("📦 WASM Hash (\(wasmHash.count) bytes): \(wasmHash.base64EncodedString())")

    let preimageUnion = ContractIDPreimage.fromAddress(
        ContractIDPreimageFromAddress(
            address: .ed25519(creator.publicKey),
            salt: salt
        )
    )

    print("📝 PreimageUnion: \(preimageUnion)")  // You may want a custom description method

    let executable = ContractExecutableWasmHash(wasmHash: wasmHash)
    print("📝 Executable: \(executable)")  // Custom debug description if available

    let encoder = HostFunctionEncoder()

    let hfBytes: Data
    do {
        hfBytes = try encoder.encodeCreateContract(
            preimage: preimageUnion,
            executable: executable
        )
    } catch {
        fatalError("❌ Failed to encode createContract host function: \(error)")
    }

    print("📄 HostFunction XDR (\(hfBytes.count) bytes, base64): \(hfBytes.base64EncodedString())")

    let invoke = InvokeHostFunctionOp(
        hostFunctionXDR: hfBytes,
        auth: []
    )

    let op = OperationInvokeHostFunction(op: invoke)
    print("📄 OperationInvokeHostFunction created with hostFunction bytes length: \(hfBytes.count)")

    let tx = Transaction(
        sourceAccount: .ed25519(sourceAccount.publicKey),
        fee: fee,
        seqNum: seqNum,
        operations: [op]
    )

    // Encode transaction to XDR for debug
    do {
        let writer = XDRWriter()
        try tx.xdrEncode(to: writer)
        let txXDR = writer.data
        print("🚀 Transaction XDR (base64, \(txXDR.count) bytes): \(txXDR.base64EncodedString())")
    } catch {
        print("❌ Failed to encode Transaction XDR: \(error)")
    }

    return tx

    }

    // 3) Invoke Contract
    public func makeInvokeContractTransaction(
        sourceAccount: SCAddressAccount,
        contractID: Data,
        functionName: String,
        args: [SCValType],
        fee: UInt32,
        seqNum: Int64
    ) -> Transaction {

        let scVals: [ScVal] = args.map {
            switch $0 {
            case .int(let i): return .i64(i)
            case .string(let s): return .string(s)
            case .bool(let b): return .bool(b)
            case .bytes(let d): return .bytes(d)
            }
        }

        let encoder = HostFunctionEncoder()

        let hfBytes: Data
        do {
            hfBytes = try encoder.encodeInvokeContract(
                contractID: contractID,
                functionName: functionName,
                args: scVals
            )
        } catch {
            fatalError("Failed to encode invokeContract host function: \(error)")
        }

        let invoke = InvokeHostFunctionOp(
            hostFunctionXDR: hfBytes,
            auth: []
        )

        let op = OperationInvokeHostFunction(op: invoke)

        return Transaction(
            sourceAccount: sourceAccount.muxed,
            fee: fee,
            seqNum: seqNum,
            operations: [op]
        )
    }

    // ---------------------------------------------------------
    // MARK: - XDR ENCODERS
    // ---------------------------------------------------------

    public func buildUploadWasmTransaction(
        sourceAccount: SCAddressAccount,
        wasm: Data,
        fee: UInt32,
        seqNum: Int64
    ) throws -> Data {

        let tx = makeUploadWasmTransaction(
            sourceAccount: sourceAccount,
            wasm: wasm,
            fee: fee,
            seqNum: seqNum
        )
        let writer = XDRWriter()
        try tx.xdrEncode(to: writer)
        return writer.data
    }

    public func buildCreateContractTransaction(
        sourceAccount: SCAddressAccount,
        creator: SCAddressAccount,
        salt: Data,
        wasmHash: Data,
        fee: UInt32,
        seqNum: Int64
    ) throws -> Data {

        let tx = makeCreateContractTransaction(
            sourceAccount: sourceAccount,
            creator: creator,
            salt: salt,
            wasmHash: wasmHash,
            fee: fee,
            seqNum: seqNum
        )
        let writer = XDRWriter()
        try tx.xdrEncode(to: writer)
        return writer.data
    }

    public func buildInvokeContractTransaction(
        sourceAccount: SCAddressAccount,
        contractID: Data,
        functionName: String,
        args: [SCValType],
        fee: UInt32,
        seqNum: Int64
    ) throws -> Data {

        let tx = makeInvokeContractTransaction(
            sourceAccount: sourceAccount,
            contractID: contractID,
            functionName: functionName,
            args: args,
            fee: fee,
            seqNum: seqNum
        )
        let writer = XDRWriter()
        try tx.xdrEncode(to: writer)
        return writer.data
    }

    // ---------------------------------------------------------
    // MARK: - BASE64 WRAPPERS
    // ---------------------------------------------------------

    public func buildUploadWasmTransactionBase64(
        sourceAccount: SCAddressAccount,
        wasm: Data,
        fee: UInt32,
        seqNum: Int64
    ) throws -> String {
        try buildUploadWasmTransaction(
            sourceAccount: sourceAccount,
            wasm: wasm,
            fee: fee,
            seqNum: seqNum
        ).base64EncodedString()
    }

    public func buildCreateContractTransactionBase64(
        sourceAccount: SCAddressAccount,
        creator: SCAddressAccount,
        salt: Data,
        wasmHash: Data,
        fee: UInt32,
        seqNum: Int64
    ) throws -> String {
        try buildCreateContractTransaction(
            sourceAccount: sourceAccount,
            creator: creator,
            salt: salt,
            wasmHash: wasmHash,
            fee: fee,
            seqNum: seqNum
        ).base64EncodedString()
    }

    public func buildInvokeContractTransactionBase64(
        sourceAccount: SCAddressAccount,
        contractID: Data,
        functionName: String,
        args: [SCValType],
        fee: UInt32,
        seqNum: Int64
    ) throws -> String {
        try buildInvokeContractTransaction(
            sourceAccount: sourceAccount,
            contractID: contractID,
            functionName: functionName,
            args: args,
            fee: fee,
            seqNum: seqNum
        ).base64EncodedString()
    }
}

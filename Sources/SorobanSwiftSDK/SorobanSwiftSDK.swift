//
//  SorobanSwiftSDK.swift
//  SorobanSwiftSDK
//
//  Created by You on 2025-11-17.
//

import Foundation

public struct SorobanSwiftSDK {
    public init() {}

    private let wasmLoader = WasmLoader()
    private let transactionBuilder = TransactionBuilder()

    public func deployWasm(wasmData: Data, sourceAccount: SCAddressAccount, fee: UInt32, seqNum: Int64) async throws -> Data {
        let wasmHash = SHA256Helper.hash(wasmData)
        let txData = try transactionBuilder.buildUploadWasmTransaction(sourceAccount: sourceAccount, wasm: wasmData, fee: fee, seqNum: seqNum)
        print("Upload transaction prepared: \(txData as NSData)")
        return wasmHash
    }

    public func createContract(creatorPublicKey: Data, wasmHash: Data, salt: Data, sourceAccount: SCAddressAccount, creator: SCAddressAccount, fee: UInt32, seqNum: Int64) async throws -> String {
        let txData = try transactionBuilder.buildCreateContractTransaction(sourceAccount: sourceAccount, creator: creator, salt: salt, wasmHash: wasmHash, fee: fee, seqNum: seqNum)
        print("Create contract transaction prepared: \(txData as NSData)")

        let contractID = ContractIDComputer.computeSaltedContractID(creatorPublicKey: creatorPublicKey, salt: salt)
        return ContractIDComputer.encodeToStrKey(contractID)
    }
}

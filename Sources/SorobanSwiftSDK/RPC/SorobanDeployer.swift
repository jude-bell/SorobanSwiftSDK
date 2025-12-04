//
//  SorobanDeployer.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/18/25.
//

import Foundation
import CryptoKit

public struct SorobanDeployer {
    let rpc: SorobanRPC
    let builder = TransactionBuilder()
    let signer = Signer()       // <-- Use your updated Signer

    public init(rpc: SorobanRPC) {
        self.rpc = rpc
    }

    /// Deploy a contract to TestNet (or RPC endpoint)
    /// - Returns: full RPC JSON response as a String
    public func deployContract(
    sourceAccount: SCAddressAccount,
    privateKey: Data,
    wasm: Data,
    fee: UInt32 = 100,
    seqNum: Int64
    ) async throws -> String {

    // 1️⃣ Compute wasm hash
    let wasmHash = builder.sha256(data: wasm)
    print("📦 WASM Hash (32 bytes): \(wasmHash.base64EncodedString())")

    // 2️⃣ Generate random salt
    let salt = builder.randomSalt()
    print("🧂 Salt (32 bytes): \(salt.base64EncodedString())")

    // 3️⃣ Build UNSIGNED transaction
    let tx = builder.makeCreateContractTransaction(
        sourceAccount: sourceAccount,
        creator: sourceAccount,
        salt: salt,
        wasmHash: wasmHash,
        fee: fee,
        seqNum: seqNum
    )

    // Debug the tx contents
    print("🔑 Creator public key (32 bytes): \(sourceAccount.publicKey.base64EncodedString())")
    print("📝 PreimageUnion: \(tx.operations.first.map { "\($0)" } ?? "<none>")")

    if let invokeOp = tx.operations.first as? OperationInvokeHostFunction {
        print("📄 HostFunction XDR (\(invokeOp.op.hostFunctionXDR.count) bytes, base64): \(invokeOp.op.hostFunctionXDR.base64EncodedString())")
    }

    // 4️⃣ Derive the 32-byte ed25519 public key from the seed
    guard let publicKey = Ed25519Signer.publicKey(fromSeed: privateKey) else {
        throw NSError(domain: "SorobanDeployer", code: -1,
                      userInfo: [NSLocalizedDescriptionKey: "Failed to derive public key from seed"])
    }
    print("🔑 Derived public key (32 bytes): \(publicKey.base64EncodedString())")

    // 5️⃣ Sign transaction
    let envelopeBase64 = try signer.sign(
        transaction: tx,
        privateKey: privateKey,
        publicKey: publicKey
    )
    print("🚀 Signed envelope base64 (\(envelopeBase64.count) chars): \(envelopeBase64)")

    // 6️⃣ Simulate first
    print("🧪 Simulating transaction...")
    let simulationData = try await rpc.simulateTransaction(
        signedTransactionBase64: envelopeBase64
    )
    if let simulationJSON = String(data: simulationData, encoding: .utf8) {
        print("📄 Simulation response:\n\(simulationJSON)")
    } else {
        print("📄 Simulation response: <binary>")
    }

    // 7️⃣ Send via RPC
    print("🚀 Sending transaction to TestNet...")
    let responseData = try await rpc.sendTransaction(
        signedTransactionBase64: envelopeBase64
    )
    let responseString = String(data: responseData, encoding: .utf8)
        ?? "<binary response>"
    print("📄 Full RPC response:\n\(responseString)")

    return responseString

    }
}

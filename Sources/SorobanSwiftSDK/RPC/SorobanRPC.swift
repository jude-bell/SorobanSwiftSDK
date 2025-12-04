//
//  SorobanRPC.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation

// =============================================================
// MARK: - Soroban RPC Error
// =============================================================
public enum SorobanRPCError: Error {
    case invalidURL
    case networkError(Error)
    case httpError(Int, Data?)
    case invalidResponse
    case decodingError(Error)
}

// =============================================================
// MARK: - Soroban RPC Client
// =============================================================
public final class SorobanRPC {
    public let rpcURL: URL
    private let session: URLSession

    public init(rpcURL: URL, session: URLSession = .shared) {
        self.rpcURL = rpcURL
        self.session = session
    }

    // =============================================================
    // MARK: - Send Transaction
    // =============================================================
    public func sendTransaction(signedTransactionBase64: String) async throws -> Data {
        debugPrintTransactionXDR(signedTransactionBase64, context: "sendTransaction")

        var req = URLRequest(url: rpcURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "sendTransaction",
            "params": ["transaction": signedTransactionBase64]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw SorobanRPCError.invalidResponse }
            if !(200...299).contains(http.statusCode) {
                throw SorobanRPCError.httpError(http.statusCode, data)
            }
            return data
        } catch {
            throw SorobanRPCError.networkError(error)
        }
    }

    // =============================================================
    // MARK: - Simulate Transaction
    // =============================================================
    public func simulateTransaction(signedTransactionBase64: String) async throws -> Data {
        debugPrintTransactionXDR(signedTransactionBase64, context: "simulateTransaction")

        var req = URLRequest(url: rpcURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "simulateTransaction",
            "params": ["transaction": signedTransactionBase64]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw SorobanRPCError.invalidResponse }
            if !(200...299).contains(http.statusCode) {
                throw SorobanRPCError.httpError(http.statusCode, data)
            }
            return data
        } catch {
            throw SorobanRPCError.networkError(error)
        }
    }

    // =============================================================
    // MARK: - Get Transaction
    // =============================================================
    public func getTransaction(txHash: String) async throws -> Data {
        var req = URLRequest(url: rpcURL)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "jsonrpc": "2.0",
            "id": 1,
            "method": "getTransaction",
            "params": ["hash": txHash]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        do {
            let (data, resp) = try await session.data(for: req)
            guard let http = resp as? HTTPURLResponse else { throw SorobanRPCError.invalidResponse }
            if !(200...299).contains(http.statusCode) {
                throw SorobanRPCError.httpError(http.statusCode, data)
            }
            return data
        } catch {
            throw SorobanRPCError.networkError(error)
        }
    }

    public func getTransactionJSON(txHash: String) async throws -> [String: Any] {
        let data = try await getTransaction(txHash: txHash)
        do {
            let obj = try JSONSerialization.jsonObject(with: data, options: [])
            guard let dict = obj as? [String: Any] else { throw SorobanRPCError.invalidResponse }
            return dict
        } catch {
            throw SorobanRPCError.decodingError(error)
        }
    }

    // =============================================================
    // MARK: - Sign and Send Transaction
    // =============================================================
    public func signAndSendTransaction(
        transaction: Transaction,
        privateKey: Data,
        publicKey: Data
    ) async throws -> Data {
        let signer = Signer()
        let signedBase64 = try signer.sign(
            transaction: transaction,
            privateKey: privateKey,
            publicKey: publicKey
        )
        return try await sendTransaction(signedTransactionBase64: signedBase64)
    }

    // =============================================================
    // MARK: - Debug Helper
    // =============================================================
    private func debugPrintTransactionXDR(_ base64: String, context: String) {
        print("📦 [\(context)] XDR Base64:\n\(base64)")

        guard let rawData = Data(base64Encoded: base64) else {
            print("❌ Could not decode base64")
            return
        }
        print("📦 [\(context)] RAW BYTES (\(rawData.count)):\n\(rawData as NSData)")

        // Try to read envelope type
        do {
            let reader = XDRReader(data: rawData)
            let typeRaw = try reader.readInt32()
            if let envelopeType = EnvelopeType(rawValue: typeRaw) {
                print("🔍 [\(context)] Envelope type: \(envelopeType)")
            } else {
                print("⚠️ [\(context)] Unknown envelope type: \(typeRaw)")
            }
        } catch {
            print("❌ [\(context)] Failed to read envelope type: \(error)")
        }
    }
}

//
//  Keypair.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation
import CryptoKit

public struct Keypair {

    public let publicKey: Data
    public let privateKey: Data

    public init() {
        let key = Curve25519.Signing.PrivateKey()
        self.privateKey = key.rawRepresentation
        self.publicKey = key.publicKey.rawRepresentation
    }
}

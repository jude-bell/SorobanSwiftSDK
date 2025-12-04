//
//  TransactionResponseParser.swift
//  SorobanSwiftSDK
//
//  Created by Jude Bell on 11/17/25.
//

import Foundation

public struct TransactionResponseParser {

    public init() {}

    public func parseContractID(from response: Data, computedContractID: Data) -> String {
        computedContractID.base64EncodedString()
    }
}

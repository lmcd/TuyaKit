//
//  ProtocolVersion.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

import Foundation

public enum ProtocolVersion: String, Codable, Comparable, CaseIterable {
    /// WORK IN PROGRESS
    case v3_1 = "3.1"
    
    /// 3.3 protocol is fully implemented
    case v3_3 = "3.3"
    
    /// WORK IN PROGRESS
    case v3_4 = "3.4"
    
    /// 3.5 protocol is fully implemented
    case v3_5 = "3.5"
    
    /// Allows comparing of two `ProtocolVersion`s
    /// E.g. `verion > .v3.3`
    public static func <(lhs: Self, rhs: Self) -> Bool {
        lhs.number < rhs.number
    }
    
    var number: Double {
        switch self {
        case .v3_1: 3.1
        case .v3_3: 3.3
        case .v3_4: 3.4
        case .v3_5: 3.5
        }
    }
    
    /// The version ascii string just converted to `Data`
    var data: Data {
        rawValue.data(using: .ascii)!
    }
    
    /// Version string + 12 zero bytes
    var protocolHeader: Data {
        data + Data(repeating: 0, count: 12)
    }
}

//
//  ProtocolVersion.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

import Foundation

public enum ProtocolVersion: String, Codable, Comparable, CaseIterable, Sendable {
    /// 3.1 version of the LAN protocol. Fully implemented
    ///
    /// Considered old/rare, and not frequently found on newly purchased devices
    case v3_1 = "3.1"
    
    /// 3.3 version of the LAN protocol. Fully implemented
    case v3_3 = "3.3"
    
    /// 3.4 version of the LAN protocol. Fully implemented
    case v3_4 = "3.4"
    
    /// 3.5 version of the LAN protocol. Fully implemented
    case v3_5 = "3.5"
    
    /// Allows comparing of two `ProtocolVersion`s
    /// E.g. `verion > .v3.3`
    public static func <(lhs: Self, rhs: Self) -> Bool {
        lhs.number < rhs.number
    }
    
    /// Numberical representation of the version (e.g. `3.5`)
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
    
    /// Version string + 12 `0x00` bytes
    var protocolHeader: Data {
        data + Data(repeating: 0, count: 12)
    }
}

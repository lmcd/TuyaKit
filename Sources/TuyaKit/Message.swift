//
//  Message.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

import Foundation

import SwiftyJSON

public struct Message: Equatable, Sendable {
    enum Prefix: UInt32 {
        /// v3.4 messages (and below) begin with the 55AA prefix, and end with corrosponding suffix
        case _55AA = 0x000055AA
        
        /// v3.5 messages begin with the 6699 prefix, and end with corrosponding suffix
        case _6699 = 0x00006699
        
        var suffix: UInt32 {
            switch self {
            case ._55AA: 0x0000AA55
            case ._6699: 0x00009966
            }
        }
        
        var headerSize: Int {
            switch self {
            case ._55AA: 16
            case ._6699: 18
            }
        }
    }
    
    struct Header {
        let prefix: Prefix
        let sequenceNumber: UInt32
        let command: Command
        let payloadLength: UInt32
    }
    
    /// For v3.5, the sequence number returns as a high value and can't be trusted
    let sequenceNumber: UInt32
    public let command: Command
    public let returnCode: UInt32?
    public let data: Data

    /// Retrieve a `JSON` representation of `data`
    public var json: JSON {
        get throws {
            if data.isEmpty {
                return .init([:])
            }
            else {
                return try JSON(data: data)
            }
        }
    }
    
    init(header: Header, returnCode: UInt32?, data: Data) {
        self.sequenceNumber = header.sequenceNumber
        self.command = header.command
        self.returnCode = returnCode
        self.data = data
    }
    
    init(sequenceNumber: UInt32, command: Command, returnCode: UInt32? = nil, data: Data) {
        self.sequenceNumber = sequenceNumber
        self.command = command
        self.returnCode = returnCode
        self.data = data
    }
}

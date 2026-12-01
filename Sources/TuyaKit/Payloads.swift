//
//  Payloads.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

import AnyCodable

public struct CommandData: Codable {
    var dataPoints: [String: AnyCodable] = [:]
    var dpIds: [Int] = []
}

extension CommandData: ExpressibleByDictionaryLiteral, ExpressibleByArrayLiteral {
    init(dpIds: [Int]) {
        self.dpIds = dpIds
    }
    
    init(dataPoints: [Int: any Codable]) {
        self.init()
        
        for (element, value) in dataPoints {
            self.dataPoints["\(element)"] = AnyCodable(value)
        }
    }
    
    public init(arrayLiteral elements: Int...) {
        self.init()
        
        for element in elements {
            self.dpIds.append(element)
        }
    }
    
    public init(dictionaryLiteral elements: (Int, any Codable)...) {
        self.init()
        
        for (element, value) in elements {
            self.dataPoints["\(element)"] = AnyCodable(value)
        }
    }
    
    public func encode(to encoder: any Encoder) throws {
        if dataPoints.isEmpty {
            try dpIds.encode(to: encoder)
        }
        else {
            try dataPoints.encode(to: encoder)
        }
    }
}

protocol TuyaPayload: Codable {
    var commandOverride: Command? { get }
    init(deviceID: String, dps: CommandData?)
}

extension TuyaPayload {
    var commandOverride: Command? { nil }
}

protocol DevicePayloads {
    init()
    
    var apConfig:  TuyaPayload.Type? { get }
    var control:   TuyaPayload.Type? { get }
    var heartbeat: TuyaPayload.Type? { get }
    var status:    TuyaPayload.Type? { get }
    var dpQuery:   TuyaPayload.Type? { get }
    var updateDPs: TuyaPayload.Type? { get }
    var subdeviceQuery: TuyaPayload.Type? { get }
}

extension DevicePayloads {
    var apConfig:  TuyaPayload.Type? { nil }
    var control:   TuyaPayload.Type? { nil }
    var heartbeat: TuyaPayload.Type? { nil }
    var status:    TuyaPayload.Type? { nil }
    var dpQuery:   TuyaPayload.Type? { nil }
    var updateDPs: TuyaPayload.Type? { nil }
    var subdeviceQuery: TuyaPayload.Type? { nil }
}

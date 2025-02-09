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
    init(deviceID: String, dps: CommandData?)
}

protocol DevicePayloads {
    associatedtype APConfigPayload: TuyaPayload
    associatedtype ControlPayload: TuyaPayload
    associatedtype HeartbeatPayload: TuyaPayload
    associatedtype StatusPayload: TuyaPayload
    associatedtype DPQueryPayload: TuyaPayload
    associatedtype UpdateDPSPayload: TuyaPayload
}

extension DevicePayloads {
    var apConfig: APConfigPayload.Type { APConfigPayload.self }
    var control: ControlPayload.Type { ControlPayload.self }
    var heartbeat: HeartbeatPayload.Type { HeartbeatPayload.self }
    var status: StatusPayload.Type { StatusPayload.self }
    var dpQuery: DPQueryPayload.Type { DPQueryPayload.self }
    var updateDPS: UpdateDPSPayload.Type { UpdateDPSPayload.self }
}

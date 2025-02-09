//
//  File.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Foundation

public class PlugSwitchDevice: Device<PlugSwitchDevice.DataPointKey> {
    public enum DataPointKey: Int, DataPointKeyable {
        case on = 1
        case timer = 2
        case current = 3
        case power = 4
        case voltage = 5
    }
    
    public var timer: Int {
        get async throws {
            try await dataPoint(for: .timer)
        }
    }
    
    public var current: Int {
        get async throws {
            try await dataPoint(for: .current)
        }
    }
    
    public var power: Int {
        get async throws {
            try await dataPoint(for: .power)
        }
    }
    
    public var voltage: Int {
        get async throws {
            try await dataPoint(for: .voltage)
        }
    }
}

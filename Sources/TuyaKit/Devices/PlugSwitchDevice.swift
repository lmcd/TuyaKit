//
//  File.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Foundation

import SwiftyJSON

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
            try await value(forKey: .timer)
        }
    }
    
    public var current: Int {
        get async throws {
            try await value(forKey: .current)
        }
    }
    
    public var power: Int {
        get async throws {
            try await value(forKey: .power)
        }
    }
    
    public var voltage: Int {
        get async throws {
            try await value(forKey: .voltage)
        }
    }
    
    public var isOn: Bool {
        get async throws {
            try await value(forKey: .on)
        }
    }
    
    /// Turn device on
    public func turnOn() async throws {
        try await setValue(true, forKey: .on)
    }
    
    /// Turn device off
    public func turnOff() async throws {
        try await setValue(false, forKey: .on)
    }
    
    @discardableResult
    public func toggleSwitch() async throws -> Bool {
        let isOn = try await isOn

        if isOn {
            try await turnOff()
        }
        else {
            try await turnOn()
        }
        
        return !isOn
    }
}

//
//  File.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Foundation

import SwiftyJSON

public class DimmerDevice: Device<DimmerDevice.DataPointKey> {
    public enum DataPointKey: Int, DataPointKeyable {
        case on = 1
        case brightness = 2
        case minimumBrightness = 3
        case lightKind = 4
        case mode = 5
    }
    
    public enum LightKind: String, Codable, Sendable {
        case led = "LED"
        case incandescent
        case halogen
    }
    
    public enum Mode: String, Sendable {
        case white
    }
    
    let brightnessRange = 10...1000
    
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
    
    public func togglePower() async throws {
        let isOn = try await isOn

        if isOn {
            try await turnOff()
        }
        else {
            try await turnOn()
        }
    }
    
    public var minimumBightness: Double {
        get async throws {
            let minimumBightness: Int = try await value(forKey: .minimumBrightness)
            
            return Self.ilerp(minimumBightness, between: brightnessRange)
        }
    }
    
    public var brightness: Double {
        get async throws {
            let brightness: Int = try await value(forKey:  .brightness)
            
            return Self.ilerp(brightness, between: brightnessRange)
        }
    }
    
    public var lightKind: LightKind {
        get async throws {
            try await value(forKey: .lightKind)
        }
    }
    
    public var mode: Mode {
        get async throws {
            try await value(forKey: .mode)
        }
    }

    public func setBrightness(_ brightness: Double) async throws {
        let tuyaValue = Self.lerp(brightness, between: brightnessRange)
        
        try await setValue(tuyaValue, forKey: .brightness)
    }
    
    public func setMinimumBrightness(_ minimumBrightness: Double) async throws {
        let tuyaValue = Self.lerp(minimumBrightness, between: brightnessRange)
        
        try await setValue(tuyaValue, forKey: .minimumBrightness)
    }
    
    public func setLightKind(_ lightKind: LightKind) async throws {
        try await setValue(lightKind, forKey: .lightKind)
    }
}

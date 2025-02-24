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
    
    public enum LightKind: String, Codable {
        case led = "LED"
        case incandescent
        case halogen
    }
    
    public enum Mode: String {
        case white
    }
    
    let brightnessRange = 10...1000
    
    public var isOn: Bool {
        get async throws {
            try await dataPoint(for: .on)
        }
    }
    
    /// Turn device on
    @discardableResult
    public func turnOn() async throws -> JSON {
        try await setValue(true, for: .on)
    }
    
    /// Turn device off
    @discardableResult
    public func turnOff() async throws -> JSON {
        try await setValue(false, for: .on)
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
            let minimumBightness: Int = try await dataPoint(for: .minimumBrightness)
            
            return Self.ilerp(minimumBightness, between: brightnessRange)
        }
    }
    
    public var brightness: Double {
        get async throws {
            let brightness: Int = try await dataPoint(for: .brightness)
            
            return Self.ilerp(brightness, between: brightnessRange)
        }
    }
    
    public var lightKind: LightKind {
        get async throws {
            try await dataPoint(for: .lightKind)
        }
    }
    
    public var mode: Mode {
        get async throws {
            try await dataPoint(for: .mode)
        }
    }

    @discardableResult
    public func setBrightness(_ brightness: Double) async throws -> JSON {
        let tuyaValue = Self.lerp(brightness, between: brightnessRange)
        
        return try await setValue(tuyaValue, for: .brightness)
    }
    
    @discardableResult
    public func setMinimumBrightness(_ minimumBrightness: Double) async throws -> JSON {
        let tuyaValue = Self.lerp(minimumBrightness, between: brightnessRange)
        
        return try await setValue(tuyaValue, for: .minimumBrightness)
    }
    
    @discardableResult
    public func setLightKind(_ lightKind: LightKind) async throws -> JSON {
        try await setValue(lightKind, for: .lightKind)
    }
}

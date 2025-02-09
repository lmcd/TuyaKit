//
//  File.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Foundation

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
    
    public var isOn: Bool {
        get async throws {
            try await dataPoint(for: .on)
        }
    }
    
    /// Turn device on
    @discardableResult
    public func turnOn() async throws -> Response {
        try await setValue(true, at: dataPointIndex(forKey: .on))
    }
    
    /// Turn device off
    @discardableResult
    public func turnOff() async throws -> Response {
        try await setValue(false, at: dataPointIndex(forKey: .on))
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
    
    public var brightness: Double {
        get async throws {
            let brightness = BulbDevice.tuyaValueToBrightness(try await dataPoint(for: .brightness))
            
            return brightness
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
    public func setBrightness(_ brightness: Double) async throws -> Response {
        let tuyaValue = BulbDevice.brightnessToTuyaValue(brightness)
        
        return try await setValue(tuyaValue, for: .brightness)
    }
    
    @discardableResult
    public func setMinimumBrightness(_ minimumBrightness: Double) async throws -> Response {
        try await setValue(minimumBrightness, for: .minimumBrightness)
    }
    
    @discardableResult
    public func setLightKind(_ lightKind: LightKind) async throws -> Response {
        try await setValue(lightKind, for: .lightKind)
    }
}

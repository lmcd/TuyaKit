//
//  BulbDevice.swift
//  TuyaKit
//
//  Created by Lee McDermott on 01/02/2025.
//

import Foundation

import Lerp
import Logging

/// Represents a Tuya-based Smart Light/Bulb
public class BulbDevice: Device, Devicable {
    public enum BulbType: String {
        /// Type A - Uses DPS index 1-5
        case A
        /// Type B - Uses DPS index 20-27 (no index 1)
        case B
        /// Type C - Same as Type A except that it is using DPS 2 for brightness, which ranges from 0-1000.  These are the Feit branded dimmers found at Costco.
        /// case C
    }
    
    public typealias Determinant = BulbType
    
    public var determinant: BulbType { bulbType }
    
    public enum DataPointKey: String, CaseIterable, CustomStringConvertible, DataPointKeyable {
        struct Mapping {
            let a: Int?
            let b: Int?
            
            subscript(bulbType: BulbType) -> Int? {
                switch bulbType {
                case .A: return a
                case .B: return b
                }
            }
        }
        
        // From here: https://developer.tuya.com/en/docs/iot/product-function-definition?id=K9s9rhj576ypf
        
        case on
        case mode
        case brightness
        case temperature
        case color
        case customScene
        case scenePreset
        case timer
        case music
        case control
        case gammaDebug
        case biorhythm
        case lightToSleep
        case lightToWake
        case powerOffMemory
        
        public init?(dataPointIndex: Int, determinant: BulbType) {
            for dataPointKey in Self.allCases {
                if dataPointKey.mapping[determinant] == dataPointIndex {
                    self = dataPointKey
                    return
                }
            }
            
            return nil
        }
        
        public func dataPointIndex(determinedWith determinant: BulbType) -> Int? {
            mapping[determinant]
        }
        
        var mapping: Mapping {
            switch self {
            case .on:               .init(a: 1,   b: 20)
            case .mode:             .init(a: 2,   b: 21)
            case .brightness:       .init(a: 3,   b: 22)
            case .temperature:      .init(a: 4,   b: 23)
            case .color:            .init(a: 5,   b: 24)
            case .customScene:      .init(a: nil, b: 25)
            case .scenePreset:      .init(a: 2,   b: nil)
            case .timer:            .init(a: nil, b: 26)
            case .music:            .init(a: nil, b: 27)
            case .control:          .init(a: nil, b: 28)
            case .gammaDebug:       .init(a: nil, b: 29)
            case .biorhythm:        .init(a: nil, b: 30)
            case .lightToSleep:     .init(a: nil, b: 31)
            case .lightToWake:      .init(a: nil, b: 32)
            case .powerOffMemory:   .init(a: nil, b: 33)
            }
        }
        
        public var description: String { rawValue }
    }
    
    public enum Transition: Int {
        case fade = 1
        case instant = 0
    }
    
    /// For type A bulbs
    public enum ScenePreset: String, Codable {
        case scene1 = "scene_1" // Nature
        case scene2 = "scene_2"
        case scene3 = "scene_3" // Rave
        case scene4 = "scene_4" // Rainbow
    }
    
    /// For type B bulbs
    public struct CustomScene: RawRepresentable {
        public struct Segment: RawRepresentable, CustomStringConvertible {
            public enum Transition: Int {
                case instant
                case jumping
                case fade
            }
            
            let transitionInterval: Int
            let duration: Int
            
            let transition: Transition
            var color = Color(r: 0, g: 0, b: 0)
            var brightness: Double = 0
            var temperature: Double = 0
            
            public var rawValue: String {
                let transitionValue = transition.rawValue.zeroPaddedHex2
                let transitionIntervalValue = transitionInterval.zeroPaddedHex2
                let durationValue = duration.zeroPaddedHex2
                let brightnessValue = Int(brightness * 1000).zeroPaddedHex4
                let temperatureValue = Int(temperature * 1000).zeroPaddedHex4
                
                return "\(transitionIntervalValue)\(durationValue)\(transitionValue)\(color.tuyaTypeBValue)\(brightnessValue)\(temperatureValue)"
            }
            
            public var description: String {
                rawValue
            }
            
            public init?(rawValue: String) {
                guard rawValue.count == 26 else {
                    return nil
                }
                
                self.transitionInterval = rawValue.hexToInt(0..<2)
                self.duration = rawValue.hexToInt(2..<4)
                
                guard let transition = Transition(rawValue: rawValue.hexToInt(4..<6)) else {
                    return nil
                }
                
                self.transition = transition
                
                guard let color = Color(rawValue: rawValue.string(at: 6..<18)) else {
                    return nil
                }
                
                self.color = color
                self.brightness = Double(rawValue.hexToInt(18..<22)) / 1000
                self.temperature = Double(rawValue.hexToInt(22..<26)) / 1000
            }
        }
        
        let id: Int
        var segments: [Segment] = []
        
        public init(id: Int = 20, segments: [Segment] = []) {
            self.id = id
            self.segments = segments
        }
        
        public init?(rawValue: String) {
            /// Number of bytes for the scene ID
            let idLength = 2
            /// Number of bytes for each segment
            let segmentLength = 26
            
            self.id = rawValue.hexToInt(0..<idLength)
            
            /// The first byte index of the first segment
            let segmentsStartIndex = idLength
            
            /// Number of bytes for all combined segments
            let allSegmentsLength = rawValue.count - segmentsStartIndex
            
            guard (allSegmentsLength % segmentLength) == 0 else {
                return nil
            }
            
            /// Number of segments
            let numberOfSegments = Int(allSegmentsLength / segmentLength)
            
            do {
                self.segments = try (0..<numberOfSegments).map { i in
                    let startIndex = segmentsStartIndex + (i * segmentLength)
                    let range = (startIndex..<(startIndex + segmentLength))
                    
                    return try Segment(rawValue: rawValue.string(at: range))
                }
            }
            catch {
                return nil
            }
        }
        
        public var rawValue: String {
            let segmentValues = segments.map(\.description).joined()
            
            return "\(id.zeroPaddedHex2)\(segmentValues)".lowercased()
        }
        
        mutating func addSegment(_ segment: Segment) {
            segments.append(segment)
        }
    }
    
    public enum Mode: String, Codable {
        case white
        /// Tuya uses the UK spelling
        case color = "colour"
        case scene
        case music
    }
    
    override var label: String { "com.lmcd.BulbDevice" }
    
    var bulbType: BulbType = .B
    
    public var isOn: Bool {
        get async throws {
            try await dataPoint(named: .on)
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
    
    public var mode: Mode {
        get async throws {
            try await dataPoint(named: .mode)
        }
    }
    
    public var brightness: Double {
        get async throws {
            let brightness: Int = try await dataPoint(named: .brightness)
            
            return Double(brightness) / 1000
        }
    }
    
    public var color: Color {
        get async throws {
            let hexValue: String = try await dataPoint(named: .color)

            return try tuyaValueToColor(hexValue: hexValue)
        }
    }
    
    public var temperature: Double {
        get async throws {
            let colorTemperature: Int = try await dataPoint(named: .temperature)
            
            return Double(colorTemperature) / 1000
        }
    }
    
    public var customScene: CustomScene {
        get async throws {
            try await dataPoint(named: .customScene)
        }
    }
    
    public var scenePreset: ScenePreset {
        get async throws {
            try await dataPoint(named: .scenePreset)
        }
    }
    
    public var timerSeconds: Int {
        get async throws {
            try await dataPoint(named: .timer)
        }
    }
    
    override public init(
        id: String,
        name: String? = nil,
        address: String,
        localKey: String,
        version: Device.Version,
        type: Device.DeviceType = .default,
        connectionSettings: Device.ConnectionSettings = .init(),
        logLevel: Logger.Level = .debug
    ) {
        super.init(
            id: id,
            name: name,
            address: address,
            localKey: localKey,
            version: version,
            type: type,
            connectionSettings: connectionSettings,
            logLevel: logLevel
        )
        
        if version <= .v3_1 {
            bulbType = .A
        }
        else {
            bulbType = .B
        }
    }
    
    static func brightnessToTuyaValue(_ percentage: Double) -> Int {
        Int(lerp(percentage, min: 10, max: 1000))
    }
    
    static func tuyaValueToBrightness(_ tuyaValue: Int) -> Double {
        ilerp(Double(tuyaValue), min: 10, max: 1000)
    }
    
    /// Convert an RGB value to the hex representation expected by Tuya Bulb.
    func colorToTuyaValue(_ color: Color) throws -> String {
        switch bulbType {
        case .A:
            return color.tuyaTypeAValue
            
        case .B:
            return color.tuyaTypeBValue
        }
    }
    
    /// Converts the hexvalue used by Tuya for colour representation into an RGB value
    func tuyaValueToColor(hexValue: String) throws -> Color {
        switch bulbType {
        case .A:
            return try Color(tuyaTypeAValue: hexValue)
            
        case .B:
            return try Color(tuyaTypeBValue: hexValue)
        }
    }
    
    /// Sets a timer
    /// If the device is off, it wil turn on when the timer is triggered
    /// If the device is on, it wil turn off when the timer is triggered
    @discardableResult
    public func setTimerSeconds(_ seconds: Int) async throws -> Response {
        try await setValue(seconds, for: .timer)
    }
    
    @discardableResult
    public func setMode(_ mode: Mode) async throws -> Response {
        try await setValue(mode, for: .mode)
    }

    @discardableResult
    public func setCustomScene(_ customScene: CustomScene, changeMode: Bool = true) async throws -> Response {
        var dataPoints: [DataPointKey: any Codable] = [
            .customScene: customScene.rawValue
        ]
        
        if changeMode {
            dataPoints[.mode] = Mode.scene
        }
        
        return try await setValues(dataPoints)
    }
    
    @discardableResult
    public func setScenePreset(_ scenePreset: ScenePreset) async throws -> Response {
        try await setValue(scenePreset, for: .scenePreset)
    }
    
    @discardableResult
    public func setBrightness(_ brightness: Double) async throws -> Response {
        let value = Self.brightnessToTuyaValue(brightness)
        
        return try await setValue(value, for: .brightness)
    }
    
    public func setTemperatureFast(_ temperature: Double, brightness: Double, transition: Transition = .fade) async throws {
        let color = Color(r: 0, g: 0, b: 0)
        
        return try await setColorAndTemperatureFast(
            color: color,
            temperature: temperature,
            brightness: brightness
        )
    }
    
    public func setColorFast(_ color: Color, transition: Transition = .fade) async throws {
        let temperature: Double = 0
        let brightness: Double = 0
        
        return try await setColorAndTemperatureFast(
            color: color,
            temperature: temperature,
            brightness: brightness
        )
    }
    
    /// This is an on-device optimisation that allows for quick/graceful scrubbing of colours
    /// This is what you're seeing when you scrub through the hue picker in the SmartLife app
    ///
    /// Note: the SmartLife app also throttles this at one call every 150ma
    /// You should also consider doing this to achieve the best effect
    ///
    /// Note: this does not persist the colour
    /// In the contact of a UI whereby the user is scrubbing colours, you should consider calling `setColor` at the end to persist
    private func setColorAndTemperatureFast(color: Color, temperature: Double = 0, brightness: Double = 0, transition: Transition = .fade) async throws {
        // String value of data point:
        // ┌─┬┬───┬───┬───┬───┬────┐
        // │ THHHHSSSSVVVVBBBBWWWW │
        // └─┼┼───┼───┼───┼───┼────┘
        //   ││   │   │   │   │
        //   ││   │   │   │   └─ Warmth - (0-1000)
        //   ││   │   │   └─ Brightness ─ (0-1000)
        //   ││   │   └─ Value ────────── (0-1000)
        //   ││   └─ Saturation ───────── (0-1000)
        //   │└─ Hue ──────────────────── (0-1000)
        //   └─ Transition ────────────── (0/1)
        //
        // Example:
        // ┌───────────────────────┐
        // │ 1002803e803e800000000 │
        // └───────────────────────┘
        
        let dataPointIndex = try dataPointIndex(forKey: .control)
        
        let colorValue = try colorToTuyaValue(color)
        let brightnessValue = Int(brightness * 1000).zeroPaddedHex4
        let temperatureValue = Int(temperature * 1000).zeroPaddedHex4
        
        let string = "\(transition.rawValue)\(colorValue)\(brightnessValue)\(temperatureValue)"
        
        try await send(
            command: .control,
            data: [dataPointIndex: string]
        )
    }
    
    public func setColorTemperature(_ temperature: Double, brightness: Double, changeMode: Bool = true) async throws -> Response {
        let temperatureValue = Int(temperature * 1000)
        let brightnessValue = Int(brightness * 1000)

        var dataPoints: [DataPointKey: any Codable] = [
            .temperature: temperatureValue,
            .brightness: brightnessValue
        ]
        
        if changeMode {
            dataPoints[.mode] = Mode.white
        }
        
        return try await setValues(dataPoints)
    }
    
    /// Set the colour of the bulb
    @discardableResult
    public func setColor(_ color: Color, changeMode: Bool = true) async throws -> Response {
        // String value of data point:
        // ┌─┬───┬───┬────┐
        // │ HHHHSSSSVVVV │
        // └─┼───┼───┼────┘
        //   │   │   │
        //   │   │   └─ Value ─- (0-1000)
        //   │   └─ Saturation - (0-1000)
        //   └─ Hue ─────────-── (0-1000)
        //
        // Example:
        // ┌──────────────┐
        // │ 002803e803e8 │
        // └──────────────┘
        
        let hexValue = try colorToTuyaValue(color)
        let string = "\(hexValue)"
        
        var dataPoints: [DataPointKey: any Codable] = [
            .color: string
        ]
        
        if changeMode {
            dataPoints[.mode] = Mode.color
        }
        
        return try await setValues(dataPoints)
    }
}

//
//  Color.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

import Lerp

public struct Color: RawRepresentable, Equatable, Sendable {
    /// Red component
    public let r: Double
    /// Green component
    public let g: Double
    /// Blue component
    public let b: Double
    
    public var rawValue: String {
        tuyaTypeBValue
    }
    
    public var hsv: (h: Double, s: Double, v: Double) {
        Self.rgbToHSV(r: r, g: g, b: b)
    }
    
    var tuyaTypeAValue: String {
        var hexValueRGB = ""
        
        hexValueRGB += Int(r * 255).zeroPaddedHex2
        hexValueRGB += Int(g * 255).zeroPaddedHex2
        hexValueRGB += Int(b * 255).zeroPaddedHex2

        var hexValueHSV = ""
        
        let hsv = hsv
        
        hexValueHSV += Int(hsv.h * 360).zeroPaddedHex2
        hexValueHSV += Int(hsv.s * 255).zeroPaddedHex2
        hexValueHSV += Int(hsv.v * 255).zeroPaddedHex2

        if hexValueHSV.count == 7 {
            hexValueHSV = "0" + hexValueHSV
        }
        else {
            hexValueHSV = "00" + hexValueHSV
        }
        
        return hexValueRGB + hexValueHSV
    }
    
    var tuyaTypeBValue: String {
        var hexValueHSV = ""
        
        hexValueHSV += Int(hsv.h *  360).zeroPaddedHex4
        hexValueHSV += Int(hsv.s * 1000).zeroPaddedHex4
        hexValueHSV += Int(hsv.v * 1000).zeroPaddedHex4
        
        return hexValueHSV
    }
    
    public init(r: Double, g: Double, b: Double) {
        self.r = r
        self.g = g
        self.b = b
    }
    
    public init(h: Double, s: Double, v: Double) {
        let (r, g, b) = Self.hsvToRGB(h: h, s: s, v: v)
        
        self.r = r
        self.g = g
        self.b = b
    }
    
    public init?(rawValue: String) {
        do {
            self = try .init(tuyaTypeBValue: rawValue)
        }
        catch {
            return nil
        }
    }
    
    init(tuyaTypeAValue: String) throws {
//        guard rawValue.count == 6 else {
//            return nil
//        }
        
        let r = Double(tuyaTypeAValue.hexToInt(0..<2)) / 255
        let g = Double(tuyaTypeAValue.hexToInt(2..<4)) / 255
        let b = Double(tuyaTypeAValue.hexToInt(4..<6)) / 255
        
        self = .init(r: r, g: g, b: b)
    }
    
    init(tuyaTypeBValue: String) throws {
//        guard rawValue.count == 12 else {
//            return nil
//        }
        
        let h = Double(tuyaTypeBValue.hexToInt(0..<4))  / 360.0
        let s = Double(tuyaTypeBValue.hexToInt(4..<8))  / 1000.0
        let v = Double(tuyaTypeBValue.hexToInt(8..<12)) / 1000.0
        
        self = .init(h: h, s: s, v: v)
    }
    
    init(hex: Int) {
        let components = (
            r: CGFloat((hex >> 16) & 0xff) / 255,
            g: CGFloat((hex >> 08) & 0xff) / 255,
            b: CGFloat((hex >> 00) & 0xff) / 255
        )
        
        self.init(r: components.r, g: components.g, b: components.b)
    }
    
    /// Convert red/green/blue to hue/saturation/value
    public static func rgbToHSV(r: Double, g: Double, b: Double) -> (h: Double, s: Double, v: Double) {
        let cmax = max(r, g, b)
        let cmin = min(r, g, b)
        let diff = cmax - cmin
        
        var h: Double = 0
        var s: Double = 0
        let v = cmax
        
        if cmax != 0 {
            s = diff / cmax
        }
        
        if diff != 0 {
            switch cmax {
            case r: h = (g - b) / diff + (g < b ? 6 : 0)
            case g: h = (b - r) / diff + 2
            case b: h = (r - g) / diff + 4
            default: break
            }
            h /= 6
        }
        
        return (h, s, v)
    }
    
    /// Convert hue/saturation/value to red/green/blue
    public static func hsvToRGB(h: Double, s: Double, v: Double) -> (r: Double, g: Double, b: Double) {
        let i = Int(h * 6)
        let f = h * 6 - Double(i)
        let p = v * (1 - s)
        let q = v * (1 - f * s)
        let t = v * (1 - (1 - f) * s)
        
        let r: Double
        let g: Double
        let b: Double
        
        switch i % 6 {
        case 0:  (r, g, b) = (v, t, p)
        case 1:  (r, g, b) = (q, v, p)
        case 2:  (r, g, b) = (p, v, t)
        case 3:  (r, g, b) = (p, q, v)
        case 4:  (r, g, b) = (t, p, v)
        case 5:  (r, g, b) = (v, p, q)
        default: (r, g, b) = (0, 0, 0)
        }
        
        return (r, g, b)
    }
    
    public static var red:    Color { .init(r: 1, g: 0, b: 0) }
    public static var yellow: Color { .init(r: 1, g: 1, b: 0) }
    public static var pink:   Color { .init(r: 1, g: 0, b: 1) }
    public static var cyan:   Color { .init(r: 0, g: 1, b: 1) }
    public static var green:  Color { .init(r: 0, g: 1, b: 0) }
    public static var blue:   Color { .init(r: 0, g: 0, b: 1) }
    
    public static var hueRainbow: [Color] { [
        .red, .yellow, .green, .cyan, .blue, .pink, .red
    ] }
}

extension Color {
    public static var warmWhite: [Color] { [
        .init(hex: 0xfed071), .init(hex: 0xd5effe)
    ] }
    
    public init(temperature: CGFloat) {
        self = .warmWhite.first!.lerp(to: .warmWhite.last!, fraction: temperature)
    }
}

extension Color {
    public func lerp(to toColor: Color, fraction: CGFloat) -> Color {
        let fraction = clamp(fraction, min: 0, max: 1)
        
        return Color(
            r: r + (toColor.r - r) * fraction,
            g: g + (toColor.g - g) * fraction,
            b: b + (toColor.b - b) * fraction
        )
    }
}

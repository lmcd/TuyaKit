//
//  BulbDevice+UIKit.swift
//  TuyaKit
//
//  Created by Lee McDermott on 30/01/2025.
//

import Foundation

#if canImport(UIKit)
import AppKit

extension UIColor {
    var components: (red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat) {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)

        return (red, green, blue, alpha)
    }
}

extension Color {
    public var uiColor: NSColor {
        UIColor(red: r, green: g, blue: b, alpha: 1)
    }
    
    public init(uiColor: UIColor) {
        self.init(r: components.red, g: components.green, b: components.blue)
    }
}
#endif

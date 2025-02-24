//
//  BulbDevice+AppKit.swift
//  TuyaKit
//
//  Created by Lee McDermott on 30/01/2025.
//

import Foundation

#if canImport(AppKit)
import AppKit

extension Color {
    public var nsColor: NSColor {
        NSColor(red: r, green: g, blue: b, alpha: 1)
    }
    
    public init(nsColor: NSColor) {
        self.init(r: nsColor.redComponent, g: nsColor.greenComponent, b: nsColor.blueComponent)
    }
}
#endif

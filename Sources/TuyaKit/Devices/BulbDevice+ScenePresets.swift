//
//  File.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Foundation

extension BulbDevice.CustomScene {
    static var smartLife_Night: Self {
        .init(rawValue: "000e0d0000000000000000c80000")!
    }
    
    static var smartLife_Read: Self {
        .init(rawValue: "010e0d0000000000000003e801f4")!
    }
    
    static var smartLife_Working: Self {
        .init(rawValue: "020e0d0000000000000003e803e8")!
    }
    
    static var smartLife_Dazzling: Self {
        .init(rawValue: "06464601000003e803e800000000464601007803e803e80000000046460100f003e803e800000000")!
    }
    
    static var smartLife_Gorgeous: Self {
        .init(rawValue: "07464602000003e803e800000000464602007803e803e80000000046460200f003e803e800000000464602003d03e803e80000000046460200ae03e803e800000000464602011303e803e800000000")!
    }
}

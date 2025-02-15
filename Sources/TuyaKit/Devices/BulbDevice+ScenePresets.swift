//
//  File.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Foundation

extension BulbDevice.CustomScene {
    /*
     CustomScene(
         id: 0,
         segments: [
             .init(
                 transitionInterval: 14,
                 duration: 13,
                 transition: .instant,
                 color: Color(r: 0.0, g: 0.0, b: 0.0),
                 brightness: 0.2,
                 temperature: 0.0
             ),
         ]
     )
     */
    public static var smartLife_Night: Self {
        .init(rawValue: "000e0d0000000000000000c80000")!
    }
    
    /*
     CustomScene(
         id: 1,
         segments: [
             .init(
                 transitionInterval: 14,
                 duration: 13,
                 transition: .instant,
                 color: Color(r: 0.0, g: 0.0, b: 0.0),
                 brightness: 1.0,
                 temperature: 0.5
             ),
         ]
     )
     */
    public static var smartLife_Read: Self {
        .init(rawValue: "010e0d0000000000000003e801f4")!
    }
    
    
    /*
     CustomScene(
         id: 2,
         segments: [
             .init(
                 transitionInterval: 14,
                 duration: 13,
                 transition: .instant,
                 color: Color(r: 0.0, g: 0.0, b: 0.0),
                 brightness: 1.0,
                 temperature: 1.0
             ),
         ]
     )
     */
    public static var smartLife_Working: Self {
        .init(rawValue: "020e0d0000000000000003e803e8")!
    }
    
    /*
     CustomScene(
         id: 6,
         segments: [
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .jumping,
                 color: Color(r: 1.0, g: 0.0, b: 0.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .jumping,
                 color: Color(r: 0.0, g: 1.0, b: 0.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .jumping,
                 color: Color(r: 0.0, g: 0.0, b: 1.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
         ]
     )
     */
    public static var smartLife_Dazzling: Self {
        .init(rawValue: "06464601000003e803e800000000464601007803e803e80000000046460100f003e803e800000000")!
    }
    
    /*
     CustomScene(
         id: 7,
         segments: [
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .fade,
                 color: Color(r: 1.0, g: 0.0, b: 0.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .fade,
                 color: Color(r: 0.0, g: 1.0, b: 0.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .fade,
                 color: Color(r: 0.0, g: 0.0, b: 1.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .fade,
                 color: Color(r: 0.9833333333333334, g: 1.0, b: 0.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .fade,
                 color: Color(r: 0.0, g: 1.0, b: 0.8999999999999999),
                 brightness: 0.0,
                 temperature: 0.0
             ),
             .init(
                 transitionInterval: 70,
                 duration: 70,
                 transition: .fade,
                 color: Color(r: 0.583333333333333, g: 0.0, b: 1.0),
                 brightness: 0.0,
                 temperature: 0.0
             ),
         ]
     )
     */
    public static var smartLife_Gorgeous: Self {
        .init(rawValue: "07464602000003e803e800000000464602007803e803e80000000046460200f003e803e800000000464602003d03e803e80000000046460200ae03e803e800000000464602011303e803e800000000")!
    }
}

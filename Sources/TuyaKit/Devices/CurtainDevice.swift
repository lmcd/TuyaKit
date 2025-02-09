//
//  File.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Foundation

public class CutainDevice: Device<CutainDevice.DataPointKey> {
    public enum DataPointKey: Int, DataPointKeyable {
        case curtainSwitch1 = 1
        case percentControl1 = 2
        case callibrationMode1 = 3
        
        case curtainSwitch2 = 4
        case percentControl2 = 5
        case callibrationMode2 = 6
        
        case steerDirection1 = 8
        case steerDirection2 = 9
        
        case quickCalibration1 = 10
        case quickCalibration2 = 11
        
        case motorMode1 = 12
        case motorMode2 = 13
        
        case lightMode = 14
    }
    
    public enum SwitchMode: String {
        case open
        case stop
        case close
        case `continue`
    }
    
    public enum CalibrationMode: String {
        case start
        case end
    }
    
    public enum SteerDirection: String {
        case forward
        case back
    }
    
    public enum MotorMode: String {
        case strongPower = "strong_power"
        case dryContact = "dry_contact"
    }
    
    public enum LightMode: String {
        case relay
        case pos
        case none
    }
}

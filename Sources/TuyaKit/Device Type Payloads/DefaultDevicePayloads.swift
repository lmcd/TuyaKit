//
//  DefaultDevicePayloads.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

// Default set of payloads
struct DefaultDevicePayloads: DevicePayloads {
    struct APConfigPayload: TuyaPayload {
        let gwId: String
        let devId: String
        let uid: String
        let t: String
        
        init(deviceID: String, dps: CommandData?) {
            self.gwId = deviceID
            self.devId = deviceID
            self.uid = deviceID
            self.t = String(Int(Date().timeIntervalSince1970))
        }
    }
    
    struct ControlPayload: TuyaPayload {
        let uid: String
        let devId: String
        let t: String
        let dps: CommandData?
        
        init(deviceID: String, dps: CommandData?) {
            self.uid = deviceID
            self.devId = deviceID
            self.t = String(Int(Date().timeIntervalSince1970))
            self.dps = dps
        }
    }
    
    struct HeartbeatPayload: TuyaPayload {
        let gwId: String
        let devId: String
        
        init(deviceID: String, dps: CommandData?) {
            self.gwId = deviceID
            self.devId = deviceID
        }
    }
    
    struct StatusPayload: TuyaPayload {
        let gwId: String
        let devId: String
        
        init(deviceID: String, dps: CommandData?) {
            self.gwId = deviceID
            self.devId = deviceID
        }
    }
    
    struct DPQueryPayload: TuyaPayload {
        let gwId: String
        let devId: String
        
        init(deviceID: String, dps: CommandData?) {
            self.gwId = deviceID
            self.devId = deviceID
        }
    }
    
    struct ControlNewPayload: TuyaPayload {
        let devId: String
        let uid: String
        let t: Date
        let dps: CommandData?
        
        init(deviceID: String, dps: CommandData?) {
            self.devId = deviceID
            self.uid = deviceID
            self.t = .now
            self.dps = dps
        }
    }
    
    struct DPQueryNewPayload: TuyaPayload {
        let devId: String
        let uid: String
        let t: Date
        let dps: CommandData?
        
        init(deviceID: String, dps: CommandData?) {
            self.devId = deviceID
            self.uid = deviceID
            self.t = .now
            self.dps = dps
        }
    }
    
    struct UpdateDPSPayload: TuyaPayload {
        let dpId: CommandData?
        
        init(deviceID: String, dps: CommandData?) {
            self.dpId = dps ?? [18, 19, 20]
        }
    }
}

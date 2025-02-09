//
//  ZigbeeDevicePayloads.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

struct ZigbeeDevicePayloads: DevicePayloads {
    typealias APConfigPayload = DefaultDevicePayloads.APConfigPayload
    
    struct ControlPayload: TuyaPayload {
        struct Data {
            let cid: String
        }
        let `protocol`: Int
        let devId: String
        let t: String
        let dps: CommandData?
        
        init(deviceID: String, dps: CommandData?) {
            self.protocol = 5
            self.devId = deviceID
            self.t = String(Int(Date().timeIntervalSince1970))
            self.dps = dps
        }
    }
    
    typealias HeartbeatPayload = DefaultDevicePayloads.HeartbeatPayload
    typealias StatusPayload = DefaultDevicePayloads.StatusPayload
    typealias DPQueryPayload = DefaultDevicePayloads.DPQueryPayload
    typealias UpdateDPSPayload = DefaultDevicePayloads.UpdateDPSPayload
}

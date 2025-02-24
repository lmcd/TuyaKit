//
//  ZigbeeDevicePayloads.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

struct ZigbeeV3_5DevicePayloads: DevicePayloads {
    struct ControlPayload: TuyaPayload {
        struct Data: Codable {
            let cid: String
            let dps: CommandData?
        }
        
        let `protocol`: Int
        let t: Int
        let data: Data
        
        init(deviceID: String, dps: CommandData?) {
            self.protocol = 5
            self.t = Int(Date().timeIntervalSince1970)
            self.data = .init(cid: deviceID, dps: dps)
        }
    }
    
    var control: TuyaPayload.Type? { ControlPayload.self }
}

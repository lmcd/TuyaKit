//
//  GatewayV3_4DevicePayloads.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

struct GatewayV3_4DevicePayloads: DevicePayloads {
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
    
    struct DPQueryPayload: TuyaPayload {
        let cid: String
        
        init(deviceID: String, dps: CommandData?) {
            self.cid = deviceID
        }
    }
    
    struct SubdeviceQueryPayload: TuyaPayload {
        struct Data: Codable {
            let cids: [String]
            
            init(cids: [String] = []) {
                self.cids = cids
            }
        }
        
        let reqType: String
        let data: Data
        
        init(deviceID: String, dps: CommandData?) {
            self.reqType = "subdev_online_stat_query"
            self.data = .init()
        }
    }
    
    var control: TuyaPayload.Type? { ControlPayload.self }
    var dpQuery: TuyaPayload.Type? { DPQueryPayload.self }
    var subdeviceQuery: TuyaPayload.Type? { SubdeviceQueryPayload.self }
}

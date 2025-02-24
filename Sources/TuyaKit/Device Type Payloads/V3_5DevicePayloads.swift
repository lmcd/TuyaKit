//
//  DefaultDevicePayloads.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

struct V3_5DevicePayloads: DevicePayloads {
    struct ControlPayload: TuyaPayload {
        struct Data: Codable {
            let dps: CommandData?
        }
        
        var commandOverride: Command? { .controlNew }
        
        let `protocol`: Int
        let t: Int
        let data: Data

        init(deviceID: String, dps: CommandData?) {
            self.protocol = 5
            self.t = Int(Date().timeIntervalSince1970)
            self.data = .init(dps: dps)
        }
    }
    
    struct DPQueryPayload: TuyaPayload {
        var commandOverride: Command? { .dpQueryNew }
        
        init(deviceID: String, dps: CommandData?) {}
    }
    
    var control: TuyaPayload.Type? = ControlPayload.self
    var dpQuery: TuyaPayload.Type? = DPQueryPayload.self
}

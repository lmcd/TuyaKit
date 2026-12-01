//
//  Command.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

/// Each message sent to, or received from the device, contains a UInt32/4-byte `Command` that determines the purpose of the message.
///
/// See here: https://github.com/tuya/tuya-iotos-embeded-sdk-wifi-ble-bk7231n/blob/master/sdk/include/lan_protocol.h
public enum Command: UInt32, Sendable {
    /// Begin session key negotiation for >= v3.4 devices
    ///
    /// `FRM_SECURITY_TYPE3` in Tuya SDK
    case sessionKeyNegStart = 3
    
    /// Response from `sessionKeyNegStart`. Payload data is used to negotiate a new session key for encryption.
    ///
    /// `FRM_SECURITY_TYPE4` in Tuya SDK
    case sessionKeyNegResponse = 4
    
    /// Finalise session key negotiation with the device
    ///
    /// `FRM_SECURITY_TYPE5` in Tuya SDK
    case sessionKeyNegFinish = 5
    
    /// Control the device by setting writable data points
    ///
    /// `FRM_TP_CMD` in Tuya SDK
    case control = 7
    
    /// `FRM_TP_STAT_REPORT` in Tuya SDK
    case status = 8
    
    /// Sent periodically to devices to keep the connection alive
    ///
    /// `FRM_TP_HB` in Tuya SDK
    case heartbeat = 9
    
    /// Query data points
    ///
    /// `FRM_LAN_QUERY_DP` in Tuya SDK
    case dpQuery = 10
    
    case controlNew = 13 // FRM_TP_NEW_CMD
    case dpQueryNew = 16 // FRM_QUERY_STAT_NEW
    
    /// Update data points
    ///
    /// `FRM_LAN_QUERY_DP` in Tuya SDK
    case updateDPs = 18
    
    /// Broadcasted by devices over UDP to advertise their presence
    case updBroadcast = 19
    
    /// Sent by a client (such as the SmartLife app), to request UDP advertisement from listening devices
    case requestDeviceInfo = 37
    
    /// Query a gateway device for attached subdevices
    ///
    /// `FRM_LAN_EXT_STREAM` in Tuya SDK
    case subdeviceQuery = 64
    
    /// `FRM_TP_CFG_WF` in Tuya SDK
    case apConfig = 1
}

extension Command {
    var skipsProtocolHeader: Bool {
        switch self {
        case .dpQuery,
             .dpQueryNew,
             .updateDPs,
             .heartbeat,
             .sessionKeyNegStart,
             .sessionKeyNegResponse,
             .sessionKeyNegFinish,
             .updBroadcast,
             .subdeviceQuery:
            return true
        default:
            return false
        }
    }
    
    /// Can multiple responses with the same `Command` be merged
    /// For example, don't send an outgoing`dpQuery` message if we're already waiting for an incoming `dpQuery` message,
    /// Instead, merge both responses.
    var responsesCanBeMerged: Bool {
        switch self {
        case .dpQuery,
             .dpQueryNew:
            return true
        default:
            return false
        }
    }
}

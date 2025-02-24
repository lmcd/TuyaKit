//
//  Command.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

public enum Command: UInt32, Sendable {
    // See here: https://github.com/tuya/tuya-iotos-embeded-sdk-wifi-ble-bk7231n/blob/master/sdk/include/lan_protocol.h
    
    // Session key negotiation for >= v3.4
    case sessionKeyNegStart    = 3  // FRM_SECURITY_TYPE3
    case sessionKeyNegResponse = 4  // FRM_SECURITY_TYPE4
    case sessionKeyNegFinish   = 5  // FRM_SECURITY_TYPE5
    
    // Others used in TuyaKit
    case control           = 7  // FRM_TP_CMD
    case status            = 8  // FRM_TP_STAT_REPORT
    case heartbeat         = 9  // FRM_TP_HB
    case dpQuery           = 10 // FRM_QUERY_STAT
    case updateDPs         = 18 // FRM_LAN_QUERY_DP
    case updBroadcast      = 19
    case requestDeviceInfo = 37
    
    // Not yet used in TuyaKit
    case apConfig          = 1  // FRM_TP_CFG_WF. Only used for ap 3.0 network config
    case active            = 2  // FRM_TP_ACTV
    case unbind            = 6  // FRM_TP_UNBIND_DEV
    case queryWifi         = 11 // FRM_SSID_QUERY
    case tokenBind         = 12 // FRM_USER_BIND_REQ
    case controlNew        = 13 // FRM_TP_NEW_CMD
    case enableWifi        = 14 // FRM_ADD_SUB_DEV_CMD
    case wifiInfo          = 15 // FRM_CFG_WIFI_INFO
    case dpQueryNew        = 16 // FRM_QUERY_STAT_NEW
    case sceneExecute      = 17 // FRM_SCENE_EXEC
    case apConfigNew       = 20 // FRM_AP_CFG_WF_V40
    case boardcastLPV34    = 35 // FR_TYPE_BOARDCAST_LPV34
    case lanExtStream      = 64 // FRM_LAN_EXT_STREAM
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
             .lanExtStream:
            return true
        default:
            return false
        }
    }
    
    /// Can multiple responses with the same `Command` be merged
    /// For example, if a `dpQuery` message is being waiting on twice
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

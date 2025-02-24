//
//  DeviceGroup.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

struct AnyDevice: Hashable {
    static func == (lhs: AnyDevice, rhs: AnyDevice) -> Bool {
        lhs.value.id == rhs.value.id
    }
    
    public func hash(into hasher: inout Hasher) {
        hasher.combine(value.id)
    }
    
    var value: any Deviceable
}

public class DeviceGroup {
    struct TinyTuyaDevices: Codable {
        let timestamp: Date
        let devices: [DeviceJSON]
        
        struct DeviceJSON: Codable {
            enum CodingKeys: String, CodingKey {
                case id
                case name
                case room
                case address = "ip"
                case localKey = "key"
                case version = "ver"
                case type
            }
            
            enum Category: String {
                case light = "dj"
                case ceilingLight = "xdd"
                
                var deviceType: (any Deviceable.Type) {
                    switch self {
                    case .light:
                        return BulbDevice.self
                    default:
                        fatalError("fuck")
                    }
                }
            }
            
            let id: String
            let name: String?
            let room: String?
            let address: String?
            let localKey: String?
            let version: ProtocolVersion
            var type: String?
        }
    }
    
    enum Error: LocalizedError {
        case notAFileURL
    }
    
    public private(set) var roomDevices: [String: [any Deviceable]] = [:]
    public private(set) var devices: [any Deviceable] = []
    
    public init(devices: [any Deviceable] = []) {
        self.devices = devices
    }
    
    public func devices<T: Deviceable>(ofType: T.Type) -> Set<T> {
        Set(devices.compactMap { $0 as? T })
    }
    
    @discardableResult
    public func addDevices(fromFileAt url: URL, connectionSettings: ConnectionSettings) throws -> [any Deviceable] {
        
        guard url.isFileURL else {
            throw Error.notAFileURL
        }
        
        let fileManager = FileManager.default
        
        guard let data = fileManager.contents(atPath: url.path) else {
            return []
        }
        
        let jsonDecoder = JSONDecoder()
        jsonDecoder.dateDecodingStrategy = .secondsSince1970
        
        let tinyTuyaDevices = try jsonDecoder.decode(
            TinyTuyaDevices.self,
            from: data
        )
        
        let deviceType: any Deviceable.Type
        
        let devices: [any Deviceable] = tinyTuyaDevices.devices.compactMap { tuyaDevice in
            guard let address = tuyaDevice.address,
                  let localKey = tuyaDevice.localKey else {
                return nil
            }
            
            guard !address.isEmpty, !localKey.isEmpty else {
                return nil
            }
            
            let deviceType: any Deviceable.Type
            
            if tuyaDevice.type == "Light" {
                deviceType = BulbDevice.self
            }
            else {
                deviceType = PlugSwitchDevice.self
            }
            
            let device = deviceType.init(
                id: tuyaDevice.id,
                name: tuyaDevice.name,
                address: address,
                localKey: localKey,
                protocolVersion: tuyaDevice.version,
                connectionSettings: connectionSettings,
                logLevel: .debug
            )
            
            do {
                var devices = roomDevices[tuyaDevice.room!, default: []]
                devices.append(device)
                
                roomDevices[tuyaDevice.room!] = devices
            }
            
            return device
        }
        
        for device in devices {
            addDevice(device)
        }
        
        return devices
    }
    
    public func addDevice(_ device: any Deviceable) {
        devices.append(device)
    }
    
    public func removeDevice(_ device: any Deviceable) {
        devices.append(device)
    }
}

extension DeviceGroup {
    public var bulbDevices: Set<BulbDevice> {
        devices(ofType: BulbDevice.self)
    }
}

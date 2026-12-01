//
//  DeviceGroup.swift
//  TuyaKit
//
//  Created by Lee McDermott on 25/01/2025.
//

import Foundation

import CryptoSwift
import Lerp
import Logging
import NIO
import SmartHomeAdditions
import SwiftyJSON

public struct ConnectionSettings: Codable, Sendable {
    /// The number of seconds that TCP waits before timing out its handshake.
    let timeout: Int
    /// How many times should we retry if connection fails?
    let retryLimit: Int
    /// How long should we wait before trying to connect again after failure?
    let retryDelay: Int?
    /// How long should we wait between heartbeat messages, to keep the connection alive
    /// If `nil`, don't send hearbeats
    let heartbeatInterval: Int?
    
    public init(
        timeout: Int = 1,
        retryLimit: Int = 1,
        retryDelay: Int? = 1,
        heartbeatInterval: Int? = 3,
        dataPointCacheTime: Int? = nil
    ) {
        self.timeout = timeout
        self.retryLimit = retryLimit
        self.retryDelay = retryDelay
        self.heartbeatInterval = heartbeatInterval
    }
}

let eventLoopGroup = MultiThreadedEventLoopGroup(numberOfThreads: 4)

public protocol DataPointValue: Equatable, Codable, CustomStringConvertible, Sendable {
    
}

extension DataPointValue where Self: RawRepresentable, RawValue: CustomStringConvertible {
    public var description: String {
        rawValue.description
    }
}

extension Int:    DataPointValue {}
extension String: DataPointValue {}
extension Double: DataPointValue {}
extension Float:  DataPointValue {}
extension Bool:   DataPointValue {}

extension BulbDevice.CustomScene: DataPointValue {}
extension BulbDevice.Mode:        DataPointValue {}
extension BulbDevice.ScenePreset: DataPointValue {}
extension DimmerDevice.LightKind: DataPointValue {}

public class Device<DataPointKey: DataPointKeyable>: TuyaDeviceProtocol, Codable {
    public typealias DeviceClient = Client<DataPointKey>
    public typealias Event = DeviceClient.Event
    
    enum CodingKeys: CodingKey {
        case id
        case name
        case gatewayID
        case address
        case localKey
        case protocolVersion
        case connectionSettings
        case logLevel
    }
    
    public var eventPublisher: StreamPublisher<DeviceClient.Event> {
        client.eventPublisher
    }
    
    public var id: String { client.id }
    
    public var isConnected: Bool {
        get async {
            await client.isConnected
        }
    }
    
    private let client: DeviceClient
    
    required public init(
        id: String,
        gatewayID: String? = nil,
        address: String,
        localKey: String,
        protocolVersion: ProtocolVersion,
        connectionSettings: ConnectionSettings = .init(),
        logLevel: Logger.Level = .debug
    ) {
        let logger = {
            let rdnnIdentifier = "com.lmcd.TuyaKit.Device"
            
            var metadata: [String: String] {
                var metadata = [
                    "device-id": "\(id)",
                    "device-address": "\(address)",
                    "device-version": "\(protocolVersion.rawValue)"
                ]
                
                if let gatewayID {
                    metadata["device-gateway-id"] = "\(gatewayID)"
                }
                
                return metadata
            }
            
            return Logger(
                label: rdnnIdentifier,
                level: logLevel,
                metadata: metadata
            )
        }()
        
        self.client = Client<DataPointKey>(
            id: id,
            gatewayID: gatewayID,
            address: address,
            localKey: localKey,
            protocolVersion: protocolVersion,
            connectionSettings: connectionSettings,
            logger: logger
        )
        
        Task {
            // TODO: remove
            await client.setParent(self)
            await client.beginHeartbeat()
        }
    }
    
    public func setValue(_ value: any DataPointValue, forKey key: DataPointKey) async throws {
        try await client.setValue(value, forKey: key)
    }
    
    public func setValues(_ values: [DataPointKey: any DataPointValue]) async throws {
        try await client.setValues(values)
    }
    
    public func setValueFast(_ value: any DataPointValue, forKey key: DataPointKey) async throws {
        try await client.setValueFast(value, forKey: key)
    }
    
    public var allValues: [DataPointKey: any DataPointValue] {
        get async throws {
            try await client.dataPoints
        }
    }
    
    public func value<T: Sendable>(forKey key: DataPointKey) async throws -> T {
        try await client.value(forKey: key)
    }
    
    public func value<T: RawRepresentable & Sendable>(forKey key: DataPointKey) async throws -> T {
        try await client.value(forKey: key)
    }

    nonisolated func determinant() -> DataPointKey.Determinant {
        return .defaultValue
    }
    
    required public convenience init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        self.init(
            id: try container.decode(forKey: .id),
            gatewayID: try container.decode(forKey: .gatewayID),
            address: try container.decode(forKey: .address),
            localKey: try container.decode(forKey: .localKey),
            protocolVersion: try container.decode(forKey: .protocolVersion),
            connectionSettings: try container.decode(forKey: .connectionSettings),
            logLevel: try container.decode(forKey: .logLevel)
        )
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)

        try container.encode(id, forKey: .id)
        try container.encode(client.gatewayID, forKey: .gatewayID)
        try container.encode(client.address, forKey: .address)
        try container.encode(client.originalLocalKey, forKey: .localKey)
        try container.encode(client.protocolVersion, forKey: .protocolVersion)
        try container.encode(client.connectionSettings, forKey: .connectionSettings)
        try container.encode(client.logger.logLevel, forKey: .logLevel)
    }
}

extension Array where Element: TuyaDeviceProtocol {
    public var commonValues: [Element.DataPointKey: (any DataPointValue)?] {
        get async throws {
            // Get all unique keys from both dictionaries
            var dictionary: [Element.DataPointKey: (any DataPointValue)?] = [:]
            
            for device in self {
                let dataPoints = try await device.allValues
                
                for (key, dataPoint) in dataPoints {
                    if let existingDataPoint = dictionary[key] {
                        if existingDataPoint?.description != dataPoint.description {
                            dictionary[key] = nil
                        }
                    }
                    else {
                        dictionary[key] = dataPoint
                    }
                }
            }
            
            return dictionary
        }
    }
}

extension Device {
    static func lerp(_ percentage: Double, between range: ClosedRange<Int>) -> Int {
        Int(Lerp.lerp(
            percentage,
            min: Double(range.lowerBound),
            max: Double(range.upperBound)
        ))
    }
    
    static func ilerp(_ tuyaValue: Int, between range: ClosedRange<Int>) -> Double {
        Lerp.ilerp(
            Double(tuyaValue),
            min: Double(range.lowerBound),
            max: Double(range.upperBound)
        )
    }
}

extension Device {
    /// Test equality of two `Device`s
    public static func == (lhs: Device, rhs: Device) -> Bool {
        lhs.id == rhs.id
    }
    
    /// For `Hashable` conformance
    nonisolated public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

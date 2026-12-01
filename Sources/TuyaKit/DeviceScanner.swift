//
//  UDPListener.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

import Foundation

import AsyncAlgorithms
import NIO
import SwiftyJSON

public struct DiscoveredDeviceConfiguration: Codable {
    public let address: String
    public let id: String
    public let version: ProtocolVersion
}

/// Used to scan for local devices on the network, by detecting their UDP broadcasts
/// Note: some devices don't broadcast when connected somewhere else (e.g. SmartLife app) over TCP
public actor DeviceDiscovery {
    /// The IPv4 address of this machine
    var ipAddress: String? {
        guard let devices = try? System.enumerateDevices() else {
            return nil
        }
        
        let validNames = [
            // WiFi
            "en0",
            
            // Wired
            "en2", "en3", "en4",
        ]
        
        let ipAddresses = devices.filter {
            validNames.contains($0.name)
        }.compactMap { device -> String? in
            device.address?.ipAddress
        }.filter {
            // Filter IPv4 address
            $0.contains(".")
        }

        return ipAddresses.first
    }

    private let udp6667 = UDPClient(eventLoopGroup: eventLoopGroup)
    private let udp7000 = UDPClient(eventLoopGroup: eventLoopGroup)
    
    public init() {}
    
    /// Make v3.5 device discovery message data, that's used to provoke listening to devices into advertising themselves
    private func makeDeviceDiscoveryMessageData() throws -> Data {
        let data = [
            "from": "app",
            "ip": ipAddress!
        ]
        
        let message = Message(
            sequenceNumber: 0,
            command: .requestDeviceInfo,
            data: try JSON(data).rawData()
        )
        
        let coder = MessageCoder.makeUDPMessageCoder(protocolVersion: .v3_5)
        let messageData = try coder.encodeMessage(message: message)
        
        return messageData
    }
    
    public func discoverDevices(timeout: TimeInterval = 10) async throws -> AsyncStream<DiscoveredDeviceConfiguration> {
        let host = "0.0.0.0"
        
        try await udp6667.connect(host: host, port: 6667)
        try await udp7000.connect(host: host, port: 7000)
        
        try await udp7000.sendMessage(makeDeviceDiscoveryMessageData())
        
        let recieveStream6667 = try await udp6667.receiveStream()
        let recieveStream7000 = try await udp7000.receiveStream()
        
        let mergedStream = merge(recieveStream6667, recieveStream7000)
        
        return AsyncStream { continuation in
            Task {
                do {
                    try await withThrowingTaskGroup(of: Void.self) { group in
                        // Timeout task that throws an error if the time runs out
                        group.addTask {
                            try await Task.sleep(for: .seconds(timeout))
                            continuation.finish()
                        }
                        
                        // Task to consume items from the stream
                        group.addTask {
                            for try await data in mergedStream {
                                guard let message = MessageCoder.decodeUDPMessage(from: data),
                                      let json = try? message.json else {
                                    continue
                                }
                                
                                let ipAddress = json["ip"].stringValue
                                let id = json["gwId"].stringValue
                                let versionString = json["version"].stringValue
                                
                                guard let protocolVersion = ProtocolVersion(rawValue: versionString) else {
                                    continue
                                }
                                
                                let configuration = DiscoveredDeviceConfiguration(
                                    address: ipAddress,
                                    id: id,
                                    version: protocolVersion
                                )
                                
                                continuation.yield(configuration)
                            }
                        }
                        
                        // Wait for the first task to complete
                        try await group.next()
                        
                        // Cancel the remaining task(s)
                        group.cancelAll()
                    }
                }
                catch {
                    
                }
                
                await udp6667.close()
                await udp7000.close()
            }
        }
    }
}

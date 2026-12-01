//
//  Client.swift
//  TuyaKit
//
//  Created by Lee McDermott on 13/03/2025.
//

import Foundation

import Logging
import SmartHomeAdditions
import SwiftyJSON

public actor Client<DataPointKey: DataPointKeyable> {
    typealias Subscriber = SmartHomeAdditions.Subscriber<Event>
    typealias MessageContinuation = CheckedContinuation<Message, Swift.Error>
    
    enum IncomingPorts: UInt16 {
        /// TCP: Used by this library
        case lanControl = 6668
        
        /// UDP
        case deviceDiscovery = 6667
    }
    
    /// Not used, but left here for documentation purposes
    enum OutgoingPorts: UInt16 {
        /// TCP: This is API requests to https://iot.tuya.com / https://platform.tuya.com
        case tuyaCloudTLS = 443
        
        /// TCP: Devices connect to an MQTT broker on the Tuya cloud
        case tuyaCloudMQTT = 8883
    }
    
    public enum Event: Sendable {
        case connectionStateChanged(isConnected: Bool)
        case dataPointsChanged(keys: Set<DataPointKey>)
        case heartbeat
    }
    
    let logger: Logger
    
    /// A dictionary of Swift concurrency continuations, mapped by message sequence number
    /// `send` waits on these continuations for a response tagged with a given sequence number
    private var responseContinuations: [Command: [MessageContinuation]] = [:]
    
    /// A unique ID associated with the device
    nonisolated let id: String
    
    /// The ID of the gateway that manages this device
    /// If `nil`, there is no gateway and we're connecting directly to the device
    nonisolated let gatewayID: String?
    
    /// The IP address
    nonisolated let address: String
    
    var isConnected: Bool {
        get async {
            await tcpClient?.isConnected ?? false
        }
    }
    
    /// Device version, e.g. 3.1, 3.3, 3.4, 3.5
    nonisolated let protocolVersion: ProtocolVersion
    private var tcpClient: TCPClient?
    
    /// The local key specificed when initialising the device
    nonisolated let originalLocalKey: [UInt8]
    
    /// An incrementing number attached to each outgoing message
    private var currentSequenceNumber: UInt32 = 1
    
    let connectionSettings: ConnectionSettings
    
    /// Used to encode/decode `Message`s
    private var messageCoder: MessageCoder
    
    /// Used to encode outgoing messages
    /// Incoming messages use `SwiftyJSON` instead
    private let jsonEncoder = JSONEncoder()
    
    /// A long-running task that sends a heartbeat message at a regular interval
    private var heartbeatTask: Task<Void, Never>?
    
    private var connectionTask: Task<TCPClient, Swift.Error>?
    
    let eventPublisher = StreamPublisher<Event>()

    /// Like `knownDataPointIndexes`, but mapped to named keys
    var knownDataPointKeys: Set<DataPointKey> {
        get async throws {
            Set(try await dataPoints.keys)
        }
    }
    
    /// Retrieve live data points from the device and map them to named keys
    var dataPoints: [DataPointKey: any DataPointValue] {
        get async throws {
            if !cachedDataPoints.isEmpty {
                return cachedDataPoints
            }
            
            let json = try await sendAndRecieve(command: .dpQuery).json
            
            let dataPoints = jsonToDataPoints(json, command: .dpQuery)
            
            cachedDataPoints = dataPoints
            
            return dataPoints
        }
    }
    
    /// TuyaKit keeps data points fully in sync with the device
    /// Thia is where they're stored
    private var cachedDataPoints: [DataPointKey: any DataPointValue] = [:]

    init(
        id: String,
        gatewayID: String?,
        address: String,
        localKey: String,
        protocolVersion: ProtocolVersion,
        connectionSettings: ConnectionSettings,
        logger: Logger
    ) {
        self.id = id
        self.gatewayID = gatewayID
        self.address = address
        self.originalLocalKey = localKey.bytes
        self.protocolVersion = protocolVersion
        self.connectionSettings = connectionSettings
        self.messageCoder = .init(sessionKey: localKey.bytes, protocolVersion: protocolVersion)
        self.logger = logger
        
//        Task {
//            await beginHeartbeat()
//        }
    }
    
    deinit {
        heartbeatTask?.cancel()

        for (_, continuations) in responseContinuations {
            for continuation in continuations {
                continuation.resume(throwing: Error.deviceDeninitalized)
            }
        }
    }
    
    func setValues(_ values: [DataPointKey: any DataPointValue]) async throws {
        var indexedValues: [Int: any DataPointValue] = [:]
        
        for (key, value) in values {
            let index = try dataPointIndex(forKey: key)
            indexedValues[index] = value
        }
        
        let response = try await sendAndRecieve(
            command: .control,
            data: indexedValues
        ).json
        
        Swift.print("lol got response", response)

//        cachedDataPoints.merge(values) { (_, new) in new }
//
//        let keys = Set(values.keys)
//
//        await eventPublisher.publish(.dataPointsChanged(keys: keys))
//        logger.log(level: .debug, "⚡️ Manual Keys changed: \(keys).")
    }
    
    func setValueFast(_ value: any DataPointValue, forKey key: DataPointKey) async throws {
        let dataPointIndex = try dataPointIndex(forKey: key)

        try await send(
            command: .control,
            data: [dataPointIndex: value]
        )
    }
    
    func setValue(_ value: any DataPointValue, forKey key: DataPointKey) async throws {
        try await setValues([key: value])
    }

    func value<T>(forKey key: DataPointKey) async throws -> T {
        let dataPoints = try await dataPoints
        
        guard let dataPoint = dataPoints[key] else {
            throw Error.dataPointNotFound
        }
        
        guard let typedDataPoint = dataPoint as? T else {
            throw Error.couldNotCastDataPointToType
        }
        
        return typedDataPoint
    }
    
    func value<T: RawRepresentable>(forKey key: DataPointKey) async throws -> T {
        let dataPoints = try await dataPoints
        
        guard let dataPoint = dataPoints[key] as? T.RawValue else {
            throw Error.dataPointNotFound
        }
        
        guard let typedDataPoint = T.init(rawValue: dataPoint) else {
            throw Error.couldNotCastDataPointToType
        }
        
        return typedDataPoint
    }
    
    /// Test if the device supports a specific data point
    internal func supports(_ dataPointKey: DataPointKey) async throws -> Bool {
        try await knownDataPointKeys.contains(dataPointKey)
    }
    
    func beginHeartbeat() {
        heartbeatTask?.cancel()
        heartbeatTask = nil
        
        if let heartbeatInterval = connectionSettings.heartbeatInterval {
            heartbeatTask = Task {
                while !Task.isCancelled {
                    do {
                        // TODO: remove?
                        try await Task.sleep(for: .milliseconds(250))
                        
                        do {
                            try await sendHeartbeat()
                        }
                        catch {
                            await throwAllResponseContinuations(error)

                            throw error
                        }
                        
                        logger.debug("♥️ Heartbeat")
                        await eventPublisher.publish(.heartbeat)
                        
                        try Task.checkCancellation()
                        
                        try? await Task.sleep(for: .seconds(heartbeatInterval))
                    }
                    catch {
                        logger.error("⚠️ Heartbeat Failed. \(error.localizedDescription)")
                    }
                }
            }
        }
    }
    
    /// Reset list of response continuations, and resume every continuation in the old list with an error
    private func throwAllResponseContinuations(_ error: Swift.Error) async {
        logger.error("⚠️ Throqinf all responses. \(error.localizedDescription)")
        
        let oldContinuations = responseContinuations
        responseContinuations = [:]
        
        for (_, continuations) in oldContinuations {
            for continuation in continuations {
                continuation.resume(throwing: Error.deviceDeninitalized)
            }
        }
    }
    
    private func jsonToDataPoints(_ json: JSON, command: Command) -> [DataPointKey: any DataPointValue] {
        var jsonData = json
        
        if protocolVersion >= .v3_4 && command == .status {
            jsonData = json["data"]
        }
        
        if gatewayID != nil,
           jsonData["cid"].string != id {
            return [:]
        }
        
        let jsonDataPoints = jsonData["dps"]
        
        var dataPoints: [DataPointKey: any DataPointValue] = [:]
        
        for (string, value) in jsonDataPoints {
            guard let index = Int(string),
                  let key = dataPointKey(at: index) else {
                continue
            }
            
            switch value.type {
            case .bool:
                dataPoints[key] = value.boolValue
            case .number:
                dataPoints[key] = value.intValue
            case .string:
                dataPoints[key] = value.stringValue
            default:
                break
            }
        }
        
        return dataPoints
    }

    func negotiateSessionKey(on tcpClient: TCPClient) async throws -> [UInt8] {
        /// Not-so-random random key
        let localNonce = "0123456789abcdef".bytes

        let startMessage = Message(
            sequenceNumber: 1,
            command: .sessionKeyNegStart,
            data: Data(localNonce)
        )
        let startMessageData = try messageCoder.encodeMessage(message: startMessage)
        
        try await tcpClient.sendMessage(startMessageData)
        
        let responseMessageData = try await tcpClient.receiveMessage()
        
        let responseMessage = try messageCoder.decodeMessage(from: responseMessageData, isReturningMessage: true)
        
        let (newSessionKey, remoteNonceDigest) = try messageCoder.generateSessionKey(
            localNonce: Data(localNonce),
            responseMessage: responseMessage
        )
        
        let finishMessage = Message(
            sequenceNumber: 2,
            command: .sessionKeyNegFinish,
            data: Data(remoteNonceDigest)
        )
        let finishMessageData = try messageCoder.encodeMessage(message: finishMessage)
        
        try await tcpClient.sendMessage(finishMessageData)
        
        return newSessionKey
    }
    
    func connect(retryCount: Int = 0) async throws -> TCPClient {
        if let tcpClient = try? await connectionTask?.value {
            if await tcpClient.isConnected {
                return tcpClient
            }
        }
        
        logger.log(level: .info, "Starting new connect()")
        
        tcpClient = nil
        connectionTask = nil
        
        // Reset session key
        messageCoder.sessionKey = originalLocalKey
        // Reset sequence number
        currentSequenceNumber = 1
        // Reset cached data points
        cachedDataPoints = [:]
        
        let connectionTask = Task {
            let tcpClient = TCPClient(eventLoopGroup: eventLoopGroup)
            
            var currentTryCount = 1
            
            while true {
                logger.log(level: .debug, "🟡 Connecting (attempt \(currentTryCount))")
                
                do {
                    try await tcpClient.connect(host: address, port: Int(IncomingPorts.lanControl.rawValue))
                    break
                }
                catch {
                    if currentTryCount >= connectionSettings.retryLimit {
                        logger.log(level: .debug, "🔴 Connecting failed. \(error.localizedDescription)")
                        throw Error.connectionFailed(error: error)
                    }
                    else {
                        if let retryDelay = connectionSettings.retryDelay {
                            try await Task.sleep(for: .seconds(retryDelay))
                        }
                        
                        currentTryCount += 1
                    }
                }
            }
            
            logger.log(level: .debug, "🟢 Connected")
            
            if protocolVersion >= .v3_4 {
                logger.log(level: .debug, "🔑 Negotiating session key...")
                
                messageCoder.sessionKey = try await negotiateSessionKey(on: tcpClient)
                
                logger.log(level: .debug, "🔑 Negotiated session key")
                
                // Device will only respond if the sequence number starts from 3
                currentSequenceNumber = 3
            }
            
            var events: [Event] = []
            
            let command: Command = .dpQuery
            
            try await send(command: command, on: tcpClient)
            logger.log(level: .debug, "Sent initial `dpQuery`")
            
            let dataPointsMessageData = try await tcpClient.receiveMessage()
            
            logger.log(level: .debug, "Recieved `dpQuery` response")
            
            let responseMessage = try? messageCoder.decodeMessage(
                from: dataPointsMessageData,
                isReturningMessage: true
            )
            
            logger.log(level: .debug, "Decoded `dpQuery` message")
            
            if let responseMessage {
                let initialDataPoints = jsonToDataPoints(try responseMessage.json, command: command)
                
                let keys = Set(initialDataPoints.keys)
                
                cachedDataPoints = initialDataPoints
                
                logger.log(level: .debug, "Publishing event")
                
                events.append(.dataPointsChanged(keys: keys))
            }
            else {
                // For some devices, if the device has *just* been powered on, a `.dpQuery` message will return 'json obj data unvalid'
                // The SmartLife encounters this too, and just ignores, continuing the connection. Lets do the same
                
                logger.log(level: .debug, "⚠️ Failed to get initial data points")
            }
            
            self.tcpClient = tcpClient
            
            logger.log(level: .debug, "✅ Device fully ready")
            
            events.insert(.connectionStateChanged(isConnected: true), at: 0)
            
            for event in events {
                await eventPublisher.publish(event)
            }
            
            Task {
                let recieveStream = try await tcpClient.receiveStream()
                
                do {
                    for try await data in recieveStream {
                        let messages = try messageCoder.decodeMessages(from: data, isReturningMessage: true)
                        
                        for message in messages {
                            if message.command == .status {
                                logger.log(level: .debug, "🚦 Recieved status...")
                                
                                let updatedDataPoints = jsonToDataPoints(try message.json, command: message.command)
                                let keys = Set(updatedDataPoints.keys)
                                
                                logger.log(level: .debug, "🚦 Recieved status. Keys changed: \(keys).")
                                
                                if !keys.isEmpty {
                                    cachedDataPoints.merge(updatedDataPoints) { (_, new) in new }
                                    await eventPublisher.publish(.dataPointsChanged(keys: keys))
                                }
                            }
                            else if message.command == .subdeviceQuery {
                                logger.log(level: .debug, "🚦 Recieved subdevice status.")
                            }
                            else {
                                let sequenceNumber = message.sequenceNumber
                                
                                /// On 3.3, devices send a sequence number of `0` when pushing status updates that aren't associated with an outgoing message
                                /// On 3.3, heartbeats come back with a `0` sequence number too
                                if sequenceNumber == 0 {}
                                
                                if let continuation = responseContinuations[message.command]?.first {
                                    responseContinuations[message.command]?.removeFirst()
                                    continuation.resume(returning: message)
                                }
                                else {
                                    // TODO: throw error that response wasn't associated with an outgoing message?
                                }
                            }
                        }
                    }
                }
                catch {
                    await throwAllResponseContinuations(error)
                    Swift.print("lol connection error", error)
                    await eventPublisher.publish(.connectionStateChanged(isConnected: false))
                }
            }
            
            return tcpClient
        }
        
        self.connectionTask = connectionTask

        return try await connectionTask.value
    }
    
    func disconnect(with error: Swift.Error? = nil) {
        connectionTask?.cancel()
        connectionTask = nil
    }
    
    /// Some devices require an `updateDPs` command to update data points
    func updateDataPoints(keys: [DataPointKey]) async throws -> JSON {
        let indexes = try keys.map {
            try dataPointIndex(forKey: $0)
        }
        
        return try await sendAndRecieve(
            command: .updateDPs,
            data: .init(dpIds: indexes)
        ).json
    }
    
    /// Send heartbeat to keep connection alive
    func sendHeartbeat() async throws {
        try await sendAndRecieve(command: .heartbeat)
    }
    
    func payloadType(forCommand command: Command) -> TuyaPayload.Type? {
        var payloads = DefaultDevicePayloads()
        
        func mergePayloads(from newPayloads: DevicePayloads) {
            payloads.apConfig  = newPayloads.apConfig  ?? payloads.apConfig
            payloads.control   = newPayloads.control   ?? payloads.control
            payloads.dpQuery   = newPayloads.dpQuery   ?? payloads.dpQuery
            payloads.heartbeat = newPayloads.heartbeat ?? payloads.heartbeat
            payloads.status    = newPayloads.status    ?? payloads.status
            payloads.updateDPs = newPayloads.updateDPs ?? payloads.updateDPs
            payloads.subdeviceQuery = newPayloads.subdeviceQuery ?? payloads.subdeviceQuery
        }
        
        if protocolVersion >= .v3_4 {
            mergePayloads(from: V3_4DevicePayloads())
        }
        
        if gatewayID != nil && protocolVersion >= .v3_4 {
            mergePayloads(from: GatewayV3_4DevicePayloads())
        }
        
        switch command {
        case .apConfig:
            return payloads.apConfig
        case .control, .controlNew:
            return payloads.control
        case .heartbeat:
            return payloads.heartbeat
        case .status:
            return payloads.status
        case .dpQuery, .dpQueryNew:
            return payloads.dpQuery
        case .updateDPs:
            return payloads.updateDPs
        case .subdeviceQuery:
            return payloads.subdeviceQuery
        default:
            return nil
        }
    }
    
    /// Generate payload data for commands
    func generatePayload(command: Command, data: CommandData? = nil) throws -> (Command?, Data) {
        guard let payloadType = payloadType(forCommand: command) else {
            throw Error.noPayloadTypeAvailable
        }
        
        let jsonPayload = payloadType.init(
            deviceID: id,
            dps: data
        )
        let commandOverride = jsonPayload.commandOverride

        let jsonData = try jsonEncoder.encode(jsonPayload)

        return (commandOverride, jsonData)
    }
    
    /// Send command to device
    @discardableResult
    final func send(command: Command, on _connection: TCPClient? = nil, data: CommandData? = nil) async throws -> Command {
        do {
            let (commandOverride, jsonData) = try generatePayload(
                command: command,
                data: data
            )
            
            let command = commandOverride ?? command
            
            let tcpClient: TCPClient
            
            if let _connection {
                tcpClient = _connection
            }
            else {
                tcpClient = try await connect()
            }
            
            let message = Message(
                sequenceNumber: currentSequenceNumber,
                command: command,
                returnCode: nil,
                data: jsonData
            )
            
            let messageData = try messageCoder.encodeMessage(message: message)
            
            currentSequenceNumber += 1
            
            try await tcpClient.sendMessage(messageData)
            
            return command
        }
        catch {
            logger.error("Failed to send command \(command): \(error.localizedDescription)")
            throw error
        }
    }
    
    final func recieve(command: Command, maximumLength: Int = 65536, timeout: Double = 2) async throws -> Message {
        try await withCheckedThrowingContinuation { continuation in
            if responseContinuations[command]?.isEmpty == false {
                if command.responsesCanBeMerged {
                    responseContinuations[command]?.append(continuation)
                    return
                }
                else {
                    continuation.resume(throwing: Error.sequenceNumberReRequested)
                }
            }
            
            responseContinuations[command, default: []].append(continuation)
            
            Task {
                try await Task.sleep(for: .seconds(timeout))
                
                if let continuation = responseContinuations[command]?.last {
                    responseContinuations[command]?.removeLast()
                    continuation.resume(throwing: Error.recieveTimeout)
                }
            }
        }
    }
    
    /// Send command to device and recieve response
    @discardableResult
    func sendAndRecieve(command: Command, data: CommandData? = nil) async throws -> Message {
        let actualCommand: Command
        
        /// Send a message if we're not already waiting on a mergable response
        if responseContinuations[command]?.isEmpty == false && command.responsesCanBeMerged {
            actualCommand = command
        }
        else {
            actualCommand = try await send(command: command, data: data)
        }
        
        do {
            /// Recieve message
            return try await recieve(command: actualCommand)
        }
        catch {
            logger.error("Failed to recieve command \(command): \(error.localizedDescription)")
            throw error
        }
    }
    
    func sendAndRecieve(command: Command, data: [Int: any DataPointValue]) async throws -> Message {
        try await sendAndRecieve(
            command: command,
            data: .init(dataPoints: data)
        )
    }
    
    weak var parent: Device<DataPointKey>?
    
    func setParent(_ parent: Device<DataPointKey>) {
        self.parent = parent
    }
}

extension Client {
    func dataPointKey(at index: Int) -> DataPointKey? {
        DataPointKey(dataPointIndex: index, determinant: parent!.determinant())
    }
    
    /// Get a numerica index for a data point given a `DataPointKey`
    func dataPointIndex(forKey key: DataPointKey) throws -> Int {
        guard let dataPointIndex = key.dataPointIndex(determinedWith: parent!.determinant()) else {
            throw Error.dataPointNotFound
        }
        
        return dataPointIndex
    }
}

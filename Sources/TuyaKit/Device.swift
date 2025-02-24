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
import SwiftyJSON

public struct ConnectionSettings {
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

public class Device<DataPointKey: DataPointKeyable>: Deviceable {
    public typealias Subscriber = TuyaKit.Subscriber<Event>
    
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
    
    /// Label in reverse domain name format to represent the logger and dispatch queue
    var label: String { "com.lmcd.Device" }
    
    private(set) lazy var logger = Logger(label: label)
    
    /// A name optionally supplied during initialisation to describe the device (e.g. Desk Lamp)
    private let customName: String?
    
    /// The name of the device
    /// If a name wasn't explicitely supplied during initialisation, then we infer a name based on the IP address
    public var name: String {
        customName ?? "Device \(address)"
    }
    
    /// A dictionary of Swift concurrency continuations, mapped by message sequence number
    /// `send` waits on these continuations for a response tagged with a given sequence number
    private var responseContinuations: [Command: CheckedContinuation<Message, Swift.Error>] = [:]
    
    /// A unique ID associated with the device
    public let id: String
    
    /// The IP address
    public let address: String
    
    public var isConnected: Bool {
        get async {
            await connection?.isConnected ?? false
        }
    }
    
    /// Device version, e.g. 3.1, 3.3, 3.4, 3.5
    public let protocolVersion: ProtocolVersion
    private var connection: Connection?
    
    /// The local key specificed when initialising the device
    private let originalLocalKey: [UInt8]
    
    /// Either `originalLocalKey` for older devices, or a new, negotiated key for newer devices
    private var sessionKey: [UInt8] {
        messageCoder.sessionKey
    }
    
    /// An incrementing number attached to each outgoing message
    private var currentSequenceNumber: UInt32 = 1
    
    private let connectionSettings: ConnectionSettings
    
    /// Used to encode/decode `Message`s
    private var messageCoder: MessageCoder
    
    /// Used to encode outgoing messages
    /// Incoming messages use `SwiftyJSON` instead
    private let jsonEncoder = {
        let jsonEncoder = JSONEncoder()
        
        // Devices don't seem to care about the order of keys, but keep the keys sorted for predictable testing
//        jsonEncoder.outputFormatting = .sortedKeys
        
        return jsonEncoder
    }()
    
    /// A long-running task that sends a heartbeat message at a regular interval
    private var heartbeatTask: Task<Void, Never>?
    
    private var connectionTask: Task<Connection, Swift.Error>?
    
    public let eventPublisher = StreamPublisher<Event>()

    /// Like `knownDataPointIndexes`, but mapped to named keys
    public var knownDataPointKeys: Set<DataPointKey> {
        get async throws {
            Set(try await dataPoints.keys)
        }
    }
    
    /// Retrieve live data points from the device and map them to named keys
    public var dataPoints: [DataPointKey: Any] {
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
    private var cachedDataPoints: [DataPointKey: Any] = [:]
    
    required public init(
        id: String,
        name: String? = nil,
        address: String,
        localKey: String,
        protocolVersion: ProtocolVersion,
        connectionSettings: ConnectionSettings = .init(),
        logLevel: Logger.Level = .debug
    ) {
        self.id = id
        self.customName = name
        self.address = address
        self.originalLocalKey = localKey.bytes
        self.protocolVersion = protocolVersion
        self.connectionSettings = connectionSettings
        self.messageCoder = .init(sessionKey: localKey.bytes, protocolVersion: protocolVersion)
        
        logger[metadataKey: "device-id"] = "\(id)"
        logger[metadataKey: "device-address"] = "\(address)"
        logger[metadataKey: "device-version"] = "\(protocolVersion.rawValue)"
        
        logger.logLevel = logLevel
        
        restartHeartbeatTask()
    }
    
    deinit {
        heartbeatTask?.cancel()

        for (_, continuation) in responseContinuations {
            continuation.resume(throwing: Error.deviceDeninitalized)
        }
    }
    
    @discardableResult
    public func setValues(_ values: [DataPointKey: any Codable]) async throws -> JSON {
        var indexedValues: [Int: any Codable] = [:]
        
        for (key, value) in values {
            let index = try dataPointIndex(forKey: key)
            indexedValues[index] = value
        }
        
        return try await sendAndRecieve(
            command: .control,
            data: indexedValues
        ).json
    }
    
    @discardableResult
    public func setValue(_ value: any Codable, for key: DataPointKey) async throws -> JSON {
        try await setValues([key: value])
    }

    public func dataPoint<T>(for key: DataPointKey) async throws -> T {
        let dataPoints = try await dataPoints
        
        guard let dataPoint = dataPoints[key] else {
            throw Error.dataPointNotFound
        }
        
        guard let typedDataPoint = dataPoint as? T else {
            throw Error.couldNotCastDataPointToType
        }
        
        return typedDataPoint
    }
    
    public func dataPoint<T: RawRepresentable>(for key: DataPointKey) async throws -> T {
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
    
    func restartHeartbeatTask() {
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
//                            await connection?.socket.close()
                            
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
        let continuations = responseContinuations
        responseContinuations = [:]
        
        for (_, continuation) in continuations {
            continuation.resume(throwing: error)
        }
    }
    
    private func jsonToDataPoints(_ json: JSON, command: Command) -> [DataPointKey: Any] {
        var paths = ["dps"]
        
        if protocolVersion >= .v3_4 && command == .status {
            paths.insert("data", at: 0)
        }
        
        guard let jsonDataPoints = json[paths].dictionaryObject else {
            return [:]
        }
        
        var dataPoints: [DataPointKey: Any] = [:]
        
        for (string, value) in jsonDataPoints {
            guard let index = Int(string),
                  let key = dataPointKey(at: index) else {
                continue
            }
            
            dataPoints[key] = value
        }
        
        return dataPoints
    }

    func negotiateSessionKey(on connection: Connection) async throws -> [UInt8] {
        /// Not-so-random random key
        let localNonce = "0123456789abcdef".bytes

        let startMessage = Message(
            sequenceNumber: 1,
            command: .sessionKeyNegStart,
            data: Data(localNonce)
        )
        let startMessageData = try messageCoder.encodeMessage(message: startMessage)
        
        try await connection.sendMessage(startMessageData)
        
        let responseMessageData = try await connection.receiveMessage()
        
        let responseMessage = try messageCoder.decodeMessage(from: responseMessageData, isReturningMessage: true)
        
        guard responseMessage.data.count >= 48 else {
            throw Error.keyNegotiationFailed
        }
        
        guard responseMessage.command == .sessionKeyNegResponse else {
            throw Error.keyNegotiationFailed
        }
        
        var payloadData = responseMessage.data
            
        if protocolVersion == .v3_4 {
            let cipher = try AES(
                key: sessionKey,
                blockMode: ECB(),
                padding: .pkcs7
            )
            
            payloadData = Data(try cipher.decrypt(payloadData.bytes))
        }
        
        let remoteNonce = payloadData.prefix(16).bytes
        
        let recievedDigest = payloadData[16..<48].bytes

        let localNonceDigest = try {
            try HMAC(key: sessionKey, variant: .sha2(.sha256)).authenticate(localNonce)
        }()
        
        guard localNonceDigest == recievedDigest else {
            throw Error.keyNegotiationFailed
        }
        
        let remoteNonceDigest = try {
            try HMAC(key: sessionKey, variant: .sha2(.sha256)).authenticate(remoteNonce)
        }()
        
        let finishMessage = Message(
            sequenceNumber: 2,
            command: .sessionKeyNegFinish,
            data: Data(remoteNonceDigest)
        )
        let finishMessageData = try messageCoder.encodeMessage(message: finishMessage)
        
        try await connection.sendMessage(finishMessageData)
        
        return try messageCoder.generateSessionKey(
            localNonce: Data(localNonce),
            remoteNonce: Data(remoteNonce)
        )
    }
    
    func connect(retryCount: Int = 0) async throws -> Connection {
        if let connection = try? await connectionTask?.value {
            if await connection.isConnected {
                return connection
            }
        }
        
        logger.log(level: .info, "Starting new connect()")
        
        connection = nil
        connectionTask = nil
        
        // Reset session key
        messageCoder.sessionKey = originalLocalKey
        // Reset sequence number
        currentSequenceNumber = 1
        // Reset cached data points
        cachedDataPoints = [:]
        
        let connectionTask = Task {
            var connection = Connection(eventLoopGroup: eventLoopGroup)
            
            var currentTryCount = 1
            
            while true {
                logger.log(level: .debug, "🟡 Connecting (attempt \(currentTryCount))")
                
                do {
                    try await connection.connect(host: address, port: Int(IncomingPorts.lanControl.rawValue))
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
                messageCoder.sessionKey = try await negotiateSessionKey(on: connection)
                
                logger.log(level: .debug, "🔑 Negotiated session key")
                
                // Device will only respond if the sequence number starts from 3
                currentSequenceNumber = 3
            }
            
            let command: Command = .dpQuery
            
            try await send(command: command, on: connection)
            logger.log(level: .debug, "Sent initial `dpQuery`")
            
            let dataPointsMessageData = try await connection.receiveMessage()
            
            logger.log(level: .debug, "Recieved `dpQuery` response")
            
            let responseMessage = try? messageCoder.decodeMessage(
                from: dataPointsMessageData,
                isReturningMessage: true
            )
            
            logger.log(level: .debug, "Decoded `dpQuery` message")
            
            var events: [Event] = []
            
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
            
            self.connection = connection
            
            logger.log(level: .debug, "✅ Device fully ready")
            
            events.insert(.connectionStateChanged(isConnected: true), at: 0)
            
            for event in events {
                await eventPublisher.publish(event)
            }
            
            Task {
                let recieveStream = try await connection.receiveStream()
                
                do {
                    for try await data in recieveStream {
                        let message = try messageCoder.decodeMessage(from: data, isReturningMessage: true)
                        
                        if message.command == .status {
                            let updatedDataPoints = jsonToDataPoints(try message.json, command: message.command)
                            let keys = Set(updatedDataPoints.keys)
                            
                            logger.log(level: .debug, "🚦 Recieved status. Keys changed: \(keys).")
                            
                            if !keys.isEmpty {
                                cachedDataPoints.merge(updatedDataPoints) { (_, new) in new }
                                await eventPublisher.publish(.dataPointsChanged(keys: keys))
                            }
                        }
                        else {
                            let sequenceNumber = message.sequenceNumber
                            
                            /// On 3.3, devices send a sequence number of `0` when pushing status updates that aren't associated with an outgoing message
                            /// On 3.3, heartbeats come back with a `0` sequence number too
                            if sequenceNumber == 0 {}
                            
                            // TODO: Weird crash here
                            if let continuation = responseContinuations.removeValue(forKey: message.command) {
                                continuation.resume(returning: message)
                            }
                            else {
                                // TODO: throw error that response wasn't associated with an outgoing message?
                            }
                        }
                    }
                }
                catch {
                    await throwAllResponseContinuations(error)
                    await eventPublisher.publish(.connectionStateChanged(isConnected: false))
                }
            }
            
            return connection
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
        }
        
        let isZigbee = false
        
        if isZigbee {
            mergePayloads(from: ZigbeeDevicePayloads())
        }
        
        if isZigbee && (protocolVersion >= .v3_4) {
            mergePayloads(from: ZigbeeV3_5DevicePayloads())
        }
        
        if protocolVersion >= .v3_4 {
            mergePayloads(from: V3_5DevicePayloads())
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
    public final func send(command: Command, on _connection: Connection? = nil, data: CommandData? = nil) async throws -> Command {
        do {
            let (commandOverride, jsonData) = try generatePayload(
                command: command,
                data: data
            )
            
            let command = commandOverride ?? command
            
            let connection: Connection
            
            if let _connection {
                connection = _connection
            }
            else {
                connection = try await connect()
            }
            
            let message = Message(
                sequenceNumber: currentSequenceNumber,
                command: command,
                returnCode: nil,
                data: jsonData
            )
            
            let messageData = try messageCoder.encodeMessage(message: message)
            
            currentSequenceNumber += 1
            
            try await connection.sendMessage(messageData)
            
            return command
        }
        catch {
            logger.error("Failed to send command \(command): \(error.localizedDescription)")
            throw error
        }
    }
    
    final func recieve(command: Command, maximumLength: Int = 65536, timeout: Double = 2) async throws -> Message {
        try await withCheckedThrowingContinuation { continuation in
            if let oldContinuation = responseContinuations.removeValue(forKey: command) {
                if command.responsesCanBeMerged {
                    responseContinuations[command] = oldContinuation
                    return
                }
                else {
                    oldContinuation.resume(throwing: Error.sequenceNumberReRequested)
                }
            }
            
            responseContinuations[command] = continuation
            
            Task {
                try await Task.sleep(for: .seconds(timeout))
                
                if let continuation = responseContinuations.removeValue(forKey: command) {
                    continuation.resume(throwing: Error.recieveTimeout)
                }
            }
        }
    }
    
    /// Send command to device and recieve response
    @discardableResult
    public func sendAndRecieve(command: Command, data: CommandData? = nil) async throws -> Message {
        let actualCommand: Command
        
        /// Send a message if we're not already waiting on a mergable response
        if !(responseContinuations[command] != nil && command.responsesCanBeMerged) {
            actualCommand = try await send(command: command, data: data)
        }
        else {
            actualCommand = command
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
    
    func sendAndRecieve(command: Command, data: [Int: any Codable]) async throws -> Message {
        try await sendAndRecieve(
            command: command,
            data: .init(dataPoints: data)
        )
    }
    
    func determinant() -> DataPointKey.Determinant {
        return .defaultValue
    }
}

extension Device {
    func dataPointKey(at index: Int) -> DataPointKey? {
        DataPointKey(dataPointIndex: index, determinant: determinant())
    }
    
    /// Get a numerica index for a data point given a `DataPointKey`
    func dataPointIndex(forKey key: DataPointKey) throws -> Int {
        guard let dataPointIndex = key.dataPointIndex(determinedWith: determinant()) else {
            throw Error.dataPointNotFound
        }
        
        return dataPointIndex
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
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }
}

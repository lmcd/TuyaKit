//
//  DeviceGroup.swift
//  TuyaKit
//
//  Created by Lee McDermott on 25/01/2025.
//

import CryptoKit
import Foundation
import Network

import BytesParser
import Logging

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
    
    let dataPointCacheTime: Int?
    
    public init(
        timeout: Int = 1,
        retryLimit: Int = 5,
        retryDelay: Int? = 0,
        heartbeatInterval: Int? = 3,
        dataPointCacheTime: Int? = nil
    ) {
        self.timeout = timeout
        self.retryLimit = retryLimit
        self.retryDelay = retryDelay
        self.heartbeatInterval = heartbeatInterval
        self.dataPointCacheTime = dataPointCacheTime
    }
}

public enum ProtocolVersion: String, Codable, Comparable {
    /// Work in progress
    case v3_1 = "3.1"
    /// 3.3 protocol is fully implemented
    case v3_3 = "3.3"
    /// Work in progress
    case v3_4 = "3.4"
    /// Work in progress
    case v3_5 = "3.5"
    
    public static func <(lhs: Self, rhs: Self) -> Bool {
        lhs.number < rhs.number
    }
    
    var number: Double {
        switch self {
        case .v3_1: 3.1
        case .v3_3: 3.3
        case .v3_4: 3.4
        case .v3_5: 3.5
        }
    }
    
    /// The version ascii string just converted to `Data`
    var data: Data {
        rawValue.data(using: .ascii)!
    }
    
    /// Version string + 12 zero bytes
    var protocolHeader: Data {
        data + Data(repeating: 0, count: 12)
    }
}

public enum Command: UInt32 {
    // See here: https://github.com/tuya/tuya-iotos-embeded-sdk-wifi-ble-bk7231n/blob/master/sdk/include/lan_protocol.h
    
    // On 3.3 devices, I have only witnessed 7, 8, 9 and 10 occuring through regular use
    
    case apConfig         = 1  // FRM_TP_CFG_WF. Only used for ap 3.0 network config
    case active           = 2  // FRM_TP_ACTV
    case sessKeyNegStart  = 3  // FRM_SECURITY_TYPE3
    case sessKeyNegResp   = 4  // FRM_SECURITY_TYPE4
    case sessKeyNegFinish = 5  // FRM_SECURITY_TYPE5
    case unbind           = 6  // FRM_TP_UNBIND_DEV
    case control          = 7  // FRM_TP_CMD
    case status           = 8  // FRM_TP_STAT_REPORT
    case heartbeat        = 9  // FRM_TP_HB
    case dpQuery          = 10 // FRM_QUERY_STAT
    case queryWifi        = 11 // FRM_SSID_QUERY
    case tokenBind        = 12 // FRM_USER_BIND_REQ
    case controlNew       = 13 // FRM_TP_NEW_CMD
    case enableWifi       = 14 // FRM_ADD_SUB_DEV_CMD
    case wifiInfo         = 15 // FRM_CFG_WIFI_INFO
    case dpQueryNew       = 16 // FRM_QUERY_STAT_NEW
    case sceneExecute     = 17 // FRM_SCENE_EXEC
    case updatedps        = 18 // FRM_LAN_QUERY_DP
    case apConfigNew      = 20 // FRM_AP_CFG_WF_V40
    case boardcastLPV34   = 35 // FR_TYPE_BOARDCAST_LPV34
    case lanExtStream     = 64 // FRM_LAN_EXT_STREAM
}

extension Command {
    var skipsProtocolHeader: Bool {
        switch self {
        case .dpQuery,
             .dpQueryNew,
             .updatedps,
             .heartbeat,
             .sessKeyNegStart,
             .sessKeyNegResp,
             .sessKeyNegFinish,
             .lanExtStream:
            return true
        default:
            return false
        }
    }
    
    /// Tuya devices don't provide a response for some commands
    var expectsResponse: Bool {
        switch self {
        case .heartbeat:
            return false
        default:
            return true
        }
    }
    
    func payloadType(forDeviceType deviceType: DeviceType) -> TuyaPayload.Type {
        let payloads: any DevicePayloads
        
        switch deviceType {
        case .default:
            payloads = DefaultDevicePayloads()
        case .zigbee:
            payloads = ZigbeeDevicePayloads()
        default:
            fatalError("Other device payload sets aren't implemented yet")
        }

        switch self {
        case .apConfig:
            return payloads.apConfig
        case .control:
            return payloads.control
        case .heartbeat:
            return payloads.heartbeat
        case .status:
            return payloads.status
        case .dpQuery:
            return payloads.dpQuery
        case .updatedps:
            return payloads.updateDPS
        default:
            fatalError("Payload for command not setup yet")
        }
    }
}

public enum DeviceType: String, Codable {
    case `default`
    case device22
    case v3_4
    case v3_5
    case gateway
    case gateway_v3_4
    case gateway_v3_5
    case zigbee
    case zigbee_v3_4
    case zigbee_v3_5
}

public actor StreamPublisher<T> {
    private var observers: [(T) -> Void] = []
    
    public func subscribe() -> AsyncStream<T> {
        AsyncStream { continuation in
            observers.append { value in
                continuation.yield(value)
            }
        }
    }
    
    public func publish(_ value: T) {
        for observer in observers {
            observer(value)
        }
    }
}

public class Device<DataPointKey: DataPointKeyable>: Deviceable {
    public static func == (lhs: Device, rhs: Device) -> Bool {
        lhs.id == rhs.id
    }
    
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    public enum Error: LocalizedError {
        case invalidJSON
        case invalidCRC
        case connectionFailed(error: Swift.Error)
        case nilResponse
        case recieveTimeout
        case invalidPayloadPrefix
        case invalidPayloadSuffix
        case payloadTooSmall(minimumPayloadSize: Int, actualSize: Int)
        case payloadCommandNotRecognised(commandNumber: UInt32)
        case deviceTypeError
        case dataPointNotFound
        case couldNotCastDataPointToType
        case deviceDeninitalised
        case sequenceNumberReRequested
        
        public var errorDescription: String? {
            switch self {
            case .invalidJSON:
                return "Invalid JSON Response from Device"
            case .invalidCRC:
                return "Invalid CRC"
            case .connectionFailed(let error):
                return "Connection to device failed: \(error)"
            case .recieveTimeout:
                return "Timed out waiting for a response from the server"
            case .nilResponse:
                return "The Device sent an empty response"
            case .invalidPayloadPrefix:
                return "Unexpected payload prefix from Device"
            case .invalidPayloadSuffix:
                return "Unexpected payload suffix from Device"
            case .payloadTooSmall(let minimumPayloadSize, let actualSize):
                return "Payload must be larger than \(minimumPayloadSize) bytes. Got \(actualSize) butes"
            case .payloadCommandNotRecognised(let commandNumber):
                return "Recieved a command number (\(commandNumber)) that was not recognised"
            case .deviceTypeError:
                return "Device22 Detected: Retry Command"
            case .dataPointNotFound:
                return "Data point not found"
            case .couldNotCastDataPointToType:
                return "Could not cast data point to type"
            case .deviceDeninitalised:
                return "Device was deninitialised"
            case .sequenceNumberReRequested:
                return "A message was sent with a previously used sequence number that wasn't fulfilled"
            }
        }
    }
    
    struct Message {
        struct Header {
            let prefix: MessagePrefix
            let sequenceNumber: UInt32
            let command: Command
            let payloadLength: Int
        }
        
        let header: Header
        let returnCode: UInt32?
        let response: Response
        let crc: UInt32
    }
    
    public typealias Response = [String: Any]
    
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
    
    enum MessagePrefix: UInt32 {
        case _55AA = 0x000055AA
        case _6699 = 0x00006699
        
        var suffix: UInt32 {
            switch self {
            case ._55AA: 0x0000AA55
            case ._6699: 0x00009966
            }
        }
        
        var headerSize: Int {
            switch self {
            case ._55AA: 16
            case ._6699: 18
            }
        }
    }
    
    enum MessageMatchStrategy: Hashable {
        case sequenceNumber(sequenceNumber: Int)
        case sequenceNumberAndCommand(sequenceNumber: Int, command: Command)
        case command(command: Command)
    }
    
    /// Label in reverse domain name format to represent the logger and dispatch queue
    var label: String { "com.lmcd.Device" }
    
    private(set) lazy var logger = Logger(label: label)
    
    private let customName: String?
    
    public var name: String {
        customName ?? "Device \(address)"
    }
    
    /// A dictionary of Swift concurrency continuations, mapped by message sequence number
    /// `send` waits on these continuations for a response tagged with a given sequence number
//    private var responseContinuations: [MessageMatchStrategy: CheckedContinuation<Response, Swift.Error>] = [:]
    private var responseContinuations: [UInt32: CheckedContinuation<Response, Swift.Error>] = [:]
    
    /// A unique ID associated with the device
    public let id: String
    
    /// The IP address
    let address: String
    
    public var isConnected: Bool {
        if let nwConnection {
            return nwConnection.state == .ready
        }
        else {
            return false
        }
    }
    
    /// Device version, e.g. 3.1, 3.3, 3.4, 3.5
    private let version: ProtocolVersion
    private var nwConnection: NWConnection?
    
    private let localKey: String
    /// Used to encrypt/decrypt messages using the device's `localKey` as the key
    private let crypto: AESCrypto
    
    /// An incrementing number attached to each outgoing message
    private var sequenceNumber: UInt32 = 1
    
    /// Different device types have different message formats
    private var deviceType: DeviceType = .default
    
    private let connectionSettings: ConnectionSettings
    
    /// The queue that the `NWConnection` runs on
    private lazy var queue = DispatchQueue(label: label, qos: .background)
    
    /// Used to encode outgoing messages
    /// Incoming messages use `JSONSerialization` instead
    private let jsonEncoder = JSONEncoder()
    
    /// A long-running task that sends a heartbeat message at a regular interval
    private var heartbeatTask: Task<Void, Never>?
    
    public enum Event {
        case connectionStateChanged
        case dataPointsChanged(keys: Set<DataPointKey>)
    }
    
    public var eventPublisher = StreamPublisher<Event>()

    /// Like `knownDataPointIndexes`, but mapped to named keys
    var knownDataPointKeys: Set<DataPointKey> {
        get async throws {
            if let cachedKnownDataPointKeys {
                return cachedKnownDataPointKeys
            }
            
            let dataPointIndexes = try await dataPoints.keys
            let dataPointKeys = Set(dataPointIndexes.compactMap {
                dataPointKey(at: $0)
            })
            
            cachedKnownDataPointKeys = dataPointKeys
            
            return dataPointKeys
        }
    }
    
    private var cachedKnownDataPointKeys: Set<DataPointKey>?
    
    var cachedLastDataPoints: [Int: Any] = [:]
    
    public init(
        id: String,
        name: String? = nil,
        address: String,
        localKey: String,
        version: ProtocolVersion,
        type: DeviceType = .default,
        connectionSettings: ConnectionSettings = .init(),
        logLevel: Logger.Level = .debug
    ) {
        self.id = id
        self.customName = name
        self.address = address
        self.localKey = localKey
        self.crypto = AESCrypto(key: localKey)
        self.version = version
        self.deviceType = type
        self.connectionSettings = connectionSettings
        
        logger[metadataKey: "device-id"] = "\(id)"
        logger[metadataKey: "device-address"] = "\(address)"
        logger[metadataKey: "device-version"] = "\(version.rawValue)"
        
        logger.logLevel = logLevel
        
        restartHeartbeatTask()
    }
    
    deinit {
        heartbeatTask?.cancel()

        for (_, continuation) in responseContinuations {
            continuation.resume(throwing: Error.deviceDeninitalised)
        }
    }
    
//    public var product: Response {
//        get async throws {
//            try await sendAndRecieve(command: .apConfigNew)
//        }
//    }
    
    public var dataPoints: [Int: Any] {
        get async throws {
            if !cachedLastDataPoints.isEmpty {
                return cachedLastDataPoints
            }
            
            let response = try await sendAndRecieve(command: .dpQuery)
            let dataPoints = responseToDataPoints(response)
            
            cachedLastDataPoints = dataPoints
            
            return dataPoints
        }
    }
    
    /// Retrieve live data points from the device and map them to named keys
    var keyedDataPoints: [DataPointKey: Any] {
        get async throws {
            dataPointsToKeyedDataPoints(try await dataPoints)
        }
    }

    func dataPointsToKeyedDataPoints(_ dataPoints: [Int: Any]) -> [DataPointKey: Any] {
        var namedDataPoints: [DataPointKey: Any] = [:]
        
        for (dataPointIndex, value) in dataPoints {
            guard let dataPointKey = dataPointKey(at: dataPointIndex) else {
                continue
            }
            
            namedDataPoints[dataPointKey] = value
        }
        
        return namedDataPoints
    }
    
    @discardableResult
    public func setValue(_ value: any Codable, for key: DataPointKey) async throws -> Response {
        try await setValues([key: value])
    }
    
    @discardableResult
    public func setValues(_ values: [DataPointKey: any Codable]) async throws -> Response {
        var indexedValues: [Int: any Codable] = [:]
        
        for (key, value) in values {
            let index = try dataPointIndex(forKey: key)
            indexedValues[index] = value
        }
        
        return try await sendAndRecieve(
            command: .control,
            data: indexedValues
        )
    }
    
    public func dataPoint<T>(for key: DataPointKey) async throws -> T {
        let dataPointIndex = try dataPointIndex(forKey: key)

        return try await dataPoint(forKey: dataPointIndex)
    }
    
    public func dataPoint<T: RawRepresentable>(for key: DataPointKey) async throws -> T {
        let dataPointIndex = try dataPointIndex(forKey: key)

        return try await dataPoint(forKey: dataPointIndex)
    }
    
    /// Test if the device supports a specific data point
    internal func supports(_ dataPointKey: DataPointKey) async throws -> Bool {
        try await knownDataPointKeys.contains(dataPointKey)
    }
    
    func restartHeartbeatTask() {
        heartbeatTask?.cancel()
        
        if let heartbeatInterval = connectionSettings.heartbeatInterval {
            heartbeatTask = Task {
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .seconds(heartbeatInterval))
                        try Task.checkCancellation()
                        try await sendHeartbeat()
                        
                        logger.debug("Heartbeat!")
                    }
                    catch {
                        logger.error("Failed to send heartbeat: \(error.localizedDescription)")
                    }
                }
            }
        }
        else {
            heartbeatTask = nil
        }
    }
    
    /// Reset list of response continuations, and resume every continuation in the old list with an error
    func throwAllResponseContinuations(_ error: Swift.Error) async {
        let continuations = responseContinuations
        responseContinuations = [:]
        
        for (_, continuation) in continuations {
            continuation.resume(throwing: error)
        }
    }
    
    func responseToDataPoints(_ response: Response) -> [Int: Any] {
        guard let jsonDataPoints = response["dps"] as? Response else {
            return [:]
        }
        
        var dataPoints: [Int: Any] = [:]
        
        for (key, value) in jsonDataPoints {
            guard let key = Int(key) else {
                continue
            }
            
            dataPoints[key] = value
        }
        
        return dataPoints
    }

    public func dataPoint<T: RawRepresentable>(forKey key: Int) async throws -> T {
        let dataPoints = try await dataPoints
        
        guard let dataPoint = dataPoints[key] as? T.RawValue else {
            throw Error.dataPointNotFound
        }
        
        guard let typedDataPoint = T.init(rawValue: dataPoint) else {
            throw Error.couldNotCastDataPointToType
        }
        
        return typedDataPoint
    }
    
    public func dataPoint<T>(forKey key: Int) async throws -> T {
        let dataPoints = try await dataPoints
        
        guard let dataPoint = dataPoints[key] else {
            throw Error.dataPointNotFound
        }
        
        guard let typedDataPoint = dataPoint as? T else {
            throw Error.couldNotCastDataPointToType
        }
        
        return typedDataPoint
    }
    
    func connect(retryCount: Int = 0) async throws -> NWConnection {
        if let nwConnection {
            switch nwConnection.state {
            case .setup, .preparing, .ready:
                return nwConnection
            default:
                break
            }
        }
        
        do {
            let endpoint = NWEndpoint.hostPort(
                host: .init(address),
                port: .init(integerLiteral: IncomingPorts.lanControl.rawValue)
            )
            
            let parameters = {
                let options = NWProtocolTCP.Options()
                options.connectionTimeout = connectionSettings.timeout
                
                return NWParameters(tls: nil, tcp: options)
            }()
            
            let nwConnection = NWConnection(to: endpoint, using: parameters)
            
            do {
                try await nwConnection.connect(queue: queue)
            }
            catch {
                throw Error.connectionFailed(error: error)
            }
            
            if retryCount > 0 {
                logger.log(level: .debug, "Connected! Retry count: \(retryCount)")
            }
            else {
                logger.log(level: .debug, "Connected!")
            }
            
            self.nwConnection = nwConnection
            
            Task {
                while nwConnection.state == .ready {
                    do {
                        guard let data = try await nwConnection.recieve() else {
                            throw Error.nilResponse
                        }
                        
                        let message = try decodeMessage(from: data)
                        let sequenceNumber = message.header.sequenceNumber
                        
                        /// Tuya devices sometimes send a sequence number of `0` when it's pushing status updates that aren't associated with an outgoing message
                        /// Heartbeats come back with a `0` sequence number too
                        if sequenceNumber == 0 {
                            let updatedDataPoints = responseToDataPoints(message.response)
                            let updatedKeyedDataPoints = dataPointsToKeyedDataPoints(updatedDataPoints)
                            let keys = Set(updatedKeyedDataPoints.keys)
                            
                            cachedLastDataPoints.merge(updatedDataPoints) { (_, new) in new }
                            
                            await eventPublisher.publish(.dataPointsChanged(keys: keys))
                        }
                        else if let continuation = responseContinuations.removeValue(forKey: sequenceNumber) {
                            
                            let response: Response = message.response
                            
                            continuation.resume(returning: response)
                        }
                        else {
                            // TODO: throw error that response wasn't associated with an outgoing message
                        }
                    }
                    catch {
                        await throwAllResponseContinuations(error)
                    }
                }
                
                await eventPublisher.publish(.connectionStateChanged)
            }
            
            let initialDataPoints = try await dataPoints
            let initialKeyedDataPoints = dataPointsToKeyedDataPoints(initialDataPoints)
            let keys = Set(initialKeyedDataPoints.keys)
            
            cachedLastDataPoints = initialDataPoints
            
            await eventPublisher.publish(.connectionStateChanged)
            await eventPublisher.publish(.dataPointsChanged(keys: keys))
            
            return nwConnection
        }
        catch {
            if let error = error as? Error,
               case .connectionFailed = error,
               retryCount < connectionSettings.retryLimit {
                logger.log(level: .debug, "Connection failed. Retrying… Retry count: \(retryCount)")
                
                if let retryDelay = connectionSettings.retryDelay {
                    logger.log(level: .debug, "Waiting \(retryDelay) seconds…")
                    
                    try await Task.sleep(for: .seconds(retryDelay))
                }
                
                return try await connect(retryCount: retryCount + 1)
            }
            else {
                logger.log(level: .debug, "Connection failed. Retry count: \(retryCount). \(error)")
                
                throw error
            }
        }
    }
    
    func disconnect(with error: Swift.Error? = nil) {
        nwConnection?.cancel()
        nwConnection = nil
    }
    
    /// Some devices require an `updatedps` command to update data points
    func updateDataPoints(indexes: [Int]) async throws -> Response {
        try await sendAndRecieve(
            command: .updatedps,
            data: .init(dpIds: indexes)
        )
    }
    
    /// Send heartbeat to keep connection alive
    func sendHeartbeat() async throws {
        try await send(command: .heartbeat)
    }
    
    /// Generate payload data for commands
    func generatePayload(command: Command, sequenceNumber: UInt32, data: CommandData? = nil) throws -> Data {
        let jsonPayload = command.payloadType(forDeviceType: deviceType).init(
            deviceID: id,
            dps: data
        )
        
        let jsonData = try jsonEncoder.encode(jsonPayload)
        let jsonString = String(data: jsonData, encoding: .utf8)!
        
        logger.log(level: .debug, "Generated JSON: \(jsonString)")
        
        return try formatMessage(
            command: command,
            sequenceNumber: sequenceNumber,
            jsonData: jsonData
        )
    }
    
    @discardableResult
    func setValue(_ value: any Codable, at index: Int) async throws -> Response {
        try await setValues([index: value])
    }
    
    @discardableResult
    func setValues(_ values: [Int: any Codable]) async throws -> Response {
        try await sendAndRecieve(
            command: .control,
            data: values
        )
    }
    
//    private func encodeHeader(_ header: Message.Header) -> Data {
//        
//    }
    
    /// Parse message header from 16/18 bytes of data
    private func decodeHeader(from data: Data) throws -> Message.Header {
        // ┌─────────────────────────┐
        // │ 0x000055AA       HEADER │ 16 bytes total
        // ├─────────────────────────┤
        // │ Prefix       →  4 bytes │ 0x000055AA
        // │ Seq Number   →  4 bytes │
        // │ Command      →  4 bytes │ Maps to Command
        // │ Length       →  4 bytes │ Length of everything after the header
        // └─────────────────────────┘
        // or
        // ┌─────────────────────────┐
        // │ 0x00006699       HEADER │ 18 bytes total
        // ├─────────────────────────┤
        // │ Prefix       →  4 bytes │ 0x00006699
        // │ Unknown      →  2 bytes │
        // │ Seq Number   →  4 bytes │
        // │ Command      →  4 bytes │ Maps to Command
        // │ Length       →  4 bytes │ Length of everything after the header
        // └─────────────────────────┘
        
        let reader = BytesReader(data: data)
        
        let prefix: MessagePrefix = try reader.readUInt32(.big)

        if prefix == ._6699 {
            // Read unknown 2 bytes
            _ = try reader.readUInt16(.big)
        }
        
        let sequenceNumber = try reader.readUInt32(.big)
        let command: Command = try reader.readUInt32(.big)
        let payloadLength = try reader.readUInt32(.big)

        return Message.Header(
            prefix: prefix,
            sequenceNumber: sequenceNumber,
            command: command,
            payloadLength: Int(payloadLength)
        )
    }
    
//    func encodeMessage(message: Message, isOutgoing: Bool = false) throws -> Data {
//        
//    }
    
    /// Parse message from device
    func decodeMessage(from data: Data, isOutgoing: Bool = false) throws -> Message {
        let usesReturnCode = !isOutgoing
        let reader = BytesReader(data: data)
        
        // Take a quick peek at the message prefix before parsing the header
        // We do this to determine what the expected size of the header will be
//        let peekedPrefix: MessagePrefix = try reader.readUInt32(.big, peek: true)
        
        let peekedPrefix: MessagePrefix = ._55AA
        
        // ┌─────────────────────────┐
        // │ 0x000055AA      MESSAGE │ Minimum 28 bytes
        // ├─────────────────────────┤
        // │ Header       → 16 bytes │ Maps to Message.Header
        // │ Return Code  →  4 bytes │ Only on incoming messages
        // │ Payload Data → NN bytes │ Can sometimes be zero length/empty
        // │ CRC          →  4 bytes │ CRC32 of all the above bytes
        // │ Suffix       →  4 bytes │ 0x0000AA55
        // └─────────────────────────┘
        // or
        // ┌─────────────────────────┐
        // │ 0x00006699      MESSAGE │ Minimum 30 bytes
        // ├─────────────────────────┤
        // │ Header       → 18 bytes │ Maps to Message.Header
        // │ Return Code  →  4 bytes │ Only on incoming messages
        // │ Payload Data → NN bytes │ Can sometimes be zero length/empty
        // │ CRC          →  4 bytes │ CRC32 of all the above bytes
        // │ Suffix       →  4 bytes │ 0x00009966
        // └─────────────────────────┘
        
        let headerSize = peekedPrefix.headerSize
        
        let returnCodeSize = usesReturnCode ? 4 : 0
        let crcSize = 4
        let suffixSize = 4
        
        // Size of everything after the header that's not the data
        // 12 bytes
        let nonHeaderMetadataSize = (returnCodeSize + crcSize + suffixSize)
        
        // The minimum message size if the size of the data is zero
        // 28 bytes
        let minimumMessageSize = (headerSize + returnCodeSize + crcSize + suffixSize)
        
        // Read the 16/18-byte header data
        let headerData = try reader.readData(count: headerSize)
        
        // Parse the header data into a `Message.Header`
        let header = try decodeHeader(from: headerData)
        
        guard data.count >= minimumMessageSize else {
            throw Error.payloadTooSmall(minimumPayloadSize: minimumMessageSize, actualSize: data.count)
        }
        
        let returnCode = usesReturnCode ? try reader.readUInt32(.big) : nil
        let returnCodeData = returnCode?.data ?? Data()
        
        let length = header.payloadLength - nonHeaderMetadataSize
        
        let originalPayloadData = (length == 0) ? Data() : try reader.readData(count: length)
        var payloadData = originalPayloadData
        
        if payloadData.starts(with: version.data) {
            payloadData = originalPayloadData.advanced(by: version.protocolHeader.count)
        }
        
        let crc = try reader.readUInt32(.big)
        let suffix = try reader.readUInt32(.big)
        
        guard suffix == header.prefix.suffix else {
            throw Error.invalidPayloadSuffix
        }
        
        // We combine and CRC the header, return code and data (CRC and suffic are skipped)
        let preCRCData = (headerData + returnCodeData + originalPayloadData)
        
        // Verify CRC value sent by the device is actually correct
        let isCRCValue = (crc == preCRCData.crc32)
        
        guard isCRCValue else {
            throw Error.invalidCRC
        }
        
        let payload: Response
        
        if payloadData.isEmpty {
            payload = [:]
            
            logger.log(level: .debug, "Recieved Empty JSON")
        }
        else {
            let jsonData = try crypto.decrypt(payloadData)
            
            if logger.logLevel == .debug {
                let jsonString = String(data: jsonData, encoding: .utf8)!
                logger.log(level: .debug, "Recieved JSON: \(jsonString)")
            }
            
            guard let response = try JSONSerialization.jsonObject(with: jsonData) as? Response else {
                throw Error.invalidJSON
            }
            
            payload = response
        }
        
        // Handle device22 type detection
        if let errorMessage = payload["msg"] as? String,
           errorMessage.contains("data unvalid"),
           deviceType == .default {
            deviceType = .device22
            
            throw Error.deviceTypeError
        }
        
        return Message(
            header: header,
            returnCode: returnCode,
            response: payload,
            crc: crc
        )
    }
    
    /// Send raw data to device
    final func send(_ data: Data, shouldRetry: Bool = true) async throws {
        let nwConnection = try await connect()
        
        do {
            return try await nwConnection.send(data)
        }
        catch {
            if shouldRetry,
               let error = error as? NWError,
               case .posix(let pOSIXErrorCode) = error
               // Sometimes the connection gets reset (Error 54 - Connection reset by peer). This is usually because someone else is connected (like the SmartLife app).
               // When the SmartLife app encounters this, it uses Cloud MQTT to update the device instead
               // Lets retry so the whole send doesn't fail
               // pOSIXErrorCode == .ECONNRESET
            {
                disconnect(with: error)
                
                logger.error("Intercepted connection reset. Trying again.")
                try await send(data, shouldRetry: false)
            }
            else {
                throw error
            }
        }
    }
    
    /// Send command to device
    public final func send(command: Command, data: CommandData? = nil) async throws {
        do {
            heartbeatTask?.cancel()
            
            let payload = try generatePayload(
                command: command,
                sequenceNumber: sequenceNumber,
                data: data
            )
            
            sequenceNumber += 1
            
            try await send(payload)
            
            restartHeartbeatTask()
        }
        catch {
            logger.error("Failed to send command \(command): \(error.localizedDescription)")
            throw error
        }
    }
    
    final func recieve(withSequenceNumber sequenceNumber: UInt32, maximumLength: Int = 65536, timeout: Double = 2) async throws -> Response {
        try await withCheckedThrowingContinuation { continuation in
            if let oldContinuation = responseContinuations.removeValue(forKey: sequenceNumber) {
                oldContinuation.resume(throwing: Error.sequenceNumberReRequested)
            }
            
            responseContinuations[sequenceNumber] = continuation
        }
    }
    
    /// Send command to device and recieve response
    public func sendAndRecieve(command: Command, data: CommandData? = nil) async throws -> Response {
        /// Save the `sequenceNumber` here, as `send` will increment it
        let currentSequenceNumber = sequenceNumber
        
        try await send(command: command, data: data)
        
        /// Tuya devices don't provide a response for some commands
        /// Just return an  empty response
        if !command.expectsResponse {
            return [:]
        }
        
        do {
            /// Recieve response
            return try await recieve(withSequenceNumber: currentSequenceNumber)
        }
        catch {
            logger.error("Failed to recieve command \(command): \(error.localizedDescription)")
            throw error
        }
    }
    
    func sendAndRecieve(command: Command, data: [Int: any Codable]) async throws -> Response {
        try await sendAndRecieve(
            command: command,
            data: .init(dataPoints: data)
        )
    }
    
    /// Helper to format message according to protocol
    private func formatMessage(command: Command, sequenceNumber: UInt32, jsonData: Data) throws -> Data {
        let encryptedJSONData: Data
        encryptedJSONData = try crypto.encrypt(jsonData, useBase64: false)
        
        var useHMAC = false
        var useIV = false
        var payload = Data()
        var prefix: MessagePrefix = ._55AA
        
        switch version {
        case .v3_1:
            if command == .control {
                let PROTOCOL_VERSION_BYTES_31 = ""
                let preMD5String = "data=\(encryptedJSONData)||lpv=\(PROTOCOL_VERSION_BYTES_31)||\(localKey)"
                
                let md5Digest = preMD5String.md5Digest
                
                payload.append(PROTOCOL_VERSION_BYTES_31.data(using: .ascii)!)
                
                payload.append(encryptedJSONData)
            }
            break
        case .v3_3:
            // NOTE: This is the only path that's tested so far
            
            if !command.skipsProtocolHeader {
                payload.append(version.protocolHeader)
            }
            
            // Add payload (encrypted JSON data)
            payload.append(encryptedJSONData)
            
            break
        case .v3_4:
            useHMAC = true
            
            if !command.skipsProtocolHeader {
                payload.append(version.protocolHeader)
            }
            
            payload.append(jsonData)
        case .v3_5:
            useHMAC = true
            useIV = true
            prefix = ._6699
            
            if !command.skipsProtocolHeader {
                payload.append(version.protocolHeader)
            }
            
            payload.append(jsonData)
        }
        
        let writer = try BytesWriter()
        
        // Add static/hardcoded prefix
        try writer.writeUInt32(prefix, .big)
        
        // Add sequence number (starting at 1, incrementing with each message)
        try writer.writeUInt32(sequenceNumber, .big)
        
        // Add command index
        try writer.writeUInt32(command, .big)

        // Add payload length
        let payloadLength = UInt32(payload.count + 8) // +8 for CRC and suffix
        
        try writer.writeUInt32(payloadLength, .big)
        
        try writer.writeData(payload)
        
        switch prefix {
        case ._55AA:
            // NOTE: This is the only path that's tested so far
            
            let dataSoFar = try writer.data()

            if useHMAC {
                let hmacKey = SymmetricKey(data: crypto.key)
                let hmac = HMAC<SHA256>.authenticationCode(for: dataSoFar, using: hmacKey)
                
                // TODO: does it even use UInt32 and first four bytes?
                let hmacData = Data(hmac).prefix(4)
                
                // Add HMAC of everything so far
                try writer.writeData(hmacData)
            }
            else {
                // NOTE: This is the only path that's tested so far
                
                let crc = try writer.data().crc32
                
                // Add CRC checksum of everything so far
                try writer.writeUInt32(crc, .big)
            }
            
        case ._6699:
            break
        }
        
        try writer.writeUInt32(prefix.suffix, .big)
        
        return try writer.data()
    }
    
    func determinant() -> DataPointKey.Determinant {
        return .defaultValue
    }
}

extension Device {
    public func dataPointKey(at index: Int) -> DataPointKey? {
        DataPointKey(dataPointIndex: index, determinant: determinant())
    }
    
    /// Get a numerica index for a data point given a `DataPointKey`
    public func dataPointIndex(forKey key: DataPointKey) throws -> Int {
        guard let dataPointIndex = key.dataPointIndex(determinedWith: determinant()) else {
            throw Device.Error.dataPointNotFound
        }
        
        return dataPointIndex
    }
}

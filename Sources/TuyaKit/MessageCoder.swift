//
//  MessageCoder.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

import Foundation

import BytesParser
import CryptoSwift

public struct MessageCoder {
    var sessionKey: [UInt8]
    private let protocolVersion: ProtocolVersion
    
    init(sessionKey: [UInt8], protocolVersion: ProtocolVersion) {
        self.sessionKey = sessionKey
        self.protocolVersion = protocolVersion
    }
    
    init(sessionKey: String, protocolVersion: ProtocolVersion) {
        self.init(sessionKey: sessionKey.bytes, protocolVersion: protocolVersion)
    }
    
    private func makeMessageAlgorithms(payloadLength: Int) throws -> (Cipher, IntegrityCheck?) {
        if protocolVersion == .v3_5 {
            let payloadLength = payloadLength
            let additionalAuthenticatedData = withUnsafeBytes(of: payloadLength.bigEndian) { Array($0) }
            
            let cipher = try AES(
                key: sessionKey,
                blockMode: GCM(
                    iv: "0123456789ab".bytes,
                    additionalAuthenticatedData: additionalAuthenticatedData
                ),
                padding: .noPadding
            )

            return (cipher, nil)
        }
        else {
            let cipher = try AES(
                key: sessionKey,
                blockMode: ECB(),
                padding: .pkcs7
            )
            
            let integrityCheck: IntegrityCheck
            
            if protocolVersion == .v3_4 {
                integrityCheck = HMAC(key: sessionKey, variant: .sha2(.sha256))
            }
            else {
                integrityCheck = CRC32()
            }
            
            return (cipher, integrityCheck)
        }
    }
    
    func encodeHeader(_ header: Message.Header) throws -> Data {
        let writer = try BytesWriter()
        
        // Add message prefix
        try writer.writeUInt32(header.prefix, .big)
        
        if header.prefix == ._6699 {
            // Write unknown 2 bytes
            try writer.writeUInt16(0, .big)
        }
        
        // Add sequence number (starting at 1, incrementing with each message)
        try writer.writeUInt32(header.sequenceNumber, .big)
        
        // Add command index
        try writer.writeUInt32(header.command, .big)

        // Add payload length
        try writer.writeUInt32(header.payloadLength, .big)
        
        return try writer.data()
    }
    
    /// Parse message header from 16/18 bytes of data
    func decodeHeader(from data: Data) throws -> Message.Header {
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
        
        let prefix: Message.Prefix = try reader.readUInt32(.big)
        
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
            payloadLength: payloadLength
        )
    }
    
    func encodeMessage(message: Message, isReturningMessage: Bool = false) throws -> Data {
        let messageData = message.data
        
        /// The message prefix (and corresponding suffix, determined by protocol version)
        let prefix: Message.Prefix = (protocolVersion == .v3_5) ? ._6699 : ._55AA
        let command = message.command
        let sequenceNumber = message.sequenceNumber
        
        func makeHeader(payloadLength: UInt32) -> Message.Header {
            return Message.Header(
                prefix: prefix,
                sequenceNumber: sequenceNumber,
                command: command,
                payloadLength: payloadLength
            )
        }
        
        let suffixLength = 4
        let hmacPayloadLength = Int(messageData.count + suffixLength)
        let (cipher, integrityCheck) = try makeMessageAlgorithms(payloadLength: hmacPayloadLength)
        
        let integrityDigestLength = integrityCheck?.length ?? 0
        
        let payload: Data
        let payloadLength: UInt32
        
        let protocolHeader = command.skipsProtocolHeader ? Data() : protocolVersion.protocolHeader
        
        switch protocolVersion {
        case .v3_1:
            throw Error.unsupportedVersion
            
            if command == .control {
                let encryptedData = try cipher.encrypt(messageData.byteArray).toBase64().data(using: .ascii)!
                
                let protocolVersionBytes = protocolVersion.rawValue.bytes
                let preMD5String = "data=\(encryptedData)||lpv=\(protocolVersionBytes)||\(sessionKey)"
                
                let md5Digest = Data(Hash.md5(preMD5String.bytes))
    
                let md5StringParts = md5Digest[8..<16]
                
                payload = protocolVersionBytes + md5StringParts + encryptedData
            }
            else {
                payload = messageData
            }
            
            payloadLength = UInt32(payload.count + integrityDigestLength + suffixLength)
            
        case .v3_3:
            // Unecrypted protocol header + encrypted data
            payload = protocolHeader + Data(try cipher.encrypt(messageData.byteArray))
            payloadLength = UInt32(payload.count + integrityDigestLength + suffixLength)
            
        case .v3_4:
            // Encrypted protocol header + data
            payload = Data(try cipher.encrypt(protocolHeader.byteArray + messageData.byteArray))
            payloadLength = UInt32(payload.count + integrityDigestLength + suffixLength)

        case .v3_5:
            let ivLength = 12
            let tagLength = 16
            
            let dataToEncrypt = protocolHeader + messageData
            payloadLength = UInt32(dataToEncrypt.count + ivLength + tagLength)
            
            let header = makeHeader(payloadLength: payloadLength)
            let headerData = try encodeHeader(header)
            let iv = "0123456789ab".bytes
            let additionalAuthenticatedData = headerData.dropFirst(4)
            
            /// Galois/Counter Mode
            let gcm = GCM(
                iv: iv,
                additionalAuthenticatedData: additionalAuthenticatedData.byteArray
            )
            
            let cipher = try AES(
                key: sessionKey,
                blockMode: gcm,
                padding: .noPadding
            )
            
            // Encrypted protocol header + encrypted data
            let encryptedData = Data(try cipher.encrypt(dataToEncrypt.byteArray))
            
            payload = Data(iv) + encryptedData + Data(gcm.authenticationTag!)
        }
        
        let writer = try BytesWriter()
        
        let header = makeHeader(payloadLength: payloadLength)
        let headerData = try encodeHeader(header)
        
        try writer.writeData(headerData)
        try writer.writeData(payload)
        
        if let integrityCheck {
            /// All the data up to this point
            let dataSoFar = try writer.data()
            
            /// Integrity digest - either HMAC or CRC32
            let generatedDigest = try integrityCheck.generate(with: dataSoFar)
            
            // Add CRC checksum of everything so far
            try writer.writeBytes(generatedDigest)
        }
        
        try writer.writeUInt32(prefix.suffix, .big)
        
        return try writer.data()
    }
    
    func decodeMessages(from data: Data, isReturningMessage: Bool = false, checkIntegrity: Bool = true) throws -> [Message] {
        var data = data
        var messages: [Message] = []
        
        repeat {
            let (message, remainingData) = try decodeMessage(
                from: data,
                isReturningMessage: isReturningMessage,
                checkIntegrity: checkIntegrity
            )
            
            messages.append(message)
            data = remainingData
        } while !data.isEmpty
        
        return messages
    }
    
    func decodeMessage(from data: Data, isReturningMessage: Bool = false, checkIntegrity: Bool = true) throws -> Message {
        let (message, _) = try decodeMessage(
            from: data,
            isReturningMessage: isReturningMessage,
            checkIntegrity: checkIntegrity
        )
        
        return message
    }
    
    /// Parse message from device
    private func decodeMessage(from data: Data, isReturningMessage: Bool = false, checkIntegrity: Bool = true) throws -> (Message, Data) {
        let prefixData = data.prefix(4).withUnsafeBytes { $0.load(as: UInt32.self) }.bigEndian
        
        let reader = BytesReader(data: data)
        
        // Take a quick peek at the message prefix before parsing the header
        // We do this to determine what the expected size of the header will be
        guard let peekedPrefix = Message.Prefix(rawValue: prefixData) else {
            throw Error.invalidPayloadPrefix
        }
        
        // ┌─────────────────────────┐
        // │ 0x000055AA      MESSAGE │ Minimum 28 bytes
        // ├─────────────────────────┤
        // │ Header       → 16 bytes │ Maps to Message.Header
        // │ Return Code  →  4 bytes │ Only on incoming messages
        // │ Payload Data → NN bytes │ Can sometimes be zero length/empty
        // │ CRC or HMAC  →  4 bytes │ CRC32 of all the above bytes
        // │ Suffix       →  4 bytes │ 0x0000AA55
        // └─────────────────────────┘
        // or
        // ┌─────────────────────────┐
        // │ 0x00006699      MESSAGE │ Minimum 26 bytes
        // ├─────────────────────────┤
        // │ Header       → 18 bytes │ Maps to Message.Header
        // │ Return Code  →  4 bytes │ Only on incoming messages
        // │ Payload Data → NN bytes │ Can sometimes be zero length/empty
        // │ Suffix       →  4 bytes │ 0x00009966
        // └─────────────────────────┘
        
        let headerSize = peekedPrefix.headerSize
        
        // Read the 16/18-byte header data
        let headerData = try reader.readData(count: headerSize)
        
        // Parse the header data into a `Message.Header`
        let header = try decodeHeader(from: headerData)
        
        var isReturningMessage = isReturningMessage
        
        if header.command == .requestDeviceInfo {
            isReturningMessage = false
        }
        
        let (cipher, integrityCheck) = try makeMessageAlgorithms(payloadLength: Int(header.payloadLength))
        
        let returnCodeSize = isReturningMessage ? 4 : 0
        let crcSize = integrityCheck?.length ?? 0
        let suffixSize = 4
        
        // The minimum message size if the size of the data is zero
        // 28 bytes
        let minimumMessageSize = (headerSize + returnCodeSize + crcSize + suffixSize)
        
        guard data.count >= minimumMessageSize else {
            throw Error.payloadTooSmall(minimumPayloadSize: minimumMessageSize, actualSize: data.count)
        }
        
        let returnCode: UInt32?
        
        var decryptedData: Data
        
        switch protocolVersion {
        case .v3_1:
            let protocolVersionBytes = protocolVersion.rawValue.bytes
            let protocolVersionLength = protocolVersionBytes.count
            let md5Length = 16
            let remainingPayloadLength = Int(header.payloadLength) - protocolVersionLength - md5Length
            
            let recievedProtocolVersionBytes = try reader.readData(count: protocolVersionLength)
            let recievedMD5 = try reader.readData(count: md5Length)
            let encryptedData = try reader.readData(count: md5Length)
            
            returnCode = nil
            decryptedData = Data(try cipher.decrypt(encryptedData.byteArray))
            
        case .v3_3, .v3_4:
            returnCode = isReturningMessage ? try reader.readUInt32(.big) : nil
            
            let encryptedDataLength = Int(header.payloadLength) - returnCodeSize - crcSize - suffixSize
            
            var encryptedData = (encryptedDataLength == 0) ? Data() : try reader.readData(count: encryptedDataLength)

            if protocolVersion == .v3_4 {
                decryptedData = encryptedData.isEmpty ? Data() : Data(try cipher.decrypt(encryptedData.byteArray))
                
                if decryptedData.starts(with: protocolVersion.data) {
                    decryptedData = decryptedData.advanced(by: protocolVersion.protocolHeader.count)
                }
            }
            else {
                if encryptedData.starts(with: protocolVersion.data) {
                    encryptedData = encryptedData.advanced(by: protocolVersion.protocolHeader.count)
                }
                
                decryptedData = encryptedData.isEmpty ? Data() : Data(try cipher.decrypt(encryptedData.byteArray))
            }

        case .v3_5:
            let ivLength = 12
            let tagLength = 16
            let encryptedDataLength = Int(header.payloadLength) - ivLength - tagLength
            
            let iv = try reader.readData(count: ivLength)
            let encryptedData = (encryptedDataLength == 0) ? Data() : try reader.readData(count: encryptedDataLength)
            let authenticationTag = try reader.readData(count: tagLength)
            let additionalAuthenticatedData = headerData.dropFirst(4)
            
            let cipher = try AES(
                key: sessionKey,
                blockMode: GCM(
                    iv: iv.byteArray,
                    authenticationTag: authenticationTag.byteArray,
                    additionalAuthenticatedData: additionalAuthenticatedData.byteArray
                ),
                padding: .noPadding
            )
            
            let decryptedBytes = try cipher.decrypt(encryptedData.byteArray)
            
            if returnCodeSize == 0 {
                returnCode = nil
                decryptedData = Data(decryptedBytes)
            }
            else {
                returnCode = Data(decryptedBytes).prefix(returnCodeSize).withUnsafeBytes { $0.load(as: UInt32.self) }.bigEndian
                decryptedData = Data(decryptedBytes.dropFirst(returnCodeSize))
            }
        }

        if let integrityCheck {
            // We combine and CRC the header, return code and data (CRC and suffic are skipped)
            let dataSoFar = data[0..<reader.readOffset()]
            
            let recievedDigest = try reader.readBytes(count: integrityCheck.length)
            
            let generatedDigest = try integrityCheck.generate(with: dataSoFar)
            
            if checkIntegrity {
                guard recievedDigest == generatedDigest else {
                    throw Error.integrityCheckFailed(
                        expected: [],
                        got: []
                    )
                }
            }
        }
        
        // Check if data contains a protocol header
        if decryptedData.prefix(3) == protocolVersion.data {
            // The protocol header used for outgoing messages
            let protocolHeader = protocolVersion.protocolHeader
            
            // The incoming protocol header has some byttes changed and is harder to predict, so just remove the known length of the header
            decryptedData = decryptedData[(protocolHeader.count)...]
        }
        
        let suffix = try reader.readUInt32(.big)
        
        guard suffix == header.prefix.suffix else {
            throw Error.invalidPayloadSuffix(
                expected: header.prefix.suffix,
                got: suffix
            )
        }
        
        let message = Message(
            header: header,
            returnCode: returnCode,
            data: decryptedData
        )
        
        let remainingData = reader.hasMoreData ? try reader.readAllRemainingData() : Data()
        
        return (message, remainingData)
    }
    
    func generateSessionKey(localNonce: Data, responseMessage: Message) throws -> (sessionKey: [UInt8], remoteNonceDigest: [UInt8]) {
        guard responseMessage.data.count >= 48 else {
            throw Error.keyNegotiationFailed
        }
        
        guard responseMessage.command == .sessionKeyNegResponse else {
            throw Error.keyNegotiationFailed
        }
        
        let payloadData = responseMessage.data
        
        let remoteNonce = payloadData.prefix(16).byteArray
        
        let recievedDigest = payloadData[16..<48].byteArray

        let localNonceDigest = try {
            try HMAC(key: sessionKey, variant: .sha2(.sha256)).authenticate(localNonce.byteArray)
        }()
        
        guard localNonceDigest == recievedDigest else {
            throw Error.keyNegotiationFailed
        }
        
        let remoteNonceDigest = try {
            try HMAC(key: sessionKey, variant: .sha2(.sha256)).authenticate(remoteNonce)
        }()
        
        let newSessionKey = try generateSessionKey(
            localNonce: Data(localNonce),
            remoteNonce: Data(remoteNonce)
        )
        
        return (sessionKey: newSessionKey, remoteNonceDigest: remoteNonceDigest)
    }
    
    /// Take a local and remote nonce from key negotiation, and generate a new session key
    func generateSessionKey(localNonce: Data, remoteNonce: Data) throws -> [UInt8] {
        let k = zip(localNonce, remoteNonce).map { String(UnicodeScalar($0 ^ $1)) }
        
        let localAndRemoteNonceKey = k.joined()
        
        if protocolVersion == .v3_4 {
            let ecb = ECB()
            let cipher = try AES(key: sessionKey, blockMode: ecb, padding: .noPadding)
            
            return try cipher.encrypt(localAndRemoteNonceKey.bytes)
        }
        else {
            let iv = localNonce.prefix(12).byteArray
            let gcm = GCM(iv: iv)
            let cipher = try AES(key: sessionKey, blockMode: gcm, padding: .noPadding)
            
            let encryptedResult = try cipher.encrypt(localAndRemoteNonceKey.bytes)
            
            // TODO: we don't need to concatenate this
            let result = Data(iv) + Data(encryptedResult) + Data(gcm.authenticationTag!)
            
            return Array(result[12..<28])
        }
    }
    
    static func makeUDPMessageCoder(protocolVersion: ProtocolVersion) -> MessageCoder {
        let udpKey = Hash.md5("yGAdlopoPVldABfn".bytes)
        
        return MessageCoder(
            sessionKey: udpKey,
            protocolVersion: protocolVersion
        )
    }
    
    /// Decode a UDP braodcast, auto-detecting the protocol version
    static func decodeUDPMessage(from data: Data) -> Message? {
        let allVersions = ProtocolVersion.allCases

        for version in allVersions {
            let coder = makeUDPMessageCoder(protocolVersion: version)
            let message: Message? = try? coder.decodeMessage(from: data, isReturningMessage: true)
            
            if let message {
                return message
            }
        }
        
        return nil
    }
}

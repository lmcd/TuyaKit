//
//  Error.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

import Foundation

public enum Error: LocalizedError {
    case integrityCheckFailed(expected: [UInt8], got: [UInt8])
    case keyNegotiationFailed
    case connectionDropped
    case connectionFailed(error: Swift.Error)
    case recieveTimeout
    case invalidPayloadPrefix
    case noPayloadTypeAvailable
    case invalidPayloadSuffix(expected: UInt32, got: UInt32)
    case payloadTooSmall(minimumPayloadSize: Int, actualSize: Int)
    case dataPointNotFound
    case couldNotCastDataPointToType
    case deviceDeninitalized
    case sequenceNumberReRequested
    case unsupportedVersion
    
    public var errorDescription: String? {
        switch self {
        case .keyNegotiationFailed:
            return "Key negotiation failed"
        case .integrityCheckFailed:
            return "Invalid CRC/HMAC"
        case .connectionDropped:
            return "Connection to device dropped"
        case .connectionFailed(let error):
            return "Connection to device failed: \(error)"
        case .recieveTimeout:
            return "Timed out waiting for a response from the server"
        case .invalidPayloadPrefix:
            return "Unexpected payload prefix from Device"
        case .noPayloadTypeAvailable:
            return "No payload type available"
        case .invalidPayloadSuffix:
            return "Unexpected payload suffix from Device"
        case .payloadTooSmall(let minimumPayloadSize, let actualSize):
            return "Payload must be larger than \(minimumPayloadSize) bytes. Got \(actualSize) butes"
        case .dataPointNotFound:
            return "Data point not found"
        case .couldNotCastDataPointToType:
            return "Could not cast data point to type"
        case .deviceDeninitalized:
            return "Device was deninitialised"
        case .sequenceNumberReRequested:
            return "A message was sent with a previously used sequence number that wasn't fulfilled"
        case .unsupportedVersion:
            return "Unsupported version"
        }
    }
}

//
//  Extensions.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import CryptoKit
import Foundation
import Network

import BytesParser

extension UInt32 {
    var data: Data {
        var value = self
        return Data(bytes: &value, count: MemoryLayout<UInt32>.size)
    }
}

extension NWConnection {
    func send(_ data: Data) async throws {
        return try await withCheckedThrowingContinuation { continuation in
            send(content: data, completion: .contentProcessed { error in
                if let error = error {
                    continuation.resume(throwing: error)
                    return
                }
                else {
                    continuation.resume()
                }
            })
        }
    }
    
    func recieve() async throws -> Data? {
        return try await withCheckedThrowingContinuation { continuation in
            receive(minimumIncompleteLength: 1, maximumLength: 60000) { content, _, isComplete, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                
                continuation.resume(returning: content)
            }
        }
    }
    
    actor ContinuationState {
        private var hasResumed = false

        func tryResume() -> Bool {
            if hasResumed {
                return false
            }
            hasResumed = true
            return true
        }
    }
    
    func connect(queue: DispatchQueue) async throws {
        do {
            try await withCheckedThrowingContinuation { continuation in
                let stateTracker = ContinuationState()

                stateUpdateHandler = { state in
                    Task {
                        switch state {
                        case .ready:
                            guard await stateTracker.tryResume() else {
                                return
                            }
                            
                            continuation.resume()
                            
                        case .failed(let error),
                             .waiting(let error):
                            guard await stateTracker.tryResume() else {
                                return
                            }
                            
                            continuation.resume(throwing: error)

                        default:
                            break
                        }
                    }
                }
                
                start(queue: queue)
            }
        }
        catch {
            forceCancel()
            throw error
        }
        
        stateUpdateHandler = nil
    }
}

extension Int {
    init(zeroPaddedHex2: String) {
        self = Int(zeroPaddedHex2, radix: 16)!
    }
    
    init(zeroPaddedHex4: String) {
        self = Int(zeroPaddedHex4, radix: 16)!
    }
    
    var zeroPaddedHex2: String {
        String(format: "%02X", self)
    }
    
    var zeroPaddedHex4: String {
        String(format: "%04X", self)
    }
}

extension String {
    func string(at range: Range<Int>) -> String {
        let start = index(startIndex, offsetBy: range.lowerBound)
        let end = index(startIndex, offsetBy: range.upperBound)

        return String(self[start..<end])
    }
    
    func hexToInt(_ range: Range<Int>) -> Int {
        let substring = string(at: range)
        return Int(substring, radix: 16) ?? 0
    }
}

extension URL {
    var isDirectory: Bool {
        let resourceValues = try? resourceValues(forKeys: [.isDirectoryKey])
        return resourceValues?.isDirectory ?? false
    }
}

enum RawRepresentableError: Error {
    case failedToInitialize
}

extension RawRepresentable {
    init(rawValue: RawValue) throws {
        guard let value = Self(rawValue: rawValue) else {
            throw RawRepresentableError.failedToInitialize
        }
        
        self = value
    }
}

extension BytesReader {
    /// Read an Int8 value
    func readUInt32<T: RawRepresentable>(_ byteOrder: BytesParser.Endianness) throws -> T where T.RawValue == UInt32 {
        return try T(rawValue: try self.readUInt32(byteOrder))
    }
}

extension BytesWriter {
    /// Read an Int8 value
    @discardableResult
    func writeUInt32<T: RawRepresentable>(_ value: T, _ byteOrder: BytesParser.Endianness) throws -> Int where T.RawValue == UInt32 {
        return try writeUInt32(value.rawValue, byteOrder)
    }
}

extension String {
    var md5Digest: Data {
        let inputData = Data(self.utf8)
        let hash = Insecure.MD5.hash(data: inputData)
        
        return Data(hash)
    }
}

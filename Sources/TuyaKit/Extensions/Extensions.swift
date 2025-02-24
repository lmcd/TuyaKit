//
//  Extensions.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import CryptoKit
import Foundation

import BytesParser

extension UInt32 {
    var data: Data {
        var value = self
        return Data(bytes: &value, count: MemoryLayout<UInt32>.size)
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

enum RawRepresentableError: Swift.Error {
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

extension [UInt8] {
    func toLongerHexString() -> String {
        return map { String(format: "0x%02X", $0) }.joined(separator: ", ")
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

//
//  CRC32.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

import CryptoSwift

protocol IntegrityCheck {
    func generate(with data: Data) throws -> UInt32
}

struct CRC32: IntegrityCheck {
    func generate(with data: Data) throws -> UInt32 {
        Checksum.crc32(data.bytes)
    }
}

extension HMAC: IntegrityCheck {
    func generate(with data: Data) throws -> UInt32 {
        let hmac = try authenticate(data.bytes)
        
        let hmacFirstFourBytes = hmac.prefix(4).withUnsafeBytes { $0.load(as: UInt32.self) }.bigEndian
        
        return hmacFirstFourBytes
    }
}

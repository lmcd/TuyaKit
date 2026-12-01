//
//  CRC32.swift
//  TuyaKit
//
//  Created by Lee McDermott on 31/01/2025.
//

import Foundation

import CryptoSwift

protocol IntegrityCheck {
    func generate(with data: Data) throws -> [UInt8]
    
    var length: Int { get }
}

struct CRC32: IntegrityCheck {
    func generate(with data: Data) throws -> [UInt8] {
        let crc32 = Checksum.crc32(data.byteArray)
        
        return withUnsafeBytes(of: crc32.bigEndian) {
            Array($0)
        }
    }
    
    var length: Int { 4 }
}

extension HMAC: IntegrityCheck {
    func generate(with data: Data) throws -> [UInt8] {
        let hmac = try authenticate(data.byteArray)

        return hmac
    }
    
    var length: Int { 32 }
}

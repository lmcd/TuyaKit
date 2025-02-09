//
//  Crypto.swift
//  TuyaKit
//
//  Created by Lee McDermott on 30/01/2025.
//

import CommonCrypto
import Foundation

class AESCrypto {
    enum Error: LocalizedError {
        enum Direction: String {
            case encrypt
            case decrypt
        }
        
        case invalidKeySize
        case invalidPadding
        case invalidInputSize(size: Int, direction: Direction)
        case encryptionError
        case decryptionError
        
        var errorDescription: String? {
            switch self {
            case .invalidKeySize:
                return "Invalid key size"
            case .invalidPadding:
                return "Invalid padding"
            case .invalidInputSize(let size, let direction):
                return "Invalid input size (\(direction), s\(size) bytes)"
            case .encryptionError:
                return "Encrypt failed"
            case .decryptionError:
                return "Decrypt failed"
            }
        }
    }
    
    let key: Data
    
    init(key: String) {
        self.key = key.data(using: .isoLatin1)!
    }
    
    // PKCS7 padding
    private func pad(_ data: Data) -> Data {
        let padLength = 16 - (data.count % 16)
        var result = data
        result.append(contentsOf: [UInt8](repeating: UInt8(padLength), count: padLength))
        return result
    }
    
    private func unpad(_ data: Data, verifyPadding: Bool = false) throws -> Data {
        guard let lastByte = data.last else {
            throw Error.invalidPadding
        }
        
        let padLength = Int(lastByte)
        if padLength < 1 || padLength > 16 {
            throw Error.invalidPadding
        }
        
        if verifyPadding {
            let padBytes = data.suffix(padLength)
            guard padBytes.allSatisfy({ $0 == lastByte }) else {
                throw Error.invalidPadding
            }
        }
        
        return data.dropLast(padLength)
    }
    
    func encrypt(_ data: Data, useBase64: Bool = true, pad: Bool = true) throws -> Data {
        var paddedData = data
        
        if pad {
            paddedData = self.pad(data)
        }
        
        let blockSize = 16
        
        guard paddedData.count % blockSize == 0 else {
            throw Error.invalidInputSize(size: paddedData.count, direction: .encrypt)
        }
        
        var encrypted = Data()
        
        // Process in blocks of 16 bytes
        for i in stride(from: 0, to: paddedData.count, by: blockSize) {
            let block = paddedData.subdata(in: i..<i+blockSize)
            
            // Create a block size buffer
            var encryptedBlock = Data(count: blockSize)
            
            // Process the block with raw AES
            try block.withUnsafeBytes { blockPtr in
                try encryptedBlock.withUnsafeMutableBytes { encryptedPtr in
                    guard let blockBase = blockPtr.baseAddress,
                          let encryptedBase = encryptedPtr.baseAddress else {
                        throw Error.encryptionError
                    }
                    
                    // Use CC_AES_encrypt for ECB mode
                    let status = CCCrypt(
                        UInt32(kCCEncrypt),       // operation
                        UInt32(kCCAlgorithmAES),  // algorithm
                        UInt32(kCCOptionECBMode), // options
                        (key as NSData).bytes,    // key
                        key.count,                // keyLength
                        nil,                      // iv
                        blockBase,                // dataIn
                        blockSize,                // dataInLength
                        encryptedBase,            // dataOut
                        blockSize,                // dataOutAvailable
                        nil                       // dataOutMoved
                    )
                    
                    guard status == kCCSuccess else {
                        throw Error.encryptionError
                    }
                }
            }
            
            encrypted.append(encryptedBlock)
        }
        
        if useBase64 {
            return encrypted.base64EncodedString().data(using: .utf8)!
        }
        else {
            return encrypted
        }
    }
    
    func decrypt(_ data: Data, useBase64: Bool = false) throws -> Data {
        var inputData = data
        
        // If input is base64 encoded, decode it first
        if useBase64 {
            guard let decodedData = Data(base64Encoded: String(data: data, encoding: .utf8) ?? "") else {
                throw Error.decryptionError
            }
            inputData = decodedData
        }
        
        let blockSize = 16
        
        guard inputData.count % blockSize == 0 else {
            throw Error.invalidInputSize(size: inputData.count, direction: .decrypt)
        }
        
        var decrypted = Data()
        
        // Process in blocks of 16 bytes
        for i in stride(from: 0, to: inputData.count, by: blockSize) {
            let block = inputData.subdata(in: i..<i+blockSize)
            
            // Create a block size buffer
            var decryptedBlock = Data(count: blockSize)
            
            // Process the block with raw AES
            try block.withUnsafeBytes { blockPtr in
                try decryptedBlock.withUnsafeMutableBytes { decryptedPtr in
                    guard let blockBase = blockPtr.baseAddress,
                          let decryptedBase = decryptedPtr.baseAddress else {
                        throw Error.decryptionError
                    }
                    
                    // Use CC_AES_decrypt for ECB mode
                    let status = CCCrypt(
                        UInt32(kCCDecrypt),       // operation
                        UInt32(kCCAlgorithmAES),  // algorithm
                        UInt32(kCCOptionECBMode), // options
                        (key as NSData).bytes,    // key
                        key.count,                // keyLength
                        nil,                      // iv
                        blockBase,                // dataIn
                        blockSize,                // dataInLength
                        decryptedBase,            // dataOut
                        blockSize,                // dataOutAvailable
                        nil                       // dataOutMoved
                    )
                    
                    guard status == kCCSuccess else {
                        throw Error.decryptionError
                    }
                }
            }
            
            decrypted.append(decryptedBlock)
        }
        
        // Remove PKCS7 padding
        return try unpad(decrypted, verifyPadding: true)
    }
}

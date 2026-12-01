//
//  DataPointKeyable.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Logging
import SmartHomeAdditions

public protocol Determinantable {
    static var defaultValue: Self { get }
}

/// This `Never?` stuff is a hack for now
extension Never?: Determinantable {
    public static var defaultValue: Never? { nil }
}

public protocol DataPointKeyable: Hashable, Sendable {
    associatedtype Determinant: Determinantable = Never?
    
    init?(dataPointIndex: Int, determinant: Determinant)
    
    func dataPointIndex(determinedWith determinant: Determinant) -> Int?
}

extension DataPointKeyable where Self: RawRepresentable, RawValue == Int {
    public func dataPointIndex(determinedWith determinant: Never?) -> Int? {
        return rawValue
    }
    
    public init?(dataPointIndex: Int, determinant: Never?) {
        self.init(rawValue: dataPointIndex)
    }
}

extension String: DataPointKeyable {
    public func dataPointIndex(determinedWith determinant: Never?) -> Int? {
        return Int(self)
    }
    
    public init?(dataPointIndex: Int, determinant: Never?) {
        self = String(dataPointIndex)
    }
}

extension Int: DataPointKeyable {
    public func dataPointIndex(determinedWith determinant: Never?) -> Int? {
        return self
    }
    
    public init?(dataPointIndex: Int, determinant: Never?) {
        self = dataPointIndex
    }
}

public protocol TuyaDeviceProtocol: Hashable {
    associatedtype Event: Sendable
    associatedtype DataPointKey: DataPointKeyable

    typealias Subscriber = SmartHomeAdditions.Subscriber<Event>
    
    nonisolated var id: String { get }
    
    var eventPublisher: StreamPublisher<Event> { get }
    
    var isConnected: Bool { get async }
    
    var allValues: [DataPointKey: any DataPointValue] { get async throws }
    
    init(
        id: String,
        gatewayID: String?,
        address: String,
        localKey: String,
        protocolVersion: ProtocolVersion,
        connectionSettings: ConnectionSettings,
        logLevel: Logger.Level
    )
}

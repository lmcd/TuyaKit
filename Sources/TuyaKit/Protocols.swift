//
//  DataPointKeyable.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

import Logging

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

public protocol Deviceable: Hashable {
    associatedtype Event: Sendable

    typealias Subscriber = TuyaKit.Subscriber<Event>
    
    var id: String { get }
    var name: String { get }
    
    var eventPublisher: StreamPublisher<Event> { get }
    
    init(
        id: String,
        name: String?,
        address: String,
        localKey: String,
        protocolVersion: ProtocolVersion,
        connectionSettings: ConnectionSettings,
        logLevel: Logger.Level
    )
}

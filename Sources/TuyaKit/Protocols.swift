//
//  DataPointKeyable.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

public protocol Determinantable {
    static var defaultValue: Self { get }
}

extension Never?: Determinantable {
    public static var defaultValue: Never? { nil }
}

public protocol DataPointKeyable: Hashable {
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

extension Int: DataPointKeyable {
    public func dataPointIndex(determinedWith determinant: Never?) -> Int? {
        return self
    }
    
    public init?(dataPointIndex: Int, determinant: Never?) {
        self = dataPointIndex
    }
}

// TODO: remove this
public protocol Deviceable: Hashable {
    var id: String { get }
}

public protocol DynamicallyKeyedDevice {
    associatedtype DataPointKey: DataPointKeyable
    
    var determinant: DataPointKey.Determinant { get }
}

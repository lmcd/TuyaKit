//
//  DataPointKeyable.swift
//  TuyaKit
//
//  Created by Lee McDermott on 08/02/2025.
//

public protocol DataPointKeyable: Hashable {
    associatedtype Determinant = ()
    
    func dataPointIndex(determinedWith determinant: Determinant) -> Int?
    
    init?(dataPointIndex: Int, determinant: Determinant)
}

extension DataPointKeyable where Self: RawRepresentable, RawValue == Int {
    public func dataPointIndex(determinedWith determinant: Determinant) -> Int? {
        rawValue
    }
    
    public init?(dataPointIndex: Int, determinant: Determinant) {
        self.init(rawValue: dataPointIndex)
    }
}

// TODO: remove this
public protocol DeviceProtocol: Hashable {
    
}

public protocol Devicable: Device {
    /// A type (usually an `enum`), that represents a more user-friendly, named version of a data point, that maps to a numerical data point index
    associatedtype DataPointKey: DataPointKeyable
    
    /// A type that will optionally be used to determine the data point index for a given key
    /// For example, data points for bulbs are mapped differently depending on the protocol version
    associatedtype Determinant = ()
    
    var determinant: Determinant { get }
}

extension Devicable where Determinant == () {
    /// If associated type `Determinant` is void, also make the `determinant` property default to void
    public var determinant: () { () }
}

extension Devicable where Determinant == DataPointKey.Determinant {
    /// Like `knownDataPointIndexes`, but mapped to named keys
    var knownDataPointKeys: Set<DataPointKey> {
        get async throws {
            Set(try await knownDataPointIndexes.compactMap {
                DataPointKey(dataPointIndex: $0, determinant: determinant)
            })
        }
    }
    
    /// Retrieve live data points from the device and map them to named keys
    var namedDataPoints: [DataPointKey: Any] {
        get async throws {
            dataPointsToNamedDataPoints(try await dataPoints)
        }
    }

    func dataPointsToNamedDataPoints(_ dataPoints: [Int: Any]) -> [DataPointKey: Any] {
        var namedDataPoints: [DataPointKey: Any] = [:]
        
        for (dataPointIndex, value) in dataPoints {
            guard let dataPointKey = DataPointKey(dataPointIndex: dataPointIndex, determinant: determinant) else {
                continue
            }
            
            namedDataPoints[dataPointKey] = value
        }
        
        return namedDataPoints
    }
    
    public func namedDataPointStream() -> AsyncStream<[DataPointKey: Any]> {
        return AsyncStream<[DataPointKey: Any]> { continuation in
            Task {
                let namedDataPoints = dataPointsToNamedDataPoints(cachedLastDataPoints)
                
                if !namedDataPoints.isEmpty {
                    continuation.yield(namedDataPoints)
                }
                
                for await dataPoints in statusStream {
                    let namedDataPoints = dataPointsToNamedDataPoints(dataPoints)
                    
                    continuation.yield(namedDataPoints)
                }
            }
        }
    }
    
    @discardableResult
    public func setValue(_ value: any Codable, for key: DataPointKey) async throws -> Response {
        try await setValues([key: value])
    }
    
    @discardableResult
    public func setValues(_ values: [DataPointKey: any Codable]) async throws -> Response {
        var indexedValues: [Int: any Codable] = [:]
        
        for (key, value) in values {
            let index = try dataPointIndex(forKey: key)
            indexedValues[index] = value
        }
        
        return try await sendAndRecieve(
            command: .control,
            data: indexedValues
        )
    }
    
    public func dataPoint<T>(named key: DataPointKey) async throws -> T {
        let dataPointIndex = try dataPointIndex(forKey: key)

        return try await dataPoint(forKey: dataPointIndex)
    }
    
    public func dataPoint<T: RawRepresentable>(named key: DataPointKey) async throws -> T {
        let dataPointIndex = try dataPointIndex(forKey: key)

        return try await dataPoint(forKey: dataPointIndex)
    }
    
    /// Get a numerica index for a data point given a `DataPointKey`
    public func dataPointIndex(forKey key: DataPointKey) throws -> Int {
        guard let dataPointIndex = key.dataPointIndex(determinedWith: determinant) else {
            throw Device.Error.dataPointNotFound
        }
        
        return dataPointIndex
    }
    
    /// Test if the device supports a specific data point
    internal func supports(_ dataPointKey: DataPointKey) async throws -> Bool {
        try await knownDataPointKeys.contains(dataPointKey)
    }
}

//
//  Subscriber.swift
//  TuyaKit
//
//  Created by Lee McDermott on 12/02/2025.
//

public struct Subscriber<T: Sendable> {
    public let stream: AsyncStream<T>
    let continuation: AsyncStream<T>.Continuation
    
    public func finish() {
        continuation.finish()
    }
}

public actor StreamPublisher<T: Sendable> {
    private var observers: [AsyncStream<T>.Continuation] = []
    
    public init() {
        
    }
    
    public func subscribe() -> Subscriber<T> {
        let (stream, continuation) = AsyncStream<T>.makeStream()
        
        let subscriber = Subscriber<T>(stream: stream, continuation: continuation)
        
        observers.append(continuation)
        
        return subscriber
    }
    
    public func publish(_ value: T) {
        for continuation in observers {
            continuation.yield(value)
        }
    }
}

//
//  Connection.swift
//  TuyaKit
//
//  Created by Lee McDermott on 21/02/2025.
//

import Foundation

import NIO
import NIOFoundationCompat

extension Data {
    /// Creates a `Data` from a given `ByteBuffer`. The entire readable portion of the buffer will be read.
    /// - parameter buffer: The buffer to read.
    public init(buffer: ByteBuffer, byteTransferStrategy: ByteBuffer.ByteTransferStrategy = .automatic) {
        var buffer = buffer
        self = buffer.readData(length: buffer.readableBytes, byteTransferStrategy: byteTransferStrategy)!
    }
}

final class CloseOnIdleHandler: ChannelInboundHandler {
    typealias InboundIn = ByteBuffer
    
    func userInboundEventTriggered(context: ChannelHandlerContext, event: Any) {
        if event is IdleStateHandler.IdleStateEvent {
            context.close(promise: nil)
        }
        
        context.fireUserInboundEventTriggered(event)
    }
}

public actor Connection {
    /// The client's event loop group.
    private let eventLoopGroup: MultiThreadedEventLoopGroup

    private var outboundContinuation: AsyncThrowingStream<Data, Swift.Error>.Continuation?
    private var inboundStream: AsyncThrowingStream<Data, Swift.Error>?
    
    private var channel: NIOAsyncChannel<ByteBuffer, ByteBuffer>?
    
    var isConnected: Bool {
        channel != nil
    }
    
    init(eventLoopGroup: MultiThreadedEventLoopGroup) {
        self.eventLoopGroup = eventLoopGroup
    }
    
    func connect(host: String, port: Int) async throws {
        let (outboundStream, outboundContinuation) = AsyncThrowingStream<Data, Swift.Error>.makeStream()
        let (inboundStream, inboundContinuation) = AsyncThrowingStream<Data, Swift.Error>.makeStream()
        
        let bootstrap = ClientBootstrap(group: eventLoopGroup)
            .connectTimeout(.seconds(1))
            .channelOption(.socketOption(.so_keepalive), value: 1)
        
        let channel = try await bootstrap
            .connect(
                host: host,
                port: port
            ) { channel in
                channel.eventLoop.makeCompletedFuture {
                    let handler = IdleStateHandler(
                        readTimeout: .seconds(4),
                        writeTimeout: .seconds(4),
                        allTimeout: .seconds(4)
                    )
                    
                    /// Add the `IdleStateHandler`, which emits events when a connection is idle for too long
                    try channel.pipeline.syncOperations.addHandler(handler)
                    
                    ///Add the `CloseOnIdleHandler`, which responds to `IdleStateHandler` events by closing the channel
                    try channel.pipeline.syncOperations.addHandler(CloseOnIdleHandler())

                    /// To live in Swift Concurrency world, we must wrap the channel in a `NIOAsyncChannel`
                    return try NIOAsyncChannel(
                        wrappingChannelSynchronously: channel,
                        configuration: NIOAsyncChannel.Configuration(
                            inboundType: ByteBuffer.self,
                            outboundType: ByteBuffer.self
                        )
                    )
                }
            }
        
        self.outboundContinuation = outboundContinuation
        self.inboundStream = inboundStream
        self.channel = channel
        
        Task {
            do {
                try await channel.executeThenClose { inbound, outbound in
                    // All sending and recieving happens in this scope
                    // When we reach the end of this scope, the connection will be closed automatically
                    
                    Task {
                        // Messages are deposited into `outboundStream` via `sendMessage`
                        for try await message in outboundStream {
                            let byteBuffer = ByteBuffer(bytes: message)
                            try await outbound.write(byteBuffer)
                        }
                    }
                    
                    for try await buffer in inbound {
                        let data = Data(buffer: buffer)
                        
                        // Deposit an incoming message into `inboundStream`
                        inboundContinuation.yield(data)
                    }
                }
            }
            catch {
                
            }
            
            inboundContinuation.finish(throwing: Error.connectionDropped)
            outboundContinuation.finish(throwing: Error.connectionDropped)
            
            self.outboundContinuation = nil
            self.inboundStream = nil
            self.channel = nil
        }
    }
    
    func close() {
        channel?.channel.close(promise: nil)
    }
    
    func sendMessage(_ data: Data) async throws {
        guard let outboundContinuation else {
            throw Error.connectionDropped
        }
        
        outboundContinuation.yield(data)
    }
    
    func receiveStream() async throws -> AsyncThrowingStream<Data, Swift.Error> {
        guard let inboundStream else {
            throw Error.connectionDropped
        }
        
        return inboundStream
    }
    
    func receiveMessage() async throws -> Data {
        guard let inboundStream else {
            throw Error.connectionDropped
        }
        
        var iterator = inboundStream.makeAsyncIterator()
        
        guard let value = try await iterator.next() else {
            throw Error.connectionDropped
        }
        
        return value
    }
}

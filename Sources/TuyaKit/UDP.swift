//
//  Connection.swift
//  TuyaKit
//
//  Created by Lee McDermott on 21/02/2025.
//

import NIO
import NIOCore
import Foundation
import NIOFoundationCompat

public actor UDP {
    /// The client's event loop group.
    private let eventLoopGroup: MultiThreadedEventLoopGroup

    private var channel: NIOAsyncChannel<AddressedEnvelope<ByteBuffer>, AddressedEnvelope<ByteBuffer>>?
    
    private var outboundContinuation: AsyncThrowingStream<Data, Swift.Error>.Continuation?
    private var inboundStream: AsyncThrowingStream<Data, Swift.Error>?
    
    var isConnected: Bool {
        channel != nil
    }
    
    init(eventLoopGroup: MultiThreadedEventLoopGroup) {
        self.eventLoopGroup = eventLoopGroup
    }
    
    func connect(host: String, port: Int) async throws {
        let (outboundStream, outboundContinuation) = AsyncThrowingStream<Data, Swift.Error>.makeStream()
        let (inboundStream, inboundContinuation) = AsyncThrowingStream<Data, Swift.Error>.makeStream()

        let bootstrap = DatagramBootstrap(group: eventLoopGroup)
            .channelOption(.socketOption(.so_broadcast), value: 1)
            .channelOption(.recvAllocator, value: FixedSizeRecvByteBufferAllocator(capacity: 2048)) // Allocate buffer size
        
        let channel = try await bootstrap.bind(host: host, port: port) { channel in
            channel.eventLoop.makeCompletedFuture {
                return try NIOAsyncChannel(
                    wrappingChannelSynchronously: channel,
                    configuration: NIOAsyncChannel.Configuration(
                        inboundType: AddressedEnvelope<ByteBuffer>.self,
                        outboundType: AddressedEnvelope<ByteBuffer>.self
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
                    Task {
                        for try await message in outboundStream {
                            let byteBuffer = ByteBuffer(bytes: message)
                            
                            let remoteAddress = try SocketAddress(ipAddress: "255.255.255.255", port: port)
                            
                            let envelope = AddressedEnvelope(remoteAddress: remoteAddress, data: byteBuffer)
                            
                            try await outbound.write(envelope)
                        }
                    }
                    
                    for try await addressedEnvelope in inbound {
                        let data = Data(buffer: addressedEnvelope.data)
                        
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
    
    func sendMessage(_ data: Data) throws {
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

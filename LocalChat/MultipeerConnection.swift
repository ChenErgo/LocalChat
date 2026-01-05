//
//  MultipeerConnection.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import Foundation
import MultipeerKit
import SwiftData
import MultipeerConnectivity

struct ChatMessage: Codable {
    let text: String
    let timestamp: Date
}

@MainActor
class MultipeerConnection: ObservableObject {
    static let shared = MultipeerConnection()

    private let serviceType = "localchat"
    private var transceiver: MultipeerTransceiver?

    @Published var peers: [Peer] = []
    @Published var messages: [Message] = []

    private var modelContext: ModelContext?

    private init() {}

    func setup(with modelContext: ModelContext, username: String) {
        self.modelContext = modelContext

        let configuration = MultipeerConfiguration(
            serviceType: serviceType,
            peerName: username,
            defaults: .standard,
            security: .default,
            invitation: .automatic
        )

        transceiver = MultipeerTransceiver(configuration: configuration)

        transceiver?.receive(ChatMessage.self) { [weak self] message, sender in
            Task { @MainActor in
                await self?.handleReceivedMessage(message, from: sender)
            }
        }

        transceiver?.peerAdded = { [weak self] peer in
            Task { @MainActor in
                await self?.handlePeerAdded(peer)
            }
        }

        transceiver?.peerRemoved = { [weak self] peer in
            Task { @MainActor in
                await self?.handlePeerRemoved(peer)
            }
        }

        transceiver?.peerConnected = { [weak self] peer in
            Task { @MainActor in
                await self?.handlePeerConnected(peer)
            }
        }

        transceiver?.peerDisconnected = { [weak self] peer in
            Task { @MainActor in
                await self?.handlePeerDisconnected(peer)
            }
        }

        print("✅ MultipeerConnection setup complete for: \(username)")
        print("🔧 Service Type: \(serviceType)")
    }

    func startBrowsing() {
        transceiver?.resume()
        print("🔍 Started browsing for peers...")
    }

    func startAdvertising() {
        transceiver?.resume()
        print("📡 Started advertising...")
    }

    func stop() {
        transceiver?.stop()
        print("⏹️ Stopped multipeer connection")
    }

    func restart() {
        print("🔄 Restarting MultipeerConnection...")
        stop()
        
        // Small delay to ensure clean shutdown
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if let context = self.modelContext, let name = self.transceiver?.localPeerId {
                self.setup(with: context, username: name)
                self.startBrowsing()
                self.startAdvertising()
            }
        }
    }

    func send(message: String, to peer: Peer) {
        let chatMessage = ChatMessage(text: message, timestamp: Date())

        if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == peer.id }) {
            transceiver?.send(chatMessage, to: [targetPeer])
        }

        let newMessage = Message(
            text: message,
            isFromCurrentUser: true,
            peerID: peer.id,
            peerName: peer.name
        )

        modelContext?.insert(newMessage)
        messages.append(newMessage)
    }

    private func handleReceivedMessage(_ message: ChatMessage, from sender: MultipeerKit.Peer) async {
        let newMessage = Message(
            text: message.text,
            isFromCurrentUser: false,
            peerID: sender.id,
            peerName: sender.name
        )

        modelContext?.insert(newMessage)
        messages.append(newMessage)
    }

    private func handlePeerAdded(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer added: \(peer.name) (ID: \(peer.id), Connected: \(peer.isConnected))")
        
        if !peers.contains(where: { $0.id == peer.id }) {
            let newPeer = Peer(id: peer.id, name: peer.name, isConnected: peer.isConnected)
            modelContext?.insert(newPeer)
            peers.append(newPeer)
            print("✅ Peer added to list: \(peer.name)")
        } else {
            print("⚠️ Peer already exists: \(peer.name)")
        }
    }

    private func handlePeerRemoved(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer removed: \(peer.name) (ID: \(peer.id))")
        
        if let index = peers.firstIndex(where: { $0.id == peer.id }) {
            peers.remove(at: index)
            print("✅ Peer removed from list: \(peer.name)")
        }
    }

private func handlePeerConnected(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer connected: \(peer.name) (ID: \(peer.id))")
        
        if let index = peers.firstIndex(where: { $0.id == peer.id }) {
            peers[index].isConnected = true
            print("✅ Peer marked as connected: \(peer.name)")
        }
    }

    private func handlePeerDisconnected(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer disconnected: \(peer.name) (ID: \(peer.id))")
        
        if let index = peers.firstIndex(where: { $0.id == peer.id }) {
            peers[index].isConnected = false
            print("✅ Peer marked as disconnected: \(peer.name)")
        }
    }

    func getMessages(for peer: Peer) -> [Message] {
        return messages.filter { $0.peerID == peer.id }
    }
}
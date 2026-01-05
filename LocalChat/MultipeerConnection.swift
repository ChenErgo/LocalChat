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

struct DeviceIdentityMessage: Codable {
    let uniqueID: String
    let displayName: String
    let timestamp: Date
}

struct NameChangeMessage: Codable {
    let newName: String
    let deviceID: String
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
    
    // Store the persistent unique ID for this device
    let myUniqueID: String
    
    // Map MultipeerKit.Peer ID to our persistent unique ID
    private var peerIDMapping: [String: String] = [:]

    private init() {
        // Load or generate a persistent unique ID
        if let savedID = UserDefaults.standard.string(forKey: "LocalChatDeviceUniqueID") {
            myUniqueID = savedID
            print("📱 Loaded existing unique ID: \(myUniqueID)")
        } else {
            myUniqueID = UUID().uuidString
            UserDefaults.standard.set(myUniqueID, forKey: "LocalChatDeviceUniqueID")
            print("📱 Generated new unique ID: \(myUniqueID)")
        }
    }

    func setup(with modelContext: ModelContext, username: String) {
        self.modelContext = modelContext

        // Load existing peers from SwiftData
        loadExistingPeers()

        // Use the display name from UserProfile if available
        let displayName = getDisplayName()

        let configuration = MultipeerConfiguration(
            serviceType: serviceType,
            peerName: displayName,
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

        transceiver?.receive(DeviceIdentityMessage.self) { [weak self] message, sender in
            Task { @MainActor in
                await self?.handleDeviceIdentity(message, from: sender)
            }
        }

        transceiver?.receive(NameChangeMessage.self) { [weak self] message, sender in
            Task { @MainActor in
                await self?.handleNameChange(message, from: sender)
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

    private func loadExistingPeers() {
        guard let context = modelContext else { return }
        
        do {
            let descriptor = FetchDescriptor<Peer>()
            let existingPeers = try context.fetch(descriptor)
            
            // Load all peers into the peers array
            for peer in existingPeers {
                // Mark all as offline initially, they will be updated when they come online
                peer.isConnected = false
                if !peers.contains(where: { $0.id == peer.id }) {
                    peers.append(peer)
                }
            }
            
            print("📚 Loaded \(existingPeers.count) peers from SwiftData")
        } catch {
            print("❌ Error loading existing peers: \(error)")
        }
    }

    func startBrowsing() {
        transceiver?.resume()
        print("🔍 Started browsing for peers...")
    }

    func startAdvertising() {
        transceiver?.resume()
        print("📡 Started advertising...")
        
        // Broadcast our identity to all connected peers
        broadcastIdentity()
    }
    
    private func broadcastIdentity() {
        let displayName = getDisplayName()
        let identityMessage = DeviceIdentityMessage(
            uniqueID: myUniqueID,
            displayName: displayName,
            timestamp: Date()
        )
        
        for peer in peers.filter({ $0.isConnected }) {
            if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == peer.id }) {
                transceiver?.send(identityMessage, to: [targetPeer])
                print("📤 Broadcast identity to: \(peer.name)")
            }
        }
    }

    func stop() {
        transceiver?.stop()
        print("⏹️ Stopped multipeer connection")
    }

    func restart() {
        print("🔄 Restarting MultipeerConnection...")
        
        // Get the persistent display name from UserProfile
        let displayName = getDisplayName()
        
        print("📝 Restarting with display name: \(displayName)")
        
        stop()
        
        // Small delay to ensure clean shutdown
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            if let context = self.modelContext {
                self.setup(with: context, username: displayName)
                self.startBrowsing()
                self.startAdvertising()
            }
        }
    }
    
    private func getDisplayName() -> String {
        guard let context = modelContext else {
            return UIDevice.current.name
        }
        
        if let profile = try? context.fetch(FetchDescriptor<UserProfile>()).first {
            return profile.displayName
        }
        
        return UIDevice.current.name
    }

    func send(message: String, to peer: Peer) {
        print("📤 Sending message to: \(peer.name) (UniqueID: \(peer.id))")
        print("📊 Current peerIDMapping: \(peerIDMapping)")
        print("📊 Available peers: \(transceiver?.availablePeers.count ?? 0)")
        
        let chatMessage = ChatMessage(text: message, timestamp: Date())

        // Find the MultipeerKit.Peer corresponding to our unique ID
        var foundTarget = false
        for (multipeerID, uniqueID) in peerIDMapping where uniqueID == peer.id {
            print("🔍 Found mapping: \(multipeerID) -> \(uniqueID)")
            if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == multipeerID }) {
                transceiver?.send(chatMessage, to: [targetPeer])
                print("✅ Message sent via transceiver (MultipeerID: \(multipeerID))")
                foundTarget = true
                break
            } else {
                print("⚠️ MultipeerKit peer not found in availablePeers: \(multipeerID)")
            }
        }
        
        if !foundTarget {
            print("⚠️ Target peer not found in peerIDMapping")
            print("⚠️ Trying direct lookup in availablePeers...")
            if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == peer.id }) {
                transceiver?.send(chatMessage, to: [targetPeer])
                print("✅ Message sent via direct lookup")
                foundTarget = true
            }
        }

        let newMessage = Message(
            text: message,
            isFromCurrentUser: true,
            peerID: peer.id,  // Use our unique ID
            peerName: peer.name,
            timestamp: Date()
        )

        modelContext?.insert(newMessage)
        messages.append(newMessage)
        print("✅ Message saved to SwiftData with uniqueID: \(peer.id)")
    }

    func broadcastNameChange(_ message: NameChangeMessage) {
        print("📢 Broadcasting name change: \(message.newName)")
        print("📢 Device ID: \(message.deviceID)")
        print("📢 Connected peers: \(peers.filter({ $0.isConnected }).count)")
        
        for peer in peers.filter({ $0.isConnected }) {
            print("📤 Trying to send to: \(peer.name) (ID: \(peer.id))")
            
            // Find the MultipeerKit.Peer corresponding to our unique ID
            var foundTarget = false
            for (multipeerID, uniqueID) in peerIDMapping where uniqueID == peer.id {
                if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == multipeerID }) {
                    transceiver?.send(message, to: [targetPeer])
                    print("✅ Name change sent to: \(peer.name) (MultipeerID: \(multipeerID))")
                    foundTarget = true
                    break
                }
            }
            
            if !foundTarget {
                print("⚠️ Failed to find MultipeerKit peer for: \(peer.name) (UniqueID: \(peer.id))")
            }
        }
    }

    private func handleReceivedMessage(_ message: ChatMessage, from sender: MultipeerKit.Peer) async {
        print("📥 Received message from: \(sender.name) (MultipeerID: \(sender.id))")
        
        // Use our unique ID if available, otherwise use sender.id
        let uniqueID = peerIDMapping[sender.id] ?? sender.id
        
        let newMessage = Message(
            text: message.text,
            isFromCurrentUser: false,
            peerID: uniqueID,  // Use our unique ID
            peerName: sender.name,
            timestamp: message.timestamp
        )

        modelContext?.insert(newMessage)
        messages.append(newMessage)
        print("✅ Message saved to SwiftData with uniqueID: \(uniqueID)")
    }

    private func handlePeerAdded(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer added: \(peer.name) (MultipeerID: \(peer.id), Connected: \(peer.isConnected))")
        
        // Create a temporary peer entry using MultipeerKit's ID
        // It will be updated when we receive the DeviceIdentityMessage
        if !peers.contains(where: { $0.id == peer.id }) {
            let tempPeer = Peer(id: peer.id, name: peer.name, isConnected: peer.isConnected)
            tempPeer.lastSeen = Date()
            peers.append(tempPeer)
            print("✅ Temporary peer created: \(peer.name)")
        }
        
        // Send our identity to the newly discovered peer immediately
        let displayName = getDisplayName()
        let identityMessage = DeviceIdentityMessage(
            uniqueID: myUniqueID,
            displayName: displayName,
            timestamp: Date()
        )
        
        if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == peer.id }) {
            transceiver?.send(identityMessage, to: [targetPeer])
            print("📤 Sent identity to newly discovered peer: \(peer.name) (displayName: \(displayName))")
        }
        
        print("⏳ Waiting for device identity message from: \(peer.name)")
    }

    private func handlePeerRemoved(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer removed: \(peer.name) (ID: \(peer.id))")
        
        // Mark as offline but keep in SwiftData
        if let index = peers.firstIndex(where: { $0.id == peer.id }) {
            peers[index].isConnected = false
            peers[index].lastSeen = Date()
            print("✅ Peer marked as offline: \(peer.name)")
        }
        
        // Update in SwiftData as well
        if let context = modelContext {
            do {
                let descriptor = FetchDescriptor<Peer>()
                let allPeers = try context.fetch(descriptor)
                if let existingPeer = allPeers.first(where: { $0.id == peer.id }) {
                    existingPeer.isConnected = false
                    existingPeer.lastSeen = Date()
                }
            } catch {
                print("❌ Error updating peer status: \(error)")
            }
        }
    }

    private func handlePeerConnected(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer connected: \(peer.name) (ID: \(peer.id))")
        
        // Send our identity to the newly connected peer
        let displayName = getDisplayName()
        let identityMessage = DeviceIdentityMessage(
            uniqueID: myUniqueID,
            displayName: displayName,
            timestamp: Date()
        )
        
        if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == peer.id }) {
            transceiver?.send(identityMessage, to: [targetPeer])
            print("📤 Sent identity to peer: \(peer.name) (displayName: \(displayName))")
        }
        
        if let index = peers.firstIndex(where: { $0.id == peer.id }) {
            peers[index].isConnected = true
            peers[index].lastSeen = Date()
            print("✅ Peer marked as connected: \(peer.name)")
        }
    }

    private func handleDeviceIdentity(_ message: DeviceIdentityMessage, from sender: MultipeerKit.Peer) async {
        print("📱 Received identity from: \(message.displayName) (UniqueID: \(message.uniqueID))")
        
        // Store the mapping from MultipeerKit.Peer ID to our unique ID
        peerIDMapping[sender.id] = message.uniqueID
        
        // Update or create peer with our unique ID
        if let context = modelContext {
            do {
                let descriptor = FetchDescriptor<Peer>()
                let allPeers = try context.fetch(descriptor)
                
                if let existingPeer = allPeers.first(where: { $0.id == message.uniqueID }) {
                    // Update existing peer
                    existingPeer.name = message.displayName
                    existingPeer.isConnected = true
                    existingPeer.lastSeen = Date()
                    
                    // Remove the temporary peer (using MultipeerKit ID) if it exists
                    if let tempIndex = peers.firstIndex(where: { $0.id == sender.id }) {
                        peers.remove(at: tempIndex)
                    }
                    
                    // Replace with the SwiftData object
                    if let index = peers.firstIndex(where: { $0.id == message.uniqueID }) {
                        peers[index] = existingPeer
                    } else {
                        peers.append(existingPeer)
                    }
                    
                    print("✅ Updated peer identity: \(message.displayName)")
                } else {
                    // Create new peer with our unique ID
                    let newPeer = Peer(id: message.uniqueID, name: message.displayName, isConnected: true)
                    newPeer.lastSeen = Date()
                    context.insert(newPeer)
                    
                    // Remove the temporary peer if it exists
                    if let tempIndex = peers.firstIndex(where: { $0.id == sender.id }) {
                        peers.remove(at: tempIndex)
                    }
                    
                    peers.append(newPeer)
                    print("✅ Created new peer with identity: \(message.displayName)")
                }
                
                // Force UI update
                objectWillChange.send()
            } catch {
                print("❌ Error handling device identity: \(error)")
            }
        }
    }

    private func handlePeerDisconnected(_ peer: MultipeerKit.Peer) async {
        print("📱 Peer disconnected: \(peer.name) (ID: \(peer.id))")
        
        if let index = peers.firstIndex(where: { $0.id == peer.id }) {
            peers[index].isConnected = false
            peers[index].lastSeen = Date()
            print("✅ Peer marked as disconnected: \(peer.name)")
        }
        
        // Update in SwiftData as well
        if let context = modelContext {
            do {
                let descriptor = FetchDescriptor<Peer>()
                let allPeers = try context.fetch(descriptor)
                if let existingPeer = allPeers.first(where: { $0.id == peer.id }) {
                    existingPeer.isConnected = false
                    existingPeer.lastSeen = Date()
                }
            } catch {
                print("❌ Error updating peer status: \(error)")
            }
        }
    }

    private func handleNameChange(_ message: NameChangeMessage, from sender: MultipeerKit.Peer) async {
        print("📝 Name change received from MultipeerID: \(sender.id)")
        print("📝 Device ID: \(message.deviceID)")
        print("📝 New Name: \(message.newName)")
        
        // Use the message's deviceID (which is the sender's unique ID)
        let senderUniqueID = message.deviceID
        
        print("🔍 Looking for peer with UniqueID: \(senderUniqueID)")
        print("🔍 Current peers: \(peers.map { "\($0.name) (\($0.id))" })")
        
        if let index = peers.firstIndex(where: { $0.id == senderUniqueID }) {
            peers[index].name = message.newName
            print("✅ Peer name updated in memory: \(message.newName)")
        } else {
            print("⚠️ Peer not found in memory with UniqueID: \(senderUniqueID)")
        }
        
        // Update in SwiftData as well
        if let context = modelContext {
            do {
                let descriptor = FetchDescriptor<Peer>()
                let allPeers = try context.fetch(descriptor)
                if let existingPeer = allPeers.first(where: { $0.id == senderUniqueID }) {
                    existingPeer.name = message.newName
                    print("✅ Peer name updated in SwiftData: \(message.newName)")
                } else {
                    print("⚠️ Peer not found in SwiftData with UniqueID: \(senderUniqueID)")
                }
            } catch {
                print("❌ Error updating peer name in SwiftData: \(error)")
            }
        }
    }

    func getMessages(for peer: Peer) -> [Message] {
        return messages.filter { $0.peerID == peer.id }
    }
    
    func debugPrintMessages() {
        guard let context = modelContext else { return }
        
        do {
            let descriptor = FetchDescriptor<Message>()
            let allMessages = try context.fetch(descriptor)
            
            print("📊 Total messages in SwiftData: \(allMessages.count)")
            for msg in allMessages {
                print("  - \(msg.peerName): \(msg.text) (peerID: \(msg.peerID), timestamp: \(msg.timestamp))")
            }
            
            print("📊 Peers in memory: \(peers.count)")
            for peer in peers {
                print("  - \(peer.name) (ID: \(peer.id), Connected: \(peer.isConnected))")
            }
            
            print("📊 Peer ID Mapping: \(peerIDMapping.count)")
            for (multipeerID, uniqueID) in peerIDMapping {
                print("  - \(multipeerID) -> \(uniqueID)")
            }
            
            print("📊 Available Peers from MultipeerKit: \(transceiver?.availablePeers.count ?? 0)")
            if let availablePeers = transceiver?.availablePeers {
                for peer in availablePeers {
                    print("  - \(peer.name) (ID: \(peer.id), Connected: \(peer.isConnected))")
                }
            }
        } catch {
            print("❌ Error fetching messages: \(error)")
        }
    }
}
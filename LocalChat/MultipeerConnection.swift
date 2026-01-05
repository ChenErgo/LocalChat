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
import AVFoundation

struct ChatMessage: Codable {
    let messageID: UUID
    let text: String
    let imageData: [String]?  // Base64 encoded images
    let videoData: [String]?  // Base64 encoded videos
    let timestamp: Date
}

struct ImageMessage: Codable {
    let messageID: UUID
    let imageData: [String]  // Base64 encoded images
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

struct ReadReceiptMessage: Codable {
    let messageID: UUID
    let timestamp: Date
}

struct AvatarChangeMessage: Codable {
    let deviceID: String
    let avatarData: String  // Base64 encoded image data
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

        transceiver?.receive(ReadReceiptMessage.self) { [weak self] message, sender in
            print("🔍 ReadReceiptMessage receiver called!")
            print("🔍 Message ID: \(message.messageID), Sender: \(sender.name)")
            Task { @MainActor in
                await self?.handleReadReceipt(message, from: sender)
            }
        }

        transceiver?.receive(AvatarChangeMessage.self) { [weak self] message, sender in
            print("🔍 AvatarChangeMessage receiver called!")
            Task { @MainActor in
                await self?.handleAvatarChange(message, from: sender)
            }
        }

        transceiver?.receive(ImageMessage.self) { [weak self] message, sender in
            print("🔍 ImageMessage receiver called!")
            Task { @MainActor in
                await self?.handleImageMessage(message, from: sender)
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

        // Create the message first to get its ID
        let newMessage = Message(
            text: message,
            isFromCurrentUser: true,
            peerID: peer.id,  // Use our unique ID
            peerName: peer.name,
            timestamp: Date()
        )

        modelContext?.insert(newMessage)
        messages.append(newMessage)
        print("✅ Message created with ID: \(newMessage.id)")

        // Send the message with the messageID
        let chatMessage = ChatMessage(
            messageID: newMessage.id,
            text: message,
            imageData: nil,
            videoData: nil,
            timestamp: Date()
        )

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

        print("✅ Message saved to SwiftData with uniqueID: \(peer.id)")
    }

    func sendImages(_ images: [UIImage], to peer: Peer, progressHandler: @escaping (Double) -> Void) {
        sendMedia(images: images, videos: [], to: peer, progressHandler: progressHandler)
    }

    func sendMedia(images: [UIImage], videos: [URL], to peer: Peer, progressHandler: @escaping (Double) -> Void) {
        print("📤 Sending \(images.count) images and \(videos.count) videos to: \(peer.name)")

        // Resize images to reduce size
        let resizedImages = images.map { resizeImageForSending($0) }

        // Load and compress videos
        let videoData = videos.compactMap { loadVideoData(from: $0) }
        print("📹 Loaded \(videoData.count) videos")

        // Create message
        let newMessage = Message(
            text: "",
            isFromCurrentUser: true,
            peerID: peer.id,
            peerName: peer.name,
            timestamp: Date(),
            imageData: resizedImages.compactMap { $0.jpegData(compressionQuality: 0.7) },
            videoData: videoData
        )

        print("📊 Message type: \(newMessage.messageType)")
        print("📊 Image data count: \(newMessage.imageData?.count ?? 0)")
        print("📊 Video data count: \(newMessage.videoData?.count ?? 0)")

        modelContext?.insert(newMessage)
        messages.append(newMessage)
        print("✅ Media message created with ID: \(newMessage.id)")

        // Send media
        let base64Images = resizedImages.compactMap { $0.jpegData(compressionQuality: 0.7)?.base64EncodedString() }
        let base64Videos = videoData.compactMap { $0.base64EncodedString() }

        print("📤 Base64 images count: \(base64Images.count)")
        print("📤 Base64 videos count: \(base64Videos.count)")

        let chatMessage = ChatMessage(
            messageID: newMessage.id,
            text: "",
            imageData: base64Images.isEmpty ? nil : base64Images,
            videoData: base64Videos.isEmpty ? nil : base64Videos,
            timestamp: Date()
        )

        var foundTarget = false
        for (multipeerID, uniqueID) in peerIDMapping where uniqueID == peer.id {
            if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == multipeerID }) {
                transceiver?.send(chatMessage, to: [targetPeer])
                print("✅ Media sent via transceiver")
                foundTarget = true
                progressHandler(1.0)
                break
            }
        }

        if !foundTarget {
            print("⚠️ Failed to send media - target not found")
            progressHandler(0.0)
        }
    }

    private func loadVideoData(from url: URL) -> Data? {
        do {
            let data = try Data(contentsOf: url)
            let sizeMB = Double(data.count) / 1024.0 / 1024.0
            print("📹 Original video: \(data.count) bytes (\(String(format: "%.2f", sizeMB)) MB)")

            // Compress video if it's too large (> 5MB)
            if data.count > 5 * 1024 * 1024 {
                print("📹 Video too large, attempting compression...")
                if let compressedData = compressVideo(url: url) {
                    let compressedSizeMB = Double(compressedData.count) / 1024.0 / 1024.0
                    print("📹 Compressed video: \(compressedData.count) bytes (\(String(format: "%.2f", compressedSizeMB)) MB)")
                    return compressedData
                }
            }

            return data
        } catch {
            print("❌ Failed to load video: \(error)")
            return nil
        }
    }

    private func compressVideo(url: URL) -> Data? {
        let asset = AVAsset(url: url)
        guard let exportSession = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetMediumQuality) else {
            print("❌ Failed to create export session")
            return nil
        }

        let tempDir = FileManager.default.temporaryDirectory
        let tempURL = tempDir.appendingPathComponent("compressed_\(UUID().uuidString).mp4")

        exportSession.outputURL = tempURL
        exportSession.outputFileType = .mp4
        exportSession.shouldOptimizeForNetworkUse = true

        let semaphore = DispatchSemaphore(value: 0)
        var compressedData: Data?

        exportSession.exportAsynchronously {
            defer { semaphore.signal() }

            switch exportSession.status {
            case .completed:
                if let data = try? Data(contentsOf: tempURL) {
                    compressedData = data
                    print("✅ Video compression completed")
                } else {
                    print("❌ Failed to read compressed video")
                }
            case .failed:
                print("❌ Video compression failed: \(exportSession.error?.localizedDescription ?? "Unknown error")")
            case .cancelled:
                print("❌ Video compression cancelled")
            default:
                print("❌ Video compression status: \(exportSession.status.rawValue)")
            }
        }

        semaphore.wait()

        // Clean up temp file
        try? FileManager.default.removeItem(at: tempURL)

        return compressedData
    }

    private func resizeImageForSending(_ image: UIImage) -> UIImage {
        let maxDimension: CGFloat = 1024
        let size = image.size

        if size.width <= maxDimension && size.height <= maxDimension {
            return image
        }

        let ratio = min(maxDimension / size.width, maxDimension / size.height)
        let newSize = CGSize(width: size.width * ratio, height: size.height * ratio)

        UIGraphicsBeginImageContextWithOptions(newSize, false, 1.0)
        image.draw(in: CGRect(origin: .zero, size: newSize))
        let resizedImage = UIGraphicsGetImageFromCurrentImageContext()
        UIGraphicsEndImageContext()

        return resizedImage ?? image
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

    func broadcastAvatarChange(avatarData: Data) {
        print("📢 Broadcasting avatar change")

        let base64Data = avatarData.base64EncodedString()
        let message = AvatarChangeMessage(
            deviceID: myUniqueID,
            avatarData: base64Data,
            timestamp: Date()
        )

        for peer in peers.filter({ $0.isConnected }) {
            print("📤 Sending avatar change to: \(peer.name)")

            var foundTarget = false
            for (multipeerID, uniqueID) in peerIDMapping where uniqueID == peer.id {
                if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == multipeerID }) {
                    transceiver?.send(message, to: [targetPeer])
                    print("✅ Avatar change sent to: \(peer.name)")
                    foundTarget = true
                    break
                }
            }

            if !foundTarget {
                print("⚠️ Failed to send avatar change to: \(peer.name)")
            }
        }
    }

    func sendReadReceipt(messageID: UUID, to peer: Peer) {
        print("📤 sendReadReceipt called for message: \(messageID) to peer: \(peer.name) (UniqueID: \(peer.id))")
        print("📤 Current peerIDMapping: \(peerIDMapping)")
        print("📤 Available peers: \(transceiver?.availablePeers.count ?? 0)")

        let receipt = ReadReceiptMessage(messageID: messageID, timestamp: Date())

        // Test serialization
        if let encoded = try? JSONEncoder().encode(receipt) {
            print("📤 ReadReceiptMessage encoded successfully: \(encoded.count) bytes")
        } else {
            print("❌ Failed to encode ReadReceiptMessage")
            return
        }

        // Find the MultipeerKit.Peer corresponding to our unique ID
        var foundTarget = false
        for (multipeerID, uniqueID) in peerIDMapping where uniqueID == peer.id {
            print("🔍 Found mapping: \(multipeerID) -> \(uniqueID)")
            if let targetPeer = transceiver?.availablePeers.first(where: { $0.id == multipeerID }) {
                transceiver?.send(receipt, to: [targetPeer])
                print("✅ Read receipt sent for message: \(messageID)")
                foundTarget = true
                break
            } else {
                print("⚠️ MultipeerKit peer not found in availablePeers: \(multipeerID)")
            }
        }

        if !foundTarget {
            print("⚠️ Failed to send read receipt - no target peer found")
        }
    }

    private func handleReceivedMessage(_ message: ChatMessage, from sender: MultipeerKit.Peer) async {
        print("📥 Received message from: \(sender.name) (MultipeerID: \(sender.id))")

        // Use our unique ID if available, otherwise use sender.id
        let uniqueID = peerIDMapping[sender.id] ?? sender.id

        // Decode image data
        let imageData = message.imageData?.compactMap { Data(base64Encoded: $0) }
        // Decode video data
        let videoData = message.videoData?.compactMap { Data(base64Encoded: $0) }

        print("📊 Received image data count: \(imageData?.count ?? 0)")
        print("📊 Received video data count: \(videoData?.count ?? 0)")

        let newMessage = Message(
            text: message.text,
            isFromCurrentUser: false,
            peerID: uniqueID,  // Use our unique ID
            peerName: sender.name,
            timestamp: message.timestamp,
            originalMessageID: message.messageID,  // Save the sender's message ID
            imageData: imageData,
            videoData: videoData
        )

        print("📊 Received message type: \(newMessage.messageType)")

        // Mark as unread
        newMessage.isRead = false

        modelContext?.insert(newMessage)
        messages.append(newMessage)
        print("✅ Message saved to SwiftData with uniqueID: \(uniqueID), originalMessageID: \(message.messageID)")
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

    private func handleReadReceipt(_ message: ReadReceiptMessage, from sender: MultipeerKit.Peer) async {
        print("📱 Received read receipt for message: \(message.messageID) from sender: \(sender.name) (MultipeerID: \(sender.id))")
        print("📱 Current peerIDMapping: \(peerIDMapping)")

        let senderUniqueID = peerIDMapping[sender.id] ?? sender.id
        print("📱 Sender UniqueID: \(senderUniqueID)")

        // Find and update the message
        if let context = modelContext {
            do {
                let descriptor = FetchDescriptor<Message>()
                let allMessages = try context.fetch(descriptor)
                print("📱 Total messages in database: \(allMessages.count)")

                // Find the message using the message ID (this is the ID of the message I sent)
                if let msg = allMessages.first(where: { $0.id == message.messageID && $0.isFromCurrentUser && $0.peerID == senderUniqueID }) {
                    msg.readReceipt = true
                    print("✅ Message readReceipt updated: \(message.messageID)")
                    try? context.save()
                    objectWillChange.send()
                } else {
                    print("⚠️ Message not found")
                    print("⚠️ Looking for messageID: \(message.messageID), isFromCurrentUser: true, peerID: \(senderUniqueID)")

                    // Debug: print all sent messages
                    let sentMessages = allMessages.filter { $0.isFromCurrentUser && $0.peerID == senderUniqueID }
                    print("📱 Sent messages to this peer: \(sentMessages.count)")
                    for msg in sentMessages {
                        print("  - messageID: \(msg.id), peerID: \(msg.peerID), readReceipt: \(msg.readReceipt)")
                    }
                }
            } catch {
                print("❌ Error handling read receipt: \(error)")
            }
        }
    }

    func getMessages(for peer: Peer) -> [Message] {
        return messages.filter { $0.peerID == peer.id }
    }

    private func handleAvatarChange(_ message: AvatarChangeMessage, from sender: MultipeerKit.Peer) async {
        print("📱 Received avatar change from: \(sender.name)")

        let senderUniqueID = peerIDMapping[sender.id] ?? sender.id

        // Decode avatar data
        guard let avatarData = Data(base64Encoded: message.avatarData) else {
            print("❌ Failed to decode avatar data")
            return
        }

        // Update peer's avatar in SwiftData
        if let context = modelContext {
            do {
                let descriptor = FetchDescriptor<Peer>()
                let allPeers = try context.fetch(descriptor)
                if let peer = allPeers.first(where: { $0.id == senderUniqueID }) {
                    peer.avatarData = avatarData
                    print("✅ Avatar updated for peer: \(sender.name)")
                    try? context.save()
                    objectWillChange.send()
                }
            } catch {
                print("❌ Error updating peer avatar: \(error)")
            }
        }
    }

    private func handleImageMessage(_ message: ImageMessage, from sender: MultipeerKit.Peer) async {
        print("📱 Received \(message.imageData.count) images from: \(sender.name)")

        let senderUniqueID = peerIDMapping[sender.id] ?? sender.id

        // Decode image data
        let imageData = message.imageData.compactMap { Data(base64Encoded: $0) }

        if imageData.isEmpty {
            print("❌ Failed to decode image data")
            return
        }

        // Create message with originalMessageID for read receipts
        let newMessage = Message(
            text: "",
            isFromCurrentUser: false,
            peerID: senderUniqueID,
            peerName: sender.name,
            timestamp: message.timestamp,
            originalMessageID: message.messageID,
            imageData: imageData
        )

        newMessage.isRead = false

        modelContext?.insert(newMessage)
        messages.append(newMessage)
        print("✅ Image message saved to SwiftData with uniqueID: \(senderUniqueID), originalMessageID: \(message.messageID)")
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
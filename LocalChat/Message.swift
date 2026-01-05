//
//  Message.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import Foundation
import SwiftData
import UIKit

@Model
final class Message {
    var id: UUID
    var text: String
    var isFromCurrentUser: Bool
    var timestamp: Date
    var peerID: String
    var peerName: String
    var isRead: Bool
    var readReceipt: Bool
    var originalMessageID: UUID?
    var imageData: [Data]?  // Store multiple images
    var videoData: [Data]?  // Store multiple videos
    var messageType: MessageType  // Text, Image, or Mixed

    enum MessageType: String, Codable {
        case text
        case image
        case video
        case mixed
    }

    init(text: String, isFromCurrentUser: Bool, peerID: String, peerName: String, timestamp: Date = Date(), originalMessageID: UUID? = nil, imageData: [Data]? = nil, videoData: [Data]? = nil) {
        self.id = UUID()
        self.text = text
        self.isFromCurrentUser = isFromCurrentUser
        self.timestamp = timestamp
        self.peerID = peerID
        self.peerName = peerName
        self.isRead = isFromCurrentUser
        self.readReceipt = false
        self.originalMessageID = originalMessageID
        self.imageData = imageData
        self.videoData = videoData
        
        // Determine message type
        if let imageData = imageData, !imageData.isEmpty, let videoData = videoData, !videoData.isEmpty {
            self.messageType = .mixed
        } else if let videoData = videoData, !videoData.isEmpty {
            self.messageType = .video
        } else if let imageData = imageData, !imageData.isEmpty {
            self.messageType = .image
        } else {
            self.messageType = .text
        }
    }

    var images: [UIImage]? {
        guard let imageData = imageData else { return nil }
        return imageData.compactMap { UIImage(data: $0) }
    }
}
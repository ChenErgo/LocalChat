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
    var messageType: MessageType  // Text or Image

    enum MessageType: String, Codable {
        case text
        case image
    }

    init(text: String, isFromCurrentUser: Bool, peerID: String, peerName: String, timestamp: Date = Date(), originalMessageID: UUID? = nil, imageData: [Data]? = nil) {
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
        self.messageType = imageData != nil ? .image : .text
    }

    var images: [UIImage]? {
        guard let imageData = imageData else { return nil }
        return imageData.compactMap { UIImage(data: $0) }
    }
}
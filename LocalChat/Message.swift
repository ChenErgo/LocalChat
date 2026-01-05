//
//  Message.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import Foundation
import SwiftData

@Model
final class Message {
    var id: UUID
    var text: String
    var isFromCurrentUser: Bool
    var timestamp: Date
    var peerID: String
    var peerName: String
    var isRead: Bool
    var readReceipt: Bool  // Track if the recipient has read this message
    var originalMessageID: UUID?  // Store the sender's message ID for read receipts

    init(text: String, isFromCurrentUser: Bool, peerID: String, peerName: String, timestamp: Date = Date(), originalMessageID: UUID? = nil) {
        self.id = UUID()
        self.text = text
        self.isFromCurrentUser = isFromCurrentUser
        self.timestamp = timestamp
        self.peerID = peerID
        self.peerName = peerName
        self.isRead = isFromCurrentUser // For received messages
        self.readReceipt = false  // Sent messages start as unread
        self.originalMessageID = originalMessageID
    }
}
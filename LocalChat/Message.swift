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

    init(text: String, isFromCurrentUser: Bool, peerID: String, peerName: String, timestamp: Date = Date()) {
        self.id = UUID()
        self.text = text
        self.isFromCurrentUser = isFromCurrentUser
        self.timestamp = timestamp
        self.peerID = peerID
        self.peerName = peerName
    }
}
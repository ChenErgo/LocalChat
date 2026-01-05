//
//  Peer.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import Foundation
import SwiftData
import UIKit

@Model
final class Peer {
    var id: String
    var name: String
    var lastSeen: Date
    var isConnected: Bool
    var avatarData: Data?

    init(id: String, name: String, isConnected: Bool = true) {
        self.id = id
        self.name = name
        self.lastSeen = Date()
        self.isConnected = isConnected
    }

    var avatarImage: UIImage? {
        guard let data = avatarData else { return nil }
        return UIImage(data: data)
    }
}
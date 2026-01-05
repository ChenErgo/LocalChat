//
//  UserProfile.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import Foundation
import SwiftData
import UIKit

@Model
final class UserProfile {
    var customName: String?
    var deviceName: String
    var deviceID: String
    var createdAt: Date
    var avatarData: Data?

    init(deviceName: String = UIDevice.current.name,
         deviceID: String = UIDevice.current.identifierForVendor?.uuidString ?? UUID().uuidString) {
        self.deviceName = deviceName
        self.deviceID = deviceID
        self.createdAt = Date()
    }

    var displayName: String {
        return customName ?? deviceName
    }

    var avatarImage: UIImage? {
        guard let data = avatarData else { return nil }
        return UIImage(data: data)
    }
}
//
//  Item.swift
//  LocalChat
//
//  Created by 陈二狗 on 2026/1/5.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}

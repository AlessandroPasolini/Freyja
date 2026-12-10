//
//  Item.swift
//  Freyja
//
//  Created by Alessandro Pasolini on 09/12/26.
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

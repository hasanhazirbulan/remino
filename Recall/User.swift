//
//  User.swift
//  Recall
//
//  Created by Hasan Hazırbulan on 7.07.2024.
//

import Foundation
import SwiftUI

struct User : Identifiable {
    var id = UUID()
    var yetki : String
    var names : [String]
    
}

let group1 = User(yetki: "Admin", names: ["Atıl", "Osman", "Atlas"])
let group2 = User(yetki: "Normal User", names: ["Ahmet", "Ayşe", "Mehmet"])
let group3 = User(yetki: "Test User", names: ["Ali", "Mustafa", "Efekan"])

let userList = [group1, group2, group3]

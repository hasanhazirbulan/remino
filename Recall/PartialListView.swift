//
//  PartialListView.swift
//  Recall
//
//  Created by Hasan Hazırbulan on 7.07.2024.
//

import SwiftUI

struct PartialListView: View {
    var body: some View {
        List {
            ForEach(userList) { group in
                Section(header: Text(group.yetki)) {
                    ForEach(group.names, id: \.self) {
                        name in Text(name)
                    }
                }
                
            }
        }
        
    }
}

#Preview {
    PartialListView()
}

//
//  ListView.swift
//  Recall
//
//  Created by Hasan Hazırbulan on 7.07.2024.
//

import SwiftUI

struct ListView: View {
    
    let myList = ["Atıl", "Hasan", "Zeynep", "Mehmet",  "Atlas"]
    
    var body: some View {
      /*  List {
            ForEach(myList, id: \.self) { person in
                Text(person)
            }
        } */
        List(myList, id:  \.self) { person in
            Text(person)
        }
    }
}

#Preview {
    ListView()
}

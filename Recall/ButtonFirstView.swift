//
//  ButtonFirstView.swift
//  Recall
//
//  Created by Hasan Hazırbulan on 4.07.2024.
//

import SwiftUI

struct ButtonFirstView: View {
    var body: some View {
        NavigationView {
            
            VStack {
                
                PrivateImageView(image: Image("mimyon"))
                
                Button(action: {
                    print("clicked")
                }, label: {
                    Text("My Button")
                } )
                NavigationLink(
                    destination: ButtonSecondView(), label: { Text("Goes to Second View")
                    })
            }.navigationTitle(Text("First View"))
        }
    }
}
#Preview {
    ButtonFirstView()
}

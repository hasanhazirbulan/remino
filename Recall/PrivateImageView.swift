//
//  PrivateImageView.swift
//  Recall
//
//  Created by Hasan Hazırbulan on 4.07.2024.
//

import SwiftUI

struct PrivateImageView: View {
    
    var image : Image
    
    
    var body: some View {
        
        image
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: UIScreen.main.bounds.width*0.95, height:UIScreen.main.bounds.height*0.3, alignment: .center)
            .clipShape(Circle())
            .overlay(Circle().stroke(Color.green, lineWidth: 9))
            .shadow(radius: 10)
            .padding()
        
    }
}

#Preview {
    PrivateImageView(image: Image("mimyon"))
}

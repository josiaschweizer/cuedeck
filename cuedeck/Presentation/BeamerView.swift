//
//  BeamerView.swift
//  cuedeck
//
//  Inhalt des Beamer-Fensters: schwarz, Folie 16:9 eingepasst, Überblendung zwischen Folien.
//

import SwiftUI

struct BeamerView: View {
    let controller: PresentationController

    var body: some View {
        ZStack {
            Color.black
            SlideStage(images: controller.images, index: controller.index,
                       blocks: controller.current?.blocks ?? [],
                       fade: Double(controller.fadeMs) / 1000,
                       prefetch: controller.prefetchIndices)
            Color.black
                .opacity(controller.blackout ? 1 : 0)
                .animation(.easeInOut(duration: Double(controller.fadeMs) / 1000), value: controller.blackout)
        }
        .ignoresSafeArea()
    }
}

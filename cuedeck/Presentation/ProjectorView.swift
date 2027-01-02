import SwiftUI

/// Content of the projector window: black, slide fitted to 16:9, transitions between slides.
struct ProjectorView: View {
    let controller: PresentationController

    var body: some View {
        ZStack {
            Color.black
            SceneStage(
                images: controller.images, scene: controller.scene, change: controller.change,
                prefetch: controller.prefetchIndices)
            Color.black
                .opacity(controller.blackout ? 1 : 0)
                .animation(.easeInOut(duration: Double(controller.fadeMs) / 1000), value: controller.blackout)
        }
        .environment(\.blockContext, controller.blockContext)
        .ignoresSafeArea()
    }
}

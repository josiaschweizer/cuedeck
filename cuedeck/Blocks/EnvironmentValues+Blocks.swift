import SwiftUI

extension EnvironmentValues {
    @Entry var blockContext = BlockContext()
    /// Stage width divided by 1920, so pixel values from the presentation scale with the stage.
    @Entry var slideScale: CGFloat = 1
}

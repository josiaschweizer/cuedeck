import SwiftUI

extension EnvironmentValues {
    @Entry var blockContext = BlockContext()
    /// Stage width divided by 1920, so pixel values from project.json scale with the stage.
    @Entry var slideScale: CGFloat = 1
}

import AVFoundation
import QuartzCore
import SwiftUI

enum SourceState: String {
    case disconnected = "nicht verbunden"
    case connecting = "verbindet …"
    case connected = "verbunden"
}

/// A picture source for the prototype lab (USB iPhone, AirPlay window). Screen blocks use `LiveFeed` instead.
protocol VideoSource: AnyObject {
    var displayName: String { get }
    var state: SourceState { get }
    /// Layer with the live picture, embedded by `LayerView`.
    var layer: CALayer { get }
    func start() async
    func stop()
    func setFill(_ fill: Bool)
}

/// Hosts an external CALayer (e.g. `AVCaptureVideoPreviewLayer`) in SwiftUI.
struct LayerView: NSViewRepresentable {
    let layer: CALayer
    var cornerRadius: CGFloat = 0

    func makeNSView(context: Context) -> LayerHostingView {
        let view = LayerHostingView()
        view.hosted = layer
        return view
    }

    func updateNSView(_ view: LayerHostingView, context: Context) {
        view.hosted = layer
        view.layer?.cornerRadius = cornerRadius
    }
}

final class LayerHostingView: NSView {
    var hosted: CALayer? {
        didSet {
            guard oldValue !== hosted else { return }
            oldValue?.removeFromSuperlayer()
            if let hosted { layer?.addSublayer(hosted) }
            needsLayout = true
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.black.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hosted?.frame = bounds
        CATransaction.commit()
    }
}

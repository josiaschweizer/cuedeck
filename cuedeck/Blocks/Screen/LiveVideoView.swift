import AVFoundation
import SwiftUI

/// One display of a source slot. Each display has its own layer because a CALayer can only have one
/// superlayer, while the same source shows on the projector and in the presenter view at once.
struct LiveVideoView: NSViewRepresentable {
    let fanout: FrameFanout
    var fill = true
    var cornerRadius: CGFloat = 0
    var background = NSColor.black

    func makeNSView(context: Context) -> LiveVideoHost {
        LiveVideoHost()
    }

    func updateNSView(_ view: LiveVideoHost, context: Context) {
        view.attach(to: fanout)
        view.displayLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        view.layer?.cornerRadius = cornerRadius
        view.layer?.backgroundColor = background.cgColor
        view.displayLayer.backgroundColor = background.cgColor
    }

    static func dismantleNSView(_ view: LiveVideoHost, coordinator: ()) {
        view.detach()
    }
}

final class LiveVideoHost: NSView {
    let displayLayer = AVSampleBufferDisplayLayer()
    private var fanout: FrameFanout?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.masksToBounds = true
        layer?.backgroundColor = NSColor.black.cgColor
        displayLayer.backgroundColor = NSColor.black.cgColor
        layer?.addSublayer(displayLayer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        displayLayer.frame = bounds
        CATransaction.commit()
    }

    func attach(to newFanout: FrameFanout) {
        guard newFanout !== fanout else { return }
        detach()
        fanout = newFanout
        newFanout.add(displayLayer.sampleBufferRenderer)
    }

    func detach() {
        fanout?.remove(displayLayer.sampleBufferRenderer)
        fanout = nil
    }
}

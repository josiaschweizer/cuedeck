//
//  VideoSource.swift
//  cuedeck
//
//  Jede Bildquelle (USB-iPhone, AirPlay-Fenster, später Netzwerk-Stream) erfüllt dieses Protokoll.
//

import AVFoundation
import QuartzCore
import SwiftUI

enum SourceState: String {
    case disconnected = "nicht verbunden"
    case connecting = "verbindet …"
    case connected = "verbunden"
}

protocol VideoSource: AnyObject {
    var displayName: String { get }
    var state: SourceState { get }
    /// Layer mit dem Live-Bild, wird von LayerView in einen Baustein eingesetzt.
    var layer: CALayer { get }
    func start() async
    func stop()
    func setFill(_ fill: Bool)
}

/// Zeigt einen fremden CALayer (z. B. AVCaptureVideoPreviewLayer) in SwiftUI an.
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

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hosted?.frame = bounds
        CATransaction.commit()
    }
}

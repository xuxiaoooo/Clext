import AppKit

/// Resolve colors when drawing so an open popover follows live appearance changes.
final class PanelBackground: NSView {
    enum Style { case surface, automatic(Bool), primary }
    var style: Style { didSet { needsDisplay = true } }

    init(frame: NSRect, style: Style) {
        self.style = style
        super.init(frame: frame)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let fill: NSColor
        let border: NSColor
        let radius: CGFloat
        switch style {
        case .surface:
            let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            fill = dark ? NSColor(white: 0.13, alpha: 0.92) : NSColor(white: 1, alpha: 0.8)
            border = NSColor.labelColor.withAlphaComponent(0.12)
            radius = 15
        case .automatic(let enabled):
            let tint: NSColor = enabled ? .controlAccentColor : .labelColor
            fill = tint.withAlphaComponent(enabled ? 0.12 : 0.075)
            border = tint.withAlphaComponent(enabled ? 0.21 : 0.1)
            radius = bounds.height / 2
        case .primary:
            // A light base preserves contrast when the system desaturates inactive glass.
            let alpha: CGFloat = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : 0.86
            fill = NSColor(srgbRed: 0.82, green: 0.92, blue: 1, alpha: alpha)
            border = NSColor.white.withAlphaComponent(0.38)
            radius = bounds.height / 2
        }
        let path = NSBezierPath(roundedRect: bounds.insetBy(dx: 0.5, dy: 0.5), xRadius: radius, yRadius: radius)
        fill.setFill()
        path.fill()
        border.setStroke()
        path.stroke()
    }
}

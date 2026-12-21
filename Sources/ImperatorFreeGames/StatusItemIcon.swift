import AppKit

/// The app's glyph, used by the menu bar item and by the panel header.
///
/// The frame every Imperator menu bar app shares, drawn with Imperator
/// WidgetClock's formula (16 x 12 pt at (1, 3) on an 18 pt canvas, 1.125 pt
/// stroke, 1.7 pt outer radius), with a game controller's marks inside: a plus
/// and two dots. The plus is as thick as a dot is wide, so the three read as one
/// set. Brandbook 8.1: 18 x 18 pt, template, `.squareLength` item.
///
/// Nonisolated: AppKit may run the drawing handler on any thread it draws on.
///
/// Drawn rather than an SF Symbol: this is the app's own mark, in the menu bar and the
/// panel header, and it has to read as this app at a glance (brandbook 8.1). The nearest
/// symbol, `gamecontroller`, would make it look like RetroPong or any game (D-88, Goran 2026-12-21).
nonisolated enum StatusItemIcon {
    /// The frame's outer edge, WidgetClock's formula snapped to whole points.
    static func frameRect(size: CGFloat) -> NSRect {
        NSRect(x: ((size - size * (16 / 18)) / 2).rounded(),
               y: ((size - size * (12 / 18)) / 2).rounded(),
               width: (size * (16 / 18)).rounded(),
               height: (size * (12 / 18)).rounded())
    }

    /// The frame's stroke: 1.125 pt at 18 pt, as WidgetClock draws it.
    static func borderWidth(size: CGFloat) -> CGFloat { size * (1.125 / 18) }

    static func make(size: CGFloat = 18) -> NSImage {
        let scale = size / 18
        let ink = frameRect(size: size)
        let line = borderWidth(size: size)
        // A stroked path is drawn on its centreline, so the radius asked for is
        // half a stroke smaller than the outer one.
        let radius = size * (1.7 / 18) - line / 2

        // One thickness for the plus arms and the dots' diameter.
        let thickness = 1.5 * scale
        let arm = 5 * scale
        // The marks as one group, centred inside the frame: the plus, a gap, the
        // lower dot, and the higher dot a step up and to the right, as on a
        // controller's face buttons.
        let gap = 2.5 * scale
        let step = 2.25 * scale
        let rise = 2.5 * scale
        let groupWidth = arm + gap + thickness + step
        let left = ink.midX - groupWidth / 2
        let midY = ink.midY

        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            NSColor.black.setStroke()
            let outline = NSBezierPath(roundedRect: ink.insetBy(dx: line / 2, dy: line / 2),
                                       xRadius: radius, yRadius: radius)
            outline.lineWidth = line
            outline.lineJoinStyle = .round
            outline.stroke()

            NSColor.black.setFill()
            let centre = NSPoint(x: left + arm / 2, y: midY)
            for rect in [
                NSRect(x: centre.x - arm / 2, y: centre.y - thickness / 2, width: arm, height: thickness),
                NSRect(x: centre.x - thickness / 2, y: centre.y - arm / 2, width: thickness, height: arm),
            ] {
                NSBezierPath(roundedRect: rect, xRadius: thickness / 2, yRadius: thickness / 2).fill()
            }
            let lower = NSPoint(x: left + arm + gap + thickness / 2, y: midY - rise / 2)
            for dot in [lower, NSPoint(x: lower.x + step, y: lower.y + rise)] {
                NSBezierPath(ovalIn: NSRect(x: dot.x - thickness / 2, y: dot.y - thickness / 2,
                                            width: thickness, height: thickness)).fill()
            }
            return true
        }
        image.isTemplate = true
        return image
    }
}

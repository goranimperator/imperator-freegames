import AppKit
import SwiftUI

/// The larger copy of a row's picture, shown while the pointer is on the
/// thumbnail. It is imperator-deals' "zoom on hover": it sits 16pt to the right
/// of the thumbnail and is centred on its height. It differs from deals in its
/// width, which runs to the right end of the lines between the rows instead of
/// the 460 the feeds ship, because the list is not wider than that.
///
/// A window of its own rather than a view in the panel, because it is taller
/// than the thumbnail and the list would clip it. It stays inside the screen's
/// visible area (so below the menu bar), ignores the pointer, fades in over
/// 200ms and goes away when the pointer leaves, when the list scrolls and when
/// the panel closes. The caller passes a URL that has already been through
/// `PictureURL`, so only the two image hosts the README names are ever shown.
@MainActor
final class ZoomPreview {
    static let shared = ZoomPreview()

    /// The feeds ship banners at 460 x 215, and the row's thumbnail is the same
    /// 2.14:1 (FreebieRow.pictureWidth), so the height follows from the width.
    private static let aspect: CGFloat = 215.0 / 460.0
    private static let gap: CGFloat = 16
    private static let edge: CGFloat = 8

    private var window: NSPanel?
    private var scrollMonitor: Any?

    /// `rightEdge` is where the lines between the rows end, in screen points.
    func show(url: URL, over thumbnail: NSRect, rightEdge: CGFloat, on screen: NSScreen?) {
        guard let visible = (screen ?? NSScreen.main)?.visibleFrame else { return }
        let x = thumbnail.maxX + Self.gap
        let width = rightEdge - x
        guard width > 0 else { return }
        let size = NSSize(width: width, height: (width * Self.aspect).rounded())

        let centred = thumbnail.midY - size.height / 2
        let y = max(visible.minY + Self.edge, min(centred, visible.maxY - size.height - Self.edge))

        let panel = window ?? makeWindow()
        window = panel
        panel.contentView = NSHostingView(rootView: ZoomImage(url: url, size: size))
        panel.setFrame(NSRect(origin: NSPoint(x: x, y: y), size: size), display: false)
        panel.alphaValue = 0
        panel.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.2
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 1
        }

        // The copy would no longer sit over its row once the list moves.
        if scrollMonitor == nil {
            scrollMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
                Task { @MainActor in self?.hide() }
                return event
            }
        }
    }

    func hide() {
        window?.orderOut(nil)
        if let monitor = scrollMonitor {
            NSEvent.removeMonitor(monitor)
            scrollMonitor = nil
        }
    }

    private func makeWindow() -> NSPanel {
        let panel = NSPanel(contentRect: .zero,
                            styleMask: [.borderless, .nonactivatingPanel],
                            backing: .buffered, defer: true)
        // One level above MenuBarPanel's .popUpMenu, so it is drawn over it.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        return panel
    }
}

private struct ZoomImage: View {
    let url: URL
    let size: NSSize

    var body: some View {
        AsyncImage(url: url) { phase in
            if let loaded = phase.image {
                loaded
                    .resizable()
                    .aspectRatio(contentMode: .fill)
            } else {
                AppColors.zoomBackdrop
            }
        }
        .frame(width: size.width, height: size.height)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(AppColors.zoomBorder))
    }
}

/// Reports the pointer entering and leaving the view it sits behind. It never
/// takes a click, so the row's own tap still works.
struct ZoomHover: NSViewRepresentable {
    let url: URL?

    func makeNSView(context: Context) -> TrackerView { TrackerView() }

    func updateNSView(_ view: TrackerView, context: Context) { view.url = url }

    final class TrackerView: NSView {
        var url: URL?

        override func hitTest(_ point: NSPoint) -> NSView? { nil }

        override func updateTrackingAreas() {
            super.updateTrackingAreas()
            trackingAreas.forEach(removeTrackingArea)
            addTrackingArea(NSTrackingArea(
                rect: .zero,
                options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect],
                owner: self
            ))
        }

        override func mouseEntered(with event: NSEvent) {
            guard let url, let window else { return }
            let rect = window.convertToScreen(convert(bounds, to: nil))
            // The thumbnail sits at the row's left edge, so the lines between
            // the rows end the same margin short of the panel's right edge.
            let rightEdge = window.frame.maxX - (rect.minX - window.frame.minX)
            MainActor.assumeIsolated {
                ZoomPreview.shared.show(url: url, over: rect, rightEdge: rightEdge, on: window.screen)
            }
        }

        override func mouseExited(with event: NSEvent) {
            MainActor.assumeIsolated { ZoomPreview.shared.hide() }
        }
    }
}

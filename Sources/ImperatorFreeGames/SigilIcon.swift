import AppKit
import SwiftUI

enum SigilIcon {
    private static let svgString = """
    <svg xmlns="http://www.w3.org/2000/svg" viewBox="-80 -80 160 160">
      <defs>
        <g id="unit">
          <path d="
            M 4.5 22.8
            L 4.5 64
            C 4.5 70, 10 69.41, 12 69.41
            A 118.58 118.58 0 0 0 58.51 54.56
            A 80 80 0 0 1 -58.51 54.56
            A 118.58 118.58 0 0 0 -12 69.41
            C -10 69.41, -4.5 70, -4.5 64
            L -4.5 22.8
            A 8 8 0 0 0 -8.65 15.79
            L 8.65 15.79
            A 8 8 0 0 0 4.5 22.8
            Z
          " />
        </g>
      </defs>
      <g fill="#000" stroke="#000" stroke-width="4.5" stroke-linejoin="round" stroke-linecap="round">
        <use href="#unit" />
        <use href="#unit" transform="rotate(120)" />
        <use href="#unit" transform="rotate(240)" />
      </g>
      <path fill="#000" fill-rule="evenodd" d="
        M 22.5 0 A 22.5 22.5 0 1 0 -22.5 0 A 22.5 22.5 0 1 0 22.5 0 Z
        M 9 0 A 9 9 0 1 0 -9 0 A 9 9 0 1 0 9 0 Z
      " />
    </svg>
    """

    static func headerImage(size: CGFloat = 16) -> NSImage? {
        guard let data = svgString.data(using: .utf8),
              let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: size, height: size)
        return image
    }

    private static let gamepadSvg = """
    <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><line x1="6" x2="10" y1="12" y2="12"/><line x1="8" x2="8" y1="10" y2="14"/><line x1="15" x2="15.01" y1="13" y2="13"/><line x1="18" x2="18.01" y1="11" y2="11"/><rect width="20" height="12" x="2" y="6" rx="2"/></svg>
    """

    static func gamepadImage(size: CGFloat = 16) -> NSImage? {
        guard let data = gamepadSvg.data(using: .utf8),
              let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: size, height: size)
        return image
    }

    private static let refreshSvg = """
    <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M3 12a9 9 0 0 1 9-9 9.75 9.75 0 0 1 6.74 2.74L21 8"/><path d="M21 3v5h-5"/><path d="M21 12a9 9 0 0 1-9 9 9.75 9.75 0 0 1-6.74-2.74L3 16"/><path d="M8 16H3v5"/></svg>
    """

    static func refreshImage(size: CGFloat = 12) -> NSImage? {
        guard let data = refreshSvg.data(using: .utf8),
              let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: size, height: size)
        return image
    }

    /// Lucide's external-link: a square with an arrow leaving its corner. The
    /// stroke is #000 rather than currentColor, which an NSImage does not resolve;
    /// template mode then takes the colour from the SwiftUI context.
    private static let externalLinkSvg = """
    <svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M15 3h6v6"/><path d="M10 14 21 3"/><path d="M18 13v6a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2V8a2 2 0 0 1 2-2h6"/></svg>
    """

    static func externalLinkImage(size: CGFloat = 12) -> NSImage? {
        guard let data = externalLinkSvg.data(using: .utf8),
              let image = NSImage(data: data) else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: size, height: size)
        return image
    }
}

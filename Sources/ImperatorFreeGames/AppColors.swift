import SwiftUI

enum AppColors {
    static let brand = Color(red: 0xa0/255.0, green: 0x18/255.0, blue: 0x18/255.0)
    static let badgeRed = Color(red: 0xD9/255.0, green: 0x33/255.0, blue: 0x33/255.0)

    /// Text and icons on `brand` and `badgeRed`: the NEW pill and the row button.
    static let onBrand = Color.white

    /// The block that holds a picture's slot while it loads, or when a row has none.
    static let picturePlaceholder = Color.white.opacity(0.06)

    /// Behind the zoomed picture while it loads, and its hairline border:
    /// imperator-deals' #0a0a0a and rgba(207,200,189,0.1).
    static let zoomBackdrop = Color(red: 10/255.0, green: 10/255.0, blue: 10/255.0)
    static let zoomBorder = Color(red: 207/255.0, green: 200/255.0, blue: 189/255.0).opacity(0.1)

    static let badgeRedNS = NSColor(red: 0xD9/255.0, green: 0x33/255.0, blue: 0x33/255.0, alpha: 1.0)
}

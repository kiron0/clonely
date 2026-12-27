import AppKit
import SwiftUI

enum StatusItemGlyph {
    static func image() -> NSImage {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(tiles)
            context.setFillColor(.black)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "Clonely"
        return image
    }

    private static var tiles: CGPath {
        let front = tile(CGRect(x: 5.5, y: 1, width: 11.5, height: 11.5))
        let back = tile(CGRect(x: 1, y: 6.5, width: 10.5, height: 10.5))
        let outline = front.copy(strokingWithWidth: 2.6, lineCap: .round, lineJoin: .round, miterLimit: 10)
        let dot = CGPath(ellipseIn: CGRect(x: 11, y: 3, width: 4, height: 4), transform: nil)
        return back.subtracting(front.union(outline)).union(front.subtracting(dot))
    }

    private static func tile(_ frame: CGRect) -> CGPath {
        RoundedRectangle(cornerRadius: frame.width * 0.255, style: .continuous).path(in: frame).cgPath
    }
}

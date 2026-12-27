import CoreGraphics

public enum MenuPlacement {
    case below(CGRect)
    case at(CGPoint)
    case beside(CGRect)

    private static let gap: CGFloat = 6
    private static let submenuGap: CGFloat = 2

    public func frame(for size: CGSize, on screen: CGRect) -> CGRect {
        var origin: CGPoint
        switch self {
        case .below(let button):
            origin = CGPoint(x: button.maxX - size.width, y: button.minY - Self.gap - size.height)
            if origin.y < screen.minY { origin.y = button.maxY + Self.gap }
        case .at(let pointer):
            origin = CGPoint(x: pointer.x, y: pointer.y - size.height)
            if origin.x + size.width > screen.maxX { origin.x = pointer.x - size.width }
            if origin.y < screen.minY { origin.y = pointer.y }
        case .beside(let row):
            origin = CGPoint(x: row.maxX + Self.submenuGap, y: row.maxY + Self.gap - size.height)
            if origin.x + size.width > screen.maxX { origin.x = row.minX - Self.submenuGap - size.width }
        }
        origin.x = max(screen.minX, min(origin.x, screen.maxX - size.width))
        origin.y = max(screen.minY, min(origin.y, screen.maxY - size.height))
        return CGRect(origin: origin, size: size)
    }
}

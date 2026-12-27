import CoreGraphics

/// Fills the area when every face stays in view. Otherwise the photo shows whole, centered.
struct PhotoPlacement: Equatable {
    let frame: CGRect

    init(photo: CGSize, area: CGSize, faces: FaceBox) {
        let fill = max(area.width / photo.width, area.height / photo.height)
        let filled = CGSize(width: photo.width * fill, height: photo.height * fill)
        if let x = Self.offset(filled.width, area.width, faces.x0, faces.x1),
           let y = Self.offset(filled.height, area.height, faces.y0, faces.y1, middle: faces.middleY.map { CGFloat($0) }) {
            frame = CGRect(origin: CGPoint(x: -x, y: -y), size: filled)
            return
        }
        let fit = min(area.width / photo.width, area.height / photo.height)
        let whole = CGSize(width: photo.width * fit, height: photo.height * fit)
        frame = CGRect(origin: CGPoint(x: (area.width - whole.width) / 2, y: (area.height - whole.height) / 2), size: whole)
    }

    /// How far to slide the photo along one axis, or nil when a face would be cut.
    private static func offset(_ size: CGFloat, _ area: CGFloat, _ start: CGFloat, _ end: CGFloat, middle: CGFloat? = nil) -> CGFloat? {
        let least = max(0, end * size - area)
        let most = min(size - area, start * size)
        guard least <= most + 0.5 else { return nil }
        let centered = (middle ?? (start + end) / 2) * size - area / 2
        return min(max(centered, least), max(least, most))
    }
}

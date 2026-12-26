import CoreGraphics

/// Fills the area when every face stays in view and clear of the words. Otherwise the photo shows whole.
struct PhotoPlacement: Equatable {
    enum Words { case bottom, top, belowPhoto }

    let frame: CGRect
    let words: Words

    init(photo: CGSize, area: CGSize, faces: FaceBox, strip: CGFloat) {
        let scale = max(area.width / photo.width, area.height / photo.height)
        let size = CGSize(width: photo.width * scale, height: photo.height * scale)
        if let x = Self.offset(size.width, area.width, faces.x0, faces.x1) {
            for words in [Words.bottom, .top] {
                if let y = Self.offset(size.height, area.height, faces.y0, faces.y1, middle: faces.middleY.map { CGFloat($0) },
                                       before: words == .top ? strip : 0, after: words == .bottom ? strip : 0) {
                    self.init(frame: CGRect(origin: CGPoint(x: -x, y: -y), size: size), words: words)
                    return
                }
            }
        }

        let whole = min(area.width / photo.width, area.height / photo.height)
        let fullHeight = area.height - photo.height * whole < 0.5
        if fullHeight, strip == 0 || faces.y1 * area.height <= area.height - strip {
            self.init(photo: photo, area: area, scale: whole, words: .bottom)
        } else if fullHeight, faces.y0 * area.height >= strip {
            self.init(photo: photo, area: area, scale: whole, words: .top)
        } else {
            let scale = min(area.width / photo.width, (area.height - strip) / photo.height)
            self.init(photo: photo, area: area, scale: scale, words: strip == 0 ? .bottom : .belowPhoto)
        }
    }

    private init(frame: CGRect, words: Words) {
        self.frame = frame
        self.words = words
    }

    private init(photo: CGSize, area: CGSize, scale: CGFloat, words: Words) {
        let size = CGSize(width: photo.width * scale, height: photo.height * scale)
        let y = words == .belowPhoto ? 0 : (area.height - size.height) / 2
        self.init(frame: CGRect(origin: CGPoint(x: (area.width - size.width) / 2, y: y), size: size), words: words)
    }

    /// How far to slide the photo along one axis, or nil when a face would be cut or covered.
    private static func offset(_ size: CGFloat, _ area: CGFloat, _ start: CGFloat, _ end: CGFloat,
                               middle: CGFloat? = nil, before: CGFloat = 0, after: CGFloat = 0) -> CGFloat? {
        let least = max(0, end * size - (area - after))
        let most = min(size - area, start * size - before)
        guard least <= most + 0.5 else { return nil }
        let centered = (middle ?? (start + end) / 2) * size - (area - after + before) / 2
        return min(max(centered, least), max(least, most))
    }
}

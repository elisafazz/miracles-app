import SwiftUI
import UIKit
import WidgetKit

struct PhotoWidgetView: View {
    let entry: PhotoEntry

    var body: some View {
        GeometryReader { geo in
            let boopHeight = (geo.size.height * 218 / 567).rounded()
            VStack(spacing: 0) {
                area(CGSize(width: geo.size.width, height: geo.size.height - boopHeight))
                BoopTiles(status: entry.boop).frame(height: boopHeight)
            }
        }
    }

    @ViewBuilder private func area(_ size: CGSize) -> some View {
        switch entry.content {
        case .photo(let image, let faces, let date):
            PhotoArea(image: image, faces: faces ?? .everything, date: date, size: size)
        case .message(let text):
            Text(text)
                .font(.system(size: 22, weight: .semibold, design: .serif))
                .foregroundStyle(Color.miraclesText)
                .multilineTextAlignment(.center)
                .padding(24)
                .frame(width: size.width, height: size.height)
        }
    }
}

private struct PhotoArea: View {
    private static let wordsHeight: CGFloat = 42
    // A plain gradient turns solid white on a tinted Home Screen; a full-color image does not.
    private static let shade = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 128)).image { context in
        let colors = [UIColor.black.withAlphaComponent(0).cgColor, UIColor.black.withAlphaComponent(0.73).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) else { return }
        context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 128), options: [])
    }

    let image: UIImage
    let faces: FaceBox
    let date: String?
    let size: CGSize

    var body: some View {
        let place = PhotoPlacement(photo: image.size, area: size, faces: faces, strip: date == nil ? 0 : Self.wordsHeight)
        ZStack(alignment: .topLeading) {
            Image(uiImage: image)
                .resizable()
                .widgetAccentedRenderingMode(.fullColor)
                .frame(width: place.frame.width, height: place.frame.height)
                .offset(x: place.frame.minX, y: place.frame.minY)
            if let date { words(date, place) }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .clipped()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.map { "Photo, \($0)" } ?? "Photo")
    }

    private func words(_ date: String, _ place: PhotoPlacement) -> some View {
        let onPhoto = place.words != .belowPhoto
        let top = place.words == .top
        let left = onPhoto ? max(0, place.frame.minX) : 0
        return Text(date)
            .font(.system(size: 19, weight: .semibold, design: .serif))
            .foregroundStyle(onPhoto ? .white : Color.miraclesText)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 18)
            .padding(.top, top ? 10 : 40)
            .padding(.bottom, top ? 34 : onPhoto ? 12 : 8)
            .frame(width: onPhoto ? min(size.width, place.frame.width) : size.width, alignment: .leading)
            .background {
                if onPhoto {
                    Image(uiImage: Self.shade)
                        .resizable()
                        .widgetAccentedRenderingMode(.fullColor)
                        .scaleEffect(y: top ? -1 : 1)
                }
            }
            .frame(width: size.width - left, height: size.height, alignment: top ? .topLeading : .bottomLeading)
            .offset(x: left)
    }
}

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
        case .photo(let image, let faces):
            PhotoArea(image: image, faces: faces ?? .everything, size: size)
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
    let image: UIImage
    let faces: FaceBox
    let size: CGSize

    var body: some View {
        let place = PhotoPlacement(photo: image.size, area: size, faces: faces)
        Image(uiImage: image)
            .resizable()
            .widgetAccentedRenderingMode(.fullColor)
            .frame(width: place.frame.width, height: place.frame.height)
            .offset(x: place.frame.minX, y: place.frame.minY)
            .frame(width: size.width, height: size.height, alignment: .topLeading)
            .clipped()
            .accessibilityLabel("Photo")
    }
}

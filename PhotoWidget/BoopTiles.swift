import SwiftUI
import UIKit
import WidgetKit

struct BoopTiles: View {
    // A plain fill turns white on a tinted Home Screen; a full-color image does not.
    private static let fills = [Color.miraclesAccent, .miraclesYellow, .miraclesSage].map(swatch)
    // Text is always light on a tinted Home Screen, so the tiles go dark there.
    private static let tintedFill = swatch(.miraclesText)
    @Environment(\.widgetRenderingMode) private var renderingMode
    let status: BoopStatus?

    private static func swatch(_ color: Color) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4)).image { context in
            UIColor(color).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    var body: some View {
        VStack(spacing: 7) {
            ForEach(0..<3) { row in
                HStack(spacing: 7) {
                    ForEach(0..<3) { column in
                        tile(HomeBoops.all[row * 3 + column], column)
                    }
                }
            }
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 12, trailing: 12))
    }

    private func tile(_ message: String, _ column: Int) -> some View {
        let answer = status?.message == message ? status?.label : nil
        // Invalidatable content inside a button that runs in the app kills the tap, so it sits behind.
        return ZStack {
            label(answer ?? message, column).accessibilityHidden(true)
            Button(intent: SendBoopIntent(message: message)) {
                Color.white.opacity(0.01).contentShape(.rect(cornerRadius: 14))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(answer ?? "Send \(message)")
        }
    }

    private func label(_ text: String, _ column: Int) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold, design: .serif))
            .foregroundStyle(renderingMode == .fullColor ? Color.miraclesText : .white)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .invalidatableContent()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                Image(uiImage: renderingMode == .fullColor ? Self.fills[column] : Self.tintedFill)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
            }
            .clipShape(.rect(cornerRadius: 14))
    }
}

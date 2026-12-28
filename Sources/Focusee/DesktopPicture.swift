import SwiftUI

/// A small drawing of a desktop with one bright window, used wherever a choice is easier to see than to read.
struct DesktopPicture: View {
    enum Windows { case both, dimmedOnly }
    var dimming: Double
    var scale = 1.0
    var windows = Windows.both

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 5).fill(Color(red: 0.95, green: 0.78, blue: 0.58))
            window(.white, width: 36, height: 24, x: 13, y: -6)
            if windows == .dimmedOnly { window(Self.lamp, width: 40, height: 26, x: -10, y: 5) }
            RoundedRectangle(cornerRadius: 5).fill(.black.opacity(dimming))
            if windows == .both { window(Self.lamp, width: 40, height: 26, x: -10, y: 5) }
        }
        .frame(height: 48 * scale)
        .accessibilityHidden(true)
    }

    private static let lamp = Color(red: 1, green: 0.95, blue: 0.84)
    private func window(_ color: Color, width: Double, height: Double, x: Double, y: Double) -> some View {
        RoundedRectangle(cornerRadius: 3).fill(color)
            .frame(width: width * scale, height: height * scale).offset(x: x * scale, y: y * scale)
    }
}

/// A choice shown as a picture with a label, outlined when selected.
struct PictureChoice<Picture: View>: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void
    @ViewBuilder let picture: Picture

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                picture
                Text(title).font(.callout).multilineTextAlignment(.center)
            }
            .padding(7)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 9).fill(.primary.opacity(isSelected ? 0.1 : 0.03)))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.accentColor, lineWidth: isSelected ? 2 : 0))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

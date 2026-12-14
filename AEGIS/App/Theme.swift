import SwiftUI

extension Color {
    /// Colors live in the asset catalog, each with light, dark, and
    /// high-contrast values. `tools/contrast.py` checks every pairing.
    static let aegis = Color("AccentColor")
    static let paper = Color("Paper")
    static let card = Color("Card")
    static let ink = Color("Ink")
    static let quietInk = Color("QuietInk")
    static let line = Color("Line")

    static func brand(_ i: Int) -> Color { Color("Brand\(i % 3)") }
}

extension EnvironmentValues {
    /// Minimum height of anything that can be tapped, chosen by the person.
    @Entry var targetHeight: CGFloat = TargetSize.standard.rawValue
}

/// The main action on an AEGIS screen. Rehearsal screens do not use it, because
/// a prominent button there would give the answer away.
struct MainButtonStyle: ButtonStyle {
    @Environment(\.targetHeight) private var height

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.paper)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.aegis, in: .rect(cornerRadius: 18))
            .opacity(configuration.isPressed ? 0.8 : 1)
            .contentShape(.rect(cornerRadius: 18))
    }
}

struct QuietButtonStyle: ButtonStyle {
    @Environment(\.targetHeight) private var height

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.aegis)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.card, in: .rect(cornerRadius: 18))
            .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.line, lineWidth: 1.5) }
            .opacity(configuration.isPressed ? 0.7 : 1)
            .contentShape(.rect(cornerRadius: 18))
    }
}

struct Card<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) { content }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.card, in: .rect(cornerRadius: 20))
    }
}

/// A scrolling page with a comfortable reading width on every device.
struct Page<Content: View>: View {
    var spacing: CGFloat = 20
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content }
                .padding(20)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .background(Color.paper.ignoresSafeArea())
        .foregroundStyle(Color.ink)
    }
}

extension AssistanceLevel {
    /// What will happen if the person pauses, in plain words.
    var promise: String {
        switch self {
        case .independent: "On your own"
        case .spoken: "A spoken hint, if you pause"
        case .highlight: "A highlight, if you pause"
        case .demonstration: "I will show you, if you pause"
        }
    }

    var shortName: String {
        switch self {
        case .independent: "On your own"
        case .spoken: "Spoken hint"
        case .highlight: "Highlight"
        case .demonstration: "Shown"
        }
    }
}

/// Three small marks that empty as help steps back.
struct HelpMarks: View {
    var level: AssistanceLevel
    var size: CGFloat = 12

    var body: some View {
        HStack(spacing: size * 0.6) {
            ForEach(1..<4) { i in
                Circle()
                    .strokeBorder(Color.aegis, lineWidth: 2)
                    .background(Circle().fill(i <= level.rawValue ? Color.aegis : .clear))
                    .frame(width: size, height: size)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Planned help")
        .accessibilityValue(level.shortName)
    }
}

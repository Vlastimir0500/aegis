import SwiftUI
#if os(iOS)
import UIKit

/// Size classes describe a window. A narrow Stage Manager window is still an iPad.
@MainActor
enum MobileFamily {
    static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }
}
#endif

extension Color {
    /// Colors live in the asset catalog, each with light, dark, and
    /// high-contrast values. `tools/contrast.py` checks every pairing.
    static let aegis = Color("AccentColor")
    static let paper = Color("Paper")
    static let card = Color("Card")
    static let ink = Color("Ink")
    static let quietInk = Color("QuietInk")
    static let line = Color("Line")
    static let caution = Color("Caution")
    static let alert = Color("Alert")
    static let accentSoft = Color("AccentSoft")
    static let cautionSoft = Color("CautionSoft")
    static let alertSoft = Color("AlertSoft")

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
            .fixedSize(horizontal: false, vertical: true)
            .font(.title3.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.paper)
            .padding(.horizontal, 24)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.aegis, in: .rect(cornerRadius: 18))
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: 15).inset(by: 4).strokeBorder(Color.paper, lineWidth: 2)
                }
            }
            .contentShape(.rect(cornerRadius: 18))
    }
}

struct QuietButtonStyle: ButtonStyle {
    @Environment(\.targetHeight) private var height

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .fixedSize(horizontal: false, vertical: true)
            .font(.title3.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.aegis)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.card, in: .rect(cornerRadius: 18))
            .overlay {
                RoundedRectangle(cornerRadius: 18)
                    .strokeBorder(configuration.isPressed ? Color.aegis : Color.line, lineWidth: configuration.isPressed ? 3 : 1.5)
            }
            .contentShape(.rect(cornerRadius: 18))
    }
}

/// Cards that sink slightly while pressed, so a touch is felt and seen.
struct PressableStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(reduceMotion ? nil : .spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, pressed in pressed }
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
    var area: String
    var spacing: CGFloat = 20
    #if os(iOS)
    var passage: CGRect = .null
    var cueInstruction: CGRect = .null
    #endif
    @ViewBuilder var content: Content

    var body: some View {
        #if os(iOS)
        if MobileFamily.isPhone {
            iPhonePage(area: area, spacing: spacing, passage: passage, cueInstruction: cueInstruction) { content }
        } else {
            iPadPage(area: area, spacing: spacing, passage: passage) { content }
        }
        #else
        ScrollView {
            VStack(alignment: .leading, spacing: spacing) { content }
                .padding(20)
                .frame(maxWidth: 640, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .solidEdges(area)
        .background(Color.paper.ignoresSafeArea())
        .foregroundStyle(Color.ink)
        #endif
    }
}

/// Report the actual range of each scroll view during UI tests. The probe
/// changes only the automation identifier. It never moves content, overrides
/// spoken values, adds controls or excludes an element from an audit.
private struct ScrollDiagnostics: ViewModifier {
    let area: String
    @State private var metrics = "aegisScroll:pending"

    @ViewBuilder func body(content: Content) -> some View {
        if ProcessInfo.processInfo.arguments.contains("--ui-testing") {
            content
                .onScrollGeometryChange(for: String.self) { g in
                    #if os(iOS)
                    // Keep raw dimensions available for diagnosing the actual
                    // top and bottom. The mobile container already excludes bars.
                    let fields = [g.contentOffset.y, g.contentSize.height, g.containerSize.height,
                                  g.contentInsets.top, g.contentInsets.bottom]
                    guard fields.allSatisfy({ $0.isFinite && abs($0) <= 10_000_000 }),
                          g.containerSize.height > 0 else { return "aegisScroll:pending" }
                    return "aegisMobile:" + fields.map { String(Int($0.rounded())) }.joined(separator: ":")
                    #else
                    let offset = g.contentOffset.y + g.contentInsets.top
                    let extent = g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom
                    let end = max(0, extent - g.containerSize.height)
                    guard offset.isFinite, end.isFinite, g.containerSize.height > 0 else {
                        return "aegisScroll:pending"
                    }
                    return "aegisScroll:\(Int(offset.rounded())):\(Int(end.rounded()))"
                    #endif
                } action: { _, value in
                    metrics = value
                }
                .accessibilityIdentifier("aegisArea:\(area)|\(metrics)")
        } else {
            content
        }
    }
}

extension View {
    /// Rehearsal panes use the same bounded surfaces as their device's pages.
    @MainActor @ViewBuilder func solidEdges(_ area: String) -> some View {
        #if os(iOS)
        if MobileFamily.isPhone {
            mobileScroll(area).modifier(iPhoneReadingBounds())
        } else {
            mobileScroll(area).modifier(iPadReadingBounds())
        }
        #else
        if #available(macOS 26, *) {
            scrollEdgeEffectStyle(.hard, for: .all).modifier(ScrollDiagnostics(area: area))
        } else {
            modifier(ScrollDiagnostics(area: area))
        }
        #endif
    }

    #if os(iOS)
    @MainActor @ViewBuilder func mobileScroll(_ area: String) -> some View {
        let surface = self
            .scrollClipDisabled(false)
            .scrollBounceBehavior(.basedOnSize)
            .modifier(ScrollDiagnostics(area: area))
            .foregroundStyle(Color.ink)
            .background(Color.paper, ignoresSafeAreaEdges: [])
            .toolbarBackground(Color.paper, for: .navigationBar)
            .toolbarBackgroundVisibility(.visible, for: .navigationBar)
        if #available(iOS 26, *) {
            surface.scrollEdgeEffectHidden(true, for: .all)
        } else {
            surface
        }
    }
    #endif
}

/// One choice from a few, as full-size rows that grow with the text size.
struct Choices<Value: Hashable>: View {
    var title: String
    @Binding var selection: Value
    var options: [(name: String, value: Value)]
    @Environment(\.targetHeight) private var height

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            ForEach(options, id: \.value) { option in
                let isChosen = option.value == selection
                Button { selection = option.value } label: {
                    HStack(spacing: 14) {
                        Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(Color.aegis)
                            .accessibilityHidden(true)
                        Text(option.name).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .font(.title3)
                    .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isChosen ? .isSelected : [])
                .accessibilityIdentifier(option.name)
            }
        }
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

    var inUse: String {
        switch self {
        case .independent: "On your own"
        case .spoken: "A hint for this step"
        case .highlight: "Look for the outline"
        case .demonstration: "Follow the pointer"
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

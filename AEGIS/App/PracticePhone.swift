import SwiftUI

/// Frames of everything tappable on the practice phone, by control id.
private struct TargetFrames: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

/// The fictional phone. Every button looks equally important on purpose: the
/// screen never hints at the answer, only AEGIS's own help does.
struct PracticePhone: View {
    var model: RehearsalModel

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.targetHeight) private var height
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var session: RehearsalSession { model.session }
    private var step: Step { session.step }
    private var tint: Color { .brand(session.rehearsal.variation.brand) }

    var body: some View {
        VStack(spacing: 0) {
            Text(step.kind == .message || step.heading == "Home" ? step.heading : session.rehearsal.brand)
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color.paper)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(tint)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 12) {
                screen
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .id("\(session.stepIndex)")
            .transition(.opacity)
        }
        .background(Color.card)
        .clipShape(.rect(cornerRadius: 28))
        .overlay { RoundedRectangle(cornerRadius: 28).strokeBorder(Color.line, lineWidth: 1.5) }
        .overlayPreferenceValue(TargetFrames.self) { frames in
            GeometryReader { space in
                if let id = model.helpTarget, let anchor = frames[id] {
                    HelpPointer(frame: space[anchor], demonstrates: model.isDemonstrating)
                        .id("\(session.stepIndex)-\(id)-\(model.isDemonstrating)")
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Practice phone")
    }

    @ViewBuilder private var screen: some View {
        switch step.kind {
        case .launcher:
            heading
            if typeSize >= .xxLarge {
                // Keep every anchor available even before it has scrolled into view.
                VStack(spacing: 12) { ForEach(step.controls) { tile($0) } }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 2), spacing: 12) {
                    ForEach(step.controls) { tile($0) }
                }
            }
        case .list:
            heading
            rows
        case .review, .status:
            heading
            FactsTable(facts: step.facts)
            rows
        case .dialog:
            VStack(alignment: .leading, spacing: 8) {
                Text(step.heading).font(.title2.bold())
                ForEach(step.facts, id: \.label) { Text($0.value).font(.title3) }
            }
            .padding(.vertical, 8)
            .accessibilityElement(children: .combine)
            rows
        case .message:
            message
        case .call:
            call
        case .keypad:
            heading
            keypad
        }
    }

    private var heading: some View {
        Text(step.heading)
            .font(.title2.bold())
            .accessibilityAddTraits(.isHeader)
    }

    private var rows: some View {
        VStack(spacing: 10) {
            ForEach(step.controls) { c in
                button(c.id) {
                    HStack(spacing: 14) {
                        if let symbol = c.symbol, !typeSize.isAccessibilitySize {
                            Image(systemName: symbol).font(.title2).foregroundStyle(tint).accessibilityHidden(true)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.label).font(.title3.weight(.medium))
                            if let detail = c.detail { Text(detail).font(.body).foregroundStyle(Color.ink) }
                        }
                        Spacer(minLength: 0)
                    }
                    .multilineTextAlignment(.leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
                    .background(Color.paper, in: .rect(cornerRadius: 16))
                }
            }
        }
    }

    private func tile(_ c: Control) -> some View {
        button(c.id, measuresTouch: true) {
            VStack(spacing: 10) {
                if let symbol = c.symbol {
                    Image(systemName: symbol).font(.largeTitle).foregroundStyle(tint).accessibilityHidden(true)
                }
                Text(c.label).font(.title3.weight(.medium)).multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(12)
            .frame(maxWidth: .infinity, minHeight: max(height * 1.7, 110))
            .background(Color.paper, in: .rect(cornerRadius: 18))
        }
    }

    private var message: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(step.message?.sender ?? "").font(.headline).foregroundStyle(Color.quietInk)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(step.controls) { c in
                    button(c.id) {
                        Text(c.label)
                            .font(.title3)
                            .multilineTextAlignment(.leading)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 10)
                            .frame(maxWidth: .infinity, minHeight: height, alignment: .leading)
                            .background(Color.card, in: .rect(cornerRadius: 12))
                    }
                }
            }
            .padding(10)
            .background(Color.paper, in: .rect(cornerRadius: 20))
        }
    }

    private var call: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Image(systemName: "person.crop.circle.fill").font(.system(size: 88)).foregroundStyle(tint).accessibilityHidden(true)
                Text(step.heading).font(.title2.bold())
                Text("Video call").font(.body).foregroundStyle(Color.ink)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            rows
        }
    }

    private var keypad: some View {
        VStack(spacing: 10) {
            Text(session.entry.isEmpty ? "$0" : "$\(session.entry)")
                .font(.system(.largeTitle, design: .rounded).bold())
                .contentTransition(reduceMotion ? .identity : .numericText())
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Amount")
                .accessibilityIdentifier("amountEntered")
                .accessibilityValue(session.entry.isEmpty ? "$0" : "$\(session.entry)")
            Grid(horizontalSpacing: 10, verticalSpacing: 10) {
                ForEach(0..<3) { row in
                    GridRow {
                        ForEach(1..<4) { column in key(row * 3 + column) }
                    }
                }
                GridRow {
                    Color.clear.frame(height: 1).accessibilityHidden(true)
                    key(0)
                    button("erase", measuresTouch: true, action: model.erase) {
                        keyFace(Image(systemName: "delete.backward").resizable().scaledToFit()
                            .frame(maxWidth: 42, maxHeight: 40))
                    }
                    .accessibilityLabel("Erase last digit")
                }
            }
            if let next = step.controls.first {
                button(next.id) {
                    Text(next.label).font(.title3.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: height)
                        .background(Color.paper, in: .rect(cornerRadius: 16))
                }
            }
        }
    }

    private func key(_ digit: Int) -> some View {
        button("key\(digit)", measuresTouch: true, action: { model.type(digit) }) { keyFace(Text("\(digit)")) }
    }

    private func keyFace(_ content: some View) -> some View {
        content
            .font(.title.weight(.medium))
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.paper, in: .rect(cornerRadius: 14))
    }

    /// Every control on the practice phone goes through here, so that help,
    /// touch measurement, and accessibility are the same everywhere.
    private func button(_ id: String, measuresTouch: Bool = false, action: (() -> Void)? = nil,
                        @ViewBuilder label: () -> some View) -> some View {
        let isTarget = model.helpTarget == id
        return Button { if let action { action() } else { model.choose(id) } } label: {
            label().foregroundStyle(Color.ink).contentShape(.rect)
        }
        .buttonStyle(PressStyle())
        .modifier(TouchMeasure(isOn: measuresTouch, record: model.recordTouch))
        .anchorPreference(key: TargetFrames.self, value: .bounds) { [id: $0] }
        .accessibilityHint(isTarget ? "Suggested next" : "")
        .accessibilityIdentifier(id)
        .id(id)
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .overlay {
                if configuration.isPressed {
                    RoundedRectangle(cornerRadius: 14).strokeBorder(Color.line, lineWidth: 3)
                }
            }
    }
}

/// Measures where touches land on compact targets. Wide rows are left out:
/// where someone taps along a row is a choice, not aiming error. Assistive
/// technologies activate buttons without a touch, so they are never measured.
private struct TouchMeasure: ViewModifier {
    var isOn: Bool
    var record: (Double, Double) -> Void
    @State private var size = CGSize.zero

    func body(content: Content) -> some View {
        #if os(iOS)
        if isOn {
            content
                .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
                .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                    guard size != .zero else { return }
                    // Vertical only: the setting this informs is button height, and
                    // on wide keys the horizontal position is partly a choice.
                    record(0, tap.location.y - size.height / 2)
                })
        } else {
            content
        }
        #else
        content
        #endif
    }
}

struct FactsTable: View {
    var facts: [Fact]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(facts.enumerated()), id: \.offset) { i, fact in
                if i > 0 { Divider().accessibilityHidden(true) }
                let stacked = typeSize >= .xLarge
                let layout = stacked
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
                layout {
                    Text(fact.label).font(.body).foregroundStyle(Color.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    if !stacked { Spacer(minLength: 12) }
                    Text(fact.value).font(.title3.weight(.semibold))
                        .multilineTextAlignment(stacked ? .leading : .trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16)
        .background(Color.paper, in: .rect(cornerRadius: 16))
    }
}

/// Levels 2 and 3: a ring around the control, and for a demonstration a
/// fingertip at its corner that presses. Other controls are not faded, and the
/// fingertip never crosses them or covers words, so everything stays readable.
private struct HelpPointer: View {
    var frame: CGRect
    var demonstrates: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isPressing = false

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 20)
                .strokeBorder(Color.aegis, lineWidth: 5)
                .frame(width: frame.width + 10, height: frame.height + 10)
                .position(x: frame.midX, y: frame.midY)
            if demonstrates {
                Image(systemName: "hand.point.up.left.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Color.paper)
                    .frame(width: 42, height: 42)
                    .background(Color.aegis, in: .circle)
                    .scaleEffect(isPressing ? 0.8 : 1)
                    .position(x: frame.maxX - 6, y: frame.maxY + 4)
            }
        }
        .onAppear {
            guard demonstrates, !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 0.6).repeatCount(6, autoreverses: true)) { isPressing = true }
        }
    }
}

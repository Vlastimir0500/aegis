import Foundation

/// Transferable skills. Several scenarios share them on purpose: checking the
/// details before confirming is one skill, whether paying a friend or a bill.
public enum SkillID: String, Codable, CaseIterable, Sendable {
    case findTheStart
    case choosePerson
    case enterAmount
    case checkDetails
    case confirmDeliberately
    case noticePressure
    case useOwnRoute
    case findInformation
    case controlCall
    case readInstruction
    case preferReversible

    /// Phrased as something a person can do.
    public var ability: String {
        switch self {
        case .findTheStart: "Find where to begin"
        case .choosePerson: "Choose the right person"
        case .enterAmount: "Enter an amount"
        case .checkDetails: "Check details before agreeing"
        case .confirmDeliberately: "Confirm when ready"
        case .noticePressure: "Notice pressure in a message"
        case .useOwnRoute: "Check using your own route"
        case .findInformation: "Find the information you need"
        case .controlCall: "Control a video call"
        case .readInstruction: "Work out what a screen is asking"
        case .preferReversible: "Choose an option you can undo"
        }
    }
}

public enum ScenarioID: String, Codable, CaseIterable, Sendable {
    case sendMoney
    case deliveryMessage
    case videoCall
    case payBill
    case unfamiliarScreen

    public var title: String {
        switch self {
        case .sendMoney: "Send money"
        case .deliveryMessage: "Check a delivery message"
        case .videoCall: "Video call family"
        case .payBill: "Pay a bill"
        case .unfamiliarScreen: "Make sense of a new screen"
        }
    }

    public var symbol: String {
        switch self {
        case .sendMoney: "arrow.up.right.circle"
        case .deliveryMessage: "shippingbox"
        case .videoCall: "video"
        case .payBill: "doc.text"
        case .unfamiliarScreen: "questionmark.square.dashed"
        }
    }
}

/// One thing on a rehearsal screen that can be tapped.
public struct Control: Identifiable, Equatable, Sendable {
    public var id: String
    public var label: String
    public var detail: String?
    public var symbol: String?
    public var isGoal: Bool
    /// Calm explanation shown if this is tapped and is not the goal.
    public var correction: String

    public init(_ id: String, _ label: String, detail: String? = nil, symbol: String? = nil,
                goal: Bool = false, correction: String = "") {
        self.id = id
        self.label = label
        self.detail = detail
        self.symbol = symbol
        isGoal = goal
        self.correction = correction
    }
}

public struct Fact: Equatable, Sendable {
    public var label: String
    public var value: String
    public init(_ label: String, _ value: String) {
        self.label = label
        self.value = value
    }
}

public enum ScreenKind: String, Sendable {
    case launcher, list, keypad, review, message, dialog, call, status
}

public struct Step: Identifiable, Equatable, Sendable {
    public var id: String
    public var skill: SkillID
    public var stakes: Stakes
    public var kind: ScreenKind
    /// What the person is trying to do, without saying which control to tap.
    public var goal: String
    /// Spoken at level 1: describes the idea, not a position, so it stays true
    /// in every layout.
    public var hint: String
    public var heading: String
    public var message: ScamMessage?
    public var facts: [Fact]
    public var controls: [Control]
    /// Whole dollars to enter, for keypad steps.
    public var amount: Int?

    public init(_ id: String, _ skill: SkillID, _ kind: ScreenKind, stakes: Stakes = .ordinary, goal: String,
                hint: String, heading: String, message: ScamMessage? = nil, facts: [Fact] = [],
                amount: Int? = nil, controls: [Control]) {
        self.id = id
        self.skill = skill
        self.stakes = stakes
        self.kind = kind
        self.goal = goal
        self.hint = hint
        self.heading = heading
        self.message = message
        self.facts = facts
        self.controls = controls
        self.amount = amount
    }

    public var goalControl: Control? { controls.first(where: \.isGoal) }
    public var goalSlot: Int? { controls.firstIndex(where: \.isGoal) }
}

public struct Rehearsal: Equatable, Sendable {
    public var scenario: ScenarioID
    public var variation: Variation
    /// Fictional app name shown in the title bar.
    public var brand: String
    public var introduction: String
    public var closing: String
    public var steps: [Step]
}

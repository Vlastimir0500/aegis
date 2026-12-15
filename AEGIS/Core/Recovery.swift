import Foundation

/// What to do after responding to a message or call that may not be genuine.
///
/// General first steps. Reporting options and remedies vary by place and provider.
public enum Mishap: String, CaseIterable, Codable, Sendable, Identifiable {
    case stillTalking, tappedLink, sharedPassword, sharedCode, paidByCard, paidOtherWay, gaveRemoteAccess, sharedDetails

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .stillTalking: "Someone is calling or messaging me right now"
        case .tappedLink: "I tapped a link"
        case .sharedPassword: "I entered or shared a password"
        case .sharedCode: "I shared a code that was sent to me"
        case .paidByCard: "I used a card, bank transfer or payment app"
        case .paidOtherWay: "I paid with gift cards, cash or crypto"
        case .gaveRemoteAccess: "I let someone into my phone or computer"
        case .sharedDetails: "I gave personal details"
        }
    }

    public var symbol: String {
        switch self {
        case .stillTalking: "phone.down"
        case .tappedLink: "link"
        case .sharedPassword: "key"
        case .sharedCode: "number"
        case .paidByCard: "creditcard"
        case .paidOtherWay: "giftcard"
        case .gaveRemoteAccess: "desktopcomputer"
        case .sharedDetails: "person.text.rectangle"
        }
    }

    public var steps: [RecoveryStep] {
        let bank = RecoveryStep("If banking details were involved, call your bank now", "Use the number on your card or statement. Tell them what happened and ask how to protect the account.")
        let trusted = RecoveryStep("Tell someone you trust", "This can happen to anyone. Ask someone to sit with you as you take the next step. Keep passwords and codes private.", contactsTrustedPerson: true)
        let report = RecoveryStep("Keep a record and report it", "Save relevant messages and receipts first. Ask your local consumer protection service or police how to report it. In Messages, use Report Junk if offered.")
        let password = RecoveryStep("Change that password now", "Use the account’s own app on a device you trust. If you can’t sign in, use its account recovery option. Replace that password anywhere else you used it.")
        switch self {
        case .stillTalking:
            return [
                RecoveryStep("Hang up or stop replying", "It’s okay to end the conversation. You can take time to check."),
                RecoveryStep("Don’t move money or share codes", "If someone tells you to move money to protect it, pause and call your bank directly."),
                RecoveryStep("Check by a route you choose", "Find the organization’s number on a card, a bill or its own app, and call that."),
                trusted,
            ]
        case .tappedLink:
            return [
                RecoveryStep("Close the page", "Leave any downloads unopened. Don’t enter more information or call a number on that page."),
                RecoveryStep("Think back on what you entered", "If you entered a password or code, follow those steps too. If you gave card or bank details, call the number on your card or statement now."),
                RecoveryStep("Check your device", "Check for software updates in Settings. If you downloaded something or allowed access, ask the device maker’s support team for help using contact details you already trust."),
                trusted,
            ]
        case .sharedPassword:
            return [password,
                    RecoveryStep("Turn on two-factor authentication", "The account’s own settings can ask for a code as well as your password, so a password alone is not enough."),
                    RecoveryStep("Check for changes you did not make", "Look for new email rules, new devices, or changed contact details in that account."),
                    trusted]
        case .sharedCode:
            return [
                RecoveryStep("Contact the organization now", "Use contact details you already trust. Explain that you shared a code. Ask what it could approve and whether they can stop it."),
                RecoveryStep("Check the account", "Look for changes you did not make. If you shared a password too, change it now through the account’s own app."),
                bank,
                trusted,
            ]
        case .paidByCard:
            return [RecoveryStep("Contact the payment provider now", "Call your bank or card issuer using the number on your card or statement. For a payment app, open it yourself and contact its support team."),
                    RecoveryStep("Ask about stopping or reversing the payment", "Explain what happened and ask whether they can stop the payment or refund you. This may depend on how you paid."),
                    RecoveryStep("Watch your statements", "Look for small test payments as well as large ones over the next few weeks."),
                    report, trusted]
        case .paidOtherWay:
            return [
                RecoveryStep("Contact the provider now", "For a gift card, call the issuer using the number on the card. For crypto, contact the exchange or cash machine operator. Ask whether a refund is possible."),
                RecoveryStep("If you sent cash, act quickly", "If it’s still in transit, ask the delivery service whether it can stop the delivery. If someone collected it, contact local police."),
                RecoveryStep("Keep every record", "Keep the gift card, receipts and messages. Save any wallet addresses and names used."),
                RecoveryStep("Be wary of offers to get your money back", "Don’t pay an upfront fee to someone who contacts you promising a refund."),
                report, trusted,
            ]
        case .gaveRemoteAccess:
            return [
                RecoveryStep("Disconnect", "End screen sharing and the call. If you can’t do that, switch off the affected device. Use a different device to get help."),
                RecoveryStep("Get help checking the device", "Contact the device maker or a support service you already trust. Ask them to check the device and help remove any unwanted remote access app."),
                RecoveryStep("Change passwords from another device", "Start with email and banking, using a device they never touched."),
                bank, trusted,
            ]
        case .sharedDetails:
            return [
                bank,
                RecoveryStep("Ask about identity protection", "If you shared an identity document or number, contact the agency that issued it. Ask what steps are available where you live."),
                RecoveryStep("Be ready for a follow-up message", "Someone who knows your address or birthday may sound convincing. Check using a number you already trust."),
                report, trusted,
            ]
        }
    }
}

public struct RecoveryStep: Equatable, Hashable, Sendable {
    public var title: String
    public var detail: String
    /// The interface offers to call or message the person's trusted contact.
    public var contactsTrustedPerson: Bool

    public init(_ title: String, _ detail: String, contactsTrustedPerson: Bool = false) {
        self.title = title
        self.detail = detail
        self.contactsTrustedPerson = contactsTrustedPerson
    }
}

/// Someone the person has chosen to ask before acting. Stored on this device only.
public struct TrustedPerson: Equatable, Hashable, Codable, Sendable {
    public var name: String
    public var phone: String

    public init(name: String, phone: String) {
        self.name = name
        self.phone = phone
    }

    /// Digits and a leading plus only, for a call or text address.
    public var dialable: String? {
        var out = ""
        for (i, c) in phone.trimmingCharacters(in: .whitespaces).enumerated() {
            if c.isASCII && c.isNumber { out.append(c) } else if c == "+" && i == 0 { out.append(c) }
            else if !" -().".contains(c) { return nil }
        }
        let digits = out.filter(\.isNumber).count
        return (3...15).contains(digits) ? out : nil
    }

    public var isComplete: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && dialable != nil
    }
}

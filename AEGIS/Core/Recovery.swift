import Foundation

/// What to do after responding to a message or call that may not be genuine.
///
/// The steps are general first aid, written to be safe to follow in any
/// country. They never promise that money can be recovered.
public enum Mishap: String, CaseIterable, Codable, Sendable, Identifiable {
    case stillTalking, tappedLink, sharedPassword, sharedCode, paidByCard, paidOtherWay, gaveRemoteAccess, sharedDetails

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .stillTalking: "Someone is calling or messaging me right now"
        case .tappedLink: "I tapped a link"
        case .sharedPassword: "I typed a password on a website"
        case .sharedCode: "I shared a code that was sent to me"
        case .paidByCard: "I paid with a card or bank transfer"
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
        let bank = RecoveryStep("Call your bank", "Use the number on the back of your card or on a statement, not one from the message. Say what happened and ask them to watch your account.")
        let trusted = RecoveryStep("Tell someone you trust", "You have done nothing to be ashamed of. These tricks are made by professionals to catch careful people.", contactsTrustedPerson: true)
        let report = RecoveryStep("Report it", "In Messages, use Report Junk. In the US and UK you can also forward a text to 7726. Your bank or local police can tell you where else to report.")
        let password = RecoveryStep("Change that password", "Open the real app or type the address yourself, then change the password. If you used it anywhere else, change it there too.")
        switch self {
        case .stillTalking:
            return [
                RecoveryStep("Hang up or stop replying", "It is not rude. A genuine caller will understand, and you can call back on a number you already know."),
                RecoveryStep("Don’t move money or share codes", "No real bank, government office or company will ask you to move money to keep it safe."),
                RecoveryStep("Check by a route you choose", "Find the organization’s number on a card, a bill or its own app, and call that."),
                trusted,
            ]
        case .tappedLink:
            return [
                RecoveryStep("Close the page", "If you typed nothing and downloaded nothing, opening a page is usually where it ends."),
                RecoveryStep("Think back on what you entered", "If you typed a password, card number or code, choose that from the list too."),
                RecoveryStep("Keep your iPhone up to date", "In Settings, check Software Update. Updates fix the weaknesses that harmful pages look for."),
                trusted,
            ]
        case .sharedPassword:
            return [password,
                    RecoveryStep("Turn on two-factor authentication", "The account’s own settings can ask for a code as well as your password, so a password alone is not enough."),
                    RecoveryStep("Check for changes you did not make", "Look for new email rules, new devices, or changed contact details in that account."),
                    trusted]
        case .sharedCode:
            return [
                RecoveryStep("Contact that organization now", "A code lets someone sign in or approve something as you. Call the organization using a number you already know."),
                password,
                bank,
                trusted,
            ]
        case .paidByCard:
            return [bank,
                    RecoveryStep("Ask about stopping or reversing the payment", "Banks can sometimes stop a payment or dispute it, especially when you call quickly. They cannot always."),
                    RecoveryStep("Watch your statements", "Look for small test payments as well as large ones over the next few weeks."),
                    report, trusted]
        case .paidOtherWay:
            return [
                RecoveryStep("Contact the company that issued it", "For gift cards, call the card company’s number from the card or its website. Keep the card and receipt."),
                RecoveryStep("Keep every record", "Save messages, receipts, wallet addresses and names used. Don’t delete the conversation."),
                RecoveryStep("Expect follow-up offers to recover money", "People who promise to get your money back for a fee are often part of the same trick."),
                report, trusted,
            ]
        case .gaveRemoteAccess:
            return [
                RecoveryStep("Disconnect", "Turn off Wi-Fi, or switch the computer off. This ends the other person’s connection."),
                RecoveryStep("Remove the app they asked for", "Delete any screen-sharing or remote-control app you installed for them."),
                RecoveryStep("Change passwords from another device", "Start with email and banking, using a device they never touched."),
                bank, trusted,
            ]
        case .sharedDetails:
            return [
                RecoveryStep("Be ready for a follow-up message", "Details like your address or birthday make the next message sound more convincing."),
                RecoveryStep("Ask your bank about extra protection", "Many banks and credit agencies can add a warning or freeze for your name."),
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

    public var isComplete: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && dialable != nil }
}

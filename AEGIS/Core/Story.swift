import Foundation

/// The three-minute guided experience: one short task, on four
/// different-looking phones. Only the screens are chosen here. How much help appears is decided by the engine from
/// what the person actually does, and is never scripted.
public enum Story {
    public static let scenario = ScenarioID.deliveryMessage
    public static let steps: Set<String> = ["route", "open", "status"]
    public static let variations = [
        Variation.first,
        Variation(layout: 1, wording: 1, brand: 1),
        Variation(layout: 2, wording: 2, brand: 2),
        Variation(layout: 1, wording: 2, brand: 0),
    ]
    /// The message that opens the story.
    public static let message = ScamMessage(
        "story", from: "Wrenfield Parcels",
        "Wrenfield Parcels: order 7714 is on hold. Pay a $1.99 redelivery fee before midnight or it will be returned. Pay here: wrenfield-fee.example/pay",
        deservesCheck: true)
}

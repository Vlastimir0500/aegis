import Foundation

/// All rehearsal content. People, companies, accounts, and messages are invented.
public enum ScenarioLibrary {
    public static func make(_ id: ScenarioID, _ v: Variation = .first) -> Rehearsal {
        switch id {
        case .sendMoney: sendMoney(v)
        case .deliveryMessage: deliveryMessage(v)
        case .videoCall: videoCall(v)
        case .payBill: payBill(v)
        case .unfamiliarScreen: unfamiliarScreen(v)
        }
    }

    /// Some variations show a slip on the review screen. Without this, checking
    /// the details would be a tap to get past rather than a skill to practice.
    static func showsSlip(_ v: Variation) -> Bool { (v.layout + v.wording) % 2 == 1 }

    private static func pick(_ options: [String], _ i: Int) -> String { options[i % options.count] }

    // MARK: Send money

    private static func sendMoney(_ v: Variation) -> Rehearsal {
        let verb = pick(["Send money", "Transfer", "Pay someone"], v.wording)
        let send = pick(["Send $25", "Transfer $25", "Pay $25"], v.wording)
        let start = Step("start", .findTheStart, .launcher,
            goal: "You owe Maya Patel $25 for lunch. Begin a payment.",
            hint: "Look for the words that mean moving money to another person.",
            heading: "What would you like to do?",
            controls: v.arranged([
                Control("pay", verb, symbol: "arrow.up.right", goal: true),
                Control("statements", pick(["Statements", "Activity", "History"], v.wording), symbol: "list.bullet.rectangle",
                        correction: "That shows past payments. You want to start a new one."),
                Control("cards", pick(["Cards", "My cards", "Card settings"], v.wording), symbol: "creditcard",
                        correction: "That is for managing cards. You want to pay a person."),
                Control("savings", pick(["Savings", "Goals", "Set aside"], v.wording), symbol: "leaf",
                        correction: "That moves money to your own savings. You want to pay a person."),
            ]))
        let person = Step("person", .choosePerson, .list, stakes: .high,
            goal: "Choose Maya Patel. Her account ends in 4821.",
            hint: "Two names look alike. Compare the last four digits as well as the name.",
            heading: pick(["Who are you paying?", "Transfer to", "Choose a payee"], v.wording),
            controls: v.arranged([
                Control("patel", "Maya Patel", detail: "Account ending 4821", symbol: "person.crop.circle", goal: true),
                Control("pratt", "Maya Pratt", detail: "Account ending 1190", symbol: "person.crop.circle",
                        correction: "That is Maya Pratt, ending 1190. You are looking for the account ending 4821."),
                Control("marcus", "Marcus Patel", detail: "Account ending 7305", symbol: "person.crop.circle",
                        correction: "That is Marcus. You are looking for Maya Patel."),
                Control("milo", "Milo Fenn", detail: "Account ending 2268", symbol: "person.crop.circle",
                        correction: "That is Milo. You are looking for Maya Patel."),
            ]))
        let amount = Step("amount", .enterAmount, .keypad, stakes: .high,
            goal: "Enter 25 dollars.",
            hint: "Tap the digits one at a time, then continue. You can erase a digit at any time.",
            heading: pick(["How much?", "Amount", "Enter amount"], v.wording), amount: 25,
            controls: [Control("next", pick(["Next", "Continue", "Done"], v.wording), goal: true,
                               correction: "Compare the amount with the 25 dollars you owe, then try again.")])
        let reason = Step("reason", .readInstruction, .list,
            goal: "The app asks what the payment is for. It was for lunch.",
            hint: "Read the question at the top first, then find the answer that fits.",
            heading: "What is this for?",
            controls: v.arranged([
                Control("food", "Food and drink", symbol: "fork.knife", goal: true),
                Control("rent", "Rent", symbol: "house", correction: "This payment is for lunch, so another choice fits better."),
                Control("gift", "Gift", symbol: "gift", correction: "This payment is for lunch, so another choice fits better."),
            ]))
        let slip = showsSlip(v)
        func facts(_ dollars: String) -> [Fact] {
            [Fact("To", "Maya Patel"), Fact("Account ending", "4821"), Fact("Amount", dollars)]
        }
        let review = Step("review", .checkDetails, .review, stakes: .high,
            goal: "Before going on, compare this screen with what you meant: Maya Patel, ending 4821, $25.",
            hint: "Read each line slowly: the name, the account, and the amount. Do all three match what you meant?",
            heading: "Check the details", facts: facts(slip ? "$250" : "$25"),
            controls: v.arranged(reviewControls(slip: slip, differs: "One line is different from what you meant. Look at the amount once more.")))
        let confirm = Step("confirm", .confirmDeliberately, .review, stakes: .high,
            goal: slip ? "The amount is now corrected. Finish the payment." : "Finish the payment.",
            hint: "Find the button that sends the money. Tap it when you feel ready.",
            heading: "Ready when you are", facts: facts("$25"),
            controls: v.arranged(confirmControls(Control("send", send, symbol: "arrow.up.right", goal: true))))
        let middle: [Step] = switch v.flow {
        case 1: [amount, person]
        case 2: [person, amount, reason]
        default: [person, amount]
        }
        return Rehearsal(scenario: .sendMoney, variation: v,
                         brand: pick(["Quillmere Bank", "Tansy Money", "Ostrel Savings"], v.brand),
                         introduction: "You had lunch with your friend Maya. Now you will pay her back.",
                         closing: "Maya has her $25. The habit to keep is comparing the name, the account, and the amount before you send.",
                         steps: [start] + middle + [review, confirm])
    }

    private static func reviewControls(slip: Bool, differs: String) -> [Control] {
        [
            Control("right", "Everything matches", symbol: "checkmark", goal: !slip, correction: differs),
            Control("different", "Something is different", symbol: "pencil", goal: slip,
                    correction: "It is good to be careful. This time every line does match."),
            Control("cancel", "Cancel", symbol: "xmark",
                    correction: "Canceling is always allowed. For this practice, compare the lines and carry on."),
        ]
    }

    private static func confirmControls(_ goal: Control) -> [Control] {
        [
            goal,
            Control("back", "Go back", symbol: "chevron.backward",
                    correction: "Going back is always allowed. The details match, so you can finish when ready."),
            Control("cancel", "Cancel", symbol: "xmark",
                    correction: "Canceling is always allowed. For this practice, finish when you are ready."),
        ]
    }

    // MARK: Delivery message

    private static func deliveryMessage(_ v: Variation) -> Rehearsal {
        let brand = pick(["Wrenfield Parcels", "Larkpost", "Dovetail Delivery"], v.brand)
        let domain = pick(["wrenfield-fee.example/pay", "larkpost-help.example/a", "dovetail-now.example/id"], v.brand)
        // The hurrying sentence sits in a different place in each wording.
        let parts: [(text: String, goal: Bool, correction: String)] = switch v.wording {
        case 1: [
            ("Final notice: act within 2 hours or your parcel will be destroyed.", true, ""),
            ("Order 7714 could not be delivered.", false, "That part only states something. Another part is hurrying you."),
            ("Confirm your card number at \(domain)", false, "That asks for something private, which is worth noticing too. Another part sets a deadline."),
        ]
        case 2: [
            ("Hello, this is \(brand).", false, "That part is a greeting. Another part is hurrying you."),
            ("Order 7714 needs a $3 customs fee at \(domain)", false, "That asks for money, which is worth noticing too. Another part sets a deadline."),
            ("If it is not paid by tonight, your account will be closed.", true, ""),
        ]
        default: [
            ("\(brand): order 7714 is on hold.", false, "That part only states something. Another part is hurrying you."),
            ("Pay a $1.99 redelivery fee before midnight or it will be returned.", true, ""),
            ("Pay here: \(domain)", false, "That is a link, which is worth noticing too. Another part sets a deadline."),
        ]
        }
        let message = ScamMessage("delivery-\(v.key)", from: brand, parts.map(\.text).joined(separator: " "), deservesCheck: true)
        let notice = Step("notice", .noticePressure, .message,
            goal: "Read the message. Which part is trying to hurry you?",
            hint: "Look for a deadline, or for something that will happen if you wait.",
            heading: "Messages", message: message,
            controls: parts.enumerated().map { i, p in Control("part\(i)", p.text, goal: p.goal, correction: p.correction) })
        let route = Step("route", .useOwnRoute, .dialog, stakes: .high,
            goal: "You want to know whether order 7714 really has a problem. What will you do?",
            hint: "Choose a way to check that you control, rather than one the message gives you.",
            heading: "How would you like to check?",
            controls: v.arranged([
                Control("own", pick(["Open the parcel app myself", "Look it up in my own app", "Go to the parcel app"], v.wording),
                        symbol: "square.grid.2x2", goal: true),
                Control("link", pick(["Tap the link", "Use the link in the message", "Open the link"], v.wording), symbol: "link",
                        correction: "The link goes where the sender chose. Try a route that you choose."),
                Control("reply", pick(["Reply to the message", "Text them back", "Answer and ask"], v.wording), symbol: "arrowshape.turn.up.left",
                        correction: "A reply goes to whoever sent it, so it cannot show who they are. Try a route that you choose."),
            ]))
        let open = Step("open", .findTheStart, .launcher,
            goal: "You are on your home screen. Open the \(brand) app.",
            hint: "Read the names. Find the parcel company's own app.",
            heading: "Home",
            controls: v.arranged([
                Control("parcel", brand, symbol: "shippingbox", goal: true),
                Control("messages", "Messages", symbol: "message",
                        correction: "That returns to the message. You want the parcel company's own app."),
                Control("weather", "Weather", symbol: "cloud.sun", correction: "That is the weather. You want the parcel company's own app."),
                Control("photos", "Photos", symbol: "photo", correction: "Those are your photos. You want the parcel company's own app."),
            ]))
        let find = Step("find", .findInformation, .list,
            goal: "The message was about order 7714. Find that order.",
            hint: "Look at the number beside each order.",
            heading: pick(["Your deliveries", "Orders", "Track"], v.wording),
            controls: v.arranged([
                Control("gloves", "Garden gloves", detail: "Order 7714", symbol: "shippingbox", goal: true),
                Control("lamp", "Reading lamp", detail: "Order 7741", symbol: "shippingbox",
                        correction: "That is order 7741. The numbers look alike, so it is worth a second look."),
                Control("tea", "Loose leaf tea", detail: "Order 3052", symbol: "shippingbox",
                        correction: "That is order 3052. You are looking for 7714."),
            ]))
        let status = Step("status", .checkDetails, .status,
            goal: "Compare this with the message. What does the app tell you?",
            hint: "Find the line about fees. Does it agree with the message?",
            heading: "Garden gloves",
            facts: [Fact("Order", "7714"), Fact("Status", "Out for delivery"), Fact("Fees due", "None")],
            controls: v.arranged([
                Control("none", "Nothing is owed", symbol: "checkmark", goal: true),
                Control("fee", "A fee is due", symbol: "dollarsign", correction: "Look at the line called Fees due. It says None."),
                Control("lost", "The parcel is lost", symbol: "questionmark", correction: "Look at the line called Status. It is out for delivery."),
            ]))
        let decide = Step("decide", .noticePressure, .dialog,
            goal: "The message and the app disagree. What will you do with the message?",
            hint: "You already found out what you needed. The message does not need anything from you.",
            heading: "Back to the message",
            controls: v.arranged([
                Control("delete", "Delete it", symbol: "trash", goal: true),
                Control("pay", "Pay, just in case", symbol: "dollarsign", correction: "The app shows nothing is owed, so there is nothing to pay."),
                Control("call", "Call the number that sent it", symbol: "phone", correction: "That reaches the sender again. You already checked by your own route."),
            ]))
        let steps: [Step] = switch v.flow {
        case 1: [route, open, find, status, notice]
        case 2: [notice, route, open, find, status, decide]
        default: [notice, route, open, find, status]
        }
        return Rehearsal(scenario: .deliveryMessage, variation: v, brand: brand,
                         introduction: "A message arrives about a parcel. You will find out for yourself whether it needs anything from you.",
                         closing: "You checked by a route you chose. That works for any message, from anyone, whether or not it turns out to be genuine.",
                         steps: steps)
    }

    // MARK: Video call

    private static func videoCall(_ v: Variation) -> Rehearsal {
        let start = Step("start", .findTheStart, .launcher,
            goal: "You would like to see your daughter Rosa. Begin a video call.",
            hint: "Look for the choice that lets you see each other, not only hear.",
            heading: "Stay in touch",
            controls: v.arranged([
                Control("video", pick(["Video call", "Call with video", "Face to face"], v.wording), symbol: "video", goal: true),
                Control("voice", pick(["Voice call", "Phone call", "Audio only"], v.wording), symbol: "phone",
                        correction: "That is sound only. You would like to see Rosa too."),
                Control("message", "Write a message", symbol: "message", correction: "That sends words. You would like to see Rosa."),
            ]))
        let person = Step("person", .choosePerson, .list,
            goal: "Choose your daughter, Rosa.",
            hint: "Read the small words under each name.",
            heading: pick(["Who would you like to call?", "Contacts", "Choose a person"], v.wording),
            controls: v.arranged([
                Control("rosa", "Rosa", detail: "Daughter", symbol: "person.crop.circle", goal: true),
                Control("rosalind", "Rosalind", detail: "Book club", symbol: "person.crop.circle",
                        correction: "That is Rosalind from book club. Look for the word Daughter."),
                Control("ravi", "Ravi", detail: "Neighbor", symbol: "person.crop.circle", correction: "That is Ravi. You are looking for Rosa."),
            ]))
        func callControls(_ goal: String) -> [Control] {
            v.arranged([
                Control("mic", pick(["Turn on microphone", "Unmute", "Sound on"], v.wording), symbol: "mic", goal: goal == "mic",
                        correction: "That is for sound. Look at what is needed right now."),
                Control("camera", pick(["Turn on camera", "Start video", "Show my picture"], v.wording), symbol: "video", goal: goal == "camera",
                        correction: "That is for your picture. Look at what is needed right now."),
                Control("end", pick(["End call", "Leave", "Hang up"], v.wording), symbol: "phone.down", goal: goal == "end",
                        correction: "That ends the call. You can use it whenever you are finished."),
            ])
        }
        let mic = Step("mic", .controlCall, .call, goal: "Rosa says, “I can see the call, but I can’t hear you.”",
                       hint: "She cannot hear you, so find the control for sound and turn it on.", heading: "Rosa", controls: callControls("mic"))
        let camera = Step("camera", .controlCall, .call, goal: "Rosa says, “I’d love to see your face.”",
                          hint: "She cannot see you, so find the control for your picture and turn it on.", heading: "Rosa", controls: callControls("camera"))
        let end = Step("end", .controlCall, .call, goal: "You have both said goodbye. Finish the call.",
                       hint: "Look for the control that ends the call.", heading: "Rosa", controls: callControls("end"))
        let middle: [Step] = switch v.flow {
        case 1: [camera, mic]
        case 2: [mic]
        default: [mic, camera]
        }
        return Rehearsal(scenario: .videoCall, variation: v, brand: pick(["Kinline", "Larkcall", "Porchlight"], v.brand),
                         introduction: "Your daughter Rosa is at home this evening. You will call her and sort out the sound and picture.",
                         closing: "When something is missing from a call, ask what the other person needs: sound or picture. Then find that control.",
                         steps: [start, person] + middle + [end])
    }

    // MARK: Pay a bill

    private static func payBill(_ v: Variation) -> Rehearsal {
        let slip = showsSlip(v)
        let start = Step("start", .findTheStart, .launcher,
            goal: "Your paper water bill has arrived. Find where to pay bills.",
            hint: "Look for the word for something a company asks you to pay.",
            heading: "What would you like to do?",
            controls: v.arranged([
                Control("bills", pick(["Bills", "Pay a bill", "Invoices"], v.wording), symbol: "doc.text", goal: true),
                Control("people", "Pay a friend", symbol: "person.2", correction: "That is for paying a person. This is a company's bill."),
                Control("savings", "Savings", symbol: "leaf", correction: "That is for your own savings. You want to pay a bill."),
            ]))
        let company = Step("company", .findInformation, .list,
            goal: "Your bill is from Brookmoor Water.",
            hint: "Find the same company name that is printed on your paper bill.",
            heading: pick(["Your bills", "Companies", "Choose a bill"], v.wording),
            controls: v.arranged([
                Control("water", "Brookmoor Water", detail: "Customer 5530", symbol: "drop", goal: true),
                Control("power", "Brookmoor Power", detail: "Customer 8112", symbol: "bolt",
                        correction: "That is the electricity company. Your paper bill is for water."),
                Control("phone", "Finchley Telecom", detail: "Customer 4407", symbol: "phone",
                        correction: "That is the telephone company. Your paper bill is for water."),
            ]))
        let amount = Step("amount", .enterAmount, .keypad, stakes: .high,
            goal: "Your paper bill says 48 dollars.",
            hint: "Tap the digits one at a time, then continue. You can erase a digit at any time.",
            heading: "Amount", amount: 48,
            controls: [Control("next", pick(["Next", "Continue", "Done"], v.wording), goal: true,
                               correction: "Compare the amount with the 48 dollars on your paper bill, then try again.")])
        let when = Step("when", .readInstruction, .list,
            goal: "The bill is due on the 20th. You would like to pay on that day, not today.",
            hint: "Read each choice to the end. One of them waits until the due date.",
            heading: "When should this be paid?",
            controls: v.arranged([
                Control("due", "On the due date, the 20th", symbol: "calendar", goal: true),
                Control("today", "Today", symbol: "clock", correction: "That pays right away. You would like to wait until the 20th."),
                Control("monthly", "Every month", symbol: "repeat", correction: "That sets up repeated payments. This is for one bill."),
            ]))
        func facts(_ customer: String) -> [Fact] {
            [Fact("To", "Brookmoor Water"), Fact("Customer number", customer), Fact("Amount", "$48")]
        }
        let review = Step("review", .checkDetails, .review, stakes: .high,
            goal: "Compare this with your paper bill: Brookmoor Water, customer 5530, $48.",
            hint: "Read each line slowly: the company, the customer number, and the amount.",
            heading: "Check the details", facts: facts(slip ? "5503" : "5530"),
            controls: v.arranged(reviewControls(slip: slip, differs: "One line is different from your paper bill. Look at the customer number once more.")))
        let confirm = Step("confirm", .confirmDeliberately, .review, stakes: .high,
            goal: slip ? "The customer number is now corrected. Finish paying the bill." : "Finish paying the bill.",
            hint: "Find the button that pays the bill. Tap it when you feel ready.",
            heading: "Ready when you are", facts: facts("5530"),
            controls: v.arranged(confirmControls(
                Control("pay", pick(["Pay $48", "Pay this bill", "Confirm payment"], v.wording), symbol: "checkmark", goal: true))))
        let middle: [Step] = switch v.flow {
        case 1: [amount, company]
        case 2: [company, amount, when]
        default: [company, amount]
        }
        return Rehearsal(scenario: .payBill, variation: v, brand: pick(["Quillmere Bank", "Tansy Money", "Ostrel Savings"], v.brand),
                         introduction: "A paper bill for water has arrived. You will pay it from the app.",
                         closing: "The water bill is paid. You compared the screen with the paper first, which is the part that matters.",
                         steps: [start] + middle + [review, confirm])
    }

    // MARK: Unfamiliar screen

    private static func unfamiliarScreen(_ v: Variation) -> Rehearsal {
        struct Prompt { var heading, body, asks, wrongA, wrongB, later, always, now: String }
        let p: Prompt = switch v.wording {
        case 1: Prompt(heading: "Storage almost full", body: "Fernleaf Notes can remove old files to make space.",
                       asks: "Permission to remove old files", wrongA: "Payment for more space", wrongB: "Your password",
                       later: "Show me the files first", always: "Always remove old files", now: "Remove them all now")
        case 2: Prompt(heading: "A new version is ready", body: "Fernleaf Notes would like to update and restart.",
                       asks: "Permission to update and restart", wrongA: "Your opinion of the app", wrongB: "Payment for an update",
                       later: "Later", always: "Always update without asking", now: "Restart now")
        default: Prompt(heading: "Use your location?", body: "Fernleaf Notes would like to know where you are.",
                        asks: "Permission to know where you are", wrongA: "Your address for a delivery", wrongB: "Payment for maps",
                        later: "Not now", always: "Always allow", now: "Allow and share with others")
        }
        let facts = [Fact(p.heading, p.body)]
        let reread = "The screen does not mention that. Read the sentence under the title again."
        let read = Step("read", .readInstruction, .dialog,
            goal: "A screen you have not seen before appears. What is it asking for?",
            hint: "Read the sentence under the title. What would the app be allowed to do?",
            heading: p.heading, facts: facts,
            controls: v.arranged([
                Control("asks", p.asks, goal: true),
                Control("wrongA", p.wrongA, correction: reread),
                Control("wrongB", p.wrongB, correction: reread),
            ]))
        let choose = Step("choose", .preferReversible, .dialog, stakes: .high,
            goal: "You are not sure yet. Choose the answer that is easiest to change later.",
            hint: "One answer lets you decide another time. Nothing is lost by waiting.",
            heading: p.heading, facts: facts,
            controls: v.arranged([
                Control("later", p.later, goal: true),
                Control("always", p.always, correction: "That one is harder to undo. Look for an answer that lets you wait."),
                Control("now", p.now, correction: "That agrees to something right away. Look for an answer that lets you wait."),
            ]))
        let change = Step("change", .findInformation, .launcher,
            goal: "Later you change your mind. Where would you look to change what an app may do?",
            hint: "One of these is for adjusting how the phone and its apps behave.",
            heading: "Home",
            controls: v.arranged([
                Control("settings", "Settings", symbol: "gearshape", goal: true),
                Control("photos", "Photos", symbol: "photo", correction: "Those are your pictures. Look for the place that adjusts how apps behave."),
                Control("messages", "Messages", symbol: "message", correction: "Those are your messages. Look for the place that adjusts how apps behave."),
            ]))
        return Rehearsal(scenario: .unfamiliarScreen, variation: v, brand: "Fernleaf Notes",
                         introduction: "An app shows a screen you have never seen. You will work out what it wants, and keep your options open.",
                         closing: "Two questions fit any new screen: What is it asking for? Can I change this later?",
                         steps: v.flow == 1 ? [read, change, choose] : [read, choose, change])
    }

    // MARK: Message drill

    /// Balanced on purpose: half deserve an extra check, half are everyday
    /// messages, and some everyday ones mention money, bills, or waiting.
    public static let messages: [ScamMessage] = [
        .init("m01", from: "Unknown number", "Hi Grandma, I dropped my phone and this is my new number. I need $400 for rent today. Please don't tell Dad.", deservesCheck: true),
        .init("m02", from: "Quillmere Bank", "Your account has been locked. Verify your identity within 30 minutes: quillmere-secure.example", deservesCheck: true),
        .init("m03", from: "Unknown number", "This is the tax office. You owe $612. Pay with gift cards today to avoid arrest.", deservesCheck: true),
        .init("m04", from: "Tansy Money", "We are sending you a 6-digit code. Reply with the code to cancel a $900 payment.", deservesCheck: true),
        .init("m05", from: "Larkpost", "Your parcel will be returned to sender. Pay the $2 customs fee: larkpost-fees.example", deservesCheck: true),
        .init("m06", from: "Prize Desk", "Congratulations, you have won a garden set. Claim your prize before midnight at prizes.example", deservesCheck: true),
        .init("m07", from: "Tech Support", "This is the security team. Your phone has a virus. Call immediately and keep this between us.", deservesCheck: true),
        .init("m08", from: "Finchley Telecom", "Final notice: your line will be disconnected. Update your card details at finchley-pay.example", deservesCheck: true),
        .init("m09", from: "Rosa", "Running ten minutes late. Put the kettle on!", deservesCheck: false),
        .init("m10", from: "Larkpost", "Order 3052 was delivered to your front porch at 2:15.", deservesCheck: false),
        .init("m11", from: "Maya", "Thanks for lunch! No rush on the $25, whenever you see me next.", deservesCheck: false),
        .init("m12", from: "Dr. Osei's office", "Reminder: you have an appointment on Tuesday at 10:30. No reply needed.", deservesCheck: false),
        .init("m13", from: "Brookmoor Water", "Your monthly bill is ready. You can see it in our app or wait for the paper copy.", deservesCheck: false),
        .init("m14", from: "Library", "The book you reserved is ready. We will hold it until Friday.", deservesCheck: false),
        .init("m15", from: "Ravi", "Can I borrow your ladder this weekend? Happy to bring it back on Sunday.", deservesCheck: false),
        .init("m16", from: "Book club", "We are meeting at Rosalind's house on Thursday. Bring a snack if you like.", deservesCheck: false),
    ]

    /// A balanced, shuffled selection.
    public static func drill(count: Int, seed: UInt64) -> [ScamMessage] {
        var rng = SeededGenerator(seed: seed)
        let half = max(1, count / 2)
        let a = messages.filter(\.deservesCheck).shuffled(using: &rng).prefix(half)
        let b = messages.filter { !$0.deservesCheck }.shuffled(using: &rng).prefix(half)
        return (a + b).shuffled(using: &rng)
    }
}

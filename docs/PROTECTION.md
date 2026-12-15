# Protection from scams: research, design and evidence

AEGIS began as a place to rehearse phone tasks with help that withdraws. This document records why protection from real scams is now its first purpose, what it does, what it deliberately does not do, and how well it works on outside data.

## The moment this addresses

A message asking for a small delivery fee can arrive while someone really is waiting for a parcel. AEGIS gives the reader a way to pause, see the exact amount and pressure words, then choose a separate contact route. The starting point is a message the person selects. This prototype does not monitor calls, authenticate senders or replace platform filtering.

## What AEGIS does differently

1. **It explains instead of judging.** Every point of concern comes from a sign shown to the person with the words that caused it. Tapping a sign marks those words in the message. There is no hidden model and no "safe" answer. The lowest level says that no familiar signs were found and that this does not prove who sent the message. A test enforces that wording.
2. **It reads links without opening them.** A short list of common endings helps estimate which part of an address to emphasize. It cannot verify ownership, resolve redirects or cover every suffix. For `apple.com.account-help.top`, AEGIS shows `apple.com.` faintly and **account-help.top** in bold. It names borrowed and lookalike names, letters from other alphabets, hidden destinations after an `@`, raw numeric addresses and shorteners. Nothing is fetched, so no site learns that it was checked.
3. **It is entirely on the device.** Pasted text and screenshots are read on the iPhone. Text recognition uses Vision. Nothing is uploaded, and the copy is cleared when the person leaves the screen.
4. **It connects to a trusted person.** The person can review a saved name and number and cancel before a call or text. Only the number goes to the system. No message, code, link or screenshot is attached. AEGIS stores the name and number on the device and never contacts anyone by itself.
5. **It helps after a mistake.** Recovery covers eight situations, from "someone is calling me right now" to "I paid with gift cards". Each is a short list of steps the person can tick off or hear read aloud. The steps never promise that money comes back. They warn that people who offer to recover money for a fee are often part of the same trick.
6. **It turns a scare into practice.** Every check offers the matching rehearsal. The adaptive engine then teaches the habit of checking by a route you choose, on varied fictional screens. Transfer to real tasks remains an open research question.
7. **It points to the iPhone's own protection.** A short guide explains Screen Unknown Senders, Filter Spam, Screen Unknown Callers and Stolen Device Protection, and how to report junk.

## What iOS allows, and what AEGIS does not attempt

- **Reading messages or calls.** Apps cannot read the Messages inbox or listen to calls. AEGIS only sees what the person types, pastes or chooses as a screenshot, and it says so.
- **Message filter extension.** iOS lets one app at a time classify SMS and MMS messages from unknown senders, never iMessage or contacts. Since iOS 26, the system's own spam filter is on by default. According to Apple engineers on the developer forums, the system also remembers how a conversation was classified. A second filter would add little and could hide genuine messages. It would also give the person no explanation, which is the part AEGIS exists for. AEGIS therefore does not ship one, and it guides people to Apple's filters. The checker is a pure Swift function, so a filter extension could reuse it if field evidence justified one.
- **Caller identification.** A call directory extension needs a maintained list of numbers. Apple's live caller ID lookup needs a server with homomorphic encryption. AEGIS has neither, and an invented list would be worse than none. Call Screening, built into iOS 26, is the better tool, and the guide explains it.
- **Network checks of links.** Looking up an address online would reveal it to a third party and could confirm to a sender that the message was opened. AEGIS reads only the text.

## How the checker scores

| Sign | Weight |
|---|---|
| Hurry, link, number to call, claims of identity, something for nothing | 1 |
| Money, secrecy, threats | 2 |
| Codes or passwords, remote access, a borrowed, lookalike, disguised, hidden or numeric address | 3 |

The scores of all signs found are summed. Only the strongest address sign counts. A total of 0 shows *No familiar warning signs*, 1–2 *Worth a second look*, 3–5 *Strong warning signs* and 6 or more *Stop and check first*. Weights and thresholds are design choices fixed before the held-out measurement below. They are not fitted probabilities.

## Measured on outside data

`aegis-bench protection` runs the checker on two public, labelled SMS corpora (both CC BY 4.0, not stored in this repository). The rules were revised while reading messages from the **even rows** of the Mishra–Soni set only. Its **odd rows** were not read before this measurement. The UCI corpus was used only to measure.

<!-- table:protection -->

| Corpus | Messages | Worth a second look or higher | Strong or higher |
|---|---|---|---|
| Mishra–Soni held out: smishing | 331 | 309 (93.4%) | 46 (13.9%) |
| Mishra–Soni held out: spam | 240 | 164 (68.3%) | 1 (0.4%) |
| Mishra–Soni held out: ordinary | 2,414 | 40 (1.7%) | 3 (0.1%) |
| UCI: spam | 747 | 583 (78.0%) | 46 (6.2%) |
| UCI: ordinary | 4,827 | 64 (1.3%) | 8 (0.2%) |
| Mishra–Soni tuning half: smishing | 307 | 288 (93.8%) | 53 (17.3%) |
| Mishra–Soni tuning half: ordinary | 2,430 | 34 (1.4%) | 2 (0.1%) |

<!-- end -->

### Overlap sensitivity

The original split reserved odd row indices, counting from zero. An exact decoded-text comparison found 10 of the 2,985 reserved rows in the tuning data, including eight smishing and two ordinary messages. After excluding these matches, **301 of 323** smishing messages reached at least the second level (93.2%). **46 of 323** reached strong (14.2%). The remaining 22 received the lowest level. Of 2,412 ordinary messages, 40 reached the second level (1.7%) and three reached strong. The 240 spam rows were unchanged.

Across the full Mishra–Soni data, 4,774 of 5,971 rows match a UCI text. The two sources cannot count as independent replications. These are per-row counts. Removing exact matches does not remove near duplicates, related templates or possible label error. The corpus replay compares every aggregate with the reference except elapsed time. It releases no raw messages.

Before this work, the six original wording cues marked 37.5% of UCI spam and 1.2% of UCI ordinary messages (revision `1188bf8`). The new cues for numbers to call and offers of something for nothing account for most of the gain.

What these numbers do and do not show:

- Both corpora are old, English and largely from the UK, Singapore and India. Modern delivery, toll and bank-impersonation texts are under-represented, and the link signs rarely fire on them: at most about 2% of messages in any class. The address checks are covered by unit tests on constructed examples, not by field data.
- *Worth a second look* is meant to be common for anything that asks you to act. It still marks about one ordinary message in 60. *Strong* is rare on ordinary messages, but it also misses most smishing. A person should never read a low level as reassurance, and the app says so on every result.
- Checking one message took about 0.1 ms on the Windows development host (`microsecondsPerMessage` in `docs/results/protection.json`).

To reproduce, download the UCI SMS Spam Collection and `Dataset_5971.csv`, then run `aegis-bench protection SMSSpamCollection Dataset_5971.csv protection.json`.

## Not yet established

- Whether older adults understand and act on the explanations. No participant has used AEGIS.
- How the checker behaves on current messages in other countries and languages.
- Whether the recovery steps match each country's reporting routes. The steps are deliberately general. Local procedures vary by country, carrier and payment provider.

## Sources

- [Apple guidance on suspicious messages](https://support.apple.com/en-us/102568) and [Apple SMS URL scheme](https://developer.apple.com/library/archive/featuredarticles/iPhoneURLScheme_Reference/SMSLinks/SMSLinks.html)
- [FTC recovery by payment type](https://consumer.ftc.gov/articles/what-do-if-you-were-scammed)
- [UCI collection](https://archive.ics.uci.edu/dataset/228/sms+spam+collection) and [Mishra and Soni dataset](https://doi.org/10.17632/f45bkkt8pr.1)

- Apple Support, [View conversations from unknown senders in Messages](https://support.apple.com/125068), and [View and recover spam messages](https://support.apple.com/124159)
- Apple Newsroom, [Apple helps safeguard users from scams and fraud](https://www.apple.com/sg/newsroom/2025/10/apple-helps-safeguard-users-from-scams-and-fraud-while-protecting-personal-data/)
- Apple Developer, [SMS and MMS message filtering](https://developer.apple.com/documentation/identitylookup/sms-and-mms-message-filtering), and [WWDC17 session 249](https://developer.apple.com/videos/play/wwdc2017/249)
- KSL, [We tested 4 popular scam-detection apps](https://www.ksl.com/article/51440941)
- Norton, [Genie scam detector](https://us.norton.com/products/genie-scam-detector), and Malwarebytes, [Best scam detection tools](https://www.malwarebytes.com/solutions/best-scam-detection-tools)
- Almeida, Gómez Hidalgo and Yamakami (2011), SMS Spam Collection, UCI Machine Learning Repository
- Mishra and Soni (2022), SMS Phishing Dataset for Machine Learning and Pattern Recognition, Mendeley Data, doi:10.17632/f45bkkt8pr.1

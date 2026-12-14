# Privacy report

| Question | Answer | How to check |
|---|---|---|
| Does AEGIS use the network? | No | No networking code. The Mac app is sandboxed without a network entitlement, so the system would block it |
| Does it have an account, analytics, or advertising? | No | No third-party code |
| What is stored? | Practice history, skill estimates, touch spread, settings | `AppModel.swift`, one SwiftData record |
| Where? | The app's own container on the device. It may be included in the person's own device backup | |
| Are imported messages stored? | No. Text and picture are dropped when the page closes | `MessageCheckView` |
| Can it see other apps, real messages, or accounts? | No. iOS does not allow it, and AEGIS does not ask | No usage-description keys |
| Does it ask for photo access? | No. The system picker hands over only the chosen picture | |
| Can everything be deleted? | Yes: Settings, Forget everything | `eraseEverything()` |

## What the data could reveal

Practice history could suggest that someone finds phones difficult, and touch spread could hint at a tremor. Both are sensitive. They never leave the device, are not shown to relatives, and are never described in health terms.

## Accepted risks

- Anyone holding the unlocked device can open the progress page.
- Deleting removes the record from the app. It does not reach into older device backups.

## Fictional content

All people, companies, accounts, and messages are invented. Web addresses use the reserved `.example` ending, which cannot lead to a real site.

# Privacy and offline behavior

## Data flow

The five rehearsals, story, message examples, cue rules, color assets, engine and instructions are bundled locally. The app code imports Apple frameworks only. There is no app account, server, generative model, payment integration, advertising or analytics SDK. The Mac target enables App Sandbox. Source inspection found no app network entitlement or direct network request. These are source findings. No packet capture or complete airplane-mode session has been performed.

| Information | Where it goes | How long it remains |
|---|---|---|
| Skill beliefs, practice records, layouts, pace, up to 60 recent vertical tap offsets on compact iOS controls, drill answers as counts and preferences | Two JSON values in one SwiftData record with CloudKit disabled | Until erased or the app’s container is removed. Device backups may contain older copies |
| Asha’s practice | A separate learner in the story view | During that visit. The story does not add to the personal progress history |
| Pasted or typed message | View state, local language recognition and cue matching | Clear or leave the view. The results screen removes the input controls but keeps the original text available for editing. Editing discards stale results. The detector bounds the first 5,000 characters and 20,000 Unicode scalars. The view and spoken summary disclose truncation and the eight-address limit |
| Chosen screenshot | System Photos picker, image data and local Vision recognition | The view cancels pending work when dismissed. AEGIS does not save the image, recognized text or quotes |
| Links found in a message | Read as text only. AEGIS never opens, resolves or looks up an address, so no website or service learns it was checked | As for the message |
| Trusted people (name and phone number, up to three) | Inside the preferences value of the saved record | Until removed or erased. The person reviews the name and number, then chooses whether to continue. AEGIS supplies only the saved number in `tel:` or `sms:`. No checked content or image is attached. Phone or Messages manages the call, composition, history and any carrier charges |
| Ticked recovery and protection steps | View state | Until the person leaves that screen |
| Spoken prompts | Local speech synthesis or accessibility announcements | No app audio recording or speech history. The result summary omits the pasted words and addresses. VoiceOver can still read text the person navigates to |
| App Intent | A selected practice scenario | Routes into practice. OS-level Shortcut use may be recorded by the system |

The rehearsal never sends money or contacts anyone. The message checker highlights patterns and offers an independent way to check. A lack of cues cannot establish who sent a message.

## Boundaries

- AEGIS never reads the clipboard automatically. The Paste button is the system's secure paste control: the person taps it, and only then is text handed over. The keyboard, clipboard, system screenshots, app-switcher snapshots and Photos library are outside its storage controls. An iCloud-only image might need a network connection to load. Use the bundled story or locally available text offline.
- Stopping clears no earlier evidence. **Settings → Forget everything** deletes saved practice and resets preferences after the store confirms success. Other open windows invalidate stale practice saves. Failure produces a warning. If decoding fails, practice can continue in memory without replacing the unreadable record.
- Someone holding an unlocked device may see progress, and practice or touch patterns can be sensitive. Erasure does not remove backups, prior system copies or user-owned source messages. No secure-memory erasure guarantee is made.
- Automated UI tests use an in-memory store, invented input and no automatic speech. During UI tests the scroll views expose their position and range in points through automation identifiers. These identifiers contain no message content. CI exports logs and selected screenshots. Never supply private messages to these tests. AEGIS has no code to transmit personal practice history to CI.

## Browser preview

The separate preview uses the local checker and rules scripts. Its field and current result are cleared on Clear or page exit. Use fictional data. Browser extensions, clipboard history, page snapshots and system services remain outside this control. The preview never launches calls, Messages or links in checked content.

## Checks still needed

On a clean device, disable networking, relaunch twice, practice, change settings, enter and clear fictional text, select a local screenshot, cancel recognition and try an unavailable photo. Erase while another Mac window is practicing, relaunch and check for an empty history. Exercise store failure and failed erasure. Inspect the signed app’s actual entitlements and observe network activity during these paths.

import SwiftUI

/// Connects the engine to time, voice, and touch for one rehearsal.
@MainActor
@Observable
final class RehearsalModel {
    private(set) var session: RehearsalSession
    /// Calm explanation after a tap that was not the goal.
    private(set) var note: String?
    /// Counts right and not-yet taps, to trigger haptics.
    private(set) var confirmations = 0
    private(set) var corrections = 0

    var isActive = true {
        didSet { if !isActive { voice.stop() } }
    }
    var voiceOverIsRunning = false {
        didSet { if voiceOverIsRunning { voice.stop() } }
    }

    private let preferences: Preferences
    private let voice: Voice
    /// Seconds of attentive time: paused while speaking or in the background.
    private var clock: TimeInterval = 0

    init(_ scenario: ScenarioID, variation: Variation, learner: Learner, preferences: Preferences, voice: Voice,
         opening: Opening? = nil, only: Set<String>? = nil) {
        self.preferences = preferences
        self.voice = voice
        session = RehearsalSession(scenario, variation: variation, learner: learner, now: 0, date: .now,
                                   paceMultiplier: preferences.paceMultiplier,
                                   opening: opening ?? preferences.opening, only: only)
    }

    var step: Step { session.step }
    var showsHint: Bool { session.delivered >= .spoken }

    /// The control that visible help points to.
    var helpTarget: String? {
        guard !session.isFinished, session.delivered >= .highlight else { return nil }
        if step.kind == .keypad {
            if session.entryNeedsErasing { return "erase" }
            if let digit = session.nextDigit { return "key\(digit)" }
        }
        return step.goalControl?.id
    }

    var isDemonstrating: Bool { session.delivered == .demonstration }

    /// Runs until the rehearsal ends or its view disappears.
    func run() async {
        announceGoal()
        var last = ContinuousClock.now
        while !Task.isCancelled, !session.isFinished {
            do { try await Task.sleep(for: .milliseconds(200)) }
            catch { return }
            let now = ContinuousClock.now
            let passed = Double((now - last).components.attoseconds) * 1e-18 + Double((now - last).components.seconds)
            last = now
            guard !Task.isCancelled, isActive, !voice.isSpeaking else { continue }
            clock += min(passed, 0.5)
            // Publish only real changes, so the screen does not redraw on every tick.
            var next = session
            let delivered = next.tick(clock)
            guard delivered != nil || next.isOfferingHint != session.isOfferingHint else { continue }
            session = next
            if delivered != nil { say(step.hint) }
        }
    }

    func choose(_ id: String) {
        switch session.choose(id, clock) {
        case .advanced:
            note = nil
            confirmations += 1
            announceGoal()
        case .finished:
            note = nil
            confirmations += 1
            voice.stop()
        case .tryAgain(let text):
            let repeated = note == text
            note = text
            corrections += 1
            // A new correction receives focus. Repeat an unchanged one explicitly.
            if !voiceOverIsRunning || repeated { say(text) }
        case .ignored:
            break
        }
    }

    func type(_ digit: Int) {
        let previous = session.entry
        session.type(digit, clock)
        if previous != session.entry { note = nil }
    }

    func erase() {
        session.erase(clock)
        if !session.entryNeedsErasing { note = nil }
    }

    func askForHelp() {
        session.requestHelp(clock)
        note = nil
        say(step.hint)
    }

    func stop() {
        session.stop()
        voice.stop()
    }

    func repeatGoal() {
        session.noteActivity(clock)
        say(step.goal, always: true)
    }

    func recordTouch(dx: Double, dy: Double) {
        session.recordTouch(.init(dx: dx, dy: dy))
    }

    private func announceGoal() { say(step.goal) }

    private func say(_ text: String, always: Bool = false) {
        guard isActive else { return }
        if voiceOverIsRunning {
            // One voice at a time: VoiceOver speaks, AEGIS stays silent.
            AccessibilityNotification.Announcement(text).post()
        } else if preferences.readsAloud || always {
            voice.say(text, rate: preferences.speechRate)
        }
    }
}

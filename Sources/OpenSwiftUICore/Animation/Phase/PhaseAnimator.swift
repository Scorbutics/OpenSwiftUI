//
//  PhaseAnimator.swift
//  OpenSwiftUICore
//
//  Status: OpenSwiftUI's own, from the public interface and documentation.
//
//  Not reproduced: on iOS (motu's lab, iPhone and iPad simulators) an animator triggered as its view
//  appears, with a linear or ease curve, can stay at its second phase until triggered again. It is a race
//  and no rule: in one capture (50570961671) animators put in later stayed there on the iPad and went
//  through on the iPhone. UIKit's animations, which the lab turns off, are not the cause.

// MARK: - PhaseAnimator

/// A container that animates its content by automatically cycling through a collection of phases
/// that you provide, each defining a discrete step within an animation.
@available(OpenSwiftUI_v5_0, *)
public struct PhaseAnimator<Phase, Content>: View where Phase: Equatable, Content: View {
    /// A value of any type, observed for changes.
    private struct Trigger: Equatable {
        var value: any Equatable

        static func == (lhs: Trigger, rhs: Trigger) -> Bool {
            func isEqual<T>(_ value: T) -> Bool where T: Equatable { (rhs.value as? T) == value }
            return isEqual(lhs.value)
        }
    }

    private var phases: [Phase]
    private var trigger: Trigger?
    private var content: (Phase) -> Content
    private var animation: (Phase) -> Animation?

    /// Which phase is shown.
    @State private var index = 0
    /// Which animation is under way: one that a newer replaced leads nowhere when it completes.
    @State private var step = 0
    /// The last animation that completed and has a phase after it.
    @State private var completed = 0

    /// Cycles through a sequence of phases in response to changes in a value.
    ///
    /// When the trigger changes, the animator goes through every phase and ends at the first.
    ///
    /// - Parameters:
    ///   - phases: Phases defining the states that will be cycled through. If the sequence is
    ///     empty, nothing is shown.
    ///   - trigger: A value to observe for changes.
    ///   - content: A view builder closure that takes the current phase.
    ///   - animation: A closure that takes the phase about to be shown and returns the animation to
    ///     use on the way to it. With `nil`, the change is not animated.
    public init(
        _ phases: some Sequence<Phase>,
        trigger: some Equatable,
        @ViewBuilder content: @escaping (Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) {
        self.phases = Array(phases)
        self.trigger = Trigger(value: trigger)
        self.content = content
        self.animation = animation
    }

    /// Cycles through a sequence of phases continuously, from when the view appears.
    ///
    /// - Parameters:
    ///   - phases: Phases defining the states that will be cycled through. If the sequence is
    ///     empty, nothing is shown.
    ///   - content: A view builder closure that takes the current phase.
    ///   - animation: A closure that takes the phase about to be shown and returns the animation to
    ///     use on the way to it. With `nil`, the change is not animated.
    public init(
        _ phases: some Sequence<Phase>,
        @ViewBuilder content: @escaping (Phase) -> Content,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) {
        self.phases = Array(phases)
        trigger = nil
        self.content = content
        self.animation = animation
    }

    public var body: some View {
        shown
            // Triggered on the way, it starts over: the second phase is asked for again (iOS).
            .onChange(of: trigger) { go(from: 0) }
            // Through the graph rather than from the completion itself: phases that take no time
            // leave room for a frame, and the next is chosen among the phases of that moment.
            .onChange(of: completed) { go(from: index) }
            .modifier(_AppearanceActionModifier(appear: { if trigger == nil { go(from: 0) } }, disappear: nil))
    }

    @ViewBuilder
    private var shown: some View {
        if !phases.isEmpty {
            content(phases[index < phases.count ? index : 0])
        }
    }

    /// Goes to the phase after the one at `index`.
    private func go(from index: Int) {
        guard phases.count > 1 else { return }
        let next = index + 1 < phases.count ? index + 1 : 0
        let step = step + 1
        var transaction = Transaction()
        transaction.animation = animation(phases[next])
        transaction.addAnimationLogicalListener {
            Update.enqueueAction(reason: nil) {
                // A triggered animator rests once back at its first phase.
                guard self.step == step, trigger == nil || next != 0 else { return }
                completed = step
            }
        }
        self.step = step
        withTransaction(transaction) { self.index = next }
    }
}

@available(*, unavailable)
extension PhaseAnimator: Sendable {}

// MARK: - View + phaseAnimator

@available(OpenSwiftUI_v5_0, *)
extension View {
    /// Cycles through the given phases when the trigger value changes, updating the view using the
    /// modifiers you apply in `content`.
    ///
    /// - Parameters:
    ///   - phases: Phases defining the states that will be cycled through.
    ///   - trigger: A value to observe for changes.
    ///   - content: A view builder closure that takes two parameters: a proxy value representing
    ///     the modified view, and the current phase.
    ///   - animation: A closure that takes the phase about to be shown and returns the animation to
    ///     use on the way to it. With `nil`, the change is not animated.
    nonisolated public func phaseAnimator<Phase>(
        _ phases: some Sequence<Phase>,
        trigger: some Equatable,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) -> some View where Phase: Equatable {
        modifier(AnimatorModifier(base: Self.self, animator: PhaseAnimator(
            phases,
            trigger: trigger,
            content: { content(PlaceholderContentView<Self>(), $0) },
            animation: animation
        )))
    }

    /// Cycles through the given phases continuously, updating the content using the modifiers you
    /// apply in `content`.
    ///
    /// - Parameters:
    ///   - phases: Phases defining the states that will be cycled through.
    ///   - content: A view builder closure that takes two parameters: a proxy value representing
    ///     the modified view, and the current phase.
    ///   - animation: A closure that takes the phase about to be shown and returns the animation to
    ///     use on the way to it. With `nil`, the change is not animated.
    nonisolated public func phaseAnimator<Phase>(
        _ phases: some Sequence<Phase>,
        @ViewBuilder content: @escaping (PlaceholderContentView<Self>, Phase) -> some View,
        animation: @escaping (Phase) -> Animation? = { _ in .default }
    ) -> some View where Phase: Equatable {
        modifier(AnimatorModifier(base: Self.self, animator: PhaseAnimator(
            phases,
            content: { content(PlaceholderContentView<Self>(), $0) },
            animation: animation
        )))
    }
}

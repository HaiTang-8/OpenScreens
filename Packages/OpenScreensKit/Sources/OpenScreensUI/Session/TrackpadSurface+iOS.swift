#if os(iOS)
import OpenScreensCore
import QuartzCore
import UIKit

/// A touch surface that is a Mac's trackpad: the deck under the picture, and
/// the trackpad of the laptop a foldable makes when it is held half open.
///
/// It reads every finger itself and leaves the meaning to
/// ``TrackpadGestureModel``, so that what a gesture started as is what it
/// stays: two fingers that began a scroll do not start zooming as they
/// drift, and the finger left on the glass when a scroll ends moves nothing.
/// What the fingers mean goes to the canvas, which owns the pointer.
final class TrackpadSurfaceView: UIView {
    private let bridge: CanvasBridge
    private let haptics: () -> Bool
    private var model = TrackpadGestureModel()
    private var holdTimer: Timer?

    init(bridge: CanvasBridge, haptics: @escaping () -> Bool) {
        self.bridge = bridge
        self.haptics = haptics
        super.init(frame: .zero)
        isMultipleTouchEnabled = true
        isExclusiveTouch = false
        backgroundColor = .clear
        isAccessibilityElement = true
        accessibilityLabel = String(localized: "Trackpad")
        accessibilityHint = String(localized: "Drag to move the pointer. Tap to click. Use two fingers to scroll.")
    }

    convenience init(session: RemoteSession) {
        self.init(bridge: session.canvasBridge, haptics: { [weak session] in session?.hapticsEnabled ?? false })
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window == nil {
            perform(model.reset())
            holdTimer?.invalidate()
            holdTimer = nil
        }
    }

    // MARK: Touches

    private func fingers(_ touches: Set<UITouch>) -> [TrackpadTouch] {
        touches.filter { $0.type == .direct }.map {
            TrackpadTouch(id: ObjectIdentifier($0).hashValue, location: $0.location(in: self))
        }
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let began = fingers(touches)
        guard !began.isEmpty else { return }
        bridge.noteWorkOnRemoteScreen()
        perform(model.touchesBegan(began, at: event?.timestamp ?? CACurrentMediaTime()))
        scheduleHold()
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let moved = fingers(touches)
        guard !moved.isEmpty else { return }
        perform(model.touchesMoved(moved, at: event?.timestamp ?? CACurrentMediaTime()))
        scheduleHold()
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        let ended = fingers(touches).map(\.id)
        guard !ended.isEmpty else { return }
        perform(model.touchesEnded(ended, at: event?.timestamp ?? CACurrentMediaTime()))
        scheduleHold()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        let cancelled = fingers(touches).map(\.id)
        guard !cancelled.isEmpty else { return }
        perform(model.touchesCancelled(cancelled, at: event?.timestamp ?? CACurrentMediaTime()))
        scheduleHold()
    }

    /// A press held still becomes a drag when its time is up, whether or not
    /// a touch is reported then.
    private func scheduleHold() {
        holdTimer?.invalidate()
        holdTimer = nil
        guard let deadline = model.holdDeadline else { return }
        let delay = max(0, deadline - CACurrentMediaTime())
        holdTimer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.perform(self.model.tick(at: max(deadline, CACurrentMediaTime())))
            }
        }
    }

    // MARK: Actions

    private func perform(_ actions: [TrackpadAction]) {
        for action in actions {
            switch action {
            case .move(let delta, let interval):
                bridge.deckMoved(by: delta, interval: interval)
            case .click(.left):
                bridge.deckClicked(.left)
            case .click(.right):
                haptic()
                bridge.deckClicked(.right)
            case .buttonDown:
                bridge.deckDrag(began: true)
            case .buttonUp:
                bridge.deckDrag(began: false)
            case .scroll(let delta, let phase, let release):
                bridge.deckScrolled(by: delta, phase: phase, releaseVelocity: release)
            case .magnify(let delta, let phase):
                bridge.deckMagnified(by: delta, phase: phase)
            case .rotate(let degrees, let phase):
                bridge.deckRotated(by: degrees, phase: phase)
            case .lookUp:
                haptic()
                bridge.deckLookUp()
            case .swipe(let fingers, let translation, let phase, let axis):
                if phase == .ended { haptic(.medium) }
                bridge.deckSwiped(fingers: fingers, translation: translation, phase: phase, axis: axis)
            }
        }
    }

    private func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        guard haptics() else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
}
#endif

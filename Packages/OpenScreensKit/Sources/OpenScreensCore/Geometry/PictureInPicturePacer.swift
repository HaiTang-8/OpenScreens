import Foundation

/// Decides when the Picture in Picture window is given a picture, and which.
///
/// A session shows a picture whenever the remote screen changes, as often as
/// the screen here can show one, and the window is handed each of them as
/// it is shown. It takes them no closer together than ``interval``. A
/// picture that comes sooner waits for its turn, and any that comes after it
/// while it waits takes its place. So the window is never more than one
/// interval behind the session, and when the remote screen goes still it
/// stops on the last picture the session showed, not on one before it.
///
/// A still screen gives the window nothing, at any rate: nothing is offered.
public struct PictureInPicturePacer<Picture> {
    /// The least time between two pictures in the window, in seconds. Zero
    /// lets every picture through as it comes.
    public var interval: TimeInterval

    /// When the window was last given a picture.
    public private(set) var lastShown: TimeInterval?
    /// The picture waiting for its turn.
    public private(set) var waiting: Picture?

    public init(interval: TimeInterval) {
        self.interval = interval
    }

    /// When the picture waiting is due, or nil when none is waiting.
    public var dueTime: TimeInterval? {
        guard waiting != nil, let lastShown else { return nil }
        return lastShown + interval
    }

    /// The session showed `picture` at `time`, in seconds on any clock that
    /// only goes forward.
    ///
    /// Returns the picture when the window is to be given it now. Otherwise
    /// it waits in place of any picture that was waiting, until
    /// ``dueTime``.
    public mutating func offer(_ picture: Picture, at time: TimeInterval) -> Picture? {
        if let lastShown, time - lastShown < interval {
            waiting = picture
            return nil
        }
        waiting = nil
        lastShown = time
        return picture
    }

    /// The picture waiting, once its turn has come at `time`, for the window
    /// to be given it now. Nil when none is waiting, or it is not yet due.
    public mutating func take(at time: TimeInterval) -> Picture? {
        guard let picture = waiting, let due = dueTime, time >= due else { return nil }
        waiting = nil
        lastShown = time
        return picture
    }

    /// Forgets the picture waiting and when the window was last given one,
    /// as it closes or stops being given pictures. The next picture offered
    /// goes through at once.
    public mutating func reset() {
        waiting = nil
        lastShown = nil
    }
}

extension PictureInPicturePacer: Sendable where Picture: Sendable {}

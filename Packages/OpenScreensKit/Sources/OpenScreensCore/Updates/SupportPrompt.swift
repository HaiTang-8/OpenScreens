import Foundation

/// When the app asks, by itself, for a star on the project's page.
///
/// The app is free, and a star is the one thing it asks for. It asks after
/// it has been of use and not before: once a few sessions have been worked
/// in, and once more, a good while later, if the answer was "not now". After that it does not ask by itself again. What is counted here is
/// counted on this device and stays on it.
public struct SupportPrompt: Codable, Equatable, Sendable {
    /// The numbers the rule goes by.
    public enum Rule {
        /// A session shorter than this was a look rather than a use.
        public static let usefulSessionLength: TimeInterval = 120
        /// Useful sessions before the question is asked, and how long after
        /// the first of them: nobody is asked in their first sitting.
        public static let sessionsBeforeAsking = 3
        public static let timeBeforeAsking: TimeInterval = 24 * 60 * 60
        /// The same for asking again after "not now".
        public static let sessionsBeforeAskingAgain = 5
        public static let timeBeforeAskingAgain: TimeInterval = 30 * 24 * 60 * 60
        /// How often the app asks by itself, at most.
        public static let timesAsked = 2
    }

    /// Useful sessions since counting last began.
    public private(set) var usefulSessions = 0
    /// When counting last began: at the first useful session, or when the
    /// question was last answered "not now".
    public private(set) var countingSince: Date?
    /// How often the question has been answered "not now".
    public private(set) var timesDeclined = 0
    /// When the link to the project's page was first followed from the app.
    public private(set) var starLinkFollowed: Date?
    /// The question is on show, and stays so until it is answered.
    public private(set) var isAsking = false

    public init() {}

    /// Whether the app still asks by itself.
    public var asksByItself: Bool {
        starLinkFollowed == nil && timesDeclined < Rule.timesAsked
    }

    /// A session was used: its user closed it while it was connected, or
    /// left the app with it open, which is how most end on a phone.
    ///
    /// - Parameter duration: How long ago it connected. A session that came
    ///   back by itself after a drop counts from its first connection, and
    ///   one that was started again counts from then.
    /// - Returns: Whether it was counted. A session is to be counted once,
    ///   and one that was too short when the app was left may still count
    ///   when it is closed.
    @discardableResult
    public mutating func sessionUsed(connectedFor duration: TimeInterval, at now: Date = .now) -> Bool {
        guard asksByItself, !isAsking, duration >= Rule.usefulSessionLength else { return false }
        usefulSessions += 1
        let since = countingSince ?? now
        countingSince = since
        let isFirstTime = timesDeclined == 0
        let sessions = isFirstTime ? Rule.sessionsBeforeAsking : Rule.sessionsBeforeAskingAgain
        let wait = isFirstTime ? Rule.timeBeforeAsking : Rule.timeBeforeAskingAgain
        if usefulSessions >= sessions, now.timeIntervalSince(since) >= wait {
            isAsking = true
        }
        return true
    }

    /// The answer was "not now".
    public mutating func decline(at now: Date = .now) {
        guard isAsking else { return }
        isAsking = false
        timesDeclined += 1
        usefulSessions = 0
        countingSince = now
    }

    /// The link to the project's page was followed, from the question or
    /// from anywhere else in the app. Whether a star was given there is not
    /// known and not looked up, and the question is not asked again.
    public mutating func followStarLink(at now: Date = .now) {
        starLinkFollowed = starLinkFollowed ?? now
        isAsking = false
    }

    // What was saved by a version that knew less is read as far as it goes.
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        usefulSessions = try values.decodeIfPresent(Int.self, forKey: .usefulSessions) ?? 0
        countingSince = try values.decodeIfPresent(Date.self, forKey: .countingSince)
        timesDeclined = try values.decodeIfPresent(Int.self, forKey: .timesDeclined) ?? 0
        starLinkFollowed = try values.decodeIfPresent(Date.self, forKey: .starLinkFollowed)
        isAsking = try values.decodeIfPresent(Bool.self, forKey: .isAsking) ?? false
    }
}

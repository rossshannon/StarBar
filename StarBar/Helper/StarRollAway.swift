import Cocoa

/// The rollout in reverse, for when the player being followed has gone: Music quit, Spotify
/// quit, or Spotify went to play on another device and is hidden, with nothing left in Music.
/// What was on show goes, the item narrows once while it is empty, and the stopped dot fades
/// in where it stays.
///
/// The stars roll back into the heart's slot, the way they rolled out of it: the rollout's own
/// poses run backwards (`StarRollout`), so the rightmost star leaves first and the leftmost,
/// which has furthest to go, arrives last, each turning clockwise as it rolls right and fading
/// as it reaches the slot. The heart fades before any star is halfway there, as it comes in
/// only once they are most of the way home. The Apple Music button and Spotify's icon fade
/// out where they are with their heart instead, as Spotify's do ahead of a rollout.
///
/// Then the hidden narrowing a collapse makes (`StarCollapse`): on macOS 27 the menu bar draws
/// a narrowed item at its old left edge and slides it into place, with the items to its left,
/// over about a third of a second. So the item keeps its width until nothing is left on show,
/// narrows once, stays empty while the menu bar slides it, and the dot fades in only then.
struct StarRollAway {

    /// What was on show when the player went
    enum Outgoing: Equatable {
        /// The stars, which roll back into the heart's slot
        case stars
        /// The Apple Music button or Spotify's icon, which fade where they are
        case badge
    }

    /// How long the Apple Music button or Spotify's icon takes to fade out with the heart: as
    /// long as Spotify's take ahead of a rollout
    static let badgeFadeDuration = StarRollout.outgoingHeartFadeDuration
    /// The menu bar's slide of the narrowed item, as after a collapse
    static let settleDuration = StarCollapse.settleDuration
    /// The stopped dot fades in, as the add button does after a collapse
    static let fadeInDuration = StarCollapse.fadeInDuration

    /// Only a display that showed a song goes back to the dot this way. The launch's dot is
    /// the stopped icon already.
    static func shouldRollAway(wasStopped: Bool, isStopped: Bool) -> Bool {
        return !wasStopped && isStopped
    }

    static func outgoing(for mode: RatingControl.Mode) -> Outgoing {
        return mode == .rating ? .stars : .badge
    }

    /// How long what was on show takes to go
    static func leavingDuration(_ outgoing: Outgoing) -> TimeInterval {
        switch outgoing {
        case .stars: return StarRollout.duration
        case .badge: return badgeFadeDuration
        }
    }

    /// How long a whole roll-away takes when nothing holds the main thread up
    static func duration(_ outgoing: Outgoing) -> TimeInterval {
        return leavingDuration(outgoing) + settleDuration + fadeInDuration
    }

    /// The rollout's progress that draws the stars `progress` of the way through their leaving
    static func rolloutProgress(leaving progress: Double) -> Double {
        return 1 - min(1, max(0, progress))
    }

    /// Where the leaving starts when it takes over from stars still rolling in, `progress` of
    /// the way: there, so that they turn back from where they are rather than jump home first
    static func leavingProgress(fromRollout progress: Double) -> Double {
        return 1 - min(1, max(0, progress))
    }

    enum Phase: Equatable {
        /// What was on show is going, 0 to 1
        case leaving(Double)
        /// Nothing is on show. The item narrows on the first frame of this, and stays empty
        /// while the menu bar slides it into place.
        case empty
        /// The stopped dot fades in, 0 to 1
        case arriving(Double)
        /// The stopped dot is at rest, and the roll-away over
        case done
    }

    /// Which phase a roll-away is in. The leaving and the dot's fade are timed as drawn, so a
    /// held main thread pauses them rather than skipping them; the wait for the menu bar's
    /// slide is timed on the clock from the frame that narrowed the item, because the menu bar
    /// slides it however little StarBar draws meanwhile.
    struct Schedule {
        let outgoing: Outgoing
        /// How far through its leaving the roll-away started
        let start: Double
        /// How long the roll-away had run, as drawn, when the dot started to fade in
        private var arrivalStart: TimeInterval?

        init(outgoing: Outgoing, from start: Double = 0) {
            self.outgoing = outgoing
            self.start = min(1, max(0, start))
        }

        /// - Parameters:
        ///   - elapsed: how long the roll-away has run, as drawn
        ///   - sinceNarrowing: time on the clock since the item narrowed, or nil if it has not
        ///     yet, which it does on the first frame that is `.empty`
        mutating func phase(elapsed: TimeInterval, sinceNarrowing: TimeInterval?) -> Phase {
            guard let sinceNarrowing = sinceNarrowing else {
                let progress = start + max(0, elapsed) / StarRollAway.leavingDuration(outgoing)
                return progress < 1 ? .leaving(progress) : .empty
            }
            if arrivalStart == nil, sinceNarrowing >= StarRollAway.settleDuration {
                arrivalStart = elapsed
            }
            guard let arrivalStart = arrivalStart else { return .empty }
            let arrival = (elapsed - arrivalStart) / StarRollAway.fadeInDuration
            return arrival < 1 ? .arriving(max(0, arrival)) : .done
        }
    }

    /// The heart's opacity: going with the stars, the rollout's own fade run backwards, so it
    /// has gone before the first star is halfway to its slot; with the Apple Music button or
    /// Spotify's icon, fading with it. Never back once the item is empty.
    static func heartOpacity(outgoing: Outgoing, phase: Phase) -> CGFloat {
        guard case .leaving(let progress) = phase else { return 0 }
        switch outgoing {
        case .stars: return StarRollout.heartOpacity(progress: rolloutProgress(leaving: progress))
        case .badge: return StarRollout.outgoingHeartOpacity(progress: progress)
        }
    }

    /// The Apple Music button's or Spotify's icon's opacity, `progress` of the way through its
    /// leaving
    static func badgeOpacity(leaving progress: Double) -> CGFloat {
        return StarRollout.outgoingHeartOpacity(progress: progress)
    }

    /// The stopped dot's opacity
    static func dotOpacity(phase: Phase) -> CGFloat {
        switch phase {
        case .leaving, .empty: return 0
        case .arriving(let progress): return StarRollout.ease(progress)
        case .done: return 1
        }
    }

    /// `image` drawn at `opacity`, at its own size, so the button places it where it places
    /// the image itself. Template if the image is, so the menu bar keeps its colour.
    static func image(_ image: NSImage, opacity: CGFloat) -> NSImage {
        let faded = NSImage(size: image.size, flipped: false) { rect in
            if opacity > 0 {
                image.draw(in: rect, from: .zero, operation: .sourceOver, fraction: min(1, opacity))
            }
            return true
        }
        faded.isTemplate = image.isTemplate
        return faded
    }
}

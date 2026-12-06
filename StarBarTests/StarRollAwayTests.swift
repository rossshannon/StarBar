//
//  StarRollAwayTests.swift
//  StarBarTests
//
//  The menu bar going back to the stopped dot when the player it follows has gone: the stars
//  rolling back into the heart's slot, the rollout run backwards, or the Apple Music button
//  fading out; the item narrowing once while it is empty; the dot fading in after the menu
//  bar's slide. The rules on their own, then as the menu bar draws them on a fake clock, with
//  Reduce Motion set by each test rather than read from the Mac (CI's runners have it on).
//

import XCTest
@testable import StarBar

final class StarRollAwayTests: XCTestCase {
    private let size = NSSize(width: 16, height: 16)

    // MARK: - When

    func testOnlyADisplayThatShowedASongRollsAway() {
        XCTAssertTrue(StarRollAway.shouldRollAway(wasStopped: false, isStopped: true))
        XCTAssertFalse(StarRollAway.shouldRollAway(wasStopped: true, isStopped: true), "the launch's dot is the dot already")
        XCTAssertFalse(StarRollAway.shouldRollAway(wasStopped: true, isStopped: false))
        XCTAssertFalse(StarRollAway.shouldRollAway(wasStopped: false, isStopped: false))
        XCTAssertEqual(StarRollAway.outgoing(for: .rating), .stars)
        XCTAssertEqual(StarRollAway.outgoing(for: .addToLibrary), .badge)
        XCTAssertEqual(StarRollAway.outgoing(for: .spotify), .badge)
    }

    func testTheStarsTakeTheRolloutsSecondAndTheButtonsAsLongAsSpotifysHeartTakes() {
        XCTAssertEqual(StarRollAway.leavingDuration(.stars), StarRollout.duration)
        XCTAssertEqual(StarRollAway.leavingDuration(.badge), StarRollout.outgoingHeartFadeDuration)
        XCTAssertEqual(StarRollAway.duration(.stars), StarRollout.duration + StarCollapse.settleDuration + StarCollapse.fadeInDuration,
                       accuracy: 1e-9)
        XCTAssertEqual(StarRollAway.duration(.badge), StarCollapse.duration, accuracy: 1e-9, "as long as a collapse")
        XCTAssertGreaterThanOrEqual(StarRollAway.settleDuration, 0.33, "the measured slide of a narrowed item")
    }

    // MARK: - The stars rolling home

    /// Where star `index` is `progress` of the way through the roll-away: x measured from the
    /// item's right edge, which stays still while the content narrows
    private func pose(_ index: Int, leaving progress: Double) -> (x: CGFloat, angle: CGFloat, opacity: CGFloat) {
        let rollout = StarRollAway.rolloutProgress(leaving: progress)
        let width = StarRollout.width(from: 32, to: 132, progress: rollout) - 8
        let pose = StarRollout.pose(index: index, starSize: size, spacing: 4, imageWidth: width, progress: rollout)
        return (pose.x - width, pose.angle, pose.opacity)
    }

    func testTheStarsStartAtRestAndEndInTheHeartsSlotUnseen() {
        for index in 0..<5 {
            let rest = pose(index, leaving: 0)
            XCTAssertEqual(rest.x, 4 + CGFloat(index) * 20 - 124, accuracy: 0.0001, "star \(index) in its own slot")
            XCTAssertEqual(rest.angle, 0, accuracy: 0.0001)
            XCTAssertEqual(rest.opacity, 1, accuracy: 0.0001)
            let home = pose(index, leaving: 1)
            XCTAssertEqual(home.x, 108 - 124, accuracy: 0.0001, "star \(index) in the heart's slot")
            XCTAssertEqual(home.opacity, 0, accuracy: 0.0001)
        }
    }

    func testItIsTheRolloutRunBackwards() {
        for step in 0...20 {
            let progress = Double(step) / 20
            XCTAssertEqual(StarRollAway.rolloutProgress(leaving: progress), 1 - progress, accuracy: 1e-12)
        }
        XCTAssertEqual(StarRollAway.rolloutProgress(leaving: -1), 1)
        XCTAssertEqual(StarRollAway.rolloutProgress(leaving: 2), 0)
        // Stars still rolling in turn back from where they are
        XCTAssertEqual(StarRollAway.rolloutProgress(leaving: StarRollAway.leavingProgress(fromRollout: 0.3)), 0.3, accuracy: 1e-12)
        XCTAssertEqual(StarRollAway.leavingProgress(fromRollout: 1), 0, "stars at rest go from the start")
        XCTAssertEqual(StarRollAway.leavingProgress(fromRollout: 0), 1, "stars not yet out have nothing to roll")
    }

    func testStarsRollRightAndTurnClockwiseWithoutReversing() {
        for index in 0..<5 {
            var previousX: CGFloat = -.greatestFiniteMagnitude
            var previousAngle: CGFloat = .greatestFiniteMagnitude
            for step in 0...100 {
                let current = pose(index, leaving: Double(step) / 100)
                XCTAssertGreaterThanOrEqual(current.x, previousX - 0.0001, "star \(index) at \(step)%")
                XCTAssertLessThanOrEqual(current.angle, previousAngle + 0.0001, "star \(index) at \(step)%")
                previousX = current.x
                previousAngle = current.angle
            }
        }
    }

    func testTheRightmostStarLeavesFirstAndTheLeftmostArrivesLast() {
        XCTAssertLessThan(pose(4, leaving: 0.1).angle, 0, "the rightmost is on its way")
        XCTAssertEqual(pose(0, leaving: 0.1).angle, 0, accuracy: 0.0001, "the leftmost hasn't moved")
        XCTAssertEqual(pose(4, leaving: 0.95).opacity, 0, "the rightmost is home")
        XCTAssertGreaterThan(pose(0, leaving: 0.95).opacity, 0, "the leftmost, which has furthest to go, is not")
    }

    func testTheHeartHasGoneBeforeAnyStarIsHalfwayToItsSlot() {
        XCTAssertEqual(StarRollAway.heartOpacity(outgoing: .stars, phase: .leaving(0)), 1)
        XCTAssertEqual(StarRollAway.heartOpacity(outgoing: .stars, phase: .leaving(0.35)), 0, accuracy: 0.0001)
        for step in 0...100 {
            let progress = Double(step) / 100
            guard StarRollAway.heartOpacity(outgoing: .stars, phase: .leaving(progress)) > 0 else { continue }
            for index in 0..<5 {
                let rest = pose(index, leaving: 0).x
                let trip = pose(index, leaving: 1).x - rest
                XCTAssertLessThan((pose(index, leaving: progress).x - rest) / trip, 0.5,
                                  "star \(index) at \(step)% while the heart still shows")
            }
        }
    }

    func testRenderingTheStarsChangesNothingOnTheControl() {
        let control = RatingControl(rating: 70, drawsFavorite: false)
        control.updateFavorited(true)
        for progress in [0.0, 0.3, 0.7, 1.0] {
            let rollout = StarRollAway.rolloutProgress(leaving: progress)
            let image = StarRollout.image(stars: control.stars, width: StarRollout.width(from: 32, to: 132, progress: rollout) - 8,
                                          progress: rollout)
            XCTAssertTrue(image.isTemplate)
        }
        XCTAssertEqual(control.rating, 70)
        XCTAssertTrue(control.isFavorited)
    }

    // MARK: - The button and the dot

    func testTheButtonAndItsHeartFadeTogether() {
        XCTAssertEqual(StarRollAway.badgeOpacity(leaving: 0), 1)
        XCTAssertEqual(StarRollAway.badgeOpacity(leaving: 1), 0)
        XCTAssertEqual(StarRollAway.badgeOpacity(leaving: 0.5), 0.5, accuracy: 0.0001)
        for step in 0...10 {
            let progress = Double(step) / 10
            XCTAssertEqual(StarRollAway.heartOpacity(outgoing: .badge, phase: .leaving(progress)),
                           StarRollAway.badgeOpacity(leaving: progress))
        }
    }

    func testNothingButTheDotOnceTheItemIsEmpty() {
        for outgoing in [StarRollAway.Outgoing.stars, .badge] {
            XCTAssertEqual(StarRollAway.heartOpacity(outgoing: outgoing, phase: .empty), 0)
            XCTAssertEqual(StarRollAway.heartOpacity(outgoing: outgoing, phase: .arriving(0.5)), 0)
            XCTAssertEqual(StarRollAway.heartOpacity(outgoing: outgoing, phase: .done), 0)
        }
        XCTAssertEqual(StarRollAway.dotOpacity(phase: .leaving(0.9)), 0)
        XCTAssertEqual(StarRollAway.dotOpacity(phase: .empty), 0)
        XCTAssertEqual(StarRollAway.dotOpacity(phase: .arriving(0)), 0)
        XCTAssertEqual(StarRollAway.dotOpacity(phase: .arriving(0.5)), 0.5, accuracy: 0.0001)
        XCTAssertEqual(StarRollAway.dotOpacity(phase: .done), 1)
    }

    func testAFadedImageKeepsItsSizeAndTemplateness() throws {
        let dot = MenuBarIcon(size: size).image
        let unseen = StarRollAway.image(dot, opacity: 0)
        XCTAssertEqual(unseen.size, dot.size, "the button puts it where it puts the dot")
        XCTAssertTrue(unseen.isTemplate, "the menu bar keeps its colour")
        XCTAssertTrue(try isBlank(unseen))
        XCTAssertFalse(try isBlank(StarRollAway.image(dot, opacity: 0.5)))
        XCTAssertEqual(try bitmap(StarRollAway.image(dot, opacity: 1)).pixelsWide, try bitmap(dot).pixelsWide)
    }

    // MARK: - The schedule

    func testWhatWasOnShowGoesThenTheItemStaysEmptyForTheSlideThenTheDotComesIn() {
        var schedule = StarRollAway.Schedule(outgoing: .stars)
        XCTAssertEqual(schedule.phase(elapsed: 0, sinceNarrowing: nil), .leaving(0))
        XCTAssertEqual(schedule.phase(elapsed: 0.5, sinceNarrowing: nil), .leaving(0.5))
        XCTAssertEqual(schedule.phase(elapsed: StarRollout.duration, sinceNarrowing: nil), .empty, "narrow now")
        XCTAssertEqual(schedule.phase(elapsed: StarRollout.duration + 0.1, sinceNarrowing: 0.1), .empty)
        let settle = StarRollAway.settleDuration
        XCTAssertEqual(schedule.phase(elapsed: StarRollout.duration + settle - 0.01, sinceNarrowing: settle - 0.01), .empty,
                       "nothing while the menu bar slides the narrowed item")
        // The dot starts from nothing on the first frame after the slide, and fades in as drawn
        let arrival = StarRollout.duration + settle
        XCTAssertEqual(schedule.phase(elapsed: arrival, sinceNarrowing: settle), .arriving(0))
        guard case .arriving(let half) = schedule.phase(elapsed: arrival + StarRollAway.fadeInDuration / 2,
                                                        sinceNarrowing: settle + StarRollAway.fadeInDuration / 2) else {
            return XCTFail("the dot is fading in")
        }
        XCTAssertEqual(half, 0.5, accuracy: 1e-9)
        XCTAssertEqual(schedule.phase(elapsed: arrival + StarRollAway.fadeInDuration + 1e-9, sinceNarrowing: 1), .done)
    }

    func testTheButtonTakesAFifthOfASecond() {
        var schedule = StarRollAway.Schedule(outgoing: .badge)
        guard case .leaving(let half) = schedule.phase(elapsed: StarRollAway.badgeFadeDuration / 2, sinceNarrowing: nil) else {
            return XCTFail("the button is fading")
        }
        XCTAssertEqual(half, 0.5, accuracy: 1e-9)
        XCTAssertEqual(schedule.phase(elapsed: StarRollAway.badgeFadeDuration, sinceNarrowing: nil), .empty)
    }

    func testTheSlideIsTimedOnTheClockAndTheDotsFadeAsDrawn() {
        // A held main thread counts for little of the roll-away's own time, but the menu bar
        // slides the item all the same; the dot's fade then starts from nothing
        var schedule = StarRollAway.Schedule(outgoing: .badge)
        let narrowed = StarRollAway.badgeFadeDuration
        XCTAssertEqual(schedule.phase(elapsed: narrowed, sinceNarrowing: nil), .empty)
        XCTAssertEqual(schedule.phase(elapsed: narrowed + SteppedTimeline.maxStep, sinceNarrowing: 0.6), .arriving(0))
        XCTAssertEqual(schedule.phase(elapsed: narrowed + SteppedTimeline.maxStep + StarRollAway.fadeInDuration + 1e-9,
                                      sinceNarrowing: 2), .done)
    }

    func testARollAwayThatTakesOverStartsWhereItWasLeft() {
        var resumed = StarRollAway.Schedule(outgoing: .stars, from: 0.6)
        XCTAssertEqual(resumed.phase(elapsed: 0, sinceNarrowing: nil), .leaving(0.6))
        XCTAssertEqual(resumed.phase(elapsed: 0.4 * StarRollout.duration, sinceNarrowing: nil), .empty, "the rest of the way only")
        var gone = StarRollAway.Schedule(outgoing: .stars, from: 1)
        XCTAssertEqual(gone.phase(elapsed: 0, sinceNarrowing: nil), .empty, "nothing on show: narrow at once")
    }

    // MARK: - As the menu bar draws it

    /// A menu bar control on a fake clock showing a rated song's stars at rest, and the width
    /// of the stopped dot it started with
    private func menuShowingStars() -> (clock: FakeClock, menu: MenuBarRatingControl, dotWidth: CGFloat) {
        let readReduceMotion = MenuBarRatingControl.reduceMotion
        MenuBarRatingControl.reduceMotion = { false }
        addTeardownBlock { MenuBarRatingControl.reduceMotion = readReduceMotion }
        let clock = FakeClock()
        let menu = MenuBarRatingControl(widthClock: clock)
        addTeardownBlock { NSStatusBar.system.removeStatusItem(menu.statusItem) }
        let dotWidth = menu.statusItem.length
        let track = FakeTrack(name: "StarBar roll-away \(UUID().uuidString)", rating: 80)
        menu.applyTrackDisplay(PlayingTrack(track: track), isStopped: false, musicIsRunning: true)
        clock.fireRepeating()
        // A frame at a time: one long step would be a held main thread, which pauses a transition
        clock.runFrames(for: StarRollout.settleDuration + StarRollout.duration + 0.05)
        XCTAssertFalse(menu.isAnimating, "the stars have rolled in")
        XCTAssertEqual(menu.ratingControl.mode, .rating)
        return (clock, menu, dotWidth)
    }

    /// Music quitting, as the player sends it
    private func quitMusic(_ menu: MenuBarRatingControl) {
        menu.applyTrackDisplay(nil, isStopped: true, musicIsRunning: false)
    }

    func testMusicQuittingRollsTheStarsHomeThenNarrowsUnseenThenShowsTheDot() throws {
        let (clock, menu, dotWidth) = menuShowingStars()
        let fullWidth = menu.statusItem.length
        XCTAssertGreaterThan(fullWidth, dotWidth)

        quitMusic(menu)
        XCTAssertTrue(menu.isStop)
        XCTAssertEqual(menu.statusItem.button?.accessibilityValue() as? String, "Not playing")
        XCTAssertTrue(menu.isAnimating, "the stars go rather than vanish, and Music's repeats wait")
        XCTAssertEqual(menu.statusItem.length, fullWidth, "the item keeps its width while the stars are on show")
        XCTAssertFalse(try isBlank(menu.statusItem.button?.image))
        XCTAssertFalse(menu.favoriteHeartView.isHidden, "the heart goes with them")
        XCTAssertEqual(menu.favoriteHeartView.alphaValue, 1, accuracy: 0.01)

        clock.fireRepeating()
        clock.runFrames(for: 0.5)
        XCTAssertEqual(menu.statusItem.length, fullWidth)
        XCTAssertFalse(try isBlank(menu.statusItem.button?.image), "the stars are on their way home")
        XCTAssertTrue(menu.favoriteHeartView.isHidden, "the heart has gone before they reach its slot")

        clock.runFrames(for: StarRollout.duration - 0.5 + 2.0 / 60.0)
        XCTAssertEqual(menu.statusItem.length, dotWidth, "narrowed, once, when nothing is on show")
        XCTAssertTrue(try isBlank(menu.statusItem.button?.image))
        XCTAssertTrue(menu.isAnimating)

        // The wait for the menu bar's slide is timed from the narrowing on the clock: however
        // late this frame is, the dot stays away until the slide is over
        clock.advance(by: StarRollAway.settleDuration * 0.8)
        clock.fireRepeating()
        XCTAssertTrue(try isBlank(menu.statusItem.button?.image), "nothing while the menu bar slides the item")

        clock.runFrames(for: StarRollAway.settleDuration * 0.2 + StarRollAway.fadeInDuration / 2)
        XCTAssertFalse(try isBlank(menu.statusItem.button?.image), "the dot fades in")
        XCTAssertTrue(menu.isAnimating)

        clock.runFrames(for: StarRollAway.fadeInDuration)
        XCTAssertFalse(menu.isAnimating)
        XCTAssertTrue(menu.statusItem.button?.image === menu.menuBarIcon.image, "the stopped icon itself")
        XCTAssertEqual(menu.statusItem.length, dotWidth)
        XCTAssertTrue(menu.favoriteHeartView.isHidden)
    }

    func testAHeldMainThreadPausesTheStarsRatherThanSendingThemHome() throws {
        let (clock, menu, _) = menuShowingStars()
        let fullWidth = menu.statusItem.length
        quitMusic(menu)
        clock.fireRepeating()
        clock.runFrames(for: 0.3)
        // On the wall clock the stars would be home by now, and the item narrowed
        clock.advance(by: StarRollout.duration)
        clock.fireRepeating()
        XCTAssertEqual(menu.statusItem.length, fullWidth)
        XCTAssertFalse(try isBlank(menu.statusItem.button?.image), "the stars carry on from where they were drawn")
    }

    func testStarsStillRollingInTurnBackFromWhereTheyAre() throws {
        let readReduceMotion = MenuBarRatingControl.reduceMotion
        MenuBarRatingControl.reduceMotion = { false }
        defer { MenuBarRatingControl.reduceMotion = readReduceMotion }
        let clock = FakeClock()
        let menu = MenuBarRatingControl(widthClock: clock)
        defer { NSStatusBar.system.removeStatusItem(menu.statusItem) }
        let dotWidth = menu.statusItem.length
        let track = FakeTrack(name: "StarBar roll-away mid-roll \(UUID().uuidString)", rating: 80)
        menu.applyTrackDisplay(PlayingTrack(track: track), isStopped: false, musicIsRunning: true)
        clock.fireRepeating()
        clock.runFrames(for: StarRollout.settleDuration + 0.4)
        XCTAssertTrue(menu.isAnimating, "the stars are still rolling in")
        let midRoll = try XCTUnwrap(menu.statusItem.button?.image)

        quitMusic(menu)
        XCTAssertLessThanOrEqual(try largestDifference(midRoll, XCTUnwrap(menu.statusItem.button?.image)), 0.02,
                                 "the roll-away starts from the stars where they were, not from their slots")
        clock.fireRepeating()
        // The way back is as far as they had come, and no further
        clock.runFrames(for: 0.4 + 2.0 / 60.0)
        XCTAssertEqual(menu.statusItem.length, dotWidth)
        XCTAssertTrue(try isBlank(menu.statusItem.button?.image))
        clock.runFrames(for: StarRollAway.settleDuration + StarRollAway.fadeInDuration + 0.05)
        XCTAssertFalse(menu.isAnimating)
        XCTAssertTrue(menu.statusItem.button?.image === menu.menuBarIcon.image)
    }

    func testTheAppleMusicButtonFadesOutWhereItIsThenTheDotComesIn() throws {
        let readReduceMotion = MenuBarRatingControl.reduceMotion
        MenuBarRatingControl.reduceMotion = { false }
        defer { MenuBarRatingControl.reduceMotion = readReduceMotion }
        let clock = FakeClock()
        let menu = MenuBarRatingControl(widthClock: clock)
        defer { NSStatusBar.system.removeStatusItem(menu.statusItem) }
        let dotWidth = menu.statusItem.length
        // A catalog song not in the library, whose button offers to add it
        let stream = FakeTrack(name: "StarBar roll-away catalog \(UUID().uuidString)", persistentID: "00000000000000E5")
        stream.objectClassCode = MusicTrackClass.urlTrack
        menu.applyTrackDisplay(PlayingTrack(track: stream, libraryCopy: { _ in nil }), isStopped: false, musicIsRunning: true)
        XCTAssertEqual(menu.ratingControl.mode, .addToLibrary)
        clock.fireRepeating()
        clock.runFrames(for: 0.5)
        XCTAssertFalse(menu.isAnimating)
        let buttonWidth = menu.statusItem.length
        XCTAssertGreaterThan(buttonWidth, dotWidth)

        quitMusic(menu)
        XCTAssertTrue(menu.isAnimating)
        clock.fireRepeating()
        clock.runFrames(for: StarRollAway.badgeFadeDuration / 2)
        XCTAssertEqual(menu.statusItem.length, buttonWidth, "the item keeps its width while the button is on show")
        XCTAssertFalse(try isBlank(menu.statusItem.button?.image))
        XCTAssertFalse(menu.favoriteHeartView.isHidden, "the heart fades with it")
        XCTAssertEqual(menu.favoriteHeartView.alphaValue, 0.5, accuracy: 0.1)

        clock.runFrames(for: StarRollAway.badgeFadeDuration / 2 + 2.0 / 60.0)
        XCTAssertEqual(menu.statusItem.length, dotWidth)
        XCTAssertTrue(try isBlank(menu.statusItem.button?.image))
        XCTAssertTrue(menu.favoriteHeartView.isHidden)

        clock.runFrames(for: StarRollAway.settleDuration + StarRollAway.fadeInDuration + 0.05)
        XCTAssertFalse(menu.isAnimating)
        XCTAssertTrue(menu.statusItem.button?.image === menu.menuBarIcon.image)
        XCTAssertTrue(stream.ratingsWritten.isEmpty)
    }

    func testASongThatComesBackMeanwhileRollsTheStarsInAgain() throws {
        let (clock, menu, _) = menuShowingStars()
        let fullWidth = menu.statusItem.length
        quitMusic(menu)
        clock.fireRepeating()
        clock.runFrames(for: StarRollout.duration + StarRollAway.settleDuration / 2)
        XCTAssertLessThan(menu.statusItem.length, fullWidth, "the item has narrowed")

        let next = FakeTrack(name: "StarBar after the roll-away \(UUID().uuidString)", persistentID: "00000000000000E6", rating: 60)
        menu.applyTrackDisplay(PlayingTrack(track: next), isStopped: false, musicIsRunning: true)
        XCTAssertFalse(menu.isStop)
        XCTAssertEqual(menu.statusItem.length, fullWidth, "widened in one step, for a rollout")
        clock.fireRepeating()
        clock.runFrames(for: StarRollout.settleDuration + StarRollout.duration + 0.05)
        XCTAssertFalse(menu.isAnimating)
        XCTAssertTrue(menu.statusItem.button?.image === menu.ratingControl.starsImage, "the new song's stars at rest")
        XCTAssertFalse(menu.favoriteHeartView.isHidden)
    }

    func testUnderReduceMotionTheDotComesAtOnce() {
        let (_, menu, dotWidth) = menuShowingStars()
        MenuBarRatingControl.reduceMotion = { true }
        quitMusic(menu)
        XCTAssertFalse(menu.isAnimating)
        XCTAssertEqual(menu.statusItem.length, dotWidth)
        XCTAssertTrue(menu.statusItem.button?.image === menu.menuBarIcon.image)
        XCTAssertTrue(menu.favoriteHeartView.isHidden)
    }

    // MARK: - Pixels

    private func bitmap(_ image: NSImage?) throws -> NSBitmapImageRep {
        let data = try XCTUnwrap(XCTUnwrap(image).tiffRepresentation)
        return try XCTUnwrap(NSBitmapImageRep(data: data))
    }

    private func isBlank(_ image: NSImage?) throws -> Bool {
        let bitmap = try bitmap(image)
        return !(0..<bitmap.pixelsWide).contains { x in
            (0..<bitmap.pixelsHigh).contains { y in (bitmap.colorAt(x: x, y: y)?.alphaComponent ?? 0) > 0 }
        }
    }

    /// The largest difference in alpha between two images of the same size
    private func largestDifference(_ first: NSImage, _ second: NSImage) throws -> CGFloat {
        let a = try bitmap(first)
        let b = try bitmap(second)
        XCTAssertEqual(a.pixelsWide, b.pixelsWide)
        XCTAssertEqual(a.pixelsHigh, b.pixelsHigh)
        var largest: CGFloat = 0
        for x in 0..<min(a.pixelsWide, b.pixelsWide) {
            for y in 0..<min(a.pixelsHigh, b.pixelsHigh) {
                let difference = abs((a.colorAt(x: x, y: y)?.alphaComponent ?? 0) - (b.colorAt(x: x, y: y)?.alphaComponent ?? 0))
                largest = max(largest, difference)
            }
        }
        return largest
    }
}

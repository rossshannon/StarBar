//
//  MenuBarRatingUITests.swift
//  StarBarUITests
//
//  Clicks and drags the real menu bar stars. The app runs with -UITesting YES, so it shows
//  the stars as if a song is playing and never talks to Music. Results are read from the
//  status item's accessibility value, such as "3½ stars".
//
//  The test runner needs permission to control the Mac (Privacy & Security > Accessibility),
//  and it moves the real mouse.
//

import AppKit
import CoreGraphics
import XCTest

final class MenuBarRatingUITests: XCTestCase {

    private var app: XCUIApplication!
    private var statusItem: XCUIElement!
    /// When the last click or drag ended, so the next one can't make a double click
    private var lastPress: Date?

    /// Width of the stars image: five 16pt stars, the heart and seven 4pt gaps
    private let imageWidth: CGFloat = 124

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-UITesting", "YES", "-allowHalfStar", "YES", "-isFirstLaunch", "NO"]
        app.launch()

        statusItem = app.statusItems["StarBar"]
        let appeared = waitUntil(timeout: 10) { statusItem.exists }
        XCTAssertTrue(appeared, "No status item. App hierarchy:\n\(app.debugDescription)")
        waitForValue("No rating")
    }

    override func tearDownWithError() throws {
        app.terminate()
    }

    // MARK: - Clicks

    func testClickEachStar() throws {
        for (index, expected) in ["1 star", "2 stars", "3 stars", "4 stars", "5 stars"].enumerated() {
            click(atImageX: CGFloat(16 + 20 * index))
            waitForValue(expected)
        }
    }

    func testClickLeftHalfOfStarGivesHalfStar() throws {
        click(atImageX: 47)
        waitForValue("2½ stars")
    }

    func testClickGapBetweenStars() throws {
        // The gap between stars 3 and 4 spans x = 60 ... 64 and is split at 62
        click(atImageX: 61)
        waitForValue("3 stars")
        click(atImageX: 63)
        waitForValue("3½ stars")
    }

    func testClickLeftOfStarsClearsRating() throws {
        click(atImageX: 56)
        waitForValue("3 stars")
        click(atImageX: 1)
        waitForValue("No rating")
    }

    func testClickHeartTogglesFavourite() throws {
        click(atImageX: 97)
        waitForValue("5 stars")
        click(atImageX: 116)
        waitForValue("5 stars, favourite")
        click(atImageX: 116)
        waitForValue("5 stars")
    }

    // MARK: - Drags

    /// On macOS 27 the app gets one click when the mouse goes down; the rating must come
    /// from where the mouse is released.
    func testDragRightSavesRatingAtRelease() throws {
        drag(fromImageX: 12, toImageX: 97)
        waitForValue("5 stars")
    }

    func testDragLeftToHalfStar() throws {
        drag(fromImageX: 97, toImageX: 43)
        waitForValue("2½ stars")
    }

    // MARK: - Helpers

    /// Screen coordinate at `x` inside the stars image, which the button centres.
    private func coordinate(atImageX x: CGFloat) -> XCUICoordinate {
        let frame = statusItem.frame
        let leftMargin = (frame.width - imageWidth) / 2
        return statusItem
            .coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: leftMargin + x, dy: frame.height / 2))
    }

    private func click(atImageX x: CGFloat) {
        waitOutDoubleClick()
        let point = coordinate(atImageX: x).screenPoint
        post(.mouseMoved, at: point)
        post(.leftMouseDown, at: point)
        pause(0.05)
        post(.leftMouseUp, at: point)
        lastPress = Date()
    }

    private func drag(fromImageX startX: CGFloat, toImageX endX: CGFloat) {
        waitOutDoubleClick()
        let start = coordinate(atImageX: startX).screenPoint
        let end = coordinate(atImageX: endX).screenPoint
        post(.mouseMoved, at: start)
        post(.leftMouseDown, at: start)
        pause(0.3)
        let steps = 20
        for step in 1...steps {
            let fraction = CGFloat(step) / CGFloat(steps)
            post(.leftMouseDragged, at: CGPoint(x: start.x + (end.x - start.x) * fraction, y: start.y + (end.y - start.y) * fraction))
            pause(0.015)
        }
        post(.leftMouseUp, at: end)
        lastPress = Date()
    }

    /// Posts a mouse event to the system, as the mouse itself would
    private func post(_ type: CGEventType, at point: CGPoint) {
        guard let event = CGEvent(mouseEventSource: CGEventSource(stateID: .hidSystemState), mouseType: type, mouseCursorPosition: point, mouseButton: .left) else {
            XCTFail("Couldn't make a \(type.rawValue) event")
            return
        }
        event.setIntegerValueField(.mouseEventClickState, value: 1)
        event.post(tap: .cghidEventTap)
    }

    private func pause(_ seconds: TimeInterval) {
        RunLoop.current.run(until: Date().addingTimeInterval(seconds))
    }

    /// Two presses closer together than the double-click interval reach the app as one double
    /// click. The waits for the stars used to keep presses a second or more apart; now that
    /// they return as soon as the value changes, this keeps every press a single click.
    private func waitOutDoubleClick() {
        guard let lastPress else { return }
        let ready = lastPress.addingTimeInterval(NSEvent.doubleClickInterval + 0.1)
        if ready > Date() {
            Thread.sleep(until: ready)
        }
    }

    /// Waits for the status item's value to be `expected`, for up to `timeout`
    private func waitForValue(_ expected: String, timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        var value: String?
        let found = waitUntil(timeout: timeout) {
            value = statusItem.value as? String
            return value == expected
        }
        XCTAssertTrue(found, "Expected \"\(expected)\", found \"\(value ?? "nil")\"", file: file, line: line)
    }

    /// Checks `condition` every 50 ms until it holds, for up to `timeout`, and answers whether
    /// it held. Not `XCTNSPredicateExpectation` or `waitForExistence(timeout:)`: both first
    /// check about a second after they start, so each of the 29 waits in this file took a
    /// second or more however soon the app had answered (measured on macos-26, 2026-12-24:
    /// 1.04 s from every click to the first check of the stars).
    private func waitUntil(timeout: TimeInterval, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            if Date() >= deadline {
                return false
            }
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
        }
        return true
    }

}

import XCTest
@testable import GrowingUp

@MainActor
final class BirthdayCelebrationTests: XCTestCase {
	private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

	func testOnlyABirthdayComingIntoViewAsksForABurst() {
		let celebration = BirthdayCelebration()
		celebration.update(isBirthdayShown: false)
		XCTAssertEqual(celebration.number, 0)
		celebration.update(isBirthdayShown: true)
		celebration.update(isBirthdayShown: true)
		XCTAssertEqual(celebration.number, 1)
		celebration.update(isBirthdayShown: false)
		celebration.update(isBirthdayShown: true)
		XCTAssertEqual(celebration.number, 2)
		XCTAssertNil(celebration.burst, "The page begins the burst itself")
	}

	func testTheHapticsFollowTheStyleAndStartOfTheConfetti() {
		let haptics = CelebrationHapticsSpy()
		let celebration = BirthdayCelebration()
		for number in 1...3 {
			celebration.update(isBirthdayShown: true)
			celebration.begin(at: start, reduceMotion: false, isFelt: true, haptics: haptics)
			celebration.update(isBirthdayShown: false)
			XCTAssertEqual(haptics.styles.last, ConfettiStyle(celebration: number))
		}
		XCTAssertEqual(celebration.burst, start)
		XCTAssertEqual(haptics.starts, [start, start, start])
		XCTAssertEqual(haptics.stops, 0)
	}

	func testReduceMotionGetsNeitherConfettiNorHaptics() {
		let haptics = CelebrationHapticsSpy()
		let celebration = BirthdayCelebration()
		celebration.update(isBirthdayShown: true)
		celebration.begin(at: start, reduceMotion: false, isFelt: true, haptics: haptics)
		celebration.begin(at: start, reduceMotion: true, isFelt: true, haptics: haptics)
		XCTAssertNil(celebration.burst)
		XCTAssertEqual(haptics.styles.count, 1)
		XCTAssertEqual(haptics.stops, 1, "Haptics still playing from before stop")
	}

	func testAPageThatIsNotFeltShowsConfettiAndLeavesTheHapticsOfAnotherPageAlone() {
		let haptics = CelebrationHapticsSpy()
		let celebration = BirthdayCelebration()
		celebration.update(isBirthdayShown: true)
		celebration.begin(at: start, reduceMotion: false, isFelt: false, haptics: haptics)
		XCTAssertEqual(celebration.burst, start)
		celebration.quiet(haptics)
		celebration.end(haptics)
		XCTAssertTrue(haptics.styles.isEmpty)
		XCTAssertEqual(haptics.stops, 0)
	}

	func testQuietKeepsTheConfettiAndEndStopsBothOnce() {
		let haptics = CelebrationHapticsSpy()
		let celebration = BirthdayCelebration()
		celebration.update(isBirthdayShown: true)
		celebration.begin(at: start, reduceMotion: false, isFelt: true, haptics: haptics)
		celebration.quiet(haptics)
		XCTAssertEqual(celebration.burst, start)
		XCTAssertEqual(haptics.stops, 1)
		celebration.end(haptics)
		XCTAssertNil(celebration.burst)
		XCTAssertEqual(haptics.stops, 1, "The haptics have already stopped")
		celebration.begin(at: start, reduceMotion: false, isFelt: true, haptics: haptics)
		celebration.end(haptics)
		XCTAssertNil(celebration.burst)
		XCTAssertEqual(haptics.stops, 2)
	}
}

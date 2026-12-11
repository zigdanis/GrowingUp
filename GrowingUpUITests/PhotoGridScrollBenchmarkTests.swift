import XCTest

/// How fast the photo grid opens and how smoothly it scrolls on a large library. It launches the app as it is, with
/// the device's own people and photo library, so it needs a simulator or real device whose library already holds
/// thousands of photos with access granted. It runs only when the test runner gets `GROWINGUP_PHOTO_BENCHMARK=1`
/// (pass `TEST_RUNNER_GROWINGUP_PHOTO_BENCHMARK=1` to `xcodebuild`), and it leaves the people untouched: it starts a
/// new person only to reach the grid and cancels it at the end.
///
/// On a physical iPhone (iOS 26+), `testOpenHitchMetric` and `testScrollHitchMetric` record Apple's official
/// `XCTHitchMetric` directly in the `.xcresult` bundle. On a simulator, where `XCTHitchMetric` reports no hitch data,
/// pass `TEST_RUNNER_GU_PROBE=/path/probe.dylib` and `TEST_RUNNER_GU_OUT=/path/dir` to log frame intervals and marks.
@MainActor
final class PhotoGridScrollBenchmarkTests: XCTestCase {
	private var app: XCUIApplication!
	private var thumbnails: XCUIElementQuery { app.buttons.matching(identifier: "photo.thumbnail") }
	private var outputDirectory: String? { ProcessInfo.processInfo.environment["GU_OUT"] }

	override func setUpWithError() throws {
		try super.setUpWithError()
		let environment = ProcessInfo.processInfo.environment
		try XCTSkipUnless(environment["GROWINGUP_PHOTO_BENCHMARK"] == "1", "Runs on request with a large library")
		continueAfterFailure = false
		app = XCUIApplication()
		if let probe = environment["GU_PROBE"], let outputDirectory {
			app.launchEnvironment["DYLD_INSERT_LIBRARIES"] = probe
			app.launchEnvironment["GU_FRAMES"] = outputDirectory + "/frames.txt"
		}
		app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
		app.launch()
		let add = app.buttons["person.add"]
		if !add.waitForExistence(timeout: 10) {
			// The app may reopen on a person; swiping down returns to the mosaic.
			app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(
				forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)))
			XCTAssertTrue(add.waitForExistence(timeout: 5))
		}
		add.tap()
		XCTAssertTrue(app.buttons["editor.cancel"].waitForExistence(timeout: 5))
		// The name field takes focus; Return lowers the keyboard so the photo menu opens on the first tap.
		let name = app.textFields["editor.name"]
		XCTAssertTrue(name.waitForExistence(timeout: 5))
		name.typeText("\n")
	}

	private func openGrid() {
		app.buttons["editor.appPhoto"].tap()
		let photos = app.buttons["photo.source.photos"]
		XCTAssertTrue(photos.waitForExistence(timeout: 5))
		photos.tap()
		XCTAssertTrue(thumbnails.firstMatch.waitForExistence(timeout: 30))
	}

	override func tearDownWithError() throws {
		if let app {
			let back = app.buttons["photo.back"]
			if back.exists { back.tap() }
			let cancel = app.buttons["editor.cancel"]
			if cancel.waitForExistence(timeout: 5) { cancel.tap() }
			// A new person with nothing typed closes at once; if the app still asks, it discards the draft.
			let discard = app.buttons["Discard"]
			if discard.waitForExistence(timeout: 2) { discard.tap() }
		}
		try super.tearDownWithError()
	}

	/// From the Photos button to the first thumbnail on screen, then back to the editor.
	func testOpeningTheGrid() {
		for iteration in 1...5 {
			app.buttons["editor.appPhoto"].tap()
			let photos = app.buttons["photo.source.photos"]
			XCTAssertTrue(photos.waitForExistence(timeout: 5))
			mark("S open \(iteration)")
			photos.tap()
			XCTAssertTrue(thumbnails.firstMatch.waitForExistence(timeout: 30))
			mark("E open \(iteration)")
			if iteration == 1 { attachScreenshot("opened") }
			app.buttons["photo.back"].tap()
			XCTAssertTrue(thumbnails.firstMatch.waitForNonExistence(timeout: 5))
		}
	}

	/// Official Apple `XCTHitchMetric` for opening the photo grid on a physical device.
	/// Measures only the tap-to-first-thumbnail opening window (setup and dismissal stay outside measurement).
	func testOpenHitchMetric() {
		let options = XCTMeasureOptions()
		options.iterationCount = 3
		options.invocationOptions = [.manuallyStart, .manuallyStop]
		let openAction: () -> Void = {
			self.app.buttons["editor.appPhoto"].tap()
			let photos = self.app.buttons["photo.source.photos"]
			XCTAssertTrue(photos.waitForExistence(timeout: 5))
			self.startMeasuring()
			photos.tap()
			XCTAssertTrue(self.thumbnails.firstMatch.waitForExistence(timeout: 30))
			self.stopMeasuring()
			self.app.buttons["photo.back"].tap()
			XCTAssertTrue(self.thumbnails.firstMatch.waitForNonExistence(timeout: 5))
		}
		if #available(iOS 26.0, *) {
			measure(metrics: [XCTHitchMetric(application: app), XCTClockMetric()], options: options, block: openAction)
		} else {
			measure(metrics: [XCTClockMetric()], options: options, block: openAction)
		}
	}

	/// Repeated fast flings down the library, as someone hunting for an old photo would do, then a pause for the
	/// thumbnails to settle.
	func testFlingingThroughTheLibrary() {
		openGrid()
		// The first swipe up raises the half sheet to full height; the flings then scroll the grid itself.
		fling()
		sleep(2)
		attachScreenshot("before-flings")
		for iteration in 1...5 {
			mark("S fling \(iteration)")
			for _ in 0..<6 { fling() }
			sleep(2)
			mark("E fling \(iteration)")
			attachScreenshot("after-flings-\(iteration)")
		}
		XCTAssertGreaterThan(thumbnails.count, 0, "The grid still shows photos after the flings")
	}

	/// Official Apple `XCTHitchMetric` for aggressive fast scrolling on a physical device.
	func testScrollHitchMetric() {
		openGrid()
		fling()
		sleep(1)
		let options = XCTMeasureOptions()
		options.iterationCount = 5
		if #available(iOS 26.0, *) {
			measure(metrics: [XCTHitchMetric(application: app), XCTClockMetric()], options: options) {
				for _ in 0..<5 { fling() }
				usleep(600_000)
			}
		} else {
			measure(metrics: [XCTClockMetric()], options: options) {
				for _ in 0..<5 { fling() }
				usleep(600_000)
			}
		}
	}

	private func fling() {
		let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8))
		let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
		start.press(forDuration: 0.01, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0)
	}

	private func mark(_ label: String) {
		guard let outputDirectory else { return }
		let line = String(format: "M %.6f %@\n", Date().timeIntervalSince1970, label)
		let url = URL(fileURLWithPath: outputDirectory + "/marks.txt")
		if let handle = try? FileHandle(forWritingTo: url) {
			handle.seekToEndOfFile()
			handle.write(Data(line.utf8))
			try? handle.close()
		} else {
			try? Data(line.utf8).write(to: url)
		}
	}

	private func attachScreenshot(_ name: String) {
		let attachment = XCTAttachment(screenshot: app.screenshot())
		attachment.name = name
		attachment.lifetime = .keepAlways
		add(attachment)
	}
}

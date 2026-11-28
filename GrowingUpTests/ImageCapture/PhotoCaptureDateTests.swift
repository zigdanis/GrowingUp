import Core
import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest

@testable import GrowingUp

final class PhotoCaptureDateTests: XCTestCase {
	private let moscow = TimeZone(identifier: "Europe/Moscow") ?? .gmt

	/// A one-pixel JPEG with `properties` as its metadata.
	private func jpeg(_ properties: [CFString: Any]) throws -> Data {
		let image = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1)).image { _ in }.cgImage)
		let data = NSMutableData()
		let destination = try XCTUnwrap(CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil))
		CGImageDestinationAddImage(destination, image, properties as CFDictionary)
		XCTAssertTrue(CGImageDestinationFinalize(destination))
		return data as Data
	}

	private let now = Date(timeIntervalSince1970: 1_900_000_000)

	private func calendar(_ identifier: String) -> Calendar {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = TimeZone(identifier: identifier) ?? .gmt
		return calendar
	}

	func testTheOriginalDateGivesTheDayOnTheClockWhereThePhotoWasTaken() throws {
		let data = try jpeg([
			kCGImagePropertyExifDictionary: [
				kCGImagePropertyExifDateTimeOriginal: "2024:07:01 23:30:15", kCGImagePropertyExifOffsetTimeOriginal: "-05:00",
				kCGImagePropertyExifDateTimeDigitized: "2020:01:01 00:00:00"
			]
		])
		// Already July 2 in UTC and in Moscow, still July 1 where it was taken.
		XCTAssertEqual(
			PhotoCaptureDate.extractDay(from: data, now: now, calendar: calendar("Europe/Moscow")), CalendarDay(year: 2024, month: 7, day: 1))
	}

	func testAPhotoTakenAfterMidnightInTokyoStaysOnItsDayElsewhere() throws {
		let data = try jpeg([
			kCGImagePropertyExifDictionary: [
				kCGImagePropertyExifDateTimeOriginal: "2025:05:10 00:15:00", kCGImagePropertyExifOffsetTimeOriginal: "+09:00"
			]
		])
		let may10 = CalendarDay(year: 2025, month: 5, day: 10)
		for zone in ["UTC", "America/New_York", "Pacific/Honolulu"] {
			XCTAssertEqual(PhotoCaptureDate.extractDay(from: data, now: now, calendar: calendar(zone)), may10, zone)
		}
		// It was 15:15 UTC on May 9: imported in New York at 11:20 that day, it is already taken, and still May 10.
		let soonAfter = Date(timeIntervalSince1970: 1_746_803_700 + 300)
		XCTAssertEqual(PhotoCaptureDate.extractDay(from: data, now: soonAfter, calendar: calendar("America/New_York")), may10)
	}

	func testWithoutAnOffsetTheDayIsTheRecordedOne() throws {
		let data = try jpeg([kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:07:01 23:30:15"]])
		XCTAssertEqual(
			PhotoCaptureDate.extractDay(from: data, now: now, calendar: calendar("Pacific/Kiritimati")), CalendarDay(year: 2024, month: 7, day: 1))
	}

	func testTheDigitizedAndThenTheTIFFDateStandIn() throws {
		let digitized = try jpeg([kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeDigitized: "2024:07:01 09:30:15"]])
		XCTAssertEqual(PhotoCaptureDate.extractDay(from: digitized, now: now), CalendarDay(year: 2024, month: 7, day: 1))
		// ImageIO writes a TIFF dictionary only with something beside the date, as every camera's make.
		let tiff = try jpeg([kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: "2024:07:02 09:30:15", kCGImagePropertyTIFFMake: "GrowingUp"]])
		XCTAssertEqual(PhotoCaptureDate.extractDay(from: tiff, now: now), CalendarDay(year: 2024, month: 7, day: 2))
	}

	func testAPhotoWithoutADateOrNotAnImageHasNone() throws {
		XCTAssertNil(PhotoCaptureDate.extractDay(from: try jpeg([:]), now: now))
		XCTAssertNil(PhotoCaptureDate.extractDay(from: Data("not an image".utf8), now: now))
		let blank = try jpeg([kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "0000:00:00 00:00:00"]])
		XCTAssertNil(PhotoCaptureDate.extractDay(from: blank, now: now), "Cameras write zeros when their clock was never set")
	}

	func testMalformedDatesAndOffsetsAreRejected() {
		let utc = calendar("UTC")
		XCTAssertNil(PhotoCaptureDate.day(exif: "2024:02:30 10:00:00", offset: nil, now: now, calendar: utc))
		XCTAssertNil(PhotoCaptureDate.day(exif: "2024-07-01 10:00", offset: nil, now: now, calendar: utc))
		XCTAssertNil(PhotoCaptureDate.day(exif: "2024:07:01 25:00:00", offset: nil, now: now, calendar: utc))
		let july = CalendarDay(year: 2024, month: 7, day: 1)
		for offset in ["UTC", "+05:-30", "+25:00", "+5:00", "+05:60", "05:00", "+٠٥:00", "+05:00:00", "−05:00", ""] {
			XCTAssertNil(PhotoCaptureDate.secondsFromGMT(offset: offset), offset)
			XCTAssertEqual(
				PhotoCaptureDate.day(exif: "2024:07:01 09:30:15", offset: offset, now: now, calendar: utc), july,
				"An offset it can't read leaves the recorded day: \(offset)")
		}
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "Z"), 0)
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "+14:00"), 50_400)
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "-09:30"), -34_200)
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "+05:45"), 20_700)
	}

	func testAnOffsetReachesTwelveHoursWestAndFourteenEastAndNoFurther() {
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "+14:00"), 14 * 3600)
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "-12:00"), -12 * 3600)
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "+13:59"), 13 * 3600 + 59 * 60)
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "+12:45"), 12 * 3600 + 45 * 60, "Chatham Islands in summer")
		XCTAssertEqual(PhotoCaptureDate.secondsFromGMT(offset: "-11:59"), -(11 * 3600 + 59 * 60))
		for offset in ["+14:01", "-12:01", "-14:00", "-14:01", "+14:59", "-13:00", "+15:00"] {
			XCTAssertNil(PhotoCaptureDate.secondsFromGMT(offset: offset), offset)
		}
	}

	func testALibraryPhotoWithoutACaptureDateIsDatedByItsAssetUnlessItIsAScreenshot() {
		let utc = calendar("UTC")
		// 2024-07-01 09:30:15 UTC.
		let added = Date(timeIntervalSince1970: 1_719_826_215)
		let july = CalendarDay(year: 2024, month: 7, day: 1)
		XCTAssertEqual(PhotoCaptureDate.fallbackDay(assetCreationDate: added, isScreenshot: false, now: now, calendar: utc), july)
		XCTAssertNil(
			PhotoCaptureDate.fallbackDay(assetCreationDate: added, isScreenshot: true, now: now, calendar: utc),
			"A screenshot made today must not become the latest photo")
		XCTAssertNil(PhotoCaptureDate.fallbackDay(assetCreationDate: nil, isScreenshot: false, now: now, calendar: utc))
		XCTAssertNil(
			PhotoCaptureDate.fallbackDay(assetCreationDate: added.addingTimeInterval(86_400), isScreenshot: false, now: added, calendar: utc),
			"An asset dated after today dates nothing")
		XCTAssertEqual(PhotoCaptureDate.fallbackDay(assetCreationDate: added, isScreenshot: false, now: added, calendar: utc), july)
	}

	func testAFutureDateDatesNothing() {
		let utc = calendar("UTC")
		// 2024-07-01 09:30:15 UTC.
		let taken = Date(timeIntervalSince1970: 1_719_826_215)
		let july = CalendarDay(year: 2024, month: 7, day: 1)
		XCTAssertEqual(PhotoCaptureDate.day(exif: "2024:07:01 09:30:15", offset: "Z", now: taken, calendar: utc), july)
		XCTAssertNil(
			PhotoCaptureDate.day(exif: "2024:07:01 09:30:15", offset: "Z", now: taken.addingTimeInterval(-60), calendar: utc),
			"A camera whose clock runs ahead")
		XCTAssertEqual(PhotoCaptureDate.day(exif: "2024:07:01 23:59:59", offset: nil, now: taken, calendar: utc), july)
		XCTAssertNil(PhotoCaptureDate.day(exif: "2024:07:02 00:00:00", offset: nil, now: taken, calendar: utc))
	}
}

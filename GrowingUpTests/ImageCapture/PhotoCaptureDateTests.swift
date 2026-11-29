import Core
import ImageIO
import UIKit
import UniformTypeIdentifiers
import XCTest

@testable import GrowingUp

final class PhotoCaptureDateTests: XCTestCase {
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

	func testTheOriginalDateGivesTheDayOnTheCameraClock() throws {
		let data = try jpeg([
			kCGImagePropertyExifDictionary: [
				kCGImagePropertyExifDateTimeOriginal: "2024:07:01 23:30:15", kCGImagePropertyExifOffsetTimeOriginal: "-05:00",
				kCGImagePropertyExifDateTimeDigitized: "2020:01:01 00:00:00"
			]
		])
		XCTAssertEqual(
			PhotoCaptureDate.extractDay(from: data, now: now, calendar: calendar("Europe/Moscow")), CalendarDay(year: 2024, month: 7, day: 1))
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

	func testMalformedDatesAreRejected() {
		XCTAssertNil(PhotoCaptureDate.day(exif: "2024:02:30 10:00:00"))
		XCTAssertNil(PhotoCaptureDate.day(exif: "2024-07-01 10:00"))
		XCTAssertNil(PhotoCaptureDate.day(exif: "2024:07:01 25:00:00"))
		XCTAssertEqual(PhotoCaptureDate.day(exif: "2024:07:01 09:30:15"), CalendarDay(year: 2024, month: 7, day: 1))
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

	func testADayLaterThanTodayDatesNothing() throws {
		let data = try jpeg([kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:07:02 00:00:00"]])
		// 2024-07-01 09:30:15 UTC.
		let today = Date(timeIntervalSince1970: 1_719_826_215)
		XCTAssertNil(PhotoCaptureDate.extractDay(from: data, now: today, calendar: calendar("UTC")), "A camera whose clock runs ahead")
		XCTAssertEqual(
			PhotoCaptureDate.extractDay(from: data, now: today.addingTimeInterval(86_400), calendar: calendar("UTC")),
			CalendarDay(year: 2024, month: 7, day: 2))
	}
}

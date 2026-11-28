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

	func testTheOriginalDateReadsInItsRecordedOffset() throws {
		let data = try jpeg([
			kCGImagePropertyExifDictionary: [
				kCGImagePropertyExifDateTimeOriginal: "2024:07:01 09:30:15", kCGImagePropertyExifOffsetTimeOriginal: "-05:00",
				kCGImagePropertyExifDateTimeDigitized: "2020:01:01 00:00:00"
			]
		])
		// 14:30:15 UTC.
		XCTAssertEqual(PhotoCaptureDate.extract(from: data, timeZone: moscow), Date(timeIntervalSince1970: 1_719_844_215))
	}

	func testWithoutAnOffsetTheDateReadsAsLocalTime() throws {
		let data = try jpeg([kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "2024:07:01 09:30:15"]])
		// 06:30:15 UTC.
		XCTAssertEqual(PhotoCaptureDate.extract(from: data, timeZone: moscow), Date(timeIntervalSince1970: 1_719_815_415))
	}

	func testTheDigitizedAndThenTheTIFFDateStandIn() throws {
		let digitized = try jpeg([kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeDigitized: "2024:07:01 09:30:15"]])
		XCTAssertEqual(PhotoCaptureDate.extract(from: digitized, timeZone: .gmt), Date(timeIntervalSince1970: 1_719_826_215))
		// ImageIO writes a TIFF dictionary only with something beside the date, as every camera's make.
		let tiff = try jpeg([kCGImagePropertyTIFFDictionary: [kCGImagePropertyTIFFDateTime: "2024:07:01 09:30:15", kCGImagePropertyTIFFMake: "GrowingUp"]])
		XCTAssertEqual(PhotoCaptureDate.extract(from: tiff, timeZone: .gmt), Date(timeIntervalSince1970: 1_719_826_215))
	}

	func testAPhotoWithoutADateOrNotAnImageHasNone() throws {
		XCTAssertNil(PhotoCaptureDate.extract(from: try jpeg([:])))
		XCTAssertNil(PhotoCaptureDate.extract(from: Data("not an image".utf8)))
		let blank = try jpeg([kCGImagePropertyExifDictionary: [kCGImagePropertyExifDateTimeOriginal: "0000:00:00 00:00:00"]])
		XCTAssertNil(PhotoCaptureDate.extract(from: blank), "Cameras write zeros when their clock was never set")
	}

	func testMalformedDatesAndOffsetsAreRejected() {
		XCTAssertNil(PhotoCaptureDate.date(exif: "2024:02:30 10:00:00", offset: nil, timeZone: .gmt))
		XCTAssertNil(PhotoCaptureDate.date(exif: "2024-07-01 10:00", offset: nil, timeZone: .gmt))
		XCTAssertEqual(
			PhotoCaptureDate.date(exif: "2024:07:01 09:30:15", offset: "UTC", timeZone: .gmt), Date(timeIntervalSince1970: 1_719_826_215),
			"An offset it can't read leaves local time")
	}

	func testAFutureDateDatesNothing() {
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = .gmt
		let today = CalendarDay(year: 2024, month: 7, day: 1)
		let morning = Date(timeIntervalSince1970: 1_719_826_215)
		XCTAssertEqual(PhotoCaptureDate.day(of: morning, today: today, calendar: calendar), today)
		XCTAssertNil(PhotoCaptureDate.day(of: morning.addingTimeInterval(86_400), today: today, calendar: calendar))
		XCTAssertNil(PhotoCaptureDate.day(of: nil, today: today, calendar: calendar))
	}
}

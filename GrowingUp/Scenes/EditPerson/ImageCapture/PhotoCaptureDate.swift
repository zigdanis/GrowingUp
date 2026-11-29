import Core
import Foundation
import ImageIO

/// The day a photo was taken, as its own metadata records it on the camera's clock.
enum PhotoCaptureDate {
	/// The capture day `data` records: the EXIF original date, else the digitized one, else the TIFF date. Nil without
	/// any, or when the first one recorded is later than today.
	static func extractDay(from data: Data, now: Date = Date(), calendar: Calendar = .current) -> CalendarDay? {
		guard let source = CGImageSourceCreateWithData(data as CFData, nil),
			let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
		else { return nil }
		let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
		let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
		let dates = [exif[kCGImagePropertyExifDateTimeOriginal], exif[kCGImagePropertyExifDateTimeDigitized], tiff[kCGImagePropertyTIFFDateTime]]
		guard let recorded = dates.lazy.compactMap({ ($0 as? String).flatMap(day(exif:)) }).first else { return nil }
		return recorded <= CalendarDay.today(now: now, calendar: calendar) ? recorded : nil
	}

	/// The day of EXIF's `yyyy:MM:dd HH:mm:ss` when it names a real moment; cameras whose clock was never set write
	/// zeros, which name none.
	static func day(exif text: String) -> CalendarDay? {
		let numbers = text.split(whereSeparator: { $0 == ":" || $0 == " " }).map { Int($0) }
		guard numbers.count == 6, let year = numbers[0], let month = numbers[1], let day = numbers[2], let hour = numbers[3],
			let minute = numbers[4], let second = numbers[5], (0...23).contains(hour), (0...59).contains(minute), (0...60).contains(second)
		else { return nil }
		let recorded = CalendarDay(year: year, month: month, day: day)
		return recorded.isValid ? recorded : nil
	}

	/// The day a Photos library asset without a capture date in its metadata is dated by: the day it was added to the
	/// library, unless that is later than today. A screenshot gets none, as the day it was taken says nothing about when
	/// anyone in it looked like that.
	static func fallbackDay(assetCreationDate: Date?, isScreenshot: Bool, now: Date = Date(), calendar: Calendar = .current) -> CalendarDay? {
		guard !isScreenshot, let assetCreationDate else { return nil }
		let day = CalendarDay(date: assetCreationDate, calendar: calendar)
		return day <= CalendarDay.today(now: now, calendar: calendar) ? day : nil
	}
}

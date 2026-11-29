import Core
import Foundation
import ImageIO

enum PhotoCaptureDate {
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

	static func day(exif text: String) -> CalendarDay? {
		let numbers = text.split(whereSeparator: { $0 == ":" || $0 == " " }).map { Int($0) }
		guard numbers.count == 6, let year = numbers[0], let month = numbers[1], let day = numbers[2], let hour = numbers[3],
			let minute = numbers[4], let second = numbers[5], (0...23).contains(hour), (0...59).contains(minute), (0...60).contains(second)
		else { return nil }
		let recorded = CalendarDay(year: year, month: month, day: day)
		return recorded.isValid ? recorded : nil
	}

	static func fallbackDay(assetCreationDate: Date?, isScreenshot: Bool, now: Date = Date(), calendar: Calendar = .current) -> CalendarDay? {
		guard !isScreenshot, let assetCreationDate else { return nil }
		let day = CalendarDay(date: assetCreationDate, calendar: calendar)
		return day <= CalendarDay.today(now: now, calendar: calendar) ? day : nil
	}
}

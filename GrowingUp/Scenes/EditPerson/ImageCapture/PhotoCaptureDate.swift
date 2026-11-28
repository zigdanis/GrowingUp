import Core
import Foundation
import ImageIO

/// When a photo was taken, as its own metadata records it.
enum PhotoCaptureDate {
	/// The capture instant `data` records: the EXIF original date, else the digitized one, else the TIFF date, each in
	/// the offset recorded beside it or, without one, in `timeZone`, as cameras write local time. Nil without any.
	static func extract(from data: Data, timeZone: TimeZone = .current) -> Date? {
		guard let source = CGImageSourceCreateWithData(data as CFData, nil),
			let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
		else { return nil }
		let exif = properties[kCGImagePropertyExifDictionary] as? [CFString: Any] ?? [:]
		let tiff = properties[kCGImagePropertyTIFFDictionary] as? [CFString: Any] ?? [:]
		let candidates: [(date: Any?, offset: Any?)] = [
			(exif[kCGImagePropertyExifDateTimeOriginal], exif[kCGImagePropertyExifOffsetTimeOriginal]),
			(exif[kCGImagePropertyExifDateTimeDigitized], exif[kCGImagePropertyExifOffsetTimeDigitized]),
			(tiff[kCGImagePropertyTIFFDateTime], exif[kCGImagePropertyExifOffsetTime])
		]
		return candidates.lazy.compactMap { candidate in
			(candidate.date as? String).flatMap { date(exif: $0, offset: candidate.offset as? String, timeZone: timeZone) }
		}.first
	}

	/// The day `date` falls on, unless it is after `today`: a camera whose clock runs ahead dates nothing.
	static func day(of date: Date?, today: CalendarDay, calendar: Calendar = .current) -> CalendarDay? {
		guard let date else { return nil }
		let day = CalendarDay(date: date, calendar: calendar)
		return day > today ? nil : day
	}

	/// Reads EXIF's `yyyy:MM:dd HH:mm:ss` in the zone of `offset`, such as `+03:00`, or of `timeZone` without one.
	static func date(exif text: String, offset: String?, timeZone: TimeZone) -> Date? {
		let numbers = text.split(whereSeparator: { $0 == ":" || $0 == " " }).map { Int($0) }
		guard numbers.count == 6, let year = numbers[0], let month = numbers[1], let day = numbers[2], let hour = numbers[3],
			let minute = numbers[4], let second = numbers[5], year > 0, month > 0, day > 0
		else { return nil }
		var calendar = Calendar(identifier: .gregorian)
		calendar.timeZone = offset.flatMap(Self.timeZone(offset:)) ?? timeZone
		let components = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
		guard components.isValidDate(in: calendar) else { return nil }
		return calendar.date(from: components)
	}

	/// The fixed zone of an EXIF offset such as `+03:00` or `-05:30`.
	private static func timeZone(offset: String) -> TimeZone? {
		let sign: Int
		switch offset.first {
		case "+": sign = 1
		case "-": sign = -1
		default: return nil
		}
		let parts = offset.dropFirst().split(separator: ":").map { Int($0) }
		guard parts.count == 2, let hours = parts[0], let minutes = parts[1], hours <= 14, minutes < 60 else { return nil }
		return TimeZone(secondsFromGMT: sign * (hours * 3600 + minutes * 60))
	}
}

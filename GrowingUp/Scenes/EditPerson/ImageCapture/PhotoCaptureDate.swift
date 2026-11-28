import Core
import Foundation
import ImageIO

/// The day a photo was taken, as its own metadata records it.
///
/// The day is the one on the camera's clock where the photo was taken: a photo taken in Tokyo at 00:15 on May 10 stays a
/// May 10 photo when it is imported in New York, where it was still May 9. The offset recorded beside the date only
/// places the moment on the timeline, so a camera whose clock runs ahead dates nothing.
enum PhotoCaptureDate {
	/// The capture day `data` records: the EXIF original date, else the digitized one, else the TIFF date. Nil without
	/// any, or when the first one recorded lies after `now`.
	static func extractDay(from data: Data, now: Date = Date(), calendar: Calendar = .current) -> CalendarDay? {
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
		guard
			let recorded = candidates.lazy.compactMap({ candidate in
				(candidate.date as? String).flatMap { wallClock(exif: $0).map { ($0, candidate.offset as? String) } }
			}).first
		else { return nil }
		return day(of: recorded.0, offset: recorded.1, now: now, calendar: calendar)
	}

	/// The day of EXIF's `yyyy:MM:dd HH:mm:ss` as the camera's clock showed it, unless it is later than `now`: compared as
	/// an instant in the zone of `offset`, such as `+09:00`, or without a valid offset as a day with today in `calendar`.
	static func day(exif text: String, offset: String?, now: Date, calendar: Calendar = .current) -> CalendarDay? {
		wallClock(exif: text).flatMap { day(of: $0, offset: offset, now: now, calendar: calendar) }
	}

	/// The seconds east of UTC of an EXIF offset: `Z`, or `±HH:MM` in ASCII digits from `-12:00` to `+14:00`, the
	/// farthest any zone reaches west and east; nil for anything else.
	static func secondsFromGMT(offset: String) -> Int? {
		if offset == "Z" { return 0 }
		let characters = Array(offset)
		guard characters.count == 6, characters[3] == ":",
			[1, 2, 4, 5].allSatisfy({ characters[$0].isASCII && characters[$0].isNumber }),
			let hours = Int(String(characters[1...2])), let minutes = Int(String(characters[4...5])),
			(0...59).contains(minutes), hours * 60 + minutes <= (characters[0] == "-" ? 12 : 14) * 60
		else { return nil }
		switch characters[0] {
		case "+": return hours * 3600 + minutes * 60
		case "-": return -(hours * 3600 + minutes * 60)
		default: return nil
		}
	}

	/// The day a Photos library asset without a capture date in its metadata is dated by: the day it was added to the
	/// library, unless that is later than today. A screenshot gets none, as the day it was taken says nothing about when
	/// anyone in it looked like that, and dating it would make it the person's latest photo.
	static func fallbackDay(assetCreationDate: Date?, isScreenshot: Bool, now: Date = Date(), calendar: Calendar = .current) -> CalendarDay? {
		guard !isScreenshot, let assetCreationDate else { return nil }
		let day = CalendarDay(date: assetCreationDate, calendar: calendar)
		return day <= CalendarDay.today(now: now, calendar: calendar) ? day : nil
	}

	// MARK: - Reading

	private static func day(of components: DateComponents, offset: String?, now: Date, calendar: Calendar) -> CalendarDay? {
		guard let year = components.year, let month = components.month, let dayOfMonth = components.day else { return nil }
		let day = CalendarDay(year: year, month: month, day: dayOfMonth)
		guard let seconds = offset.flatMap(secondsFromGMT(offset:)), let zone = TimeZone(secondsFromGMT: seconds) else {
			return day <= CalendarDay.today(now: now, calendar: calendar) ? day : nil
		}
		var recorded = Calendar(identifier: .gregorian)
		recorded.timeZone = zone
		guard let instant = recorded.date(from: components) else { return nil }
		return instant <= now ? day : nil
	}

	/// The components of EXIF's `yyyy:MM:dd HH:mm:ss` when they name a real moment; cameras whose clock was never set
	/// write zeros, which name none.
	private static func wallClock(exif text: String) -> DateComponents? {
		let numbers = text.split(whereSeparator: { $0 == ":" || $0 == " " }).map { Int($0) }
		guard numbers.count == 6, let year = numbers[0], let month = numbers[1], let day = numbers[2], let hour = numbers[3],
			let minute = numbers[4], let second = numbers[5], CalendarDay(year: year, month: month, day: day).isValid,
			(0...23).contains(hour), (0...59).contains(minute), (0...60).contains(second)
		else { return nil }
		return DateComponents(year: year, month: month, day: day, hour: hour, minute: minute, second: second)
	}
}

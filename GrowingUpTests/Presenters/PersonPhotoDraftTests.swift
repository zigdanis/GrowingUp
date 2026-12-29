import Core
import XCTest

@testable import GrowingUp

final class PersonPhotoDraftTests: XCTestCase {
	private let recorded = CalendarDay(year: 2021, month: 6, day: 20)
	private let addedAt = Date(timeIntervalSince1970: 1_795_867_200)
	private let crop = PhotoCrop(minX: 0.1, minY: 0.2, width: 0.5, height: 0.375)

	func testAPickedPhotoTakesItsDayAndWhereItCameFrom() {
		let dated = PersonPhotoDraft(framed(takenDay: recorded, dateSource: .exif), addedAt: addedAt)
		XCTAssertEqual(dated.date, .day(recorded))
		XCTAssertEqual(dated.source, .exif)
		XCTAssertEqual(dated.exifDay, recorded)

		let byHand = PersonPhotoDraft(framed(takenDay: recorded, dateSource: .manual), addedAt: addedAt)
		XCTAssertEqual(byHand.date, .day(recorded))
		XCTAssertEqual(byHand.source, .manual)
		XCTAssertNil(byHand.exifDay)

		for source in [PhotoDateSource.exif, .manual, .unspecified] {
			let undated = PersonPhotoDraft(framed(takenDay: nil, dateSource: source), addedAt: addedAt)
			XCTAssertEqual(undated.date, .undated)
			XCTAssertEqual(undated.source, .unspecified)
			XCTAssertNil(undated.exifDay)
		}
	}

	func testTheSourceFollowsTheDate() {
		var draft = PersonPhotoDraft(framed(takenDay: recorded, dateSource: .exif), addedAt: addedAt)
		draft.date = .month(6, of: 2021)
		XCTAssertEqual(draft.source, .manual, "Its month is less than the file records")
		draft.date = .undated
		XCTAssertEqual(draft.source, .unspecified)
		draft.date = .day(recorded)
		XCTAssertEqual(draft.source, .exif)
		XCTAssertEqual(draft.exifDay, recorded)
	}

	func testAPhotoIsFramedFromItsOriginal() {
		let source = UIImage()
		let draft = PersonPhotoDraft(FramedPhoto(source: source, crop: crop, picture: UIImage()), addedAt: addedAt)
		XCTAssertTrue(draft.framingSource.uiImage === source)
		XCTAssertEqual(draft.savedCrop, crop)
	}

	func testAPhotoWithoutAnOriginalKeepsItsPictureAsOneOnceReframed() {
		var draft = PersonPhotoDraft(PersonPhoto(id: UUID(), appPicId: UUID(), addedAt: addedAt))
		let picture = draft.appImage.id
		XCTAssertEqual(draft.framingSource.id, picture)
		XCTAssertNil(draft.savedCrop, "Its region was never stored")

		var kept = draft
		kept.keepAppImageAsOriginal()
		XCTAssertEqual(kept.savedCrop, .whole, "It shows all of itself")

		draft.reframe(framed(takenDay: nil, dateSource: .unspecified))
		XCTAssertEqual(draft.framingSource.id, picture)
		XCTAssertNotEqual(draft.appImage.id, picture)
		XCTAssertEqual(draft.savedCrop, crop)
	}

	func testANewPhotoCountsAsAddedAfterEveryOther() {
		var timeline = PhotoTimelineDraft(person: nil)
		let photo = framed(takenDay: nil, dateSource: .unspecified)
		for offset in 0..<3 {
			let draft = timeline.draft(of: photo, now: addedAt)
			XCTAssertEqual(draft.addedAt, addedAt.addingTimeInterval(TimeInterval(offset)))
			timeline.append(draft)
		}
		let later = addedAt.addingTimeInterval(60)
		XCTAssertEqual(timeline.draft(of: photo, now: later).addedAt, later)
	}

	private func framed(takenDay: CalendarDay?, dateSource: PhotoDateSource) -> FramedPhoto {
		FramedPhoto(source: UIImage(), crop: crop, picture: UIImage(), takenDay: takenDay, dateSource: dateSource)
	}
}

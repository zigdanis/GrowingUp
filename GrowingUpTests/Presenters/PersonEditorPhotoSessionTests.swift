import Core
import XCTest

@testable import GrowingUp

@MainActor
final class PersonEditorPhotoSessionTests: XCTestCase {
	private let now = Date(timeIntervalSince1970: 1_795_867_200)

	func testANewOriginalWaitsOnDiskOnceAnotherPhotoIsFramed() async throws {
		let editor = await newPersonEditor()
		editor.addPhoto(framed(takenOn: day(2021, 6, 1)), from: .photos)
		let first = try XCTUnwrap(editor.selectedPhotoID)
		let staged = try await stagedURL(of: first, in: editor)
		XCTAssertTrue(FileManager.default.fileExists(atPath: staged.path))
		XCTAssertNotNil(editor.originalImage?.uiImage, "The photo being framed keeps its pixels")

		editor.addPhoto(framed(takenOn: day(2022, 6, 1)), from: .photos)

		let waiting = try XCTUnwrap(editor.photos.first { $0.id == first }?.originalImage)
		XCTAssertNil(waiting.uiImage, "A photo not being framed holds no decoded original")
		XCTAssertEqual(waiting.stagedOriginalURL, staged)
		editor.selectPhoto(first)
		let reloaded = await editor.loadFramingSource()
		XCTAssertEqual(reloaded.map { CropGeometry.pixelSize(of: $0) }, CGSize(width: 90, height: 120), "Framed again from its file")
	}

	func testTheStagedFolderGoesWithItsSession() async throws {
		var store: StagedOriginalStore? = StagedOriginalStore()
		let url = try await XCTUnwrap(store).stage(Self.image(width: 30, height: 40), id: UUID())
		let directory = try XCTUnwrap(store).directory
		XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
		store = nil
		XCTAssertFalse(FileManager.default.fileExists(atPath: directory.path), "Cancel or a finished session leaves nothing behind")
	}

	private func stagedURL(of id: UUID, in editor: PersonEditorPresenter) async throws -> URL {
		let deadline = ContinuousClock.now + .seconds(60)
		while ContinuousClock.now < deadline {
			if let url = editor.photos.first(where: { $0.id == id })?.originalImage?.stagedOriginalURL { return url }
			try await Task.sleep(for: .milliseconds(10))
		}
		throw CoreError.missingValue
	}

	private func newPersonEditor() async -> PersonEditorPresenter {
		let gateway = PersonsGatewaySpy()
		gateway.fetchPersonsResultToBeReturned = .success([])
		let editor = SceneConfigurator(gateway: gateway, now: { [now] in now }).editor(person: nil, onMutation: { _ in })
		await editor.load()
		editor.dayOfBirth = Calendar.current.date(from: DateComponents(year: 2018, month: 3, day: 2))!
		return editor
	}

	private func framed(takenOn day: CalendarDay? = nil) -> FramedPhoto {
		let photo = Self.image(width: 90, height: 120)
		return FramedPhoto(source: photo, crop: .whole, picture: photo, takenDay: day, dateSource: .exif)
	}

	private func day(_ year: Int, _ month: Int, _ day: Int) -> CalendarDay {
		CalendarDay(year: year, month: month, day: day)
	}

	private static func image(width: Int, height: Int) -> UIImage {
		let format = UIGraphicsImageRendererFormat()
		format.scale = 1
		let size = CGSize(width: width, height: height)
		return UIGraphicsImageRenderer(size: size, format: format).image { context in
			UIColor.orange.setFill()
			context.fill(CGRect(origin: .zero, size: size))
		}
	}
}

import XCTest

@testable import GrowingUp

final class PersonPageLayoutTests: XCTestCase {
	func testTheWindowsShapePicksTheLayout() {
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 440, height: 956)), .phone, "The widest iPhone")
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 449, height: 700)), .phone, "Just under the limit")
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 0, height: 0)), .phone, "Not measured yet")
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 450, height: 700)), .widePortrait, "The limit itself")
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 466, height: 678)), .widePortrait, "iPhone Duo's outer display")
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 744, height: 1133)), .widePortrait, "iPad mini")
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 951, height: 669)), .landscape, "iPhone Duo unfolded")
		XCTAssertEqual(PersonPageLayout(window: CGSize(width: 700, height: 700)), .landscape, "A square window")
	}

	func testOnlyAPhonesWideWindowsSpanAFold() {
		XCTAssertFalse(PersonPageLayout.phone.spansFold(idiom: .phone))
		XCTAssertTrue(PersonPageLayout.widePortrait.spansFold(idiom: .phone), "iPhone Duo upright")
		XCTAssertTrue(PersonPageLayout.landscape.spansFold(idiom: .phone), "iPhone Duo unfolded")
		for layout in [PersonPageLayout.phone, .widePortrait, .landscape] {
			XCTAssertFalse(layout.spansFold(idiom: .pad), "\(layout) on iPad")
		}
	}
}

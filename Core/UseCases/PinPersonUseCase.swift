import Foundation

public protocol PinPersonUseCase {
	/// Puts the person with `personID` on the widgets or takes them off; the widgets hold up to six people.
	func setOnWidget(_ isOnWidget: Bool, personID: UUID) async throws -> Person
}

import Foundation

public final class PinPersonUseCaseImplementation: PinPersonUseCase {
	let personsGateway: PersonsGateway

	public init(personsGateway: PersonsGateway) {
		self.personsGateway = personsGateway
	}

	public func setOnWidget(_ isOnWidget: Bool, personID: UUID) async throws -> Person {
		try await personsGateway.setOnWidget(isOnWidget, personID: personID)
	}
}

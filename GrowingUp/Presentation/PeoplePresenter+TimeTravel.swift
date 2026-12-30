import Core
import Foundation

extension PeoplePresenter {
	var referenceClock: ReferenceClock { configurator.referenceClock }

	/// Keeps the chosen day within the people's range; until they are read, a saved day stays as it is.
	func normalizeReferenceDay() {
		guard hasLoadedPeople else { return }
		timeTravel.normalize()
	}

	/// Everyone the store holds now: a removed person whose tile is still leaving is gone already.
	var storedPersons: [Person] {
		persons.filter { $0.id != leavingID }
	}
}

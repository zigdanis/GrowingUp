import Core
import Foundation

/// The order of people on the mosaic as the store holds it, and the moves that change the order shown.
///
/// The mosaic shows a new order at once and stores it later, so the shown and the stored order can differ for a while;
/// this remembers the stored one, which a failed save puts the people back to.
struct MosaicOrder {
	private var stored: [UUID: Int]

	/// The order the store holds for these freshly read people.
	init(storedIn people: [Person]) {
		stored = Dictionary(people.map { ($0.id, $0.displayOrder) }, uniquingKeysWith: { first, _ in first })
	}

	/// Notes the place a saved person has in the store.
	mutating func noteStored(_ person: Person) {
		stored[person.id] = person.displayOrder
	}

	/// Notes a whole order the store now holds, first to last.
	mutating func noteStored(order: [UUID]) {
		for (index, id) in order.enumerated() { stored[id] = index + 1 }
	}

	/// Forgets a person the store no longer holds.
	mutating func forget(_ id: UUID) {
		stored[id] = nil
	}

	/// `people` put back in the order the store holds; anyone it has no place for keeps theirs.
	func restoringStored(_ people: [Person]) -> [Person] {
		people.map { person in
			var person = person
			person.displayOrder = stored[person.id] ?? person.displayOrder
			return person
		}
		.sorted()
	}

	/// `people` with the person `id` moved to `index`, clamped to the mosaic; nil when nothing moves.
	static func moving(_ id: UUID, to index: Int, in people: [Person]) -> [Person]? {
		guard let source = people.firstIndex(where: { $0.id == id }) else { return nil }
		let destination = min(max(index, 0), people.count - 1)
		guard source != destination else { return nil }
		var reordered = people
		reordered.insert(reordered.remove(at: source), at: destination)
		return reordered
	}

	/// `people` with the person `id` moved `offset` places along the mosaic; the tile of `leavingID` does not count as a
	/// place, and a leaving person cannot move. Nil when nothing moves.
	static func shifting(_ id: UUID, by offset: Int, in people: [Person], leavingID: UUID?) -> [Person]? {
		let staying = people.filter { $0.id != leavingID }
		guard let index = staying.firstIndex(where: { $0.id == id }) else { return nil }
		let neighbour = staying[min(max(index + offset, 0), staying.count - 1)].id
		guard let destination = people.firstIndex(where: { $0.id == neighbour }) else { return nil }
		return moving(id, to: destination, in: people)
	}

	/// `people` numbered in the order shown, from 1, skipping the tile of `leavingID`, which has no place left to store.
	static func numbering(_ people: [Person], leavingID: UUID?) -> [Person] {
		var numbered = people
		for (place, index) in numbered.indices.filter({ numbered[$0].id != leavingID }).enumerated() {
			numbered[index].displayOrder = place + 1
		}
		return numbered
	}
}

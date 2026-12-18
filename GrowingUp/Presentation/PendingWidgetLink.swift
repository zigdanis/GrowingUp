import Core
import Foundation

/// A widget link the app was opened with, held until the people are read so it can be followed then.
///
/// A link to a person and the "Add person" link are held apart: a later person link replaces an earlier one, but neither
/// kind clears the other. Taking a link always lets go of it, whether or not it still leads anywhere.
struct PendingWidgetLink {
	private var personLink: WidgetLink?
	private var addsPerson = false

	mutating func hold(_ link: WidgetLink) {
		if link == .addPerson {
			addsPerson = true
		} else {
			personLink = link
		}
	}

	/// The person the held link opens among `persons`, or nil when it names nobody there. A place counts among the
	/// pinned people in mosaic order, as the widgets number them.
	mutating func takePerson(in persons: [Person]) -> UUID? {
		defer { personLink = nil }
		switch personLink {
		case let .person(id):
			return persons.contains(where: { $0.id == id }) ? id : nil
		case let .personIndex(index):
			let pinned = persons.filter(\.isOnWidget).sorted()
			return pinned.indices.contains(index) ? pinned[index].id : nil
		case .addPerson, nil:
			return nil
		}
	}

	/// Whether an "Add person" link was held.
	mutating func takeAddPerson() -> Bool {
		defer { addsPerson = false }
		return addsPerson
	}

	/// Lets go of every held link, so a link from before a failed read is never followed after a later one succeeds.
	mutating func drop() {
		personLink = nil
		addsPerson = false
	}
}

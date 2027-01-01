import Foundation

/// The full-screen cover over the mosaic, which shows the viewer's pages or a new person: what it shows, the tile it
/// zooms from and back into, and what waits for it to close.
struct MosaicCover: Equatable {
	/// The person the viewer shows, or last showed, and whose mosaic tile it zooms from and back into; nil while a new
	/// person is added, which names the "Add" button as the place the cover grows out of and shrinks back into.
	///
	/// It outlives the viewer, so a dismissal still knows its tile, and after an add it names the new tile to scroll to.
	private(set) var personID: UUID?
	/// Whether the cover is over the mosaic. SwiftUI closes it through this too; whatever waits for the close stays until
	/// `finishClosing()`.
	var isOpen = false
	/// Whether the cover shows a new person's empty edit mode rather than the viewer's pages. It lasts until the cover has
	/// closed, so a cancelled new person shrinks back into the button as the empty page it was; a saved one becomes
	/// their own page, which shrinks into their new tile.
	private(set) var isAddingPerson = false
	/// A removed person whose tile stays until the viewer has zoomed back into it; `takeLeaving()` then lets it go.
	private(set) var leavingID: UUID?
	private var opensWidgetPeopleOnceClosed = false

	// MARK: - Showing

	mutating func showNewPerson() {
		personID = nil
		isAddingPerson = true
		isOpen = true
	}

	mutating func show(_ id: UUID) {
		personID = id
		isAddingPerson = false
		isOpen = true
	}

	/// Names the person with `id` as the one shown; true when that turned the open viewer to another page. The pager also
	/// reports the page it already shows, as when it first appears.
	@discardableResult
	mutating func turn(to id: UUID) -> Bool {
		let isAnotherPage = id != personID && isOpen && !isAddingPerson
		personID = id
		return isAnotherPage
	}

	// MARK: - Closing

	mutating func close() { isOpen = false }

	/// Closes on a new person who was just saved, whose page shrinks into their new tile.
	mutating func close(onAdded id: UUID) {
		personID = id
		isAddingPerson = false
		isOpen = false
	}

	/// Closes on a removed person, whose tile stays until the viewer has zoomed back into it.
	mutating func close(onRemoved id: UUID) {
		personID = id
		leavingID = id
		isOpen = false
	}

	/// Closes to make room for the "On widget" sheet; false when the cover is not open, so the sheet need not wait.
	mutating func closeForWidgetPeople() -> Bool {
		guard isOpen else { return false }
		isOpen = false
		opensWidgetPeopleOnceClosed = true
		return true
	}

	/// Drops the "On widget" sheet that waits for the cover to close, if any.
	mutating func cancelWidgetPeople() { opensWidgetPeopleOnceClosed = false }

	/// Notes that the cover has closed; true when the "On widget" sheet waited for it. Call it only while the cover is
	/// not open again.
	mutating func finishClosing() -> Bool {
		isAddingPerson = false
		defer { opensWidgetPeopleOnceClosed = false }
		return opensWidgetPeopleOnceClosed
	}

	// MARK: - Removed people

	/// The removed person whose tile can leave the mosaic now, if one still waits.
	mutating func takeLeaving() -> UUID? {
		guard let id = leavingID else { return nil }
		leavingID = nil
		if personID == id { personID = nil }
		return id
	}

	/// Names nobody, as the person it named is gone and no viewer has to zoom back into their tile.
	mutating func forgetPerson() { personID = nil }
}

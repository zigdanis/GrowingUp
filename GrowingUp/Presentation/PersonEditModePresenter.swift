import Core
import Observation
import SwiftUI

/// The in-place edit mode of an existing person's page or of a new, still empty person: what the screen shows and does
/// while it edits, on top of the `PersonEditorPresenter` session that holds the draft and saves or removes it.
///
/// The mode only ends through Cancel, which drops the draft at once without asking, or Done, which saves it. Leaving the
/// app keeps the draft as it is. `PeoplePresenter` owns the session, so a widget link or a newer session that replaces
/// it ends the mode as well.
@MainActor
@Observable
final class PersonEditModePresenter {
	let editor: PersonEditorPresenter
	/// The centred card over the screen, if any; there is only ever one.
	private(set) var popover: PersonEditPopover?
	/// Whether the removal alert is up.
	var isConfirmingRemoval = false
	private(set) var statusMessage: String?
	/// The photo being framed: the person's original, or a main picture saved before originals were kept; `nil` without a
	/// main picture or until it loads.
	var photo: UIImage? { editedPhoto.photo }
	/// The widget picture shown as it is while no main photo shows, as the person's page shows it: only a main photo
	/// is framed. `nil` while there is a main photo, without a widget picture, or until it loads.
	private(set) var backdrop: UIImage?
	/// Whether no picture of the draft loads, so it shows the person's monogram, as their page does. A new person's draft
	/// has none, as it gets its own monogram colour only once added.
	private(set) var showsMonogram: Bool
	/// Where the photo sits now, rubber-banding while a pinch or drag moves it.
	var framing: PhotoFraming { editedPhoto.framing }
	/// Whether a pinch or drag is moving the photo.
	var isFraming: Bool { editedPhoto.isMoving }
	/// Whether Done is rendering the framing and saving.
	private(set) var isFinishing = false
	var isTransitioningPhoto: Bool { activeTransitions > 0 }
	private var activeTransitions = 0
	/// How far the import of several photos picked at once has got; nil while none is under way.
	private(set) var photoImport: PhotoImportProgress?
	var isImportingPhotos: Bool { photoImport != nil }
	@ObservationIgnored private var importTask: Task<Void, Never>?
	/// Whether the session ended, as a widget link or a new session ends it: an import under way stops without a
	/// summary, and none starts.
	@ObservationIgnored private var isImportAbandoned = false
	private var editedPhoto: EditedPhoto
	/// Where the photo shows what the saved main picture shows, as the viewer did: Done saves nothing new from here.
	var savedFraming: PhotoFraming { editedPhoto.savedFraming }
	private var unsavedReframes: Set<UUID> = []
	private var reframeCommit: Task<Void, Never>?
	private let now: () -> Date
	let calendar: Calendar
	let locale: Locale
	private let onCancel: () -> Void

	init(
		editor: PersonEditorPresenter, now: @escaping () -> Date, referenceDay: CalendarDay? = nil, calendar: Calendar = .autoupdatingCurrent,
		locale: Locale = .autoupdatingCurrent, idiom: UIUserInterfaceIdiom = UIDevice.current.userInterfaceIdiom,
		onCancel: @escaping () -> Void
	) {
		self.editor = editor
		// A person without any picture shows the monogram at once; a picture that is loading never flashes it first.
		showsMonogram = editor.person != nil && editor.appImage == nil && editor.widgetImage == nil
		self.now = now
		self.calendar = calendar
		self.locale = locale
		editedPhoto = EditedPhoto(idiom: idiom)
		self.onCancel = onCancel
		if let referenceDay, let viewed = editor.person?.photo(on: referenceDay, calendar: calendar) {
			editor.selectPhoto(viewed.id)
		}
	}

	// MARK: - Fields

	/// The day of birth on its capsule, such as "Apr 19, 2026" or "19 апр. 2026 г.".
	var dateText: String {
		editor.birthday.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: locale, calendar: calendar))
	}

	/// The time of birth on its capsule, always shown; midnight, such as "00:00", stands for an unknown time.
	var timeText: String {
		editor.birthday.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: locale, calendar: calendar))
	}

	/// The age the edited birthday gives right now, such as "5 years, 3 months": it confirms the date was entered right.
	var ageText: String {
		AgeSummary(birthday: editor.birthday, now: now(), finestUnit: .minutes, calendar: calendar).localizedCompact(locale: locale)
	}

	/// The removal alert's title with the person's saved name.
	var removalTitle: String {
		String(localized: "Remove \(editor.person?.name ?? editor.name)?", locale: locale)
	}

	/// Whether the draft is a new person, who is only added by Done.
	var isNewPerson: Bool { editor.person == nil }

	var showsWidgetPictureButton: Bool { editor.primaryPhoto != nil }

	/// A new person has nobody to remove yet.
	var showsRemoveButton: Bool { !isNewPerson }

	var isLoadedPhotoCurrent: Bool { editedPhoto.isCurrent(for: editor.selectedPhotoID) }

	/// Whether the photo was moved or zoomed away from how the viewer showed it.
	var hasReframed: Bool { editedPhoto.isReframed(for: editor.selectedPhotoID) }

	/// Done saves a changed draft with a name, a new framing counting as a change.
	var canSave: Bool {
		!isFinishing && !isTransitioningPhoto && !isImportingPhotos && (editor.canSave || (hasReframed && editor.isReadyToSave))
	}

	/// Cancel waits while a save is in flight or photos are being imported.
	var canCancel: Bool { !isFinishing && !editor.isBusy && !isImportingPhotos }

	// MARK: - Actions

	func show(_ popover: PersonEditPopover) {
		isConfirmingRemoval = false
		self.popover = popover
		if !popover.isPhotoDate { editor.analytics.track(.birthdayPickerOpened(popover)) }
	}

	func dismissPopover() { popover = nil }

	func confirmRemoval() {
		popover = nil
		isConfirmingRemoval = true
	}

	/// Drops every edit at once; the draft is not worth a question.
	func cancel() {
		guard canCancel else { return }
		onCancel()
	}

	/// Renders a new framing of the photo into the main picture and saves the draft through the editor, which then closes
	/// the mode; true when the save landed. The photo itself stays whole, so the next framing can reach back to all of it.
	@discardableResult
	func done() async -> Bool {
		guard canSave else { return false }
		isFinishing = true
		defer { isFinishing = false }
		await commitPendingReframe()
		guard await editor.save() else { return false }
		let stored = Set(editor.photos.map(\.id))
		if !unsavedReframes.isDisjoint(with: stored) { editor.analytics.track(.photoReframed) }
		unsavedReframes = []
		return true
	}

	/// Removes the person; true when the removal landed.
	@discardableResult
	func remove() async -> Bool {
		isConfirmingRemoval = false
		return await editor.remove()
	}

	func prepareToAddPhoto() async {
		await transition {}
	}

	func placePhoto(_ framed: FramedPhoto, from source: ImageCaptureSource) async {
		await transition { [self] in
			guard editor.canAddPhoto else { return }
			editor.addPhoto(framed, from: source)
			guard let added = editor.selectedPhoto else { return }
			if let taken = added.exifDay {
				statusMessage = String(localized: "Date from photo: \(TimeTravelFormat.date(taken, locale: locale, calendar: calendar))", locale: locale)
			} else {
				statusMessage = added.isDated ? nil : String(localized: "No capture date — tap to set", locale: locale)
			}
		}
	}

	func clearStatusMessage() { statusMessage = nil }

	func selectPhoto(_ id: UUID) async {
		guard !isTransitioningPhoto, id != editor.selectedPhotoID else { return }
		await transition { [self] in
			editor.selectPhoto(id)
			statusMessage = nil
		}
	}

	func removeSelectedPhoto() {
		clearStatusMessage()
		editor.removeMainPhoto()
	}

	func widgetFramingSource() async -> UIImage? {
		guard !isTransitioningPhoto, !isFinishing else { return nil }
		return await transition { [self] in
			if editor.selectedPhotoID == editor.primaryPhotoID, isLoadedPhotoCurrent { return photo }
			return await editor.loadPrimaryFramingSource()
		}
	}

	private func transition<T>(_ change: () async -> T) async -> T {
		activeTransitions += 1
		defer { activeTransitions -= 1 }
		await commitPendingReframe()
		return await change()
	}

	private func commitPendingReframe() async {
		if let reframeCommit {
			await reframeCommit.value
			return
		}
		guard hasReframed, let photo, let geometry = geometry(of: photo), let targetID = editor.selectedPhotoID else { return }
		let committed = framing
		let task = Task { [self] in
			let framed = await geometry.output(of: photo, scale: committed.scale, offset: committed.offset)
			guard editor.reframePhoto(id: targetID, framed: framed) else { return }
			unsavedReframes.insert(targetID)
			guard editor.selectedPhotoID == targetID else { return }
			editedPhoto.noteSaved(committed)
		}
		reframeCommit = task
		await task.value
		reframeCommit = nil
	}

	/// Places a separately framed circle as the widget picture.
	func placeWidgetPicture(_ framed: FramedPhoto, primaryPhotoID: UUID?) {
		guard primaryPhotoID == editor.primaryPhotoID else { return }
		editor.setWidgetPhoto(framed)
		editor.analytics.track(.widgetPictureFramed)
	}

	// MARK: - Framing

	/// Loads the photo the draft's main picture is framed from, else its widget picture as the backdrop, else settles on
	/// the monogram: the person's page picks the same way. The photo opens on the region its main picture shows, as the
	/// viewer showed it; the same photo loaded again, as when the screen returns from the widget picture's crop, keeps
	/// its framing.
	func loadPhoto() async {
		let targetTimelineID = editor.selectedPhotoID
		// The same photo stays loaded, and framed as it was, when only a picture framed from it changed.
		if isLoadedPhotoCurrent { return }
		let loaded = await editor.loadFramingSource()
		guard !Task.isCancelled, editor.selectedPhotoID == targetTimelineID else { return }
		editedPhoto.show(loaded, id: targetTimelineID, savedCrop: savedCrop)
		guard loaded == nil else {
			backdrop = nil
			showsMonogram = false
			return
		}
		let widgetPicture = await editor.loadWidgetPicture()
		guard !Task.isCancelled else { return }
		backdrop = widgetPicture
		showsMonogram = widgetPicture == nil && !isNewPerson
	}

	/// Takes the window's size and safe area, which the photo is framed on.
	func updateCanvas(_ size: CGSize, safeAreaInsets: EdgeInsets) {
		editedPhoto.layOut(on: size, safeAreaInsets: safeAreaInsets, selectedID: editor.selectedPhotoID, savedCrop: savedCrop)
	}

	/// The region of the photo the saved main picture shows; `nil` for a legacy picture, whose region was never stored.
	private var savedCrop: PhotoCrop? { editor.originalImage == nil ? nil : editor.mainCrop }

	/// The crop math of framing `photo` on the window; `nil` until its size is known.
	func geometry(of photo: UIImage) -> CropGeometry? { editedPhoto.geometry(of: photo) }

	func drag(by translation: CGSize) { editedPhoto.drag(by: translation, selectedID: editor.selectedPhotoID) }

	func endDrag() { editedPhoto.endDrag(selectedID: editor.selectedPhotoID) }

	func magnify(by magnification: CGFloat) { editedPhoto.magnify(by: magnification, selectedID: editor.selectedPhotoID) }

	func endMagnify() { editedPhoto.endMagnify(selectedID: editor.selectedPhotoID) }

	/// Puts the photo back as the viewer showed it.
	func resetFraming() { editedPhoto.reset(selectedID: editor.selectedPhotoID) }
}

// MARK: - Importing photos

extension PersonEditModePresenter {
	/// Adds several photos picked at once, as many as the person has room for, each framed centred as the crop step
	/// opens it; any can be framed again before Done. They load one at a time, so only one original is decoded at once.
	/// The newest of them shows once they are in. Ignored while an import is already running.
	func importPhotos(_ photos: [LibraryPhoto]) {
		guard importTask == nil, !isImportAbandoned else { return }
		let batch = Array(photos.prefix(editor.photoSlotsLeft))
		guard !batch.isEmpty else { return }
		photoImport = PhotoImportProgress(total: batch.count)
		importTask = Task { [weak self] in await self?.runImport(of: batch) }
	}

	/// Stops an import; the photos already added stay, and the one still loading is dropped.
	func stopImportingPhotos() { importTask?.cancel() }

	/// Ends the session's importing when the session ends, as a widget link or a new session ends it: nothing more is
	/// loaded, shown or counted for a draft that is gone.
	func abandonImport() {
		isImportAbandoned = true
		importTask?.cancel()
	}

	private func runImport(of batch: [LibraryPhoto]) async {
		await transition { [self] in
			var added: Set<UUID> = []
			for photo in batch {
				guard !Task.isCancelled else { break }
				if let id = await importPhoto(photo) { added.insert(id) }
				photoImport?.done += 1
			}
			if !isImportAbandoned { finishImport(added: added, of: batch.count) }
		}
		photoImport = nil
		importTask = nil
	}

	private func importPhoto(_ photo: LibraryPhoto) async -> UUID? {
		guard let picked = try? await photo.load(), !Task.isCancelled, let geometry = geometry(of: picked.image) else { return nil }
		let centred = geometry.centredFraming
		let framed = await geometry.output(of: picked.image, scale: centred.scale, offset: centred.offset)
		return await editor.importPhoto(framed.dated(like: picked))
	}

	/// Shows the newest photo the import added and says how many landed; the batch is counted here, where it ends.
	private func finishImport(added: Set<UUID>, of total: Int) {
		let imported = editor.orderedPhotos.filter { added.contains($0.id) }
		if let newest = imported.last {
			editor.selectPhoto(newest.id)
			editor.analytics.track(.photosImported(count: imported.count))
		}
		let undated = imported.filter { !$0.isDated }.count
		statusMessage =
			if imported.count < total, undated > 0 {
				String(localized: "\(imported.count) of \(total) photos added, \(undated) without a date", locale: locale)
			} else if imported.count < total {
				String(localized: "\(imported.count) of \(total) photos added", locale: locale)
			} else if undated > 0 {
				String(localized: "\(imported.count) photos added, \(undated) without a date", locale: locale)
			} else {
				String(localized: "\(imported.count) photos added", locale: locale)
			}
	}
}

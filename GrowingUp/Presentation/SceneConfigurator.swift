import Core
import UIKit

@MainActor
struct SceneConfigurator {
	let fetchUseCase: FetchPersonsUseCase
	let addUseCase: AddPersonUseCase
	let editUseCase: EditPersonUseCase
	let removeUseCase: RemovePersonUseCase
	let reorderUseCase: ReorderPersonsUseCase
	let loadImage: (PersonImage) async throws -> UIImage
	/// Decodes a person's stored original at its full size, for framing their pictures.
	let loadOriginal: (PersonImage) async throws -> UIImage
	/// A mosaic tile's thumbnail of a stored picture, at most the given pixels on its longer side: kept on disk between
	/// launches, else decoded without caching the full-size picture.
	let loadThumbnail: (PersonImage, Int) async throws -> TileThumbnail
	let now: () -> Date
	let photoFixtures: [UIImage]?
	/// Product events and handled failures; silent in tests, previews and UI-test launches.
	let analytics: AnalyticsGateway
	/// Times the App Store rating request; nil where the app never asks: tests, previews and verification launches.
	let reviewPrompter: ReviewPrompter?
	/// The earlier libraries store recovery set aside; nil where there are none to find: tests, previews and UI tests.
	let preservedStores: PreservedStoreGateway?
	/// Reads the whole library for an export and adds a backup's people back; nil where the Backup sheet offers neither.
	let backup: PeopleBackupGateway?
	/// Keeps a copy of the library in the person's iCloud and restores from it; nil where nothing may touch the real
	/// iCloud: tests, previews and UI-test launches.
	let iCloudBackup: ICloudBackupService?
	/// Shows the Home Screen widget hint on the mosaic; nil where it never shows: tests, previews and verification
	/// launches other than `GROWINGUP_WIDGET_HINT=force`.
	let widgetHinter: WidgetHinter?
	/// The day the mosaic and the viewer look at people on. Only the live app keeps it between launches; tests, previews
	/// and UI-test launches start in the present and keep nothing.
	let referenceClock: ReferenceClock

	init(
		gateway: PersonsGateway, loadImage: @escaping (PersonImage) async throws -> UIImage = ImagesCache.loadImageFromDiskOrMemory,
		loadOriginal: @escaping (PersonImage) async throws -> UIImage = ImagesCache.loadOriginal,
		loadThumbnail: @escaping (PersonImage, Int) async throws -> TileThumbnail = ImagesCache.loadTileThumbnail,
		now: @escaping () -> Date = Date.init, photoFixtures: [UIImage]? = nil, analytics: AnalyticsGateway = NoopAnalyticsGateway(),
		reviewPrompter: ReviewPrompter? = nil, preservedStores: PreservedStoreGateway? = nil, backup: PeopleBackupGateway? = nil,
		iCloudBackup: ICloudBackupService? = nil, widgetHinter: WidgetHinter? = nil, referenceClock: ReferenceClock? = nil
	) {
		self.referenceClock = referenceClock ?? .ephemeral(now: now)
		self.analytics = analytics
		self.preservedStores = preservedStores
		self.backup = backup
		self.iCloudBackup = iCloudBackup
		self.reviewPrompter = reviewPrompter
		self.widgetHinter = widgetHinter
		self.loadImage = loadImage
		self.loadOriginal = loadOriginal
		self.loadThumbnail = loadThumbnail
		self.now = now
		self.photoFixtures = photoFixtures
		fetchUseCase = FetchPersonsUseCaseImplementation(personsGateway: gateway)
		addUseCase = AddPersonUseCaseImplementation(personsGateway: gateway)
		editUseCase = EditPersonUseCaseImplementation(personsGateway: gateway)
		removeUseCase = RemovePersonUseCaseImplementation(personsGateway: gateway)
		reorderUseCase = ReorderPersonsUseCaseImplementation(personsGateway: gateway)
	}

	/// An editing session for `person`, or a new person, dating photos in the reference clock's time zone.
	func editor(
		person: Person?, onMutation: @escaping (PersonMutation) -> Void
	) -> PersonEditorPresenter {
		PersonEditorPresenter(
			person: person, addUseCase: addUseCase, editUseCase: editUseCase,
			removeUseCase: removeUseCase, fetchUseCase: fetchUseCase,
			now: now(), clock: now, loadImage: loadImage, loadOriginal: loadOriginal, photoFixtures: photoFixtures, analytics: analytics,
			calendar: referenceClock.calendar,
			onError: { [weak reviewPrompter, weak widgetHinter] in
				reviewPrompter?.noteSetback()
				widgetHinter?.noteSetback()
			}, onMutation: onMutation)
	}

	/// An alert or a removal: the session is no moment for a rating request or the widget hint.
	func noteSetback() {
		reviewPrompter?.noteSetback()
		widgetHinter?.noteSetback()
	}

	/// The stored people changed, or were first read: the iCloud backup follows a moment later.
	func libraryChanged() {
		iCloudBackup?.libraryChanged()
	}

	static func live(analytics: AnalyticsGateway) -> SceneConfigurator {
		let gateway = CoreDataPersonsGateway(coreDataStack: CoreDataStackImplementation.sharedInstance)
		let reviewStore = ReviewPromptStore()
		let reviewPrompter = ReviewPromptMode.current().map { ReviewPrompter(store: reviewStore, mode: $0) }
		// The hint counts days and visits as the rating prompt stores them.
		let widgetHinter = WidgetHintMode.current().map {
			WidgetHinter(
				store: WidgetHintStore(), usage: { reviewStore.state }, mode: $0,
				lookUpWidget: InstalledWidgetLookup.isHomeScreenWidgetInstalled, analytics: analytics)
		}
		let backup = try? CoreDataPeopleBackupGateway.shared()
		return SceneConfigurator(
			gateway: CachePersonsGateway(coreDataGateway: gateway, imageStore: DiskImageStore()), analytics: analytics,
			reviewPrompter: reviewPrompter, preservedStores: try? PreservedStoreLibrary.shared(), backup: backup,
			iCloudBackup: backup.map { ICloudBackupService.live(gateway: $0, analytics: analytics) }, widgetHinter: widgetHinter,
			// The app's own defaults, never the App Group: the widget cannot see the day, and always shows the present.
			referenceClock: ReferenceClock(defaults: .standard, now: Date.init))
	}
}

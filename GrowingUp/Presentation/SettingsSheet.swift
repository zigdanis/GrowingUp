import Core
import SwiftUI
import UniformTypeIdentifiers

/// Settings, which the home screen's corner button opens: the earlier data store recovery set aside, while there is any;
/// the library's backup, to iCloud and restored from there, export to a file and import from one; the Home Screen widget
/// guide and the "On widget" sheet; and the privacy policy, the developer's address and the app's version.
struct SettingsSheet: View {
	@Bindable var backup: BackupPresenter
	@Bindable var preserved: PreservedDataPresenter
	/// The pinned people as the widget guide shows them; nil while they load.
	let widgetPreview: AgeEntry?
	@Binding var isShowingWidgetGuide: Bool
	let peoplePresenter: PeoplePresenter
	let pictures: MosaicPicturesPresenter
	let now: () -> Date
	@State private var path: [PreservedStore]
	@State private var isPickingFile = false
	@State private var isWidgetGuideOnScreen = false
	@State private var isWidgetPeopleOnScreen = false
	@Environment(\.dismiss)
	private var dismiss

	/// - Parameter preservedStore: The earlier data to open at once, as the "Earlier data preserved" capsule does.
	init(
		backup: BackupPresenter, preserved: PreservedDataPresenter, widgetPreview: AgeEntry?, isShowingWidgetGuide: Binding<Bool>,
		peoplePresenter: PeoplePresenter, pictures: MosaicPicturesPresenter, now: @escaping () -> Date, preservedStore: PreservedStore?
	) {
		self.backup = backup
		self.preserved = preserved
		self.widgetPreview = widgetPreview
		_isShowingWidgetGuide = isShowingWidgetGuide
		self.peoplePresenter = peoplePresenter
		self.pictures = pictures
		self.now = now
		_path = State(initialValue: preservedStore.map { [$0] } ?? [])
	}

	var body: some View {
		NavigationStack(path: $path) {
			List {
				if !preserved.stores.isEmpty {
					BackupRecoverySection(stores: preserved.stores)
				}
				BackupFileSection(presenter: backup, onImport: { isPickingFile = true })
				SettingsWidgetSection(
					onOpenGuide: { isShowingWidgetGuide = true }, onOpenPeople: { peoplePresenter.openWidgetPeople(from: .settings) })
				SettingsAboutSection(version: .current)
			}
			.navigationTitle("Settings")
			.navigationBarTitleDisplayMode(.inline)
			.navigationDestination(for: PreservedStore.self) { store in
				PreservedDataView(presenter: preserved, store: store)
			}
			.toolbar {
				ToolbarItem(placement: .confirmationAction) {
					Button("Done") { dismiss() }
				}
			}
			.fileImporter(isPresented: $isPickingFile, allowedContentTypes: [.zip]) { result in
				switch result {
				case .success(let url): Task { await backup.open(pickedFile: url) }
				case .failure: backup.alert = .unreadable(nil)
				}
			}
			.modifier(RestoreConfirmation(presenter: backup, source: .file))
			.sheet(isPresented: isSharingBackup) {
				if case .ready(let url) = backup.export {
					ActivityShareSheet(url: url) { backup.finishExport() }
						.presentationDetents([.medium, .large])
				}
			}
		}
		// On the stack, so it also shows over the list of iCloud backups.
		.alert(backup.alert?.title ?? "", isPresented: showsBackupAlert, presenting: backup.alert) { _ in
			Button("OK", role: .cancel) { backup.alert = nil }
		} message: { alert in
			Text(alert.message)
		}
		// Pushed pages, such as the earlier data, need the whole height.
		.presentationDetents([.large])
		.presentationDragIndicator(.visible)
		.modifier(
			WidgetGuidePresentation(
				isPresented: $isShowingWidgetGuide, isOnScreen: $isWidgetGuideOnScreen, entry: widgetPreview, now: now)
		)
		.modifier(
			WidgetPeoplePresentation(
				presenter: peoplePresenter, pictures: pictures, isEnabled: !isPresentingOther, isOnScreen: $isWidgetPeopleOnScreen)
		)
		// A deleted copy's page closes.
		.onChange(of: preserved.stores.map(\.id)) { _, ids in
			path.removeAll { !ids.contains($0.id) }
		}
		.sheet(isPresented: isSharingPreservedData) {
			if case .ready(let url) = preserved.export {
				ActivityShareSheet(url: url) { preserved.finishExport() }
					.presentationDetents([.medium, .large])
			}
		}
		.alert(preserved.failure?.title ?? "", isPresented: showsPreservedFailure) {
			Button("OK", role: .cancel) { preserved.failure = nil }
		} message: {
			Text(preserved.failure?.message ?? "")
		}
	}

	private var showsBackupAlert: Binding<Bool> {
		Binding(get: { backup.alert != nil && !isWidgetPeopleOnScreen }, set: { if !$0 { backup.alert = nil } })
	}

	private var showsPreservedFailure: Binding<Bool> {
		Binding(get: { preserved.failure != nil && !isWidgetPeopleOnScreen }, set: { if !$0 { preserved.failure = nil } })
	}

	/// The "On widget" sheet waits for these, or SwiftUI drops it while it still counts as open. An iCloud restore asks
	/// on its own page, so a question left after that page closed does not hold the sheet back. Shares and alerts that
	/// come while the sheet shows wait for it in turn.
	private var isPresentingOther: Bool {
		isWidgetGuideOnScreen || isPickingFile || showsBackupAlert.wrappedValue || backup.pendingRestore?.source == .file
			|| isSharingBackup.wrappedValue || isSharingPreservedData.wrappedValue || showsPreservedFailure.wrappedValue
	}

	private var isSharingBackup: Binding<Bool> {
		Binding(
			get: { if case .ready = backup.export { !isWidgetPeopleOnScreen } else { false } },
			set: { if !$0 { backup.finishExport() } })
	}

	private var isSharingPreservedData: Binding<Bool> {
		Binding(
			get: { if case .ready = preserved.export { !isWidgetPeopleOnScreen } else { false } },
			set: { if !$0 { preserved.finishExport() } })
	}
}

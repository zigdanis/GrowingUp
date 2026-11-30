import SwiftUI

/// The Settings picker for the filter on a photo taken after the shown day, while the filters are tried on devices.
struct SettingsLaterPhotoSection: View {
	@AppStorage(LaterPhotoFilter.storageKey)
	private var filter = LaterPhotoFilter.riso

	var body: some View {
		Section {
			Picker("Photo from later", selection: $filter) {
				ForEach(LaterPhotoFilter.allCases) { filter in
					Text(filter.title).tag(filter)
				}
			}
			.pickerStyle(.inline)
			.accessibilityIdentifier("settings.laterPhotoFilter")
		} header: {
			Text("Photo from later")
		} footer: {
			Text("How a photo looks when you travel to a day before it was taken. A trial setting while one filter is chosen.")
		}
	}
}

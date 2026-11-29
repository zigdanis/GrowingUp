import SwiftUI

/// The Settings picker for how a photo taken after the shown day is marked, while the three styles are tried on devices.
struct SettingsLaterPhotoSection: View {
	@AppStorage(LaterPhotoStyle.storageKey)
	private var style = LaterPhotoStyle.seal

	var body: some View {
		Section {
			Picker("Photo from later", selection: $style) {
				ForEach(LaterPhotoStyle.allCases) { style in
					Text(style.title).tag(style)
				}
			}
			.pickerStyle(.inline)
			.accessibilityIdentifier("settings.laterPhotoStyle")
		} header: {
			Text("Photo from later")
		} footer: {
			Text("How a photo is marked when you travel to a day before it was taken. A trial setting while one style is chosen.")
		}
	}
}

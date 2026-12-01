import SwiftUI

/// The Settings rows for the widgets: the Home Screen widget guide, the lasting home of the once-only hint on the mosaic,
/// and the "On widget" sheet that chooses who the widgets show.
struct SettingsWidgetSection: View {
	let onOpenGuide: () -> Void
	let onOpenPeople: () -> Void

	var body: some View {
		Section {
			Button(action: onOpenGuide) {
				Label("Home Screen widget", systemImage: "square.grid.2x2")
			}
			.accessibilityIdentifier("settings.widgetGuide")
			Button(action: onOpenPeople) {
				Label("On widget", systemImage: "checklist")
			}
			.accessibilityIdentifier("settings.widgetPeople")
		} footer: {
			Text("How to add the widget with your people's photos and ages to your Home Screen or Today View.")
		}
	}
}

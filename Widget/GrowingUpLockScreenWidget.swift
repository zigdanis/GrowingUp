import SwiftUI
import WidgetKit

/// The Lock Screen and StandBy widget with the first pinned person.
struct GrowingUpLockScreenWidget: Widget {
	let kind = "pro.ziganshin.GrowingUp.LockScreenWidget"

	var body: some WidgetConfiguration {
		StaticConfiguration(kind: kind, provider: LockScreenWidgetProvider()) { entry in
			LockScreenWidgetContentView(entry: entry)
				.containerBackground(for: .widget) { Color.clear }
		}
		.configurationDisplayName("GrowingUp")
		.description("Age and next birthday of your first pinned person.")
		.supportedFamilies([.accessoryRectangular])
	}
}

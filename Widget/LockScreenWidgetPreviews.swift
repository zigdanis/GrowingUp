import SwiftUI
import WidgetKit

#Preview(as: .accessoryRectangular) {
	GrowingUpLockScreenWidget()
} timeline: {
	LockScreenEntry(date: .now, content: .loaded(LockScreenWidgetProvider.samplePerson()))
	LockScreenEntry(date: .now, content: .loaded(LockScreenWidgetProvider.samplePerson(birthdayInDays: 3)))
	LockScreenEntry(date: .now, content: .loaded(LockScreenWidgetProvider.samplePerson(birthdayInDays: 0)))
	LockScreenEntry(date: .now, content: .nobodyPinned(libraryHasPeople: true))
	LockScreenEntry(date: .now, content: .nobodyPinned(libraryHasPeople: false))
	LockScreenEntry(date: .now, content: .unavailable)
}

#Preview("Russian") {
	let entry = LockScreenEntry(date: .now, content: .loaded(LockScreenWidgetProvider.samplePerson(birthdayInDays: 3)))
	LockScreenWidgetContentView(entry: entry)
		.frame(width: 172, height: 76)
		.padding()
		.background(.black)
		.environment(\.locale, Locale(identifier: "ru"))
		.environment(\.colorScheme, .dark)
}

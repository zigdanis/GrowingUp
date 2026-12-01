import SwiftUI

/// Presents the "On widget" sheet while the people presenter has it open. The home screen presents it while Settings is
/// closed, and Settings over itself while it shows.
struct WidgetPeoplePresentation: ViewModifier {
	let presenter: PeoplePresenter
	let pictures: MosaicPicturesPresenter
	var isEnabled = true

	func body(content: Content) -> some View {
		content.sheet(isPresented: isPresented) {
			if let widgetPeople = presenter.widgetPeople {
				WidgetPeopleSheet(presenter: widgetPeople, picture: { pictures.picture(for: $0)?.image }, now: presenter.configurator.now)
			}
		}
	}

	private var isPresented: Binding<Bool> {
		Binding(get: { isEnabled && presenter.widgetPeople != nil }, set: { if !$0 { presenter.closeWidgetPeople() } })
	}
}

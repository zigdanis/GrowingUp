import SwiftUI

/// Presents the "On widget" sheet while the people presenter has it open. The home screen presents it while Settings is
/// closed, and Settings over itself while it shows. `isEnabled` only holds the sheet back: once on screen it stays until
/// closed, and reports so until it has fully left, so others can wait for it.
struct WidgetPeoplePresentation: ViewModifier {
	let presenter: PeoplePresenter
	let pictures: MosaicPicturesPresenter
	var isEnabled = true
	@Binding var isOnScreen: Bool

	func body(content: Content) -> some View {
		content.sheet(
			isPresented: isPresented, onDismiss: { isOnScreen = false },
			content: {
				if let widgetPeople = presenter.widgetPeople {
					WidgetPeopleSheet(presenter: widgetPeople, picture: { pictures.picture(for: $0)?.image }, now: presenter.configurator.now)
						.onAppear {
							isOnScreen = true
							widgetPeople.appear()
						}
				}
			})
	}

	private var isPresented: Binding<Bool> {
		Binding(
			get: { presenter.widgetPeople != nil && (isEnabled || isOnScreen) },
			set: { if !$0 { presenter.closeWidgetPeople() } })
	}
}

import Core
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
					WidgetPeopleSheet(presenter: widgetPeople, picture: photo, now: presenter.configurator.now)
						.onAppear {
							isOnScreen = true
							widgetPeople.appear()
						}
				}
			})
	}

	/// A person's photo; a photo-less person's mosaic monogram is a tall tile, so the row draws its own instead.
	private func photo(of person: Person) -> UIImage? {
		guard let picture = pictures.picture(for: person), picture.pictureID != nil else { return nil }
		return picture.image
	}

	private var isPresented: Binding<Bool> {
		Binding(
			get: { presenter.widgetPeople != nil && (isEnabled || isOnScreen) },
			set: { if !$0 { presenter.closeWidgetPeople() } })
	}
}

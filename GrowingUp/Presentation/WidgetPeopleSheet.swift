import Core
import SwiftUI

/// "On widget": everyone in mosaic order with a switch that puts them on the widgets at once, opened from an empty
/// widget or from Settings. With six on, the others' switches are disabled and the footer says why.
struct WidgetPeopleSheet: View {
	@Bindable var presenter: WidgetPeoplePresenter
	/// A person's mosaic picture; nil while it loads.
	let picture: (Person) -> UIImage?
	let now: () -> Date
	@Environment(\.dismiss)
	private var dismiss

	var body: some View {
		NavigationStack {
			List {
				Section {
					ForEach(presenter.persons, id: \.id) { person in
						WidgetPeopleRow(person: person, picture: picture(person), now: now, isOn: isOn(person))
							.disabled(presenter.isLockedOut(person))
					}
				} header: {
					Text("Chosen \(presenter.pinnedCount) of \(Constants.widgetPeopleLimit)")
				} footer: {
					VStack(alignment: .leading, spacing: 8) {
						Text("Order follows the mosaic. Smaller widgets show the first one.")
						if presenter.isFull {
							Text("The widget fits 6 people. Turn someone off to add another.")
						}
					}
				}
			}
			.navigationTitle("On widget")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .confirmationAction) {
					Button("Done") { dismiss() }
						.accessibilityIdentifier("widgetPeople.done")
				}
			}
		}
		.sceneError($presenter.error)
	}

	private func isOn(_ person: Person) -> Binding<Bool> {
		Binding(
			get: { presenter.isOnWidget(person) },
			set: { isOn in Task { await presenter.setOnWidget(isOn, for: person) } })
	}
}

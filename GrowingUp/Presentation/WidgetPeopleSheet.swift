import Core
import SwiftUI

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
							.disabled(presenter.isLockedOut(person) || presenter.isSaving(person))
					}
				} header: {
					Text("Chosen \(presenter.pinnedCount) of \(Constants.widgetPeopleLimit)")
				} footer: {
					VStack(alignment: .leading, spacing: 8) {
						Text("Order follows the mosaic. A small widget shows the first person, a medium one the first three.")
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
						.disabled(presenter.isSaving)
						.accessibilityIdentifier("widgetPeople.done")
				}
			}
		}
		.sceneError($presenter.error)
		// A failed save needs the sheet to show its alert, and the closing counts need the store's answer.
		.interactiveDismissDisabled(presenter.isSaving)
	}

	private func isOn(_ person: Person) -> Binding<Bool> {
		Binding(
			get: { presenter.isOnWidget(person) },
			set: { isOn in Task { await presenter.setOnWidget(isOn, for: person) } })
	}
}

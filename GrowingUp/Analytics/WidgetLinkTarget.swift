/// What a widget link that opened the app asks for.
enum WidgetLinkTarget: String, Equatable {
	case person
	/// An empty widget's link while the library is empty: a new person's edit mode.
	case addPerson = "add_person"
	/// The same link while the library has people: the "On widget" sheet to choose who the widgets show.
	case choosePeople = "choose_people"
}

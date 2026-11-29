/// How the system photo picker closed: cancelled, with one photo already loaded for framing, or with several still to
/// be loaded and imported centred.
enum SystemPickerResult {
	case cancelled
	case photo(PickedPhoto)
	case photos([LibraryPhoto])
}

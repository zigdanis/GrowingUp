/// Where a person's photo got its date from.
public enum PhotoDateSource: String, Codable, Hashable, Sendable {
	/// The capture date the photo itself records.
	case exif
	/// A date the person set by hand.
	case manual
	/// No date was given, as for a photo saved before photos were dated.
	case unspecified
}

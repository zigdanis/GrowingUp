/// Where a person's photo got its date from.
public enum PhotoDateSource: String, Codable, Hashable, Sendable {
	/// The capture date the photo itself records.
	case exif
	/// A date the person set by hand.
	case manual
	/// No date was given.
	case unspecified
	/// The one photo a person had before photos were dated, which stood for them until then: undated, it keeps standing
	/// for them today against photos dated earlier, until someone dates it, removes it or adds one dated today.
	case legacy
}

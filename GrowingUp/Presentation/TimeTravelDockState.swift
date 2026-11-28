/// How much of the time ruler the screen shows: nothing but the clock button in the present, the amber capsule on
/// another day, or the whole dock.
enum TimeTravelDockState: Equatable {
	/// The present, with only the clock button that opens the dock.
	case closed
	/// Another day, folded into the amber capsule with "Today" beside it; there is no hidden way to leave the present.
	case compact
	/// The dock with its two-scale ruler.
	case open
}

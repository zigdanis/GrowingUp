/// The scale of the time ruler that sets the day: the one the person last touched, while it is dragged or still flings.
/// Touching the other scale meanwhile hands the day to it, and the first one stops and follows.
enum TimeRulerDriver: Equatable {
	case month
	case day
}

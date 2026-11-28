import Combine
import UIKit

/// Midnight passing and significant clock or time-zone changes, on the main thread whichever thread posts them: the
/// mosaic moves today on with them, and edit mode the latest day a photo can be dated on.
enum CalendarDayChanges {
	static let publisher: AnyPublisher<Void, Never> = NotificationCenter.default.publisher(for: .NSCalendarDayChanged)
		.merge(with: NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification))
		.map { _ in () }
		.receive(on: DispatchQueue.main)
		.eraseToAnyPublisher()
}

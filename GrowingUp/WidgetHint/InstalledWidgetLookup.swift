import Core
import WidgetKit

/// Asks WidgetKit whether a GrowingUp Home Screen widget is installed. Widgets in the Today View report the same kind
/// and families, so they count too; the Lock Screen widget is another kind.
enum InstalledWidgetLookup {
	/// Whether a GrowingUp Home Screen widget of any size is installed; nil when WidgetKit can't say.
	static func isHomeScreenWidgetInstalled() async -> Bool? {
		try? await WidgetCenter.shared.currentConfigurations().contains { $0.kind == Constants.homeScreenWidgetKind }
	}
}

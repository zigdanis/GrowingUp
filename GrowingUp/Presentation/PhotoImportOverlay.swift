import SwiftUI

/// The card over edit mode while several photos picked at once are added, with a way to stop after the current one.
struct PhotoImportOverlay: View {
	let progress: PhotoImportProgress
	let onStop: () -> Void

	var body: some View {
		VStack(spacing: 12) {
			Text("Adding photos")
				.font(.headline)
			ProgressView(value: progress.fraction)
				.progressViewStyle(.linear)
				.frame(width: 180)
				.accessibilityHidden(true)
			Text("\(progress.done) of \(progress.total)")
				.font(.subheadline.monospacedDigit())
				.foregroundStyle(.secondary)
			Button("Stop", action: onStop)
				.font(.subheadline.weight(.semibold))
				.accessibilityIdentifier("editor.photoImport.stop")
		}
		.padding(24)
		.background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
		.dynamicTypeSize(...DynamicTypeSize.accessibility2)
		.accessibilityElement(children: .contain)
		.accessibilityIdentifier("editor.photoImport")
	}
}

#Preview {
	PhotoImportOverlay(progress: PhotoImportProgress(total: 12, done: 5), onStop: {})
		.frame(maxWidth: .infinity, maxHeight: .infinity)
		.background(.black)
}

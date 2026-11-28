import Core
import SwiftUI

/// The photo behind a person's page, edge to edge with a scrim that keeps the white text readable; in a landscape
/// window, the photo whole on the leading half and blurred behind the age on the trailing half. Without a photo, the
/// monogram stands in.
struct PersonPagePhoto: View {
	let person: Person
	let presenter: OverviewPresenter
	let layout: PersonPageLayout
	/// The whole window, safe areas included, since the page draws edge to edge.
	let pageSize: CGSize
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion

	var body: some View {
		Group {
			if layout == .landscape { panes } else { photo }
		}
		.accessibilityHidden(true)
	}

	private var photo: some View {
		ZStack {
			Color.black
			photoOrMonogram
			scrim
		}
	}

	/// The photo whole on the leading half; on the trailing half, the same photo blurred and dimmed behind the age and
	/// controls.
	private var panes: some View {
		HStack(spacing: 0) {
			ZStack {
				Color.black
				photoOrMonogram
			}
			.frame(width: pageSize.width / 2)
			ZStack {
				Color.black
				// Crossfades with the leading pane, so both halves change photo together.
				ZStack {
					if let image = presenter.image {
						filling(image).blur(radius: 60, opaque: true)
							.id(presenter.activePhotoID)
							.transition(.opacity)
					} else if presenter.showsMonogram {
						PersonMonogram(id: person.id, name: person.name).blur(radius: 60, opaque: true)
							.transition(.opacity)
					}
				}
				.animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: presenter.activePhotoID)
				Color.black.opacity(0.45)
				scrim
			}
		}
	}

	/// The photo, or the monogram once no photo loads; black while one loads, so a photo never flashes the monogram first.
	/// A photo of another day crossfades over the one before it.
	private var photoOrMonogram: some View {
		ZStack {
			if let image = presenter.image {
				filling(image)
					.id(presenter.activePhotoID)
					.transition(.opacity)
			} else if presenter.showsMonogram {
				PersonMonogram(id: person.id, name: person.name)
					.transition(.opacity)
			}
		}
		.animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: presenter.activePhotoID)
	}

	private func filling(_ image: UIImage) -> some View {
		GeometryReader { geometry in
			Image(uiImage: image)
				.resizable()
				.scaledToFill()
				.frame(width: geometry.size.width, height: geometry.size.height)
				.clipped()
		}
	}

	/// Darkens the top behind the age and, more strongly, the bottom behind the birthday line,
	/// so white text stays readable on very light photos.
	private var scrim: some View {
		LinearGradient(
			stops: [
				.init(color: .black.opacity(0.55), location: 0),
				.init(color: .black.opacity(0.15), location: 0.35),
				.init(color: .clear, location: 0.5),
				.init(color: .black.opacity(0.3), location: 0.68),
				.init(color: .black.opacity(0.8), location: 1)
			],
			startPoint: .top, endPoint: .bottom)
	}
}

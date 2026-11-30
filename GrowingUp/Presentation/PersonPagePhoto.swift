import Core
import SwiftUI

struct PersonPagePhoto: View {
	let person: Person
	let presenter: OverviewPresenter
	let layout: PersonPageLayout
	/// The whole window, safe areas included, since the page draws edge to edge.
	let pageSize: CGSize
	@Environment(\.accessibilityReduceMotion)
	private var reduceMotion
	@AppStorage(LaterPhotoFilter.storageKey)
	private var laterPhotoFilter = LaterPhotoFilter.riso

	var body: some View {
		Group {
			if layout == .landscape { panes } else { photo }
		}
		.accessibilityHidden(true)
	}

	private var photo: some View {
		ZStack {
			Color.black
			photoOrMonogram()
			scrim
		}
	}

	private var panes: some View {
		HStack(spacing: 0) {
			ZStack {
				Color.black
				photoOrMonogram()
			}
			.frame(width: pageSize.width / 2)
			ZStack {
				Color.black
				photoOrMonogram(blur: 60)
				Color.black.opacity(0.45)
				scrim
			}
		}
	}

	/// The photo, or the monogram once no photo loads; black while one loads, so a photo never flashes the monogram first.
	private func photoOrMonogram(blur radius: CGFloat = 0) -> some View {
		ZStack {
			if let image = presenter.image {
				filling(image)
					.modifier(LaterPhotoFiltered(filter: laterPhotoFilter, amount: presenter.showsLaterPhoto ? 1 : 0))
					.animation(pictureAnimation, value: presenter.showsLaterPhoto)
					.blur(radius: radius, opaque: true)
					.id(presenter.activePhotoID)
					.transition(.opacity)
			} else if presenter.showsMonogram {
				PersonMonogram(id: person.id, name: person.name).blur(radius: radius, opaque: true)
					.transition(.opacity)
			}
		}
		.animation(pictureAnimation, value: presenter.activePhotoID)
	}

	private var pictureAnimation: Animation? {
		reduceMotion ? nil : .easeInOut(duration: 0.35)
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

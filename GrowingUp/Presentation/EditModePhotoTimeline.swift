import Core
import SwiftUI

struct EditModePhotoTimeline: View {
	static let thumbnailSize = CGSize(width: 44, height: 56)
	private static let badgeOverhang: CGFloat = 5

	let mode: PersonEditModePresenter
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			if let selected = mode.editor.selectedPhoto {
				row(selected)
			}
			if mode.editor.photos.count > 1 {
				strip
			}
			if let status = mode.statusMessage {
				Text(status)
					.font(.caption.weight(.semibold))
					.foregroundStyle(TimeTravelAccent.amberInkOnDark)
					.transition(.opacity)
					.accessibilityIdentifier("editor.photo.status")
			}
		}
		.foregroundStyle(.white)
		.shadow(color: .black.opacity(0.35), radius: 6, y: 1)
		.dynamicTypeSize(...DynamicTypeSize.accessibility2)
		.animation(.easeOut(duration: 0.2), value: mode.statusMessage)
		.task(id: mode.statusMessage) {
			guard mode.statusMessage != nil else { return }
			do { try await Task.sleep(for: .seconds(4)) } catch { return }
			mode.clearStatusMessage()
		}
	}

	private func row(_ selected: PersonPhotoDraft) -> some View {
		let date = mode.dateText(of: selected)
		return HStack(spacing: 10) {
			Button {
				haptics.play(.selectionChanged)
				mode.showPhotoDate()
			} label: {
				Label {
					Text(date ?? String(localized: "When was this taken?"))
						.lineLimit(1)
						.minimumScaleFactor(0.8)
				} icon: {
					Image(systemName: "calendar")
				}
				.font(.subheadline.weight(.semibold))
				.foregroundStyle(date == nil ? TimeTravelAccent.amberInkOnDark : .white)
				.padding(.horizontal, 12)
				.padding(.vertical, 7)
			}
			.modifier(GlassButtonChrome(prominent: false, shape: .capsule))
			.accessibilityLabel(Text("Photo date"))
			.accessibilityValue(Text(date ?? String(localized: "Not dated")))
			.accessibilityIdentifier("editor.photo.date")
			Text(mode.detailText(of: selected))
				.font(.caption.weight(.medium))
				.lineLimit(1)
				.opacity(0.85)
		}
	}

	private var strip: some View {
		ScrollViewReader { proxy in
			ScrollView(.horizontal) {
				HStack(alignment: .top, spacing: 8) {
					ForEach(mode.editor.orderedPhotos) { draft in
						thumbnail(draft)
							.id(draft.id)
					}
				}
				// Room for the primary badge above the first row and the selection stroke.
				.padding(.top, Self.badgeOverhang + 1)
				.padding(.bottom, 2)
				.padding(.horizontal, 2)
			}
			.scrollIndicators(.hidden)
			// Thumbnails scroll out to the screen edges instead of being cut at the chrome margin.
			.scrollClipDisabled()
			.onAppear { proxy.scrollTo(mode.editor.selectedPhotoID, anchor: .center) }
			.onChange(of: mode.editor.selectedPhotoID) { _, id in
				withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
			}
		}
	}

	private func thumbnail(_ draft: PersonPhotoDraft) -> some View {
		let isSelected = draft.id == mode.editor.selectedPhotoID
		let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
		return Button {
			guard !isSelected else { return }
			haptics.play(.selectionChanged)
			Task { await mode.selectPhoto(draft.id) }
		} label: {
			VStack(spacing: 3) {
				PersonImageLoader(
					image: draft.appImage, loadImage: mode.editor.loadImage, onError: { _ in },
					content: { picture in
						ZStack {
							shape.fill(.white.opacity(0.15))
							if let picture {
								Image(uiImage: picture)
									.resizable()
									.scaledToFill()
							}
						}
						.frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
						.clipShape(shape)
					}
				)
				.overlay { shape.stroke(.white.opacity(isSelected ? 1 : 0.25), lineWidth: isSelected ? 2 : 1) }
				.overlay(alignment: .topTrailing) {
					if mode.isPrimary(draft) { primaryBadge }
				}
				Text(mode.caption(of: draft))
					.font(.system(size: 10, weight: .medium).monospacedDigit())
					.lineLimit(1)
					.minimumScaleFactor(0.7)
					.frame(width: Self.thumbnailSize.width + 8)
					.opacity(isSelected ? 1 : 0.75)
			}
		}
		.buttonStyle(.plain)
		.disabled(mode.isTransitioningPhoto && !isSelected)
		.accessibilityElement(children: .ignore)
		.accessibilityLabel(Text("Photo"))
		.accessibilityValue(Text(mode.summaryText(of: draft)))
		.accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
		.accessibilityIdentifier("editor.photo.thumbnail")
	}

	private var primaryBadge: some View {
		Image(systemName: "square.grid.2x2.fill")
			.font(.system(size: 8, weight: .bold))
			.foregroundStyle(.black)
			.frame(width: 16, height: 16)
			.background(Circle().fill(.white))
			.offset(x: Self.badgeOverhang, y: -Self.badgeOverhang)
			.accessibilityHidden(true)
	}
}

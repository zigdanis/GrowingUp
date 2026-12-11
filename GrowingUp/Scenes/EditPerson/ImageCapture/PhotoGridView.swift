//
//  PhotoGridView.swift
//  GrowingUp
//
//  Custom PhotoKit grid with full -> limited -> denied/restricted handling.
//  Single-select: a tap loads the photo as a working image and reports it upward.
//

import Photos
import SwiftUI

struct PhotoGridView: View {
	let viewModel: PhotoGridViewModel
	let onPicked: (PickedPhoto) -> Void

	@State private var showLimitedPicker = false
	@Environment(\.haptics)
	private var haptics

	var body: some View {
		content
			.task { await viewModel.onAppear() }
			.onDisappear { viewModel.cancelSelection() }
			.overlay {
				if viewModel.isPreparingSelection {
					SelectionProgressOverlay(progress: viewModel.selectionProgress) {
						viewModel.cancelSelection()
					}
				}
			}
			.alert("Couldn't load photo", isPresented: errorBinding) {
			} message: {
				Text("The photo couldn't be loaded. Try again or pick another.")
			}
			.background(
				LimitedLibraryPickerPresenter(isPresented: $showLimitedPicker) { viewController in
					viewModel.presentLimitedPicker(from: viewController)
				}
			)
			.background(Color(.secondarySystemBackground))
			.modifier(SceneErrorHaptics(isShown: viewModel.selectionFailed))
	}

	private var errorBinding: Binding<Bool> {
		Binding(
			get: { viewModel.selectionFailed },
			set: { if !$0 { viewModel.dismissError() } }
		)
	}

	@ViewBuilder private var content: some View {
		switch viewModel.authState {
		case .notDetermined:
			ProgressView()
				.frame(maxWidth: .infinity, maxHeight: .infinity)
		case .full, .limited:
			VStack(spacing: 0) {
				if viewModel.authState == .limited {
					LimitedAccessHeader { showLimitedPicker = true }
				}
				PhotoGridCollectionRepresentable(
					assets: viewModel.assets,
					loader: viewModel.store.thumbnails,
					onSelect: { asset in
						haptics.play(.selectionChanged)
						viewModel.select(asset, completion: onPicked)
					}
				)
				.ignoresSafeArea(edges: .bottom)
			}
		case .denied:
			PermissionExplainerView(config: .photosDenied)
		case .restricted:
			PermissionExplainerView(config: .photosRestricted)
		}
	}
}

import Photos
import UIKit

/// Single-pass O(1)-layout UIKit photo grid controller backed by pre-materialized `PhotoAssetList` and
/// bounded off-main-thread `PhotoThumbnailLoader`.
final class PhotoGridCollectionViewController: UICollectionViewController {
	private let flowLayout: UICollectionViewFlowLayout
	private let loader: PhotoThumbnailLoader
	private let onSelect: (PhotoAsset) -> Void
	private var assets = PhotoAssetList()
	private var cachedWidth: CGFloat = 0
	private var cachedThumbnailPixels: CGFloat = 0

	init(
		loader: PhotoThumbnailLoader,
		onSelect: @escaping (PhotoAsset) -> Void
	) {
		self.loader = loader
		self.onSelect = onSelect
		let layout = UICollectionViewFlowLayout()
		layout.minimumInteritemSpacing = PhotoGridMetrics.spacing
		layout.minimumLineSpacing = PhotoGridMetrics.spacing
		flowLayout = layout
		super.init(collectionViewLayout: layout)
	}

	@available(*, unavailable)
	required init?(coder: NSCoder) {
		fatalError("init(coder:) has not been implemented")
	}

	override func viewDidLoad() {
		super.viewDidLoad()
		collectionView.backgroundColor = .secondarySystemBackground
		collectionView.alwaysBounceVertical = true
		collectionView.isPrefetchingEnabled = true
		collectionView.register(
			PhotoGridCollectionCell.self,
			forCellWithReuseIdentifier: PhotoGridCollectionCell.reuseIdentifier
		)
	}

	override func viewDidLayoutSubviews() {
		super.viewDidLayoutSubviews()
		updateMetricsIfNeeded(width: collectionView.bounds.width)
	}

	func update(assets newAssets: PhotoAssetList) {
		let previous = assets
		guard isViewLoaded, collectionView.window != nil else {
			reloadAll(assets: newAssets)
			return
		}
		if newAssets.isSameSnapshot(as: previous) {
			assets = newAssets
			return
		}
		// PhotoKit move sources use post-removal/insertion indices while UIKit batch moves use pre-change indices,
		// so only pure insert/delete/change deltas use `performBatchUpdates`; mixed moves reload cleanly.
		guard let details = newAssets.incrementalChanges(from: previous),
			!details.hasMoves,
			collectionView.numberOfItems(inSection: 0) == previous.count
		else {
			reloadAll(assets: newAssets)
			return
		}
		applyBatchChanges(details, reaching: newAssets)
	}

	private func updateMetricsIfNeeded(width: CGFloat) {
		guard width > 0, abs(width - cachedWidth) > 0.5 else { return }
		let previousPixels = cachedThumbnailPixels
		cachedWidth = width
		let side = PhotoGridMetrics.cellSide(for: width)
		let newPixels = PhotoGridMetrics.thumbnailPixels(forWidth: width, scale: traitCollection.displayScale)
		cachedThumbnailPixels = newPixels
		flowLayout.itemSize = CGSize(width: side, height: side)

		if previousPixels > 0, abs(newPixels - previousPixels) > 0.5 {
			for indexPath in collectionView.indexPathsForVisibleItems {
				guard assets.indices.contains(indexPath.item),
					let cell = collectionView.cellForItem(at: indexPath) as? PhotoGridCollectionCell
				else { continue }
				cell.configure(with: assets[indexPath.item], pixels: newPixels, loader: loader)
			}
		}
	}

	private func reloadAll(assets newAssets: PhotoAssetList) {
		assets = newAssets
		guard isViewLoaded else { return }
		collectionView.reloadData()
	}

	private func applyBatchChanges(_ changes: PHFetchResultChangeDetails<PHAsset>, reaching newAssets: PhotoAssetList) {
		let toPaths: (IndexSet?) -> [IndexPath] = { indexes in
			indexes?.map { IndexPath(item: $0, section: 0) } ?? []
		}
		collectionView.performBatchUpdates {
			self.assets = newAssets
			self.collectionView.deleteItems(at: toPaths(changes.removedIndexes))
			self.collectionView.insertItems(at: toPaths(changes.insertedIndexes))
		}
		let validRange = 0..<newAssets.count
		let changed = (changes.changedIndexes ?? IndexSet())
			.filter { validRange.contains($0) }
			.map { IndexPath(item: $0, section: 0) }
		if !changed.isEmpty {
			collectionView.reconfigureItems(at: changed)
		}
	}

	private var activeThumbnailPixels: CGFloat {
		if cachedThumbnailPixels > 0 { return cachedThumbnailPixels }
		let width = collectionView.bounds.width > 0 ? collectionView.bounds.width : view.bounds.width
		return PhotoGridMetrics.thumbnailPixels(forWidth: width, scale: traitCollection.displayScale)
	}
}

extension PhotoGridCollectionViewController {
	override func numberOfSections(in collectionView: UICollectionView) -> Int { 1 }

	override func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
		assets.count
	}

	override func collectionView(
		_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath
	) -> UICollectionViewCell {
		let cell = collectionView.dequeueReusableCell(
			withReuseIdentifier: PhotoGridCollectionCell.reuseIdentifier, for: indexPath
		)
		if let photoCell = cell as? PhotoGridCollectionCell, assets.indices.contains(indexPath.item) {
			photoCell.configure(with: assets[indexPath.item], pixels: activeThumbnailPixels, loader: loader)
		}
		return cell
	}

	override func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
		guard assets.indices.contains(indexPath.item) else { return }
		onSelect(assets[indexPath.item])
	}

	override func collectionView(
		_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell, forItemAt indexPath: IndexPath
	) {
		(cell as? PhotoGridCollectionCell)?.willDisplay(pixels: activeThumbnailPixels)
	}

	override func collectionView(
		_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell, forItemAt indexPath: IndexPath
	) {
		(cell as? PhotoGridCollectionCell)?.cancelRequest()
	}
}

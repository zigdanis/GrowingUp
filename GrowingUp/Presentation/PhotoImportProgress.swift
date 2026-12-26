/// How far the import of several photos picked at once has got: `done` of `total` photos tried, added or not.
struct PhotoImportProgress: Equatable {
	let total: Int
	var done = 0
}

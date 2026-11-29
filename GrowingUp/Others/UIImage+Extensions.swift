//
//  UIImage+Extensions.swift
//  GrowingUp
//
//  Created by zigdanis on 25/02/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Core
import Foundation
import UIKit

extension UIImage {

	func squareImage(for size: CGSize) -> UIImage {
		assert(size.width > 0 && size.height > 0, "You cannot safely scale an image to a zero width or height")
		let side = min(size.width, size.height)
		let isWide = self.size.width > self.size.height
		let resizeFactor = isWide ? side / self.size.height : side / self.size.width
		let scaledSize = CGSize(
			width: self.size.width * resizeFactor,
			height: self.size.height * resizeFactor)
		let origin = CGPoint(
			x: (side - scaledSize.width) / 2.0,
			y: (side - scaledSize.height) / 2.0)

		UIGraphicsBeginImageContextWithOptions(size, true, 0.0)
		draw(in: CGRect(origin: origin, size: scaledSize))
		let scaledImage = UIGraphicsGetImageFromCurrentImageContext() ?? self
		UIGraphicsEndImageContext()

		return scaledImage
	}

	func circleImage(for size: CGSize) -> UIImage {
		let radius = min(size.width, size.height) / 2.0
		let square = squareImage(for: size)
		let squareRect = CGRect(origin: CGPoint.zero, size: square.size)

		UIGraphicsBeginImageContextWithOptions(square.size, false, 0.0)
		let clippingPath = UIBezierPath(roundedRect: squareRect, cornerRadius: radius)
		clippingPath.addClip()
		square.draw(in: squareRect)
		drawShadeOnTop(in: squareRect)
		let roundedImage = UIGraphicsGetImageFromCurrentImageContext()!
		UIGraphicsEndImageContext()

		return roundedImage
	}

	func drawShadeOnTop(in rect: CGRect) {
		guard let context = UIGraphicsGetCurrentContext() else { return }
		context.setFillColor(#colorLiteral(red: 0, green: 0, blue: 0, alpha: 0.5040713028))
		context.fill(rect)
	}

	func scaled(to size: CGSize) -> UIImage {
		UIGraphicsBeginImageContextWithOptions(size, true, 0)
		defer { UIGraphicsEndImageContext() }
		draw(in: CGRect(origin: .zero, size: size))
		return UIGraphicsGetImageFromCurrentImageContext()!
	}

	/// Downscale so the longest side is at most `maxPixelSide` pixels, preserving
	/// aspect ratio. Never upscales. Renders at scale 1 so the result's pixel
	/// dimensions equal its point dimensions — a deterministic on-disk size.
	func downsized(maxPixelSide: CGFloat) -> UIImage {
		guard max(size.width, size.height) * scale > maxPixelSide else { return self }
		return redrawn(maxPixelSide: maxPixelSide)
	}

	/// Drawn into pixels of its own, scaled down like `downsized(maxPixelSide:)` when larger, and transparent where it
	/// is. A cropped image only references the photo it was cut from, so redrawing it lets that photo's pixels go.
	func redrawn(maxPixelSide: CGFloat) -> UIImage {
		let pixelWidth = size.width * scale
		let pixelHeight = size.height * scale
		let ratio = min(1, maxPixelSide / max(pixelWidth, pixelHeight))
		let target = CGSize(width: (pixelWidth * ratio).rounded(), height: (pixelHeight * ratio).rounded())
		let format = UIGraphicsImageRendererFormat.default()
		format.scale = 1
		format.opaque = !hasAlpha
		let renderer = UIGraphicsImageRenderer(size: target, format: format)
		return renderer.image { _ in
			draw(in: CGRect(origin: .zero, size: target))
		}
	}

	private var hasAlpha: Bool {
		guard let alpha = cgImage?.alphaInfo else { return false }
		return ![.none, .noneSkipFirst, .noneSkipLast].contains(alpha)
	}

	/// The pixels of `crop`, at the photo's own resolution. Cropping only references the pixels; the app frames upright
	/// photos, and anything else is drawn upright first so the region means what the photo shows.
	func cropped(to crop: PhotoCrop) -> UIImage {
		let photo = imageOrientation == .up && cgImage != nil ? self : upright()
		guard let pixels = photo.cgImage else { return self }
		let size = CGSize(width: pixels.width, height: pixels.height)
		// Each edge goes to its nearest pixel, so a region that lies on pixel edges keeps its exact size.
		let exact = crop.rect(in: size)
		let origin = CGPoint(x: exact.minX.rounded(), y: exact.minY.rounded())
		let rect = CGRect(
			x: origin.x, y: origin.y, width: max(1, exact.maxX.rounded() - origin.x), height: max(1, exact.maxY.rounded() - origin.y)
		).intersection(CGRect(origin: .zero, size: size))
		guard !rect.isEmpty, let cropped = pixels.cropping(to: rect) else { return photo }
		return UIImage(cgImage: cropped, scale: 1, orientation: .up)
	}

	/// The pixels of `crop`, scaled down so the longer side is at most `maxPixelSide` pixels. Scaling down redraws, so it
	/// runs off the main actor.
	func rendered(_ crop: PhotoCrop, maxPixelSide: CGFloat) async -> UIImage {
		let cropped = cropped(to: crop)
		return await Task.detached(priority: .userInitiated) { cropped.redrawn(maxPixelSide: maxPixelSide) }.value
	}

	/// The photo drawn with its orientation applied, at its own pixel size.
	private func upright() -> UIImage {
		let format = UIGraphicsImageRendererFormat.default()
		format.scale = 1
		let pixelSize = CGSize(width: size.width * scale, height: size.height * scale)
		return UIGraphicsImageRenderer(size: pixelSize, format: format).image { _ in draw(in: CGRect(origin: .zero, size: pixelSize)) }
	}

	/// Mirrors pixels horizontally so front-camera capture matches its preview.
	func horizontallyMirrored() -> UIImage {
		let format = UIGraphicsImageRendererFormat.default()
		format.scale = scale
		let renderer = UIGraphicsImageRenderer(size: size, format: format)
		return renderer.image { context in
			let cgContext = context.cgContext
			cgContext.translateBy(x: size.width, y: 0)
			cgContext.scaleBy(x: -1, y: 1)
			draw(in: CGRect(origin: .zero, size: size))
		}
	}

}

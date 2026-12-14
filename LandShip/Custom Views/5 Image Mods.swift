//
//  Custom Views.swift
//  LandShip
//
//  Created by JP on 9/4/25.
//

import Foundation
import SwiftUI
import Combine
@preconcurrency import PhotosUI

func formattedImageSize(from data: Data?) -> String {
	guard let count = data?.count else { return "" }
	let kb = Double(count) / 1024.0
	return "Image size: \(localizedDecimal(kb, 0)) KB"
}

#if os(iOS)
typealias PlatformImage = UIImage
#elseif os(macOS)
typealias PlatformImage = NSImage
#endif

#if os(iOS)
extension UIImage {
	func resizeForCloudKit(maxDimension: CGFloat = 1024) -> UIImage? {
		let size = self.size
		let aspectRatio = size.width / size.height
		
		var newSize: CGSize
		if size.width > size.height {
			newSize = CGSize(width: maxDimension, height: maxDimension / aspectRatio)
		} else {
			newSize = CGSize(width: maxDimension * aspectRatio, height: maxDimension)
		}
		
		let renderer = UIGraphicsImageRenderer(size: newSize)
		return renderer.image { _ in
			self.draw(in: CGRect(origin: .zero, size: newSize))
		}
	}
}
#elseif os(macOS)
extension NSImage {
	func resizeForCloudKit(maxDimension: CGFloat = 1024) -> NSImage? {
		let size = self.size
		let aspectRatio = size.width / size.height
		
		var newSize: CGSize
		if size.width > size.height {
			newSize = CGSize(width: maxDimension, height: maxDimension / aspectRatio)
		} else {
			newSize = CGSize(width: maxDimension * aspectRatio, height: maxDimension)
		}
		
		let newImage = NSImage(size: newSize)
		newImage.lockFocus()
		self.draw(in: NSRect(origin: .zero, size: newSize),
							from: NSRect(origin: .zero, size: size),
							operation: .copy,
							fraction: 1.0)
		newImage.unlockFocus()
		return newImage
	}
}
#endif

// view modifiers for image views
struct ImageViewModifier_Thumbnail: ViewModifier {
	func body(content: Content) -> some View {
		content
			.scaledToFit()
			.frame(width: 100, height: 70)
			.clipShape(RoundedRectangle(cornerRadius: 8))
	}
}
struct ImageViewModifier_Details: ViewModifier {
	func body(content: Content) -> some View {
		content
			.scaledToFit()
			.frame(height: 200)
			.clipShape(RoundedRectangle(cornerRadius: 8))
	}
}
struct ImageViewModifier_Empty: ViewModifier {
	func body(content: Content) -> some View {
		content
			.scaledToFit()
			.frame(width: 100, height: 70)
			.clipShape(RoundedRectangle(cornerRadius: 8))
	}
}
extension View {
	func imageViewModifier_Thumbnail() -> some View {
		self.modifier(ImageViewModifier_Thumbnail())}
	func imageViewModifier_Details() -> some View {
		self.modifier(ImageViewModifier_Details())}
	func imageViewModifier_Empty() -> some View {
		self.modifier(ImageViewModifier_Empty())}
}
// view modifiers for image views


struct Image_View_Thumbnail: View {
	var imageData: Data?
	var body: some View {
#if os(macOS)
		if let imageData = imageData, let uiImage = NSImage(data: imageData) {
			Image(nsImage: uiImage)
				.resizable()
				.imageViewModifier_Thumbnail()
		}
#elseif os(iOS)
		if let imageData = imageData, let uiImage = UIImage(data: imageData) {
			Image(uiImage: uiImage)
				.resizable()
				.imageViewModifier_Thumbnail()
		}
#endif
		Text("") /// used to extend list divider full left
			.frame(alignment: .leading)

	}
}

struct Image_View_Details: View {
	let label: String
	var imageData: Data?
	var imageDescription: String
	@State private var isLargeViewerPresented: Bool = false
	
	var body: some View {
		VStack(alignment: .leading) {
#if os(macOS)
			if let imageData = imageData, let uiImage = NSImage(data: imageData) {
				HStack { LabelDataText(label: "\(Vertical.current.assetSingular) Graphic \(label): ", data: "\(imageDescription)") }
				Image(nsImage: uiImage)
					.resizable()
					.imageViewModifier_Details()
					.contentShape(Rectangle())
					.onTapGesture { isLargeViewerPresented = true }
				Text(formattedImageSize(from: imageData))
					.font(.caption)
					.foregroundStyle(.secondary)
			}
#elseif os(iOS)
			if let imageData = imageData, let uiImage = UIImage(data: imageData) {
				HStack { LabelDataText(label: "\(Vertical.current.assetSingular) Graphic \(label)", data: "\(imageDescription)") }
				Image(uiImage: uiImage)
					.resizable()
					.imageViewModifier_Details()
					.contentShape(Rectangle())
					.onTapGesture { isLargeViewerPresented = true }
				Text(formattedImageSize(from: imageData))
					.font(.caption)
					.foregroundStyle(.secondary)
			}
#endif
		}
		.sheet(isPresented: $isLargeViewerPresented) {
			LargeImageViewer(imageData: imageData)
		}
	}
}

/// Pinch / drag / double-tap zoomable image with optional 90° rotation. Zoom is clamped to
/// 1x...6x; at 1x the image is aspect-fit and panning is disabled (offset resets).
struct ZoomableImage: View {
	let image: Image
	@Binding var scale: CGFloat
	@Binding var rotation: Double

	@State private var offset: CGSize = .zero
	@State private var lastOffset: CGSize = .zero
	@State private var pinchBase: CGFloat?

	private let minScale: CGFloat = 1
	private let maxScale: CGFloat = 6

	var body: some View {
		image
			.resizable()
			.scaledToFit()
			.rotationEffect(.degrees(rotation))
			.scaleEffect(scale)
			.offset(offset)
			.frame(maxWidth: .infinity, maxHeight: .infinity)
			.contentShape(Rectangle())
			.clipped()
			.gesture(
				MagnifyGesture()
					.onChanged { value in
						let base = pinchBase ?? scale
						pinchBase = base
						scale = min(max(base * value.magnification, minScale), maxScale)
					}
					.onEnded { _ in
						pinchBase = nil
						if scale <= minScale { resetOffset() }
					}
			)
			.simultaneousGesture(
				DragGesture()
					.onChanged { value in
						guard scale > minScale else { return }
						offset = CGSize(width: lastOffset.width + value.translation.width,
										height: lastOffset.height + value.translation.height)
					}
					.onEnded { _ in lastOffset = offset }
			)
			.onTapGesture(count: 2) {
				withAnimation(.snappy) {
					if scale > minScale {
						scale = minScale
						resetOffset()
					} else {
						scale = 2.5
					}
				}
			}
			.onChange(of: scale) { _, newValue in
				if newValue <= minScale { resetOffset() }
			}
	}

	private func resetOffset() {
		offset = .zero
		lastOffset = .zero
	}
}

struct LargeImageViewer: View {
	var imageData: Data?
	@Environment(\.dismiss) private var dismiss

	@State private var scale: CGFloat = 1
	@State private var rotation: Double = 0

	private var decodedImage: Image? {
		guard let imageData else { return nil }
#if os(macOS)
		guard let nsImage = NSImage(data: imageData) else { return nil }
		return Image(nsImage: nsImage)
#elseif os(iOS)
		guard let uiImage = UIImage(data: imageData) else { return nil }
		return Image(uiImage: uiImage)
#endif
	}

	var body: some View {
		ZStack {
			Color.black.opacity(0.95)
				.ignoresSafeArea()

			if let decodedImage {
				ZoomableImage(image: decodedImage, scale: $scale, rotation: $rotation)
					.padding()
			} else {
				Image(systemName: "photo")
					.resizable()
					.scaledToFit()
					.foregroundStyle(.secondary)
					.padding()
			}

			VStack {
				HStack {
					Spacer()
					Button {
						dismiss()
					} label: {
						Image(systemName: "xmark.circle.fill")
							.font(.system(size: 28, weight: .bold))
							.foregroundStyle(.white.opacity(0.9))
					}
					.buttonStyle(.plain)
				}
				.padding()
				Spacer()
				if let decodedImage {
					controlBar(image: decodedImage)
				}
			}
		}
#if os(macOS)
		.frame(minWidth: 600, minHeight: 500)
#endif
	}

	private func controlBar(image: Image) -> some View {
		HStack(spacing: 22) {
			Button { withAnimation(.snappy) { scale = max(1, scale / 1.5) } } label: {
				Image(systemName: "minus.magnifyingglass")
			}
			.disabled(scale <= 1)
			Button { withAnimation(.snappy) { scale = min(6, scale * 1.5) } } label: {
				Image(systemName: "plus.magnifyingglass")
			}
			.disabled(scale >= 6)
			Button { withAnimation(.snappy) { scale = 1; rotation = 0 } } label: {
				Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
			}
			.disabled(scale == 1 && rotation == 0)
			Button { withAnimation(.snappy) { rotation -= 90 } } label: {
				Image(systemName: "rotate.left")
			}
			Button { withAnimation(.snappy) { rotation += 90 } } label: {
				Image(systemName: "rotate.right")
			}
			ShareLink(item: image, preview: SharePreview("Image", image: image)) {
				Image(systemName: "square.and.arrow.up")
			}
		}
		.font(.title2)
		.buttonStyle(.plain)
		.foregroundStyle(.white)
		.padding(.horizontal, 20)
		.padding(.vertical, 10)
		.background(.black.opacity(0.5), in: Capsule())
		.padding(.bottom)
	}
}

struct Image_Edit: View {
	let label: String
	@Binding var imageData: Data?
	@Binding var imageDescription: String
	@State private var isImageAvailable: Bool = false
	@Environment(\.dismiss) private var dismiss
#if os(macOS)
	@State private var image: NSImage?
#elseif os(iOS)
	@State private var image: UIImage?
#endif
	@State private var isConfirmationDialogPresented: Bool = false
	@State private var isImagePickerPresented: Bool = false
	@State private var sourceType: SourceType = .camera
	@State private var selectedPhoto: PhotosPickerItem?

	enum SourceType {
		case camera
		case photoLibrary
	}
	
	var body: some View {
		VStack {
			if imageData != nil {
				HStack{LabelDataTextview(label: "Image Description", data: $imageDescription)}
			}
#if os(macOS)
			if let imageData = imageData, let uiImage = NSImage(data: imageData) {
				Image(nsImage: uiImage)
					.resizable()
					.imageViewModifier_Details()
					.contentShape(Rectangle())
					.onTapGesture { isConfirmationDialogPresented = true }
				Text(formattedImageSize(from: imageData))
					.font(.caption)
					.foregroundStyle(.secondary)
			} else {
				Image(systemName: "photo.on.rectangle.angled")
					.resizable()
					.imageViewModifier_Empty()
					.contentShape(Rectangle())
					.onTapGesture { isConfirmationDialogPresented = true }
			}
#elseif os(iOS)
			if let imageData = imageData, let uiImage = UIImage(data: imageData) {
				Image(uiImage: uiImage)
					.resizable()
					.imageViewModifier_Details()
					.contentShape(Rectangle())
					.onTapGesture { isConfirmationDialogPresented = true }
				Text(formattedImageSize(from: imageData))
					.font(.caption)
					.foregroundStyle(.secondary)
			} else {
				Image(systemName: "photo.on.rectangle.angled")
					.resizable()
					.imageViewModifier_Empty()
					.contentShape(Rectangle())
					.onTapGesture { isConfirmationDialogPresented = true }
			}
#endif
		}

#if os(iOS)
		// for iOS, open dialog to select photos or camera
		.confirmationDialog("Selection Options", isPresented: $isConfirmationDialogPresented) {
			Button("Camera"){
				sourceType = .camera
				isImagePickerPresented = true
			}
			Button("Photo Library"){
				sourceType = .photoLibrary
				isImagePickerPresented = true
			}
		}
		.sheet(isPresented: $isImagePickerPresented) {
			ImagePicker(
				isPresented: $isImagePickerPresented,
				image: $image,
				sourceType: sourceType == .camera ? .camera : .photoLibrary
			)
		}

		.onChange(of: image) { oldValue, newValue in
			guard let newValue else { return }
			// Resize the image first
			if let resizedImage = newValue.resizeForCloudKit(maxDimension: 1024),
				 let data = resizedImage.jpegData(compressionQuality: 0.6) { // Reduced from 0.9
				imageData = data
				isImageAvailable = true
				// removed debug print of image size
				if let data = imageData, data.count > 950_000 { // Leave some buffer under 1MB
					print("⚠️ Image too large: \(data.count / 1024)KB - may cause CloudKit sync issues")
				}
			}
		}
		#endif
			
#if os(macOS)
		// if macOS, open PhotosPicker since no camera is available
		let hasImage = imageData != nil
		PhotosPicker(
			selection: $selectedPhoto,
			matching: .images,
			photoLibrary: .shared()
		) {
			if hasImage {
				Text("Change Photo")
			}else{
				Text("Select Photo From Library")
			}
		}
		.onChange(of: selectedPhoto) {
			Task {
				await loadImageData(from: selectedPhoto)
			}
		}
#endif
	}
#if os(macOS)
	private func loadImageData(from item: PhotosPickerItem?) async {
		if let data = try? await item?.loadTransferable(type: Data.self),
			 let originalImage = NSImage(data: data),
			 let resizedImage = originalImage.resizeForCloudKit(maxDimension: 1024) {
			// Convert to JPEG with compression
			if let tiffData = resizedImage.tiffRepresentation,
				 let bitmapImage = NSBitmapImageRep(data: tiffData),
				 let jpegData = bitmapImage.representation(using: .jpeg, properties: [.compressionFactor: 0.6]) {
				self.imageData = jpegData
				// removed debug print of image size
			}
		}
	}
#endif
	
#if os(iOS)
	// ImagePicker struct is a SwiftUI wrapper around UIImagePickerController
	struct ImagePicker: UIViewControllerRepresentable {
		@Binding var isPresented: Bool  // Binding to control the presentation of the image picker
		@Binding var image: UIImage?    // Binding to hold the selected image
		var sourceType: UIImagePickerController.SourceType// Specifies the source type for the image picker (camera or photo library)
		
		// This method creates a Coordinator instance which handles the delegation of UIImagePickerController
		func makeCoordinator() -> Coordinator {
			Coordinator(parent: self)
		}
		
		// This method creates a UIImagePickerController instance and sets its delegate and source type
		func makeUIViewController(context: Context) -> UIImagePickerController {
			let picker = UIImagePickerController()
			picker.delegate = context.coordinator  // Set the delegate to handle image picker events
			picker.sourceType = sourceType // Set the source type (camera or photo library)
			return picker
		}
		
		// This method is used to update the UIImagePickerController when SwiftUI view updates, but not used in this example
		func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) { }
		
		// Coordinator class to handle the delegate methods of UIImagePickerController
		class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
			var parent:ImagePicker  // Reference to the parent ImagePicker struct
			init(parent: ImagePicker) {
				self.parent = parent
			}
			
			// This delegate method is called when an image is selected
			func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey : Any]) {
				if let uiImage = info[.originalImage] as? UIImage {// Retrieve the selected image
					parent.image = uiImage
				}
				parent.isPresented = false// Dismiss the image picker
			}
			
			// This delegate method is called when the image picker is cancelled
			func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
				parent.isPresented = false // Dismiss the image picker
			}
		}
	}
#endif
}

// Standalone (not a computed property on FuelStop_ImagePicker) so it can be built fresh from
// inside PhotosPicker's label closure without crossing an actor-isolation boundary back to `self`.
private struct FuelStopThumbnail: View {
	let imageData: Data?

	var body: some View {
#if os(macOS)
		if let imageData, let nsImage = NSImage(data: imageData) {
			Image(nsImage: nsImage)
				.resizable()
				.scaledToFill()
				.frame(width: 100, height: 70)
				.clipped()
				.clipShape(RoundedRectangle(cornerRadius: 6))
		} else {
			RoundedRectangle(cornerRadius: 6)
				.fill(Color.secondary.opacity(0.15))
				.frame(width: 100, height: 70)
				.overlay(Image(systemName: "photo.badge.plus").foregroundStyle(.secondary))
		}
#elseif os(iOS)
		if let imageData, let uiImage = UIImage(data: imageData) {
			Image(uiImage: uiImage)
				.resizable()
				.scaledToFill()
				.frame(width: 100, height: 70)
				.clipped()
				.clipShape(RoundedRectangle(cornerRadius: 6))
		} else {
			RoundedRectangle(cornerRadius: 6)
				.fill(Color.secondary.opacity(0.15))
				.frame(width: 100, height: 70)
				.overlay(Image(systemName: "photo.badge.plus").foregroundStyle(.secondary))
		}
#endif
	}
}

struct FuelStop_ImagePicker: View {
	@Binding var imageData: Data?

#if os(macOS)
	@State private var selectedPhoto: PhotosPickerItem?
#elseif os(iOS)
	@State private var isConfirmationDialogPresented = false
	@State private var isImagePickerPresented = false
	@State private var sourceType: UIImagePickerController.SourceType = .camera
	@State private var pickedImage: UIImage?
#endif

	var body: some View {
#if os(macOS)
		// Captured into a local so the PhotosPicker label closure (Sendable) captures a plain
		// value instead of reaching back into `self`, which is main-actor isolated.
		let currentImageData = imageData
		ZStack(alignment: .topTrailing) {
			PhotosPicker(selection: $selectedPhoto, matching: .images, photoLibrary: .shared()) {
				FuelStopThumbnail(imageData: currentImageData)
			}
			.buttonStyle(.plain)
			if imageData != nil {
				Button { imageData = nil } label: {
					Image(systemName: "xmark.circle.fill")
						.font(.caption2)
						.foregroundStyle(.red.opacity(0.8))
						.background(Color.white.opacity(0.8).clipShape(Circle()))
				}
				.buttonStyle(.plain)
				.padding(2)
			}
		}
		.onChange(of: selectedPhoto) {
			Task { await loadMacImage(from: selectedPhoto) }
		}
#elseif os(iOS)
		ZStack(alignment: .topTrailing) {
			FuelStopThumbnail(imageData: imageData)
				.contentShape(Rectangle())
				.onTapGesture { isConfirmationDialogPresented = true }
			if imageData != nil {
				Button { imageData = nil } label: {
					Image(systemName: "xmark.circle.fill")
						.font(.caption2)
						.foregroundStyle(.red.opacity(0.8))
						.background(Color.white.opacity(0.8).clipShape(Circle()))
				}
				.buttonStyle(.plain)
				.padding(2)
			}
		}
		.confirmationDialog("Select Photo", isPresented: $isConfirmationDialogPresented) {
			Button("Camera") { sourceType = .camera; isImagePickerPresented = true }
			Button("Photo Library") { sourceType = .photoLibrary; isImagePickerPresented = true }
		}
		.sheet(isPresented: $isImagePickerPresented) {
			Image_Edit.ImagePicker(isPresented: $isImagePickerPresented, image: $pickedImage, sourceType: sourceType)
		}
		.onChange(of: pickedImage) { _, newValue in
			guard let newValue else { return }
			if let resized = newValue.resizeForCloudKit(maxDimension: 1024),
			   let data = resized.jpegData(compressionQuality: 0.6) {
				imageData = data
			}
		}
#endif
	}

#if os(macOS)
	private func loadMacImage(from item: PhotosPickerItem?) async {
		guard let item,
			  let data = try? await item.loadTransferable(type: Data.self),
			  let nsImage = NSImage(data: data),
			  let resized = nsImage.resizeForCloudKit(maxDimension: 1024),
			  let tiff = resized.tiffRepresentation,
			  let rep = NSBitmapImageRep(data: tiff),
			  let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.6])
		else { return }
		await MainActor.run { imageData = jpeg }
	}
#endif
}

/// Decodes and caches small thumbnails for picker rows so we don't re-decode the same
/// externally-stored image data on every picker render. Keyed by a caller-supplied
/// identity (e.g. persistentModelID) plus the data size, so an edited photo invalidates the cache.
final class PickerThumbnailCache: @unchecked Sendable {
	static let shared = PickerThumbnailCache()
	private let cache = NSCache<NSString, PlatformImage>()

	func image(for data: Data, key: String, maxDimension: CGFloat = 44) -> PlatformImage? {
		let cacheKey = "\(key)-\(data.count)" as NSString
		if let cached = cache.object(forKey: cacheKey) {
			return cached
		}
#if os(iOS)
		guard let decoded = UIImage(data: data) else { return nil }
#elseif os(macOS)
		guard let decoded = NSImage(data: data) else { return nil }
#endif
		let resized = decoded.resizeForCloudKit(maxDimension: maxDimension) ?? decoded
		cache.setObject(resized, forKey: cacheKey)
		return resized
	}
}

/// A small square thumbnail used to adorn picker rows (e.g. the vehicle photo in vehicle pickers).
/// Falls back to a placeholder glyph when there's no image data.
struct PickerRowThumbnail: View {
	var data: Data?
	var cacheKey: String
	var placeholderSystemImage: String = Vertical.current.assetIcon

	var body: some View {
		Group {
			if let data, let image = PickerThumbnailCache.shared.image(for: data, key: cacheKey) {
#if os(iOS)
				Image(uiImage: image)
					.resizable()
#elseif os(macOS)
				Image(nsImage: image)
					.resizable()
#endif
			} else {
				Image(systemName: placeholderSystemImage)
					.resizable()
					.foregroundStyle(.secondary)
					.padding(4)
			}
		}
		.scaledToFill()
		.frame(width: 24, height: 24)
		.clipShape(RoundedRectangle(cornerRadius: 4))
	}
}

struct FuelStop_ImageThumb: View {
	var imageData: Data?
	@State private var isLargeViewerPresented = false

	var body: some View {
		if let imageData {
#if os(macOS)
			if let nsImage = NSImage(data: imageData) {
				Image(nsImage: nsImage)
					.resizable()
					.scaledToFill()
					.frame(width: 130, height: 90)
					.clipped()
					.clipShape(RoundedRectangle(cornerRadius: 8))
					.onTapGesture { isLargeViewerPresented = true }
					.sheet(isPresented: $isLargeViewerPresented) {
						LargeImageViewer(imageData: imageData)
					}
			}
#elseif os(iOS)
			if let uiImage = UIImage(data: imageData) {
				Image(uiImage: uiImage)
					.resizable()
					.scaledToFill()
					.frame(width: 130, height: 90)
					.clipped()
					.clipShape(RoundedRectangle(cornerRadius: 8))
					.onTapGesture { isLargeViewerPresented = true }
					.sheet(isPresented: $isLargeViewerPresented) {
						LargeImageViewer(imageData: imageData)
					}
			}
#endif
		}
	}
}


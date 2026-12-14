//
//  AttachmentsSection.swift
//  LandShip
//
//  A reusable "Attachments" card for any owner record, backed by RecordAttachment's
//  polymorphic ownerType/ownerKey (Models/26) rather than a Data?+filename+type triple
//  duplicated per model. Not feature-gated — all three verticals want document storage,
//  it's just most useful for AeroTrax's 8130-3/invoice/ICA paperwork.
//
//  Deliberately bypasses the image-resize pipeline in Custom Views/5 Image Mods.swift —
//  that path re-encodes to JPEG at 0.6 quality, which would destroy a scanned PDF.
//

import SwiftUI
import SwiftData
import PDFKit
import UniformTypeIdentifiers
import QuickLook
import PhotosUI
#if os(iOS)
import VisionKit
#elseif os(macOS)
import Quartz
#endif

/// Client-side ceiling enforced at the picker. `.externalStorage` mirrors to a CKAsset,
/// bounded by the container's asset quota rather than the ~1 MB per-record field cap — the
/// app already relies on this for every image — but a 200 MB scanned POH is still a bad
/// idea to sync on cellular. An 8130-3 scan is well under 1 MB.
let attachmentMaxByteCount = 25 * 1024 * 1024

private func formattedByteCount(_ count: Int) -> String {
	ByteCountFormatter.string(fromByteCount: Int64(count), countStyle: .file)
}

/// Locale-independent stamp for generated file names ("2026-11-15 1430").
private func fileTimestamp() -> String {
	let formatter = DateFormatter()
	formatter.locale = Locale(identifier: "en_US_POSIX")
	formatter.dateFormat = "yyyy-MM-dd HHmm"
	return formatter.string(from: Date())
}

private func isImageType(_ identifier: String) -> Bool {
	UTType(identifier)?.conforms(to: .image) ?? false
}

/// Types the viewer renders itself; everything else goes through Quick Look.
private func isPDFType(_ identifier: String) -> Bool { identifier == UTType.pdf.identifier }
private func isTextType(_ identifier: String) -> Bool { identifier == UTType.plainText.identifier }

private func iconName(for identifier: String) -> String {
	if isPDFType(identifier) { return "doc.richtext" }
	if isImageType(identifier) { return "photo" }
	if let type = UTType(identifier) {
		if type.conforms(to: .spreadsheet) { return "tablecells" }
		if type.conforms(to: .text) { return "doc.text" }
		if type.conforms(to: .presentation) { return "rectangle.on.rectangle" }
	}
	return "doc"
}

/// Kinds offered out of the box. User-added kinds are not stored separately: they're simply
/// the distinct `attachmentKind` values already on attachments, so they sync with the data
/// and show up for every record type.
private let builtInAttachmentKinds = [
	"Release Document", "Certificate of Conformity", "Invoice/PO", "Logbook Page",
	"ICA", "STC/Form 337", "Manual Excerpt", "Photo", "Other"
]

/// Tag for the picker row that opens the "new kind" prompt; never stored on an attachment.
private let addKindTag = "\u{0}add-kind"

/// Drop into any editor as `AttachmentsSection(ownerType: "MxParts1", ownerKey: dataSet.partName)`.
/// `ownerKey` is that owner's existing name-link value, not a new identity scheme.
struct AttachmentsSection: View {
	let ownerType: String
	let ownerKey: String
	/// For owners with no natural name key: called when an attachment is added while
	/// `ownerKey` is empty, and returns the newly assigned key.
	var prepareKey: (() -> String)? = nil

	@Environment(\.modelContext) private var modelContext
	@Environment(\.entitlements) private var entitlements

	@State private var attachments: [RecordAttachment] = []
	@State private var isImporting = false
	@State private var viewingAttachment: RecordAttachment?
	@State private var oversizeMessage: String?
	@State private var importErrorMessage: String?
	@State private var isPickingPhoto = false
	@State private var selectedPhoto: PhotosPickerItem?
#if os(iOS)
	@State private var isScanning = false
#endif

	var body: some View {
		VStack(alignment: .leading, spacing: 8) {
			HStack {
				SectionText(label: "ATTACHMENTS")
				Spacer()
				Menu {
					Button {
						guard entitlements.requestCreate(RecordAttachment.self, in: modelContext) else { return }
						isImporting = true
					} label: {
						Label("Choose File…", systemImage: "folder")
					}
					Button {
						guard entitlements.requestCreate(RecordAttachment.self, in: modelContext) else { return }
						isPickingPhoto = true
					} label: {
						Label("Photo Library", systemImage: "photo.on.rectangle")
					}
#if os(iOS)
					if VNDocumentCameraViewController.isSupported {
						Button {
							guard entitlements.requestCreate(RecordAttachment.self, in: modelContext) else { return }
							isScanning = true
						} label: {
							Label("Scan Document", systemImage: "doc.viewfinder")
						}
					}
#endif
				} label: {
					Image(systemName: "plus.capsule")
				}
				.menuStyle(.button)
				.menuIndicator(.hidden)
				.fixedSize()
			}
			if attachments.isEmpty {
				Text("No attachments. Add the release document, invoice, or a photo of the data plate.")
					.font(.subheadline)
					.foregroundStyle(.secondary)
			} else {
				ForEach(attachments) { attachment in
					Button {
						viewingAttachment = attachment
					} label: {
						HStack(alignment: .top) {
							Image(systemName: iconName(for: attachment.contentTypeIdentifier))
								.foregroundStyle(.secondary)
							VStack(alignment: .leading, spacing: 2) {
								Text(attachment.fileName).font(.subheadline).bold()
								if !attachment.attachmentKind.isEmpty {
									Text(attachment.attachmentKind).font(.caption).foregroundStyle(.secondary)
								}
								Text("\(formattedByteCount(attachment.fileByteCount)) · \(Functions().formatDate_DDMMMyy(date: attachment.documentDate))")
									.font(.caption)
									.foregroundStyle(.secondary)
							}
							Spacer()
						}
					}
					.buttonStyle(.plain)
					.padding(.vertical, 2)
					Divider()
				}
			}
		}
		.onAppear { loadAttachments() }
		.onChange(of: ownerKey) { loadAttachments() }
		.fileImporter(
			isPresented: $isImporting,
			allowedContentTypes: [.data],
			allowsMultipleSelection: false
		) { result in
			handleImport(result)
		}
		.photosPicker(isPresented: $isPickingPhoto, selection: $selectedPhoto, matching: .images)
		.onChange(of: selectedPhoto) { _, item in
			guard let item else { return }
			selectedPhoto = nil
			Task { await handlePickedPhoto(item) }
		}
#if os(iOS)
		.fullScreenCover(isPresented: $isScanning) {
			DocumentScanner { pdfData in
				isScanning = false
				guard let pdfData else { return }
				addAttachment(data: pdfData, fileName: "Scan \(fileTimestamp()).pdf", typeIdentifier: UTType.pdf.identifier)
			} onFailure: { error in
				isScanning = false
				importErrorMessage = error.localizedDescription
			}
			.ignoresSafeArea()
		}
#endif
		.sheet(item: $viewingAttachment, onDismiss: { loadAttachments() }) { attachment in
			AttachmentViewer(attachment: attachment)
		}
		.alert("File Too Large", isPresented: Binding(
			get: { oversizeMessage != nil },
			set: { if !$0 { oversizeMessage = nil } }
		)) {
			Button("OK", role: .cancel) {}
		} message: {
			Text(oversizeMessage ?? "")
		}
		.alert("Couldn't Add Attachment", isPresented: Binding(
			get: { importErrorMessage != nil },
			set: { if !$0 { importErrorMessage = nil } }
		)) {
			Button("OK", role: .cancel) {}
		} message: {
			Text(importErrorMessage ?? "")
		}
	}

	private func loadAttachments(key: String? = nil) {
		let type = ownerType
		let key = key ?? ownerKey
		guard !key.isEmpty else { attachments = []; return }
		let fd = FetchDescriptor<RecordAttachment>(
			predicate: #Predicate { $0.ownerType == type && $0.ownerKey == key },
			sortBy: [SortDescriptor(\RecordAttachment.documentDate, order: .reverse)]
		)
		attachments = (try? modelContext.fetch(fd)) ?? []
	}

	private func handleImport(_ result: Result<[URL], Error>) {
		switch result {
			case .failure(let error):
				importErrorMessage = error.localizedDescription
			case .success(let urls):
				guard let url = urls.first else { return }
				let accessed = url.startAccessingSecurityScopedResource()
				defer { if accessed { url.stopAccessingSecurityScopedResource() } }
				do {
					let data = try Data(contentsOf: url)
					let typeId = (try? url.resourceValues(forKeys: [.contentTypeKey]))?.contentType?.identifier
						?? UTType(filenameExtension: url.pathExtension)?.identifier
						?? UTType.data.identifier
					addAttachment(data: data, fileName: url.lastPathComponent, typeIdentifier: typeId)
				} catch {
					importErrorMessage = error.localizedDescription
				}
		}
	}

	private func handlePickedPhoto(_ item: PhotosPickerItem) async {
		do {
			guard let data = try await item.loadTransferable(type: Data.self) else { return }
			let type = item.supportedContentTypes.first(where: { $0.conforms(to: .image) }) ?? .jpeg
			let ext = type.preferredFilenameExtension ?? "jpg"
			addAttachment(data: data, fileName: "Photo \(fileTimestamp()).\(ext)", typeIdentifier: type.identifier)
		} catch {
			importErrorMessage = error.localizedDescription
		}
	}

	/// Single insertion path for every import source (file, photo library, scanner) so the
	/// size ceiling and save/reload behavior stay identical.
	private func addAttachment(data: Data, fileName: String, typeIdentifier: String) {
		guard data.count <= attachmentMaxByteCount else {
			oversizeMessage = "\(fileName) is \(formattedByteCount(data.count)). Attachments are limited to \(formattedByteCount(attachmentMaxByteCount))."
			return
		}
		let key = ownerKey.isEmpty ? (prepareKey?() ?? "") : ownerKey
		guard !key.isEmpty else {
			importErrorMessage = "This record can't hold attachments yet."
			return
		}
		let attachment = RecordAttachment(
			ownerType: ownerType,
			ownerKey: key,
			fileName: fileName,
			contentTypeIdentifier: typeIdentifier,
			fileByteCount: data.count,
			payload: data
		)
		modelContext.insert(attachment)
		do {
			try modelContext.save()
			loadAttachments(key: key)
		} catch {
			importErrorMessage = error.localizedDescription
		}
	}
}

/// Full-screen viewer/editor for one attachment. PDFs reuse the shared PDFKitView from
/// PDFReportStyle.swift; images get a plain scaled Image (not Image_View_Details, which
/// is captioned for vehicle graphics specifically, not generic documents).
private struct AttachmentViewer: View {
	let attachment: RecordAttachment

	@Environment(\.modelContext) private var modelContext
	@Environment(\.dismiss) private var dismiss

	@State private var zoomAction: ZoomAction?
	@State private var imageScale: CGFloat = 1
	@State private var imageRotation: Double = 0
	@State private var fileURL: URL?
	@State private var showsDetails = true
	@State private var isPresentingDeleteConfirm = false
	@State private var attachmentKind: String = ""
	@State private var customKinds: [String] = []
	@State private var isAddingKind = false
	@State private var newKindText = ""
	@State private var documentDate: Date = Date()
	@State private var notes: String = ""

	var body: some View {
		NavigationStack {
			Group {
				if isPDFType(attachment.contentTypeIdentifier),
				   let data = attachment.payload, let doc = PDFDocument(data: data) {
					PDFKitView(showing: doc, zoomAction: $zoomAction)
				} else if isTextType(attachment.contentTypeIdentifier),
						  let data = attachment.payload, let text = String(data: data, encoding: .utf8) {
					ScrollView { Text(text).font(.body.monospaced()).padding().frame(maxWidth: .infinity, alignment: .leading) }
				} else if isImageAttachment, let data = attachment.payload {
					attachmentImage(data)
				} else if let fileURL {
					// Word, Excel, CSV, etc. — rendered by the system's Quick Look.
					QuickLookPreview(url: fileURL)
				} else {
					Text("No preview available.")
						.foregroundStyle(.secondary)
						.frame(maxWidth: .infinity, maxHeight: .infinity)
				}
			}
			.overlay(alignment: .top) { viewerControls }
			.safeAreaInset(edge: .bottom) {
				if showsDetails {
				CardView {
					VStack {
						HStack {
							Text("Kind").textLabelModified()
							Picker("", selection: kindSelection) {
								if attachmentKind.isEmpty { Text("None").tag("") }
								ForEach(allKinds, id: \.self) { kind in
									Text(kind).tag(kind)
								}
								Divider()
								Text("Add New Kind…").tag(addKindTag)
							}
							.pickerStyle(.automatic)
							.frame(maxWidth: .infinity, alignment: .trailing)
						}
						HStack{LabelDataPicker_Date(label: "Document Date", data: $documentDate)}
						TextFieldNote_FullWidth_3lines(sectionText: "NOTES", prompt: "Enter notes...", data: $notes)
					}
				}
				.padding()
				}
			}
			.navigationTitle(attachment.fileName)
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Close") { save(); dismiss() }
				}
				ToolbarItem(placement: .destructiveAction) {
					Button("Delete", role: .destructive) { isPresentingDeleteConfirm = true }
				}
			}
			.alert("New Attachment Kind", isPresented: $isAddingKind) {
				TextField("Kind", text: $newKindText)
				Button("Add") { addCustomKind() }
				Button("Cancel", role: .cancel) {}
			} message: {
				Text("It will be available for every attachment.")
			}
			.confirmationDialog("Delete this attachment?", isPresented: $isPresentingDeleteConfirm) {
				Button("Delete", role: .destructive) {
					modelContext.delete(attachment)
					try? modelContext.save()
					dismiss()
				}
				Button("Cancel", role: .cancel) {}
			}
		}
#if os(macOS)
		.frame(minWidth: 640, idealWidth: 900, maxWidth: .infinity, minHeight: 560, idealHeight: 760, maxHeight: .infinity)
#endif
		.onAppear {
			attachmentKind = attachment.attachmentKind
			loadCustomKinds()
			documentDate = attachment.documentDate
			notes = attachment.notes
			fileURL = writeTemporaryCopy()
		}
		.onDisappear {
			if let fileURL { try? FileManager.default.removeItem(at: fileURL.deletingLastPathComponent()) }
		}
	}

	/// In-content control bar (not toolbar items): a sheet's toolbar collapses all but one
	/// primary-action button on Mac, which hid these.
	@ViewBuilder
	private var viewerControls: some View {
		HStack(spacing: 18) {
			if isPDFType(attachment.contentTypeIdentifier) {
				Button { zoomAction = .zoomOut } label: { Image(systemName: "minus.magnifyingglass") }
				Button { zoomAction = .zoomIn } label: { Image(systemName: "plus.magnifyingglass") }
				Button { zoomAction = .fit } label: { Image(systemName: "arrow.up.left.and.down.right.magnifyingglass") }
			} else if isImageAttachment {
				Button { withAnimation(.snappy) { imageScale = max(1, imageScale / 1.5) } } label: {
					Image(systemName: "minus.magnifyingglass")
				}
				.disabled(imageScale <= 1)
				Button { withAnimation(.snappy) { imageScale = min(6, imageScale * 1.5) } } label: {
					Image(systemName: "plus.magnifyingglass")
				}
				Button { withAnimation(.snappy) { imageScale = 1; imageRotation = 0 } } label: {
					Image(systemName: "arrow.up.left.and.down.right.magnifyingglass")
				}
				.disabled(imageScale == 1 && imageRotation == 0)
				Button { withAnimation(.snappy) { imageRotation -= 90 } } label: {
					Image(systemName: "rotate.left")
				}
				Button { withAnimation(.snappy) { imageRotation += 90 } } label: {
					Image(systemName: "rotate.right")
				}
			}
			Button { withAnimation(.snappy) { showsDetails.toggle() } } label: {
				Image(systemName: showsDetails ? "rectangle.bottomhalf.inset.filled" : "rectangle")
			}
			.help(showsDetails ? "Hide details" : "Show details")
			if let fileURL {
				ShareLink(item: fileURL) { Image(systemName: "square.and.arrow.up") }
			}
		}
		.font(.title3)
		.buttonStyle(.plain)
		.padding(.horizontal, 18)
		.padding(.vertical, 8)
		.background(.regularMaterial, in: Capsule())
		.padding(.top, 8)
	}

	/// Built-ins, then every other kind already used on any attachment, then the current
	/// value if it's not in either (e.g. just typed, not yet saved).
	private var allKinds: [String] {
		var kinds = builtInAttachmentKinds
		for kind in customKinds + [attachmentKind] where !kind.isEmpty
			&& !kinds.contains(where: { $0.caseInsensitiveCompare(kind) == .orderedSame }) {
			kinds.append(kind)
		}
		return kinds
	}

	/// Intercepts the "Add New Kind…" row so it opens the prompt instead of becoming the value.
	private var kindSelection: Binding<String> {
		Binding(
			get: { attachmentKind },
			set: { newValue in
				if newValue == addKindTag {
					newKindText = ""
					isAddingKind = true
				} else {
					attachmentKind = newValue
				}
			}
		)
	}

	private func loadCustomKinds() {
		let all = (try? modelContext.fetch(FetchDescriptor<RecordAttachment>())) ?? []
		let used = Set(all.map(\.attachmentKind).filter { !$0.isEmpty })
		customKinds = used
			.filter { kind in !builtInAttachmentKinds.contains(where: { $0.caseInsensitiveCompare(kind) == .orderedSame }) }
			.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
	}

	private func addCustomKind() {
		let trimmed = newKindText.trimmingCharacters(in: .whitespacesAndNewlines)
		guard !trimmed.isEmpty else { return }
		// Reuse the existing spelling if it matches a known kind ignoring case.
		attachmentKind = allKinds.first { $0.caseInsensitiveCompare(trimmed) == .orderedSame } ?? trimmed
	}

	private var isImageAttachment: Bool {
		// Attachments saved before types were recorded have an empty identifier; those were
		// always images, so keep treating them that way.
		let id = attachment.contentTypeIdentifier
		return (isImageType(id) || id.isEmpty) && attachment.payload != nil
	}

	/// Quick Look and ShareLink need a real file with the original name/extension, so the
	/// payload is written to a per-view temp folder (removed when the viewer closes).
	private func writeTemporaryCopy() -> URL? {
		guard let data = attachment.payload else { return nil }
		let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
		let name = attachment.fileName.isEmpty ? "Attachment" : attachment.fileName
		do {
			try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
			let url = folder.appendingPathComponent(name)
			try data.write(to: url)
			return url
		} catch {
			return nil
		}
	}

	@ViewBuilder
	private func attachmentImage(_ data: Data) -> some View {
#if os(macOS)
		if let img = NSImage(data: data) {
			ZoomableImage(image: Image(nsImage: img), scale: $imageScale, rotation: $imageRotation)
		}
#elseif os(iOS)
		if let img = UIImage(data: data) {
			ZoomableImage(image: Image(uiImage: img), scale: $imageScale, rotation: $imageRotation)
		}
#endif
	}

	private func save() {
		attachment.attachmentKind = attachmentKind
		attachment.documentDate = documentDate
		attachment.notes = notes
		attachment.updatedAt = Date()
		try? modelContext.save()
	}
}

// MARK: - Quick Look (Word, Excel, CSV and other non-PDF/image/text files)

#if os(iOS)
private struct QuickLookPreview: UIViewControllerRepresentable {
	let url: URL

	func makeCoordinator() -> Coordinator { Coordinator(url: url) }

	func makeUIViewController(context: Context) -> QLPreviewController {
		let controller = QLPreviewController()
		controller.dataSource = context.coordinator
		return controller
	}

	func updateUIViewController(_ controller: QLPreviewController, context: Context) {}

	final class Coordinator: NSObject, QLPreviewControllerDataSource {
		let url: URL
		init(url: URL) { self.url = url }
		func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
		func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
			url as NSURL
		}
	}
}

/// VisionKit document camera: pages are combined into a single PDF so a multi-page paper
/// record becomes one attachment. Presented via `.fullScreenCover`.
private struct DocumentScanner: UIViewControllerRepresentable {
	let onFinish: (Data?) -> Void
	let onFailure: (Error) -> Void

	func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish, onFailure: onFailure) }

	func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
		let controller = VNDocumentCameraViewController()
		controller.delegate = context.coordinator
		return controller
	}

	func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}

	final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
		let onFinish: (Data?) -> Void
		let onFailure: (Error) -> Void
		init(onFinish: @escaping (Data?) -> Void, onFailure: @escaping (Error) -> Void) {
			self.onFinish = onFinish
			self.onFailure = onFailure
		}

		func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
			let document = PDFDocument()
			for index in 0..<scan.pageCount {
				if let page = PDFPage(image: scan.imageOfPage(at: index)) {
					document.insert(page, at: document.pageCount)
				}
			}
			onFinish(document.pageCount > 0 ? document.dataRepresentation() : nil)
		}

		func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) {
			onFinish(nil)
		}

		func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) {
			onFailure(error)
		}
	}
}
#elseif os(macOS)
private struct QuickLookPreview: NSViewRepresentable {
	let url: URL

	func makeNSView(context: Context) -> QLPreviewView {
		let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
		view.previewItem = url as NSURL
		return view
	}

	func updateNSView(_ view: QLPreviewView, context: Context) {
		view.previewItem = url as NSURL
	}
}
#endif

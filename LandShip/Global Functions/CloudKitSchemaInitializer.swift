//
//  CloudKitSchemaInitializer.swift
//  LandShip
//
//  DEBUG-only. A CloudKit schema only learns about a field the first time a record using it
//  is saved in the Development environment. A field nobody has used yet (say, a service
//  record's second photo) is therefore never deployed, and the first user to use it on a
//  Production build gets "Cannot create or modify field ... in production schema" — which
//  then blocks every later upload.
//
//  initializeCloudKitSchema() sidesteps that by writing a throwaway record of every type with
//  every field populated, so the whole model lands in Development at once. Run it from a
//  Development-signed Debug build, then deploy the schema to Production in the CloudKit
//  Dashboard before each release.
//

#if DEBUG
import CloudKit
import CoreData
import SwiftData
import SwiftUI

enum CloudKitSchemaInitializer {
	/// Creates every record type and field of the app's model in the Development schema.
	/// Runs against a throwaway store so the live database is never touched.
	nonisolated static func run() throws -> String {
		guard let model = NSManagedObjectModel.makeManagedObjectModel(for: AppSchema.modelTypes) else {
			throw NSError(domain: "SchemaInit", code: 1, userInfo: [
				NSLocalizedDescriptionKey: "Couldn\u{2019}t build the data model."
			])
		}

		let containerID = "iCloud." + (Bundle.main.bundleIdentifier ?? "com.aeronauticaltrax.LandShip")
		let workDir = FileManager.default.temporaryDirectory
			.appendingPathComponent("CloudKitSchemaInit-\(UUID().uuidString)", isDirectory: true)
		try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)
		defer { try? FileManager.default.removeItem(at: workDir) }

		let container = NSPersistentCloudKitContainer(name: "SchemaInit", managedObjectModel: model)
		let description = NSPersistentStoreDescription(url: workDir.appendingPathComponent("SchemaInit.sqlite"))
		description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: containerID)
		container.persistentStoreDescriptions = [description]

		final class ErrorBox: @unchecked Sendable { var error: Error? }
		let loadResult = ErrorBox()
		container.loadPersistentStores { _, error in loadResult.error = error }
		if let error = loadResult.error { throw error }

		// Detach the temporary store afterwards so it stops mirroring the real zone.
		defer {
			let coordinator = container.persistentStoreCoordinator
			for store in coordinator.persistentStores { try? coordinator.remove(store) }
		}

		try container.initializeCloudKitSchema(options: [])
		return "Created or verified \(model.entities.count) record types (with every field) in the Development schema of \(containerID)."
	}
}

/// Debug Tools section wrapping the initializer.
struct CloudKitSchemaToolSection: View {
	@State private var isRunning = false
	@State private var result: String?
	@State private var failed = false

	var body: some View {
		Section {
			Button {
				run()
			} label: {
				if isRunning {
					HStack {
						ProgressView().controlSize(.small)
						Text("Creating schema… this can take a minute")
					}
				} else {
					Label("Create All Fields in Development Schema", systemImage: "icloud.and.arrow.up")
				}
			}
			.disabled(isRunning)
			if let result {
				Text(result)
					.font(.footnote)
					.foregroundStyle(failed ? Color.red : Color.secondary)
			}
		} header: {
			Text("CloudKit Schema (Debug builds only)")
		} footer: {
			Text("Run from a Development-signed build. Then, in the CloudKit Dashboard, compare Development with Production and Deploy Schema Changes before every release, so no user hits a field Production doesn\u{2019}t have.")
		}
	}

	private func run() {
		isRunning = true
		result = nil
		Task {
			do {
				let message = try await Task.detached(priority: .utility) {
					try CloudKitSchemaInitializer.run()
				}.value
				result = message
				failed = false
			} catch {
				result = "Failed: \(error.localizedDescription)"
				failed = true
			}
			isRunning = false
		}
	}
}
#endif

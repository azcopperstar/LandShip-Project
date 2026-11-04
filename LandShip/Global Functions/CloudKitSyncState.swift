//
//  CloudKitSyncState.swift
//  LandShip
//
//  Observable snapshot of CloudKit mirroring health, fed by CloudKitSyncMonitor from
//  NSPersistentCloudKitContainer events. Answers "is sync stuck, throttled, or just slow?"
//  without needing Console.app, and lets app-initiated writes back off while CloudKit
//  is rate limiting this container.
//

import CloudKit
import CoreData
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class CloudKitSyncState {
	static let shared = CloudKitSyncState()

	enum Operation: String {
		case setup = "Setup"
		case export = "Upload"
		case `import` = "Download"

		init?(_ type: NSPersistentCloudKitContainer.EventType) {
			switch type {
				case .setup: self = .setup
				case .export: self = .export
				case .import: self = .import
				@unknown default: return nil
			}
		}
	}

	private enum Key {
		static let lastExport = "cloudKitLastExportSuccess"
		static let lastImport = "cloudKitLastImportSuccess"
		static let throttledUntil = "cloudKitThrottledUntil"
		static let schemaBlock = "cloudKitSchemaBlock"
		static let stuckItem = "cloudKitStuckItem"
		static let stuckCount = "cloudKitStuckCount"
	}

	private(set) var lastExportSuccess: Date? = UserDefaults.standard.object(forKey: Key.lastExport) as? Date
	private(set) var lastImportSuccess: Date? = UserDefaults.standard.object(forKey: Key.lastImport) as? Date
	private(set) var inFlight: Set<Operation> = []
	/// Set while CloudKit has told us to slow down; nil once the wait has elapsed.
	/// Persisted so the window survives a relaunch (launch-time writes check it).
	private(set) var throttledUntil: Date? = UserDefaults.standard.object(forKey: Key.throttledUntil) as? Date
	private(set) var lastErrorSummary: String?

	/// Set when the server rejected an upload because the Production schema lacks a field
	/// ("Cannot create or modify field ... in production schema"). Nothing the user can fix,
	/// and resetting the local store would only throw away the changes that can't upload.
	private(set) var schemaBlock: SchemaBlock? = {
		guard let raw = UserDefaults.standard.string(forKey: Key.schemaBlock) else { return nil }
		let parts = raw.components(separatedBy: "|")
		guard parts.count == 2 else { return nil }
		return SchemaBlock(recordType: parts[0], field: parts[1])
	}()

	/// The record whose own error (not collateral "atomic failure") keeps failing the
	/// upload batch, and how many consecutive failed uploads it has caused.
	private(set) var stuckItem: String? = UserDefaults.standard.string(forKey: Key.stuckItem)
	private(set) var stuckCount: Int = UserDefaults.standard.integer(forKey: Key.stuckCount)

	struct SchemaBlock: Equatable {
		var recordType: String
		var field: String

		/// "ServiceRecords1" rather than the CloudKit-internal "CD_ServiceRecords1".
		var friendlyRecordType: String {
			recordType.hasPrefix("CD_") ? String(recordType.dropFirst(3)) : recordType
		}
	}

	/// True while a single bad item (or a schema gap) is holding up every upload.
	var isUploadBlocked: Bool {
		schemaBlock != nil || (stuckItem != nil && stuckCount >= 2)
	}

	/// Plain-language explanation of a blocked upload, for the banner and popup.
	var blockedDetail: String? {
		if let schemaBlock {
			return "iCloud rejected the field \u{201C}\(schemaBlock.field)\u{201D} on \(schemaBlock.friendlyRecordType) records because it isn\u{2019}t in the production schema yet."
		}
		if let stuckItem, stuckCount >= 2 {
			return "One item (record \(stuckItem)) keeps failing to upload, which holds up everything queued behind it."
		}
		return nil
	}

	/// True while a CloudKit rate-limit window is still open.
	var isThrottled: Bool {
		guard let throttledUntil else { return false }
		return throttledUntil > Date()
	}

	/// Plain-language state for the UI.
	var headline: String {
		if isThrottled { return "Paused by iCloud (rate limited)" }
		if schemaBlock != nil { return "Upload blocked (iCloud schema)" }
		if isUploadBlocked { return "Upload blocked by one item" }
		if lastErrorSummary != nil && inFlight.isEmpty { return "Last attempt failed" }
		if inFlight.contains(.export) { return "Uploading changes…" }
		if inFlight.contains(.import) { return "Downloading changes…" }
		if inFlight.contains(.setup) { return "Setting up…" }
		return "Idle"
	}

	func begin(_ operation: Operation) {
		inFlight.insert(operation)
	}

	func succeeded(_ operation: Operation, at date: Date) {
		inFlight.remove(operation)
		lastErrorSummary = nil
		switch operation {
			case .export:
				lastExportSuccess = date
				UserDefaults.standard.set(date, forKey: Key.lastExport)
				clearBlocks()
			case .import:
				lastImportSuccess = date
				UserDefaults.standard.set(date, forKey: Key.lastImport)
			case .setup:
				break
		}
	}

	/// Records a failure. A rate-limit error opens a back-off window honoring CloudKit's
	/// own `retryAfterSeconds`; anything else just updates the summary.
	func failed(_ operation: Operation, error: Error) {
		inFlight.remove(operation)
		lastErrorSummary = (error as NSError).localizedDescription
		if operation == .export { trackBlockage(from: error) }
		if let wait = Self.retryAfter(for: error) {
			let until = Date().addingTimeInterval(wait)
			throttledUntil = until
			UserDefaults.standard.set(until, forKey: Key.throttledUntil)
		}
	}

	/// An operation ended with nothing worth reporting (offline, or deferred by the system) —
	/// it just stops showing as in flight.
	func finishedWithoutResult(_ operation: Operation) {
		inFlight.remove(operation)
	}

	private func clearBlocks() {
		schemaBlock = nil
		stuckItem = nil
		stuckCount = 0
		UserDefaults.standard.removeObject(forKey: Key.schemaBlock)
		UserDefaults.standard.removeObject(forKey: Key.stuckItem)
		UserDefaults.standard.removeObject(forKey: Key.stuckCount)
	}

	/// Updates the schema-gap and stuck-item trackers from a failed upload.
	private func trackBlockage(from error: Error) {
		let diagnosis = Self.diagnose(error)

		if let field = diagnosis.schemaField, let recordType = diagnosis.schemaRecordType {
			let block = SchemaBlock(recordType: recordType, field: field)
			schemaBlock = block
			UserDefaults.standard.set("\(block.recordType)|\(block.field)", forKey: Key.schemaBlock)
		}

		guard let culprit = diagnosis.culprits.sorted().first else { return }
		if culprit == stuckItem {
			stuckCount += 1
		} else {
			stuckItem = culprit
			stuckCount = 1
		}
		UserDefaults.standard.set(stuckItem, forKey: Key.stuckItem)
		UserDefaults.standard.set(stuckCount, forKey: Key.stuckCount)
	}

	/// What a failed export's error tree says about *why* it failed.
	struct Diagnosis {
		/// Set when the server refused a field missing from the production schema.
		var schemaField: String?
		var schemaRecordType: String?
		/// Records whose own error is the cause. Excludes the "Atomic failure" (batch
		/// request failed) errors that valid records get purely because a batch-mate failed.
		var culprits: [String] = []
		/// iCloud postponed the work for system reasons (Low Power Mode, thermal, etc.).
		var deferredBySystem = false
	}

	nonisolated static func diagnose(_ error: Error) -> Diagnosis {
		var diagnosis = Diagnosis()
		let ns = error as NSError

		if ns.domain == NSCocoaErrorDomain && ns.code == 134419 {
			diagnosis.deferredBySystem = true
		}

		let text = messages(in: error).joined(separator: "\n")
		if text.localizedCaseInsensitiveContains("deferred by the system") {
			diagnosis.deferredBySystem = true
		}
		if let regex = try? NSRegularExpression(pattern: "Cannot create or modify field '([^']+)' in record '([^']+)'"),
		   let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
		   let fieldRange = Range(match.range(at: 1), in: text),
		   let typeRange = Range(match.range(at: 2), in: text) {
			diagnosis.schemaField = String(text[fieldRange])
			diagnosis.schemaRecordType = String(text[typeRange])
		}

		if let ckError = error as? CKError, ckError.code == .partialFailure {
			for (itemID, subError) in ckError.partialErrorsByItemID ?? [:] {
				guard (subError as? CKError)?.code != .batchRequestFailed,
					  let recordID = itemID as? CKRecord.ID else { continue }
				diagnosis.culprits.append(recordID.recordName)
			}
		}
		return diagnosis
	}

	/// Every human-readable string in an error and the errors nested inside it, including
	/// the per-record errors CloudKit tucks into `CKPartialErrors`.
	private nonisolated static func messages(in error: Error, depth: Int = 0) -> [String] {
		guard depth < 6 else { return [] }
		let ns = error as NSError
		var found = [ns.localizedDescription]
		for value in ns.userInfo.values {
			if let text = value as? String {
				found.append(text)
			} else if let nested = value as? NSError {
				found += messages(in: nested, depth: depth + 1)
			} else if let dict = value as? [AnyHashable: Any] {
				for entry in dict.values {
					if let nested = entry as? NSError {
						found += messages(in: nested, depth: depth + 1)
					} else if let text = entry as? String {
						found.append(text)
					}
				}
			}
		}
		return found
	}

	/// Seconds CloudKit asked us to wait, if this error (or any per-item error inside a
	/// partial failure) is a rate-limit / busy-zone response. Falls back to 60s when
	/// CloudKit throttles without saying for how long.
	nonisolated static func retryAfter(for error: Error) -> TimeInterval? {
		guard let ckError = error as? CKError else { return nil }

		switch ckError.code {
			case .requestRateLimited, .zoneBusy, .serviceUnavailable:
				return ckError.retryAfterSeconds ?? 60
			case .partialFailure:
				let waits = (ckError.partialErrorsByItemID ?? [:]).values.compactMap { retryAfter(for: $0) }
				return waits.max()
			default:
				return nil
		}
	}
}

// MARK: - Debug Tools section

/// Compact sync-health readout for the Debug Tools sheet.
struct CloudKitSyncStatusSection: View {
	private var state: CloudKitSyncState { .shared }

	var body: some View {
		Section("iCloud Sync Status") {
			LabeledContent("State", value: state.headline)
			LabeledContent("Last upload") { timestamp(state.lastExportSuccess) }
			LabeledContent("Last download") { timestamp(state.lastImportSuccess) }
			if state.isThrottled, let until = state.throttledUntil {
				LabeledContent("Resumes") {
					Text(until, style: .relative)
				}
			}
			if let summary = state.lastErrorSummary {
				Text(summary)
					.font(.footnote)
					.foregroundStyle(.secondary)
			}
		}
	}

	@ViewBuilder
	private func timestamp(_ date: Date?) -> some View {
		if let date {
			Text(date, format: .dateTime.month().day().hour().minute())
		} else {
			Text("Never").foregroundStyle(.secondary)
		}
	}
}

// MARK: - Sidebar status bar

/// One-line sync readout, sized to sit under the sidebar's logo and copyright line. Tapping it opens the
/// sync activity popup.
struct CloudKitSyncStatusBar: View {
	@State private var showingActivity = false

	private var state: CloudKitSyncState { .shared }

	private var lastSync: Date? {
		[state.lastExportSuccess, state.lastImportSuccess].compactMap { $0 }.max()
	}

	private var symbol: String {
		if state.isThrottled { return "icloud.slash" }
		if state.lastErrorSummary != nil && state.inFlight.isEmpty { return "exclamationmark.icloud" }
		if !state.inFlight.isEmpty { return "arrow.triangle.2.circlepath.icloud" }
		return "checkmark.icloud"
	}

	private var tint: Color {
		if state.isThrottled || (state.lastErrorSummary != nil && state.inFlight.isEmpty) { return .orange }
		if !state.inFlight.isEmpty { return .accentColor }
		return .secondary
	}

	var body: some View {
		Button { showingActivity = true } label: {
			HStack(spacing: 6) {
				Image(systemName: symbol)
					.foregroundStyle(tint)
				Text(state.headline)
					.lineLimit(1)
				Spacer(minLength: 4)
				if let lastSync {
					Text(lastSync, format: .dateTime.hour().minute())
						.monospacedDigit()
				}
			}
			.font(.caption2)
			.foregroundStyle(.secondary)
			.frame(maxWidth: .infinity, alignment: .center)
			.contentShape(Rectangle())
		}
		.buttonStyle(.plain)
		.sheet(isPresented: $showingActivity) { SyncActivitySheet() }
		.accessibilityLabel("iCloud sync: \(state.headline)")
		.accessibilityHint("Opens sync activity")
	}
}

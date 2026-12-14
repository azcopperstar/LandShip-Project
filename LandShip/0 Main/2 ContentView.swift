//
//  ContentView.swift
//  LandShip
//
//  Created by JP on 7/19/25.
//
//  Overview
//  --------
//  ContentView is the primary root view for the app’s UI. It presents a platform-appropriate,
//  three-column NavigationSplitView (sidebar, content, detail) on macOS and iPadOS, and a compact
//  adaptive experience on iPhone.
//
//  Major responsibilities:
//  - Presents a sidebar (menu) with top-level navigation and actions (backup, restore, settings).
//  - Drives the middle “content” column based on the current SidebarItem selection.
//  - Provides a detail placeholder in the trailing column.
//  - Persists user choices across launches:
//      * trackVehicleSelected via AppStorage (shared across scenes).
//      * split view visibility via SceneStorage (per scene/window).
//      * onboarding completion via AppStorage.
//  - Hosts sheets for Settings and (on iOS) Help.
//  - Implements Backup and Restore flows using SwiftUI’s FileDocument exporter/importer.
//  - Triggers onboarding for first-time use and prevents dismissal until completion.
//
//  Platform notes:
//  - macOS:
//      * Settings are presented in a sheet (instead of a separate Settings window) to create a
//        single consistent experience across platforms.
//      * Split view divider positions are autosaved via .splitViewAutosave.
//  - iPadOS:
//      * Shows the sidebar by default and selects “Vehicles” on first appearance.
//  - iOS (iPhone):
//      * The sidebar is hidden by default and selection is nil to reveal a content placeholder.
//
//  Backup/Restore overview:
//  - See comments further below.
//
//  Selection behavior on first appearance: see comments further below.
//

import SwiftUI
import UniformTypeIdentifiers
import SwiftData
import CloudKit

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// The root view that hosts the three-column navigation interface, top-level sheets,
/// backup/restore flows, and first-run onboarding.
struct ContentView: View {
	// MARK: - Global presentation state
	
	// Settings and Help sheets
	@State private var showingPreferences = false // Reserved for future use if needed
	@State private var showingSettingsSheet = false
	@State private var showingHelpSheet = false
	@State private var showingChangelogSheet = false
	@State private var showingFeedbackSheet = false
	
	// Hidden Debug Tools sheet (appears on long-press of title)
	@State private var showingDebugTools = false
	
	// MARK: - Cross-view and persisted state
	
	@AppStorage(StorageKey.trackVehicleSelected) private var trackVehicleSelected: String = "All Vehicles"
	@SceneStorage(StorageKey.splitColumnVisibility) private var columnVisibilityRawValue: String = "all"
	
	@State private var splitVisibility: NavigationSplitViewVisibility = .all
	@State private var preferredCompactColumn: NavigationSplitViewColumn = .sidebar
	
	@AppStorage(StorageKey.hasCompletedOnboarding) private var hasCompletedOnboarding: Bool = false
	@AppStorage(StorageKey.launchScreen) private var launchScreen: String = "dashboard"
	@AppStorage(StorageKey.lastSidebarSection) private var lastSidebarSection: String = "dashboard"
	@State private var showingOnboarding: Bool = false
	
	// Column width persistence (primarily for iPad, macOS uses autosave)
	@SceneStorage(StorageKey.sidebarColumnWidth) private var sidebarWidth: Double = 240
	@SceneStorage(StorageKey.contentColumnWidth) private var contentWidth: Double = 450
	@SceneStorage(StorageKey.detailColumnWidth) private var detailWidth: Double = 400
	
	// MARK: - Sidebar selection
	
	@State private var sidebarSelection: SidebarItem? = {
#if os(iOS)
		return UIDevice.current.userInterfaceIdiom == .pad ? .dashboard : nil
#else
		return .dashboard
#endif
	}()
    @State private var detailPath = NavigationPath()
    @State private var splitResetID = UUID()
	
	// MARK: - Backup / Restore state

	// Manual backups only — automatic backups track their own timestamp
	// (StorageKey.lastAutoBackupDate) so the two are never conflated.
	@AppStorage(StorageKey.lastBackupDate) private var lastBackupDateInterval: Double = 0
	@AppStorage(StorageKey.lastBackupSizeText) private var lastBackupSizeText: String = ""
	// Security-scoped bookmark to the folder the last manual backup was saved to
	// (an arbitrary, user-picked location), so it can be revealed later.
	@AppStorage(StorageKey.lastManualBackupBookmark) private var lastManualBackupBookmark: Data = Data()

	@State private var isExportingBackup: Bool = false
	@State private var isBackupInProgress: Bool = false
	@State private var backupDocument: BackupDocument = .empty
	// Files that couldn't be read and were left out of the backup currently staged for export
	// (e.g. an iCloud placeholder that hadn't finished downloading) — surfaced in the success message.
	@State private var backupSkippedFiles: [String] = []
	@State private var backupErrorMessage: String?
    @State private var backupSuccessMessage: String?
    @State private var isBackupSuccessPresented: Bool = false

	@State private var showRestoreSourceChoice: Bool = false
	@State private var isImportingRestore: Bool = false
	@State private var showingManageAutoBackups: Bool = false
	@State private var pendingRestoreURL: URL?
	@State private var showConfirmRestore: Bool = false
	@State private var isRestoreInProgress: Bool = false
	@State private var restoreErrorMessage: String?
	@State private var restoreSuccessMessage: String?

	@State private var isBackupErrorPresented: Bool = false
	@State private var isRestoreErrorPresented: Bool = false
	@State private var isRestoreSuccessPresented: Bool = false
	@State private var restartRequiredAfterRestore: Bool = false

	// Whether the running ModelContainer was created in CloudKit-backed mode at launch (see
	// LandShipApp). Restoring a raw local-store snapshot while CloudKit sync is active risks
	// pushing stale/deleted data back out to every synced device, so restore offers a choice
	// of mode in that case — see BackupService.restoreFromBackupFolder.
	private var isCloudKitActive: Bool {
		BackupService.isCloudKitActive()
	}

	@Environment(\.modelContext) private var modelContext
	@Environment(\.scenePhase) private var scenePhase

	/// Watched only so a date/time format change (made here or synced from another device)
	/// is mirrored into DateDisplayPrefs for the formatters.
	@Query(filter: #Predicate<Settings1> { $0.userName == "primary1" })
	private var settingsRecords: [Settings1]
	@Environment(\.entitlements) private var entitlements

#if os(iOS)
	private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
#endif

	// Prevent duplicate launch logging per process
	private static var didLogLaunch = false
	// Avoid checking for a due automatic backup more than once per launch on .onAppear;
	// .onChange(of: scenePhase) still re-checks each time the app becomes active.
	private static var didCheckAutoBackupOnLaunch = false
	
	// MARK: - Active travel log

#if os(iOS)
	private var tripRouter: ActiveTripRouter { ActiveTripRouter.shared }

	/// Presents the active travel log in edit mode, scrolled to `target`. It's shown as a sheet
	/// over whatever screen is up, so it opens on the first tap from anywhere in the app — a push
	/// into the travel log list was dropped while that list was still sliding in.
	private func openActiveTravelLog(_ trip: TripLog2, at target: TripFormTarget) {
		tripRouter.openTarget = target
		tripRouter.openTrip = trip
	}

	private var openTravelLogBinding: Binding<TripLog2?> {
		Binding(
			get: { tripRouter.openTrip },
			set: { newValue in
				tripRouter.openTrip = newValue
				if newValue == nil { tripRouter.openTarget = nil }
			}
		)
	}
#endif

	// MARK: - Body

    // Sidebar column, shared between the 3-column layout and the iPad-Dashboard 2-column layout.
    @ViewBuilder
    private var sidebarColumn: some View {
        SidebarView(
            sidebarSelection: $sidebarSelection,
            showingSettingsSheet: $showingSettingsSheet,
            showingHelpSheet: $showingHelpSheet,
            showingChangelogSheet: $showingChangelogSheet,
            showingFeedbackSheet: $showingFeedbackSheet,
            showingOnboarding: $showingOnboarding,
            isBackupInProgress: isBackupInProgress,
            onBackupTapped: handleBackupTapped,
            onRestoreTapped: { showRestoreSourceChoice = true },
            onShowManageAutoBackups: { showingManageAutoBackups = true }
        )
        .listStyle(.sidebar)
        .navigationSplitViewColumnWidth(min: 150, ideal: sidebarWidth, max: 300)
#if os(macOS)
        // macOS: rendered as static content (not a toolbar item) so it can't be pushed
        // around by toolbar reflow elsewhere in the split view. Matches the iPad layout,
        // where the app name sits at the top of the left/sidebar column.
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    AppTitleView()
                        .simultaneousGesture(
                            LongPressGesture(minimumDuration: 2.0)
                                .onEnded { _ in
                                    showingDebugTools = true
                                    InAppLogger.shared.log("DebugTools opened via long-press")
                                }
                        )
                        .accessibilityHint("Long-press for debug tools")
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.vertical, 6)
                Divider()
            }
            .background(.ultraThinMaterial)
        }
#else
        .toolbar {
            ToolbarItem(placement: .principal) {
                // Hidden long-press to open Debug Tools (available in all builds)
                AppTitleView()
                    .simultaneousGesture(
                        LongPressGesture(minimumDuration: 2.0)
                            .onEnded { _ in
                                showingDebugTools = true
                                InAppLogger.shared.log("DebugTools opened via long-press")
                            }
                    )
                    .accessibilityHint("Long-press for debug tools")
            }
        }
#endif
    }

    // On iPad, the Dashboard has no middle "content" column to show, so the standard 3-column
    // NavigationSplitView leaves that column visible-but-empty, wasting a wide strip of screen
    // width. Using a genuine 2-column split for this case lets the Dashboard fill that space.
#if os(iOS)
    private var dashboardIPadSplit: some View {
        NavigationSplitView(
            columnVisibility: $splitVisibility,
            preferredCompactColumn: $preferredCompactColumn
        ) {
            sidebarColumn
        } detail: {
            NavigationStack {
                DashboardView(onQuickAction: { section, vehicle in
                    sidebarSelection = section
                    if let vehicle { trackVehicleSelected = vehicle }
                })
            }
        }
    }
#endif

    private var threeColumnSplit: some View {
        NavigationSplitView(
            columnVisibility: $splitVisibility,
            preferredCompactColumn: $preferredCompactColumn
        ) {
            sidebarColumn
        } content: {
            MiddleColumnView(
                sidebarSelection: $sidebarSelection,
                trackVehicleSelected: $trackVehicleSelected
            )
            .navigationSplitViewColumnWidth(min: 200, ideal: contentWidth, max: 500)
        } detail: {
            DetailColumnView(
                detailPath: $detailPath,
                selectionID: sidebarSelection
            )
            .navigationSplitViewColumnWidth(min: 100, ideal: detailWidth, max: 600)
        }
#if os(macOS)
        .splitViewAutosave("MainSplit")
#endif
    }

    // Extracted root NavigationSplitView to reduce type-checking complexity
    private var splitRoot: some View {
        Group {
#if os(iOS)
            if isPad && sidebarSelection == .dashboard {
                dashboardIPadSplit
            } else {
                threeColumnSplit
            }
#else
            threeColumnSplit
#endif
        }
        .id(splitResetID)
    }

	var body: some View {
        splitRoot
#if os(iOS)
		// iPhone: a running-stats bar for a travel log that has been started but not ended,
		// visible on every screen. Opens the log at its Travel End section.
		.sheet(item: openTravelLogBinding) { trip in
			NavigationStack {
				EditTripLog(dataSet: trip, startEditing: true, scrollTo: tripRouter.openTarget)
					.id(trip.id)
					.toolbar {
						ToolbarItem(placement: .cancellationAction) {
							Button("Close") { tripRouter.openTrip = nil; tripRouter.openTarget = nil }
						}
					}
			}
		}
		.safeAreaInset(edge: .bottom, spacing: 0) {
			if !isPad {
				ActiveTripOverlay(
					onEndTravelDay: { openActiveTravelLog($0, at: .travelEnd) },
					onAddStop: { openActiveTravelLog($0, at: .nextStop) }
				)
			}
		}
#endif
		.sheet(isPresented: $showingSettingsSheet) {
			SettingsEditorView(onRestoreRequested: { url in
				showingSettingsSheet = false
				requestRestore(from: url)
			})
		}
		
#if !os(macOS)
		.sheet(isPresented: $showingHelpSheet) {
			NavigationStack {
				HelpView()
					.navigationTitle("Help")
					.toolbar {
						ToolbarItem(placement: .cancellationAction) {
							Button("Close") { showingHelpSheet = false }
						}
					}
			}
		}
#endif
		.sheet(isPresented: $showingChangelogSheet) {
			ChangelogSheet { showingChangelogSheet = false }
#if os(macOS)
				.frame(minWidth: 560, minHeight: 620)
#endif
		}
		.sheet(isPresented: $showingFeedbackSheet) {
			FeedbackSheet { showingFeedbackSheet = false }
#if os(macOS)
				.frame(minWidth: 520, minHeight: 560)
#endif
		}
		
		.sheet(item: Binding(
			get: { entitlements.paywallContext },
			set: { entitlements.paywallContext = $0 }
		)) { context in
			PaywallView(context: context)
#if os(macOS)
				.frame(minWidth: 520, minHeight: 620)
#else
				.presentationDetents([.large])
#endif
		}

		// Backup export
		.fileExporter(
			isPresented: $isExportingBackup,
			document: backupDocument,
			contentType: .folder,
			defaultFilename: BackupService.defaultBackupFilename()
		) { result in
            switch result {
                case .success(let url):
                    var summary = BackupService.summarizeBackupFolder(at: url)
                    if !backupSkippedFiles.isEmpty {
                        summary += "\n\n⚠️ \(backupSkippedFiles.count) file(s) couldn't be read and were left out of this backup (see Backup_Warnings.txt inside it):\n" + backupSkippedFiles.joined(separator: "\n")
                    }
                    backupSuccessMessage = summary
                    isBackupSuccessPresented = true
                    lastBackupDateInterval = Date().timeIntervalSince1970
                    lastBackupSizeText = BackupService.formatBytes(BackupService.totalSize(of: url))
                    saveLastManualBackupBookmark(for: url)
                    InAppLogger.shared.log("Backup export succeeded: \(url.lastPathComponent)")
                case .failure(let error):
                    backupErrorMessage = error.localizedDescription
                    isBackupErrorPresented = true
                    InAppLogger.shared.log("Backup export failed: \(error.localizedDescription)")
            }
        }
		
		// Restore source choice — presented before the file picker so the user can
		// restore from an automatic backup (picked from Manage Auto-Backups) instead.
		.confirmationDialog(
			"Restore Data",
			isPresented: $showRestoreSourceChoice,
			titleVisibility: .visible
		) {
			Button("From Manual Backup…") {
				isImportingRestore = true
			}
			Button("From Automatic Backup…") {
				showingManageAutoBackups = true
			}
			Button("Cancel", role: .cancel) {}
		} message: {
			Text("Restore from a backup folder you saved yourself, or from one of the automatic backups \(AppInfo.displayName) has created for you.")
		}
		.sheet(isPresented: $showingManageAutoBackups) {
			NavigationStack {
				ManageAutoBackupsView(onRestoreRequested: { url in
					showingManageAutoBackups = false
					requestRestore(from: url)
				})
				.toolbar {
					ToolbarItem(placement: .cancellationAction) {
						Button("Close") { showingManageAutoBackups = false }
					}
				}
			}
		}

		// Restore import
		.fileImporter(
			isPresented: $isImportingRestore,
			allowedContentTypes: [.folder],
			allowsMultipleSelection: false
		) { result in
			switch result {
				case .success(let urls):
					guard let url = urls.first else { return }
					pendingRestoreURL = url
					showConfirmRestore = true
					InAppLogger.shared.log("Restore selected URL: \(url.lastPathComponent)")
				case .failure(let error):
					restoreErrorMessage = error.localizedDescription
					isRestoreErrorPresented = true
					InAppLogger.shared.log("Restore import failed: \(error.localizedDescription)")
			}
		}
		
		.confirmationDialog(
			"Restore Data",
			isPresented: $showConfirmRestore,
			titleVisibility: .visible
		) {
			if isCloudKitActive {
				Button("Resync from iCloud (Recommended)") {
					performRestore(forceExactSnapshot: false)
				}
				Button("Restore Exact Snapshot (Advanced)", role: .destructive) {
					performRestore(forceExactSnapshot: true)
				}
			} else {
				Button("Replace current data with selected backup", role: .destructive) {
					performRestore(forceExactSnapshot: false)
				}
			}
			Button("Cancel", role: .cancel) {}
		} message: {
			Text(isCloudKitActive
				? "\u{201C}Resync from iCloud\u{201D} restores your Documents (PDFs, etc.) from the backup and re-downloads your \(Vertical.current.assetSingular.lowercased())/service data fresh from iCloud — safe, but records already deleted from iCloud will stay deleted. \u{201C}Restore Exact Snapshot\u{201D} instead rebuilds your data from the backup and uploads it to iCloud, replacing what iCloud has now — use this if iCloud's data didn't come back correctly, or you're restoring onto a different iCloud account. Other devices on the same account will update to match once they sync. A restart is required after restoring either way."
				: "This will replace your current data with the contents of the selected backup folder. A restart is required after restoring.")
		}
		
		.alert("Backup Failed", isPresented: $isBackupErrorPresented) {
			Button("OK", role: .cancel) { }
		} message: {
			Text(backupErrorMessage ?? "")
		}
        .sheet(isPresented: $isBackupSuccessPresented) {
            BackupSummarySheet(message: backupSuccessMessage ?? "") {
                isBackupSuccessPresented = false
            }
        }
		.alert("Restore Failed", isPresented: $isRestoreErrorPresented) {
			Button("OK", role: .cancel) { }
		} message: {
			Text(restoreErrorMessage ?? "")
		}
		.sheet(isPresented: $isRestoreSuccessPresented) {
			RestoreReadySheet(message: restoreSuccessMessage ?? "") {
				isRestoreSuccessPresented = false
#if os(macOS)
				// terminate(nil) is only a request and gets silently swallowed while the
				// sheet's modal session is still winding down — so dismiss first, wait a
				// beat, then quit. If something still blocks termination, hard-exit: the
				// staged restore replaces the store at next launch, so there's nothing
				// left in this process worth preserving.
				DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
					NSApp.terminate(nil)
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
						exit(0)
					}
				}
#else
				restartRequiredAfterRestore = true
#endif
			}
			.interactiveDismissDisabled(true)
#if os(macOS)
			.frame(minWidth: 520, minHeight: 480)
#endif
		}
#if !os(macOS)
		.fullScreenCover(isPresented: $restartRequiredAfterRestore) {
			RestartRequiredView()
				.interactiveDismissDisabled(true)
		}
#endif

		.tint(Color.accentColor)

		// Progress dialog while a manual backup is being prepared or a restore is
		// running — restores can take 30+ seconds, so make it clear work is happening.
		.overlay {
			if isRestoreInProgress {
				BackupRestoreProgressOverlay(
					title: "Restoring Backup…",
					message: "Your data is being restored from the selected backup. This can take 30 seconds or more. Please keep \(AppInfo.displayName) open until it finishes."
				)
			} else if isBackupInProgress {
				BackupRestoreProgressOverlay(
					title: "Preparing Backup…",
					message: "Gathering your data, documents, and photos into a backup. This can take a moment for large libraries — you'll be asked where to save it next."
				)
			}
		}
		.animation(.default, value: isRestoreInProgress)
		.animation(.default, value: isBackupInProgress)

		.onAppear {
			// Log launch once per process
			if !Self.didLogLaunch {
				Self.didLogLaunch = true
				let ts = ISO8601DateFormatter().string(from: Date())
				let bundleID = Bundle.main.bundleIdentifier ?? "(unknown)"
				let version = AppInfo.version
				let storeMode = UserDefaults.standard.string(forKey: "StartupStoreMode") ?? "(unknown)"
				InAppLogger.shared.log("Launch @ \(ts) — Bundle: \(bundleID), Version: \(version), StoreMode: \(storeMode)")
				// Backup trace from the previous run — its last line shows how far a backup got
				// before the process died (a hard kill leaves no crash report).
				let previousTrace = BackupTrace.drainPreviousRun()
				if !previousTrace.isEmpty {
					InAppLogger.shared.log("Backup trace from previous run (\(previousTrace.count) lines):")
					for line in previousTrace { InAppLogger.shared.log("  \(line)") }
				}
			}
			
			// Ensure the sidebar is shown on launch (iPadOS/macOS).
			if columnVisibilityRawValue != "all" {
				columnVisibilityRawValue = "all"
			}
			splitVisibility = visibility(from: columnVisibilityRawValue)
			
			if trackVehicleSelected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
				trackVehicleSelected = "All Vehicles"
			}
			
			if !hasCompletedOnboarding {
				showingOnboarding = true
			}
			
			// Migrate existing vehicles to populate displayName from name
			migrateVehicleDisplayNames()
			deduplicateSettings()
			mirrorDateDisplayPrefs()
			
			// Resolve the launch screen preference
			let launchItem: SidebarItem
			if launchScreen == "lastSection" {
				launchItem = SidebarItem(rawValue: lastSidebarSection) ?? .dashboard
			} else {
				launchItem = SidebarItem(rawValue: launchScreen) ?? .dashboard
			}
#if os(iOS)
			if isPad {
				Task { @MainActor in
					sidebarSelection = launchItem
					splitVisibility = .all
				}
			} else {
				Task { @MainActor in sidebarSelection = nil }
			}
#else
			Task { @MainActor in sidebarSelection = launchItem }
#endif
			
			// Log iCloud account status (also printed to console)
			Task {
				let containerID = "iCloud.com.aeronauticaltrax.LandShip"
				let status = try? await CKContainer(identifier: containerID).accountStatus()
				let msg: String
				switch status {
					case .available?: msg = "available"
					case .noAccount?: msg = "noAccount"
					case .restricted?: msg = "restricted"
					case .couldNotDetermine?: msg = "couldNotDetermine"
					case .temporarilyUnavailable?: msg = "temporarilyUnavailable"
					default: msg = "unknown"
				}
				print("[LandShip] (ContentView) iCloud account: \(msg)")
				InAppLogger.shared.log("iCloud account status: \(msg)")
			}

			// Check for a due automatic backup once per launch.
			if !Self.didCheckAutoBackupOnLaunch {
				Self.didCheckAutoBackupOnLaunch = true
				checkAutoBackupIfNeeded()
			}
		}
		.onChangeCompat(of: scenePhase) { _, newPhase in
			// Re-check whenever the app comes back to the foreground, since a scheduled
			// backup could become due while the app was in the background.
			if newPhase == .active {
				checkAutoBackupIfNeeded()
			}
		}
		.onChangeCompat(of: showingSettingsSheet) { _, isShowing in
			// Re-check right after Settings closes, so turning on automatic backups
			// (with none yet on record) creates the first one immediately rather than
			// waiting for the next launch or foreground event.
			if !isShowing {
				checkAutoBackupIfNeeded()
			}
		}
		.onChangeCompat(of: splitVisibility) { _, newValue in
			columnVisibilityRawValue = raw(from: newValue)
		}
        .onChangeCompat(of: sidebarSelection) { _, newValue in
            // Clear the detail navigation when switching sections to avoid stale detail views
            detailPath = NavigationPath()
            splitResetID = UUID()
            // Persist last section for "Last Section Open" launch preference
            if let item = newValue {
                lastSidebarSection = item.rawValue
            }
#if os(iOS)
            if isPad {
                // Always keep all columns visible so the sidebar remains accessible
                splitVisibility = .all
            }
#endif
        }
#if !os(macOS)
		.navigationBarTitleDisplayMode(.inline)
#endif
		
		// Onboarding
#if os(macOS)
		.sheet(isPresented: $showingOnboarding) {
			OnboardingView(
				didFinish: {
					hasCompletedOnboarding = true
					showingOnboarding = false
					InAppLogger.shared.log("Onboarding finished")
				},
				startingPage: entitlements.isFullVersion ? 1 : 0
			)
			.interactiveDismissDisabled(true)
		}
#else
		.fullScreenCover(isPresented: $showingOnboarding) {
			OnboardingView(
				didFinish: {
					hasCompletedOnboarding = true
					showingOnboarding = false
					InAppLogger.shared.log("Onboarding finished")
				},
				startingPage: entitlements.isFullVersion ? 1 : 0
			)
			.interactiveDismissDisabled(true)
		}
#endif
		
		// Debug Tools sheet (available in all builds)
		.sheet(isPresented: $showingDebugTools) {
			DebugToolsView()
		}
		// macOS menu fallback — see DebugCommands in LandShipApp.swift.
		.onChange(of: (settingsRecords.first?.dateDisplayStyleRaw ?? "") + "|" + (settingsRecords.first?.timeDisplayStyleRaw ?? "")) {
			mirrorDateDisplayPrefs()
		}
		.onReceive(NotificationCenter.default.publisher(for: .openDebugToolsRequested)) { _ in
			showingDebugTools = true
			InAppLogger.shared.log("DebugTools opened via menu")
		}
	}
	
	// MARK: - Actions

	/// Copies the synced date/time format choice into the local mirror read by the formatters.
	private func mirrorDateDisplayPrefs() {
		guard let s = settingsRecords.first else { return }
		DateDisplayPrefs.mirror(dateRaw: s.dateDisplayStyleRaw, timeRaw: s.timeDisplayStyleRaw)
	}

	/// Removes duplicate Settings1 records that can appear when multiple devices each create
	/// a record before CloudKit sync delivers the other device's copy.
	/// All devices independently converge on the same winner by sorting on persistentModelID.
	private func deduplicateSettings() {
		let descriptor = FetchDescriptor<Settings1>(
			predicate: #Predicate { $0.userName == "primary1" }
		)
		guard let all = try? modelContext.fetch(descriptor), all.count > 1 else { return }
		let enc = JSONEncoder()
		func idData2(_ m: Settings1) -> Data { (try? enc.encode(m.persistentModelID)) ?? Data() }
		let sorted = all.sorted { idData2($0).lexicographicallyPrecedes(idData2($1)) }
		for duplicate in sorted.dropFirst() {
			modelContext.delete(duplicate)
		}
		try? modelContext.save()
		print("[LandShip] Deduplicated \(all.count - 1) extra Settings1 record(s)")
	}

	private func handleBackupTapped() {
		guard !isBackupInProgress else { return }
		do {
			// Fetching model data must happen here, synchronously, on the main actor —
			// ModelContext isn't Sendable and can't be touched from a background task.
			let mediaSnapshots = try BackupService.collectMediaSnapshots(context: modelContext)
			isBackupInProgress = true
			InAppLogger.shared.log("Backup export started")
			Task {
				defer { isBackupInProgress = false }
				do {
					// The actual file-system read happens off the main thread so this
					// doesn't freeze the UI while scanning Application Support/Documents.
					let (doc, skippedFiles) = try await BackupService.makeBackupDocument(mediaSnapshots: mediaSnapshots)
					self.backupDocument = doc
					self.backupSkippedFiles = skippedFiles
					self.isExportingBackup = true
					if !skippedFiles.isEmpty {
						InAppLogger.shared.log("Backup export: \(skippedFiles.count) file(s) skipped (couldn't be read)")
					}
				} catch {
					self.backupErrorMessage = error.localizedDescription
					self.isBackupErrorPresented = true
					InAppLogger.shared.log("Backup export failed: \(error.localizedDescription)")
				}
			}
		} catch {
			self.backupErrorMessage = error.localizedDescription
			self.isBackupErrorPresented = true
			InAppLogger.shared.log("Backup export failed early: \(error.localizedDescription)")
		}
	}

	/// Persists a security-scoped bookmark to the folder the user just picked for a manual
	/// backup, so its location can be reopened/revealed later (see SidebarView's "Last Manual
	/// Backup" link) even in a future launch of the app.
	private func saveLastManualBackupBookmark(for url: URL) {
#if os(macOS)
		let options: URL.BookmarkCreationOptions = [.withSecurityScope]
#else
		let options: URL.BookmarkCreationOptions = []
#endif
		do {
			lastManualBackupBookmark = try url.bookmarkData(options: options, includingResourceValuesForKeys: nil, relativeTo: nil)
		} catch {
			InAppLogger.shared.log("Failed to bookmark manual backup location: \(error.localizedDescription)")
		}
	}

	/// Presents the restore confirmation for a given backup folder URL, deferred to the next
	/// run loop so it doesn't race with another sheet/view that's still dismissing.
	private func requestRestore(from url: URL) {
		DispatchQueue.main.async {
			pendingRestoreURL = url
			showConfirmRestore = true
		}
	}

	/// Silently creates an automatic backup if one is due (see AutoBackupInterval in Settings).
	/// Safe to call opportunistically — it's a no-op unless enabled and overdue.
	private func checkAutoBackupIfNeeded() {
		guard AutoBackupService.isDue() else { return }
		// Refuses a second concurrent run, and a retry after a run that was killed mid-way.
		guard AutoBackupService.beginAttempt() else { return }
		do {
			// Must happen here, synchronously, on the main actor — ModelContext isn't
			// Sendable and can't be fetched from a background task.
			let mediaSnapshots = try BackupService.collectMediaSnapshots(context: modelContext)
			Task {
				await AutoBackupService.run(mediaSnapshots: mediaSnapshots)
				AutoBackupService.endAttempt()
			}
		} catch {
			AutoBackupService.endAttempt()
			InAppLogger.shared.log("Automatic backup snapshot collection failed: \(error.localizedDescription)")
		}
	}

	private func performRestore(forceExactSnapshot: Bool) {
		guard let url = pendingRestoreURL else { return }
		isRestoreInProgress = true
		Task {
			defer { isRestoreInProgress = false }
			do {
				let message = try await BackupService.restoreFromBackupFolder(url, forceExactSnapshot: forceExactSnapshot)
				restoreSuccessMessage = message
				isRestoreSuccessPresented = true
				InAppLogger.shared.log("Restore complete (\(forceExactSnapshot ? "exact snapshot" : "auto")): \(message)")
			} catch {
				restoreErrorMessage = error.localizedDescription
				isRestoreErrorPresented = true
				InAppLogger.shared.log("Restore failed: \(error.localizedDescription)")
			}
		}
	}
	
	/// Migrates existing Vehicle8 records to populate displayName from name if displayName is empty
	private func migrateVehicleDisplayNames() {
		let descriptor = FetchDescriptor<Vehicle8>()
		guard let vehicles = try? modelContext.fetch(descriptor) else {
			print("[Migration] Failed to fetch vehicles for displayName migration")
			return
		}
		
		var migratedCount = 0
		for vehicle in vehicles {
			if vehicle.displayName.isEmpty {
				// Check if name looks like a UUID (contains dashes and is long)
				if vehicle.name.contains("-") && vehicle.name.count > 30 {
					// It's a UUID, use a friendly default
					vehicle.displayName = "Unnamed \(Vertical.current.assetSingular)"
				} else {
					// It's a regular name, copy it to displayName
					vehicle.displayName = vehicle.name
				}
				migratedCount += 1
			}
		}
		
		if migratedCount > 0 {
			do {
				try modelContext.save()
				print("[Migration] Successfully migrated displayName for \(migratedCount) vehicle(s)")
			} catch {
				print("[Migration] Failed to save displayName migration: \(error.localizedDescription)")
			}
		} else {
			print("[Migration] No vehicles needed displayName migration")
		}
		
		// Also migrate vehicleId fields in all data models
		migrateVehicleIds()
	}
	
	/// Migrates vehicleId fields across all models to use vehicle names instead of UUIDs
	private func migrateVehicleIds() {
		// First, fetch all vehicles to create a UUID -> name mapping
		let vehicleDescriptor = FetchDescriptor<Vehicle8>()
		guard let vehicles = try? modelContext.fetch(vehicleDescriptor) else {
			print("[Migration] Failed to fetch vehicles for vehicleId migration")
			return
		}
		
		// Build lookup map: try matching by id string representation
		var totalMigrated = 0
		// Some migrations are commented out because their model types are unavailable in this target; re-enable when models are added.
		
		// Helper to check if a string looks like a UUID
		func looksLikeUUID(_ string: String) -> Bool {
			return string.contains("-") && string.count > 30
		}
		
		// Helper to find vehicle by matching UUID pattern in name or other fields
		func findVehicleForUUID(_ uuid: String) -> Vehicle8? {
			return vehicles.first { vehicle in
				vehicle.name == uuid || 
				vehicle.displayName == uuid ||
				String(describing: vehicle.id) == uuid
			}
		}
		
		// Migrate MxItems3
		if let items = try? modelContext.fetch(FetchDescriptor<MxItems3>()) {
			var count = 0
			for item in items where looksLikeUUID(item.vehicleId) {
				if let vehicle = findVehicleForUUID(item.vehicleId) {
					item.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) MxItems3 record(s)")
				totalMigrated += count
			}
		}
		
		// Migrate ServiceRecords3
		/*
		if let records = try? modelContext.fetch(FetchDescriptor<ServiceRecords3>()) {
			var count = 0
			for record in records where looksLikeUUID(record.vehicleId) {
				if let vehicle = findVehicleForUUID(record.vehicleId) {
					record.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) ServiceRecords3 record(s)")
				totalMigrated += count
			}
		}
		*/
		// TODO: ServiceRecords3 type not found in this target. Enable this block when the model is available.
		
		// Migrate FuelLog3
		/*
		if let logs = try? modelContext.fetch(FetchDescriptor<FuelLog3>()) {
			var count = 0
			for log in logs where looksLikeUUID(log.vehicleId) {
				if let vehicle = findVehicleForUUID(log.vehicleId) {
					log.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) FuelLog3 record(s)")
				totalMigrated += count
			}
		}
		*/
		// TODO: FuelLog3 type not found in this target. Enable this block when the model is available.
		
		// Migrate TripLog3
		/*
		if let trips = try? modelContext.fetch(FetchDescriptor<TripLog3>()) {
			var count = 0
			for trip in trips where looksLikeUUID(trip.vehicleId) {
				if let vehicle = findVehicleForUUID(trip.vehicleId) {
					trip.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) TripLog3 record(s)")
				totalMigrated += count
			}
		}
		*/
		// TODO: TripLog3 type not found in this target. Enable this block when the model is available.
		
		// Migrate MxParts3
		/*
		if let parts = try? modelContext.fetch(FetchDescriptor<MxParts3>()) {
			var count = 0
			for part in parts where looksLikeUUID(part.vehicleId) {
				if let vehicle = findVehicleForUUID(part.vehicleId) {
					part.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) MxParts3 record(s)")
				totalMigrated += count
			}
		}
		*/
		// TODO: MxParts3 type not found in this target. Enable this block when the model is available.

		// Migrate VehicleSystems2
		/*
		if let systems = try? modelContext.fetch(FetchDescriptor<VehicleSystems2>()) {
			var count = 0
			for system in systems where looksLikeUUID(system.vehicleId) {
				if let vehicle = findVehicleForUUID(system.vehicleId) {
					system.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) VehicleSystems2 record(s)")
				totalMigrated += count
			}
		}
		*/
		// TODO: VehicleSystems2 type not found in this target. Enable this block when the model is available.
		
		// Migrate ProjectList
		if let projects = try? modelContext.fetch(FetchDescriptor<ProjectList>()) {
			var count = 0
			for project in projects where looksLikeUUID(project.vehicleId) {
				if let vehicle = findVehicleForUUID(project.vehicleId) {
					project.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) ProjectList record(s)")
				totalMigrated += count
			}
		}
		
		// Migrate CheckList
		if let checklists = try? modelContext.fetch(FetchDescriptor<CheckList>()) {
			var count = 0
			for checklist in checklists where looksLikeUUID(checklist.vehicleId) {
				if let vehicle = findVehicleForUUID(checklist.vehicleId) {
					checklist.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) CheckList record(s)")
				totalMigrated += count
			}
		}
		
		// Migrate Additions
		if let additions = try? modelContext.fetch(FetchDescriptor<Additions>()) {
			var count = 0
			for addition in additions where looksLikeUUID(addition.vehicleId) {
				if let vehicle = findVehicleForUUID(addition.vehicleId) {
					addition.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) Additions record(s)")
				totalMigrated += count
			}
		}
		
		// Migrate Subscriptions
		if let subscriptions = try? modelContext.fetch(FetchDescriptor<Subscriptions>()) {
			var count = 0
			for subscription in subscriptions where looksLikeUUID(subscription.vehicleId) {
				if let vehicle = findVehicleForUUID(subscription.vehicleId) {
					subscription.vehicleId = vehicle.name
					count += 1
				}
			}
			if count > 0 {
				print("[Migration] Migrated vehicleId for \(count) Subscriptions record(s)")
				totalMigrated += count
			}
		}
		
		// Save all changes
		if totalMigrated > 0 {
			do {
				try modelContext.save()
				print("[Migration] Successfully migrated vehicleId for \(totalMigrated) total record(s)")
			} catch {
				print("[Migration] Failed to save vehicleId migration: \(error.localizedDescription)")
			}
		} else {
			print("[Migration] No records needed vehicleId migration")
		}
	}
}

// MARK: - Sidebar row styling

private extension View {
	func sidebarRowStyle(selected: Bool) -> some View {
		self
			.symbolRenderingMode(.hierarchical)
			.foregroundStyle(.primary)
			.fontWeight(selected ? .semibold : .regular)
	}
}

private extension View {
    /// Convenience to apply the recommended list row adjustments for card-styled rows.
    /// Use on the same view you call `.cardStyle(...)` within a List row.
    func cardListRowDefaults() -> some View {
        self
            .listRowInsets(EdgeInsets())
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
    }
}

// MARK: - Extracted subviews

private struct SidebarView: View {
	@Binding var sidebarSelection: SidebarItem?
	@Binding var showingSettingsSheet: Bool
	@Binding var showingHelpSheet: Bool
	@Binding var showingChangelogSheet: Bool
	@Binding var showingFeedbackSheet: Bool
	@Binding var showingOnboarding: Bool
#if os(macOS)
	// Opens the standalone Help window declared in LandShipApp.
	@Environment(\.openWindow) private var openWindow
#endif
	@Environment(\.entitlements) private var entitlements
	@Environment(\.openURL) private var openURL
	var isBackupInProgress: Bool
	var onBackupTapped: () -> Void
	var onRestoreTapped: () -> Void
	// Opens ContentView's Manage Auto-Backups sheet (kept centralized there so both this
	// link and the Restore… source-choice dialog share the same presentation state).
	var onShowManageAutoBackups: () -> Void

	@AppStorage(StorageKey.lastBackupDate) private var lastBackupDateInterval: Double = 0
	@AppStorage(StorageKey.lastBackupSizeText) private var lastBackupSizeText: String = ""
	@AppStorage(StorageKey.lastManualBackupBookmark) private var lastManualBackupBookmark: Data = Data()
	@AppStorage(StorageKey.lastAutoBackupDate) private var lastAutoBackupDateInterval: Double = 0
	@AppStorage(StorageKey.lastAutoBackupSizeText) private var lastAutoBackupSizeText: String = ""
	@AppStorage(StorageKey.autoBackupInterval) private var autoBackupIntervalRaw: String = AutoBackupInterval.off.rawValue
	// Same flag AutoBackupService.isDue() gates on (Entitlement.cachedIsFullVersion).
	@AppStorage(StorageKey.fullVersionUnlocked) private var isFullVersionUnlocked: Bool = false

	/// Compact "3/4/26 2:05 PM 47 MB" — the size is omitted for backups made before it was recorded.
	private func compactBackupLabel(interval: Double, sizeText: String) -> String {
		let df = DateFormatter()
		df.dateStyle = .short
		df.timeStyle = .short
		let stamp = df.string(from: Date(timeIntervalSince1970: interval))
		return sizeText.isEmpty ? stamp : "\(stamp) \(sizeText)"
	}

	private var lastBackupLabel: String {
		guard lastBackupDateInterval > 0 else { return "none" }
		return compactBackupLabel(interval: lastBackupDateInterval, sizeText: lastBackupSizeText)
	}

	private var lastAutoBackupLabel: String {
		let isOff = (AutoBackupInterval(rawValue: autoBackupIntervalRaw) ?? .off) == .off
		let base = lastAutoBackupDateInterval > 0
			? compactBackupLabel(interval: lastAutoBackupDateInterval, sizeText: lastAutoBackupSizeText)
			: "none"
		return isOff ? "(OFF) " + base : base
	}

	/// Resolves the bookmarked manual-backup location and reveals it: in Finder on macOS,
	/// or in a Files-style folder browser on iOS/iPadOS. No-op if nothing's bookmarked yet
	/// or the bookmark can no longer be resolved (e.g. the folder was moved or deleted).
	private func revealLastManualBackup() {
		guard !lastManualBackupBookmark.isEmpty else { return }
#if os(macOS)
		let resolveOptions: URL.BookmarkResolutionOptions = [.withSecurityScope]
#else
		let resolveOptions: URL.BookmarkResolutionOptions = []
#endif
		var isStale = false
		guard let url = try? URL(
			resolvingBookmarkData: lastManualBackupBookmark,
			options: resolveOptions,
			relativeTo: nil,
			bookmarkDataIsStale: &isStale
		) else { return }

#if os(macOS)
		let accessed = url.startAccessingSecurityScopedResource()
		NSWorkspace.shared.activateFileViewerSelecting([url])
		if accessed { url.stopAccessingSecurityScopedResource() }
#else
		folderBrowserURL = url
#endif
	}

#if !os(macOS)
	@State private var folderBrowserURL: URL?
#endif

	var body: some View {
		List(selection: $sidebarSelection) {
			if !entitlements.isFullVersion {
				Section(header: CenteredSectionHeader(title: PaywallCopy.Sidebar.sectionTitle)) {
					Button {
						entitlements.paywallContext = .sidebar
						InAppLogger.shared.log("Opened Paywall from sidebar")
					} label: {
						Label(PaywallCopy.Sidebar.rowTitle, systemImage: "lock.open")
							.sidebarRowStyle(selected: false)
					}
					.buttonStyle(.plain)

					HStack(spacing: 0) {
						Spacer().frame(width: 32)
						Text(PaywallCopy.Sidebar.trialCaption)
							.font(.caption2)
							.foregroundStyle(.secondary)
						Spacer()
					}
					.listRowBackground(Color.clear)
				}
			}

			Section(header: CenteredSectionHeader(title: "")) {
				Label("Dashboard", systemImage: "rectangle.grid.2x2")
					.sidebarRowStyle(selected: sidebarSelection == .dashboard)
					.tag(SidebarItem.dashboard)
			}

			Section(header: CenteredSectionHeader(title: Vertical.current.garageSectionTitle)) {
				Label(Vertical.current.assetPlural, systemImage: Vertical.current.assetGroupIcon)
					.sidebarRowStyle(selected: sidebarSelection == .vehicles)
					.tag(SidebarItem.vehicles)
				Label("Parts", systemImage: "gearshape.2.fill")
					.sidebarRowStyle(selected: sidebarSelection == .parts)
					.tag(SidebarItem.parts)
			}

			Section(header: CenteredSectionHeader(title: "Data Tracking")) {
				Label("Fuel Log", systemImage: "fuelpump.arrowtriangle.left")
					.sidebarRowStyle(selected: sidebarSelection == .fuelLog)
					.tag(SidebarItem.fuelLog)
				Label(Vertical.current.travelLogLabel, systemImage: "map")
					.sidebarRowStyle(selected: sidebarSelection == .tripLog)
					.tag(SidebarItem.tripLog)
				if Vertical.current.enabledFeatures.contains(.pilotLogbook) {
					Label("Pilot Logbook", systemImage: "book.closed")
						.sidebarRowStyle(selected: sidebarSelection == .pilotLogbook)
						.tag(SidebarItem.pilotLogbook)
				}
				if Vertical.current.enabledFeatures.contains(.marinerSeaService) {
					Label("Sea Service Log", systemImage: "book.closed")
						.sidebarRowStyle(selected: sidebarSelection == .seaService)
						.tag(SidebarItem.seaService)
				}
			}

			Section(header: CenteredSectionHeader(title: "\(Vertical.current.assetSingular) Service")) {
				Label("Records", systemImage: "wrench.and.screwdriver.fill")
					.sidebarRowStyle(selected: sidebarSelection == .records)
					.tag(SidebarItem.records)
				Label("Items", systemImage: "folder.badge.gearshape")
					.sidebarRowStyle(selected: sidebarSelection == .items)
					.tag(SidebarItem.items)
			}
			
			Section(header: CenteredSectionHeader(title: "\(Vertical.current.assetSingular) Financials")) {
				Label("Improvements", systemImage: "cart.badge.plus")
					.sidebarRowStyle(selected: sidebarSelection == .additions)
					.tag(SidebarItem.additions)
				Label("Expenditures", systemImage: "calendar.badge.clock")
					.sidebarRowStyle(selected: sidebarSelection == .subscriptions)
					.tag(SidebarItem.subscriptions)
			}

			Section(header: CenteredSectionHeader(title: "Projects/Checklists")) {
				Label("Projects", systemImage: "list.number.badge.ellipsis")
					.sidebarRowStyle(selected: sidebarSelection == .projectList)
					.tag(SidebarItem.projectList)
//				Label("Punch-Lists", systemImage: "iphone.badge.checkmark")
//					.sidebarRowStyle(selected: sidebarSelection == .livePunchList)
//					.tag(SidebarItem.livePunchList)

//				Divider()
//					.listRowBackground(Color.clear)
//					.listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))

				Label("Checklists", systemImage: "checklist")
					.sidebarRowStyle(selected: sidebarSelection == .displayChecklist)
					.tag(SidebarItem.displayChecklist)
			}

			Section(header: CenteredSectionHeader(title: "Setup")) {
				Label("Systems", systemImage: "glowplug")
					.sidebarRowStyle(selected: sidebarSelection == .systems)
					.tag(SidebarItem.systems)
				Label("Vendors / Shops", systemImage:  "person.2.badge.gearshape")
					.sidebarRowStyle(selected: sidebarSelection == .vendors)
					.tag(SidebarItem.vendors)
				
				Button {
					showingSettingsSheet = true
					InAppLogger.shared.log("Opened Settings sheet")
				} label: {
					Label("Settings", systemImage: "gearshape")
						.sidebarRowStyle(selected: sidebarSelection == .settings)
				}
				.buttonStyle(.plain)
			}
			
			Section(header: CenteredSectionHeader(title: "Data Management")) {
				Button {
					onBackupTapped()
				} label: {
					HStack {
						Label("Backup…", systemImage: "square.and.arrow.up")
							.sidebarRowStyle(selected: sidebarSelection == .backup)
						if isBackupInProgress {
							Spacer()
							ProgressView()
								.controlSize(.small)
						}
					}
				}
				.buttonStyle(.plain)
				.disabled(isBackupInProgress)

				HStack(spacing: 0) {
					Spacer().frame(width: 32)
					if lastManualBackupBookmark.isEmpty {
						Text("Last Manual " + lastBackupLabel)
							.font(.caption2)
							.foregroundStyle(.secondary)
					} else {
						Button {
							revealLastManualBackup()
						} label: {
							Text("Last Manual " + lastBackupLabel)
								.font(.caption2)
								.underline()
								.foregroundStyle(.tint)
						}
						.buttonStyle(.plain)
						.accessibilityHint("Opens the folder this backup was saved to")
					}
					Spacer()
				}
				.listRowBackground(Color.clear)

				// Auto backup only runs with the full version, so in trial this row is replaced by
				// a prompt that explains why and offers the upgrade.
				if isFullVersionUnlocked {
					HStack(spacing: 0) {
						Spacer().frame(width: 32)
						Button {
							onShowManageAutoBackups()
						} label: {
							Text("Last Auto " + lastAutoBackupLabel)
								.font(.caption2)
								.underline()
								.foregroundStyle(.tint)
						}
						.buttonStyle(.plain)
						.accessibilityHint("Opens the Manage Auto-Backups screen")
						Spacer()
					}
					.listRowBackground(Color.clear)
				} else {
					HStack(spacing: 0) {
						Spacer().frame(width: 32)
						Button {
							entitlements.paywallContext = .autoBackup
						} label: {
							Text("Auto backup requires the full version")
								.font(.caption2)
								.foregroundStyle(.orange)
						}
						.buttonStyle(.plain)
						.accessibilityHint("Shows the options for unlocking the full version")
						Spacer()
					}
					.listRowBackground(Color.clear)
				}

				Button {
					onRestoreTapped()
				} label: {
					Label("Restore…", systemImage: "square.and.arrow.down")
						.sidebarRowStyle(selected: sidebarSelection == .restore)
				}
				.buttonStyle(.plain)
			}
			
			Section(header: CenteredSectionHeader(title: "Resources")) {
				Button {
					// On macOS, Help is a standalone window (also reachable from the
					// Help menu); on iOS/iPadOS it presents as a sheet.
#if os(macOS)
					openWindow(id: "help")
#else
					showingHelpSheet = true
#endif
					InAppLogger.shared.log("Opened Help")
				} label: {
					Label("Help", systemImage: "questionmark.circle")
						.sidebarRowStyle(selected: false)
				}
				.buttonStyle(.plain)

				Button {
					showingOnboarding = true
					InAppLogger.shared.log("Opened Onboarding via sidebar")
				} label: {
					Label("Getting Started", systemImage: "hand.wave")
						.sidebarRowStyle(selected: false)
				}
				.buttonStyle(.plain)

				Button {
					showingChangelogSheet = true
					InAppLogger.shared.log("Opened What's New")
				} label: {
					Label("What's New", systemImage: "clock.arrow.circlepath")
						.sidebarRowStyle(selected: false)
				}
				.buttonStyle(.plain)

				Button {
					showingFeedbackSheet = true
					InAppLogger.shared.log("Opened Send Feedback")
				} label: {
					Label("Send Feedback", systemImage: "paperplane")
						.sidebarRowStyle(selected: false)
				}
				.buttonStyle(.plain)

				Button {
					if let url = URL(string: "https://aeronauticaltrax.com") {
						openURL(url)
						InAppLogger.shared.log("Opened website")
					}
				} label: {
					Label("Website", systemImage: "globe")
						.sidebarRowStyle(selected: false)
				}
				.buttonStyle(.plain)
			}
		}
		.safeAreaInset(edge: .bottom, spacing: 0) {
			VStack(alignment: .center, spacing: 2) {
				Button {
					if let url = URL(string: "https://aeronauticaltrax.com") {
						openURL(url)
						InAppLogger.shared.log("Opened website via logo")
					}
				} label: {
					Image("AeroNauticalTraxLogo")
						.resizable()
						.scaledToFit()
#if os(macOS)
						.frame(maxWidth: 110, maxHeight: 34)
#else
						.frame(maxWidth: 160, maxHeight: 48)
#endif
						.clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
						.mask(
							LinearGradient(
								stops: [
									.init(color: .clear, location: 0.0),
									.init(color: .black, location: 0.12),
									.init(color: .black, location: 0.88),
									.init(color: .clear, location: 1.0)
								],
								startPoint: .leading, endPoint: .trailing
							)
						)
						.mask(
							LinearGradient(
								stops: [
									.init(color: .clear, location: 0.0),
									.init(color: .black, location: 0.12),
									.init(color: .black, location: 0.88),
									.init(color: .clear, location: 1.0)
								],
								startPoint: .top, endPoint: .bottom
							)
						)
				}
				.buttonStyle(.plain)
				.accessibilityLabel("Visit aeronauticaltrax.com")

				Text("\u{00A9} AERONAUTICALTRAX \(String(Calendar.current.component(.year, from: Date())))")
					.font(.system(size: 5.5))
					.foregroundStyle(.secondary)
					.frame(maxWidth: .infinity, alignment: .center)

				// Sits under the copyright line, sharing this block's background and padding.
				CloudKitSyncStatusBar()
			}
			.frame(maxWidth: .infinity, alignment: .center)
			.padding(.horizontal)
			.padding(.vertical, 8)
			.background(.ultraThinMaterial)
		}
#if !os(macOS)
		.sheet(isPresented: Binding(
			get: { folderBrowserURL != nil },
			set: { isPresented in if !isPresented { folderBrowserURL = nil } }
		)) {
			if let url = folderBrowserURL {
				FolderBrowserView(url: url)
			}
		}
#endif
	}
}

#if !os(macOS)
/// Presents a system folder browser already navigated to a given folder's enclosing
/// directory, so the user can see/open it — used to "reveal" a manual backup's saved
/// location, which lives outside the app's own sandbox so it can't be shown any other way.
/// Browsing only: picking or cancelling both just dismiss the sheet.
private struct FolderBrowserView: UIViewControllerRepresentable {
	let url: URL

	func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
		let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
		picker.directoryURL = url.deletingLastPathComponent()
		picker.delegate = context.coordinator
		return picker
	}

	func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

	func makeCoordinator() -> Coordinator { Coordinator() }

	final class Coordinator: NSObject, UIDocumentPickerDelegate {
		func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {}
		func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {}
	}
}
#endif

/// Extracted middle column content to reduce type-checking complexity
struct MiddleColumnView: View {
    @Binding var sidebarSelection: SidebarItem?
    @Binding var trackVehicleSelected: String

    @Query private var projectLists: [ProjectList]

    @State private var selectedProjectSubcategory: String = "Oil"

    @ViewBuilder
    var body: some View {
        let selection = sidebarSelection ?? .none

        // Derive unique, non-empty subcategory names from ProjectList.subCategory
        let subcategories: [String] = Array(
            Set(
                projectLists.compactMap { item in
                    let trimmed = item.subCategory.trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }
            )
        ).sorted()

        let safeSubcategories = subcategories.isEmpty ? ["General"] : subcategories

        Group {
            switch selection {
            case .dashboard:
#if os(iOS)
                if UIDevice.current.userInterfaceIdiom == .pad {
                    Color.clear  // Dashboard shown full-width in detail column on iPad
                } else {
                    DashboardView(onQuickAction: { section, vehicle in
                        sidebarSelection = section
                        if let vehicle { trackVehicleSelected = vehicle }
                    })
                }
#else
                DashboardView(onQuickAction: { section, vehicle in
                    sidebarSelection = section
                    if let vehicle { trackVehicleSelected = vehicle }
                })
#endif
            case .vehicles:
                ChooseVehicle(trackVehicleSelected: $trackVehicleSelected)
            case .parts:
                DisplayParts(trackVehicleSelected: $trackVehicleSelected)
            case .fuelLog:
                DisplayFuelLog(trackVehicleSelected: $trackVehicleSelected)
            case .tripLog:
                DisplayTripLog(trackVehicleSelected: $trackVehicleSelected)
            case .pilotLogbook:
                DisplayPilotLogbook()
            case .seaService:
                DisplaySeaService()
            case .records:
                DisplayRecords(trackVehicleSelected: $trackVehicleSelected)
            case .items:
                DisplayItems(trackVehicleSelected: $trackVehicleSelected)
            case .systems:
                DisplaySystems(trackVehicleSelected: $trackVehicleSelected)
            case .vendors:
                DisplayVendors()
            case .settings:
                ContentUnavailableView("Settings opens in a sheet", systemImage: "gearshape")
            case .backup:
                ContentUnavailableView("Use Backup in Data Management", systemImage: "square.and.arrow.up")
            case .restore:
                ContentUnavailableView("Use Restore in Data Management", systemImage: "square.and.arrow.down")
            case .additions:
                DisplayAdditions()
            case .subscriptions:
                DisplaySubscriptions()
            case .projectList:
                DisplayProjectList(trackVehicleSelected: $trackVehicleSelected)
            case .livePunchList:
                LivePunchListView()
            case .punchList:
                pdfReportPunchList(
                    trackVehicleSelected: trackVehicleSelected,
                    projectSubcategory: selectedProjectSubcategory
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
							case .displayChecklist:
								DisplayCheckList(trackVehicleSelected: $trackVehicleSelected)
							case .none:
                ContentPlaceholderView()
            }
        }
        .onAppear {
            if selectedProjectSubcategory.isEmpty, let first = safeSubcategories.first {
                selectedProjectSubcategory = first
            }
        }
        .onChange(of: subcategories) {
            if !subcategories.contains(selectedProjectSubcategory) {
                selectedProjectSubcategory = safeSubcategories.first ?? "General"
            }
        }
        .navigationSplitViewColumnWidth(min: 160, ideal: 300)
    }
}

/// Placeholder for the middle column when no section is selected.
private struct ContentPlaceholderView: View {
    var body: some View {
        ContentUnavailableView("Select a section", systemImage: "sidebar.leading")
    }
}

/// Extracted detail column container to reduce type-checking complexity
private struct DetailColumnView: View {
    @Binding var detailPath: NavigationPath
    var selectionID: SidebarItem?

    var body: some View {
        NavigationStack(path: $detailPath) {
            DetailPlaceholderView()
        }
        .id(selectionID)
    }
}

/// Placeholder for the trailing detail column when nothing is selected.
private struct DetailPlaceholderView: View {
#if os(iOS)
	private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
#endif
	
	var body: some View {
#if os(iOS)
		if isPad {
			ContentUnavailableView("Details", systemImage: "sidebar.right")
				.toolbar {
					ToolbarItem(placement: .principal) {
						AppTitleView()
					}
				}
		} else {
			ContentUnavailableView("Details", systemImage: "sidebar.right")
				.toolbar {
					ToolbarItem(placement: .principal) {
						AppTitleView()
					}
				}
		}
#else
		ContentUnavailableView("Details", systemImage: "sidebar.right")
#endif
	}
}

#Preview {
	ContentView()
}

// MARK: - Compatibility helpers

private extension View {
	@ViewBuilder
	func onChangeCompat<Value: Equatable>(
		of value: Value,
		perform action: @escaping (_ oldValue: Value, _ newValue: Value) -> Void
	) -> some View {
		if #available(iOS 17, macOS 14, *) {
			self.onChange(of: value) { oldValue, newValue in
				action(oldValue, newValue)
			}
		} else {
			self.onChange(of: value) { newValue in
				action(value, newValue)
			}
		}
	}
}

// MARK: - Split view helpers

private extension ContentView {
	func visibility(from raw: String) -> NavigationSplitViewVisibility {
		switch raw {
			case "all": return .all
			case "doubleColumn": return .doubleColumn
			case "detailOnly": return .detailOnly
			default: return .automatic
		}
	}
	
	func raw(from visibility: NavigationSplitViewVisibility) -> String {
		switch visibility {
			case .all: return "all"
			case .doubleColumn: return "doubleColumn"
			case .detailOnly: return "detailOnly"
			default: return "automatic"
		}
	}
}

// MARK: - Debug tools (All builds)

private struct DebugToolsView: View {
	@Environment(\.dismiss) private var dismiss
	@Environment(\.openURL) private var openURL
	@Environment(\.modelContext) private var modelContext
	
	private var bundleID: String { Bundle.main.bundleIdentifier ?? "(unknown)" }
	private var version: String { AppInfo.version }
	private var storeMode: String { UserDefaults.standard.string(forKey: "StartupStoreMode") ?? "(unknown)" }
	private let containerID = "iCloud.com.aeronauticaltrax.LandShip"
	
#if os(iOS)
	private var platform = "iOS"
#elseif os(macOS)
	private var platform = "macOS"
#else
	private var platform = "Apple Platform"
#endif

	@State private var logsText: String = InAppLogger.shared.joined()
	@State private var showingResetConfirmation = false
	@State private var isBackingUpForReset = false
	@State private var resetErrorMessage: String?
#if !os(macOS)
	@State private var shareItem: LogShareItem?
#endif

	// Cleared on appear so the AppTitleView badge only signals "there's something
	// you haven't looked at yet" — see StorageKey.hasUnreadCloudKitFailure.
	@AppStorage(StorageKey.hasUnreadCloudKitFailure) private var hasUnreadCloudKitFailure = false

#if DEBUG
	@Environment(\.entitlements) private var entitlements
#endif

	var body: some View {
		NavigationStack {
			Form {
#if DEBUG
				Section("Trial / Purchases") {
					Picker("Override", selection: Binding(
						get: { entitlements.debugOverride },
						set: { entitlements.debugOverride = $0 }
					)) {
						ForEach(DebugEntitlementOverride.allCases) { option in
							Text(option.label).tag(option)
						}
					}
					LabeledContent("Full Version", value: entitlements.isFullVersion ? "Yes" : "No")
					LabeledContent("Source", value: entitlements.source.rawValue)
					LabeledContent("Original App Version", value: UserDefaults.standard.string(forKey: StorageKey.originalAppVersionCached) ?? "(none)")
					LabeledContent("App Store Environment", value: UserDefaults.standard.string(forKey: StorageKey.appStoreEnvironment) ?? "(none)")
					LabeledContent("Prior Install Detected", value: UserDefaults.standard.bool(forKey: StorageKey.priorInstallDetected) ? "Yes" : "No")
					Button(role: .destructive) {
						entitlements.resetTrialState()
					} label: {
						Label("Reset Trial State", systemImage: "arrow.counterclockwise")
					}
				}
#endif

				Section("Environment") {
					LabeledContent("Platform", value: platform)
#if DEBUG
					LabeledContent("Build", value: "DEBUG")
#else
					LabeledContent("Build", value: "RELEASE")
#endif
					LabeledContent("Version", value: version)
					LabeledContent("Bundle ID", value: bundleID)
					LabeledContent("CloudKit Container", value: containerID)
					LabeledContent("Startup Store Mode", value: storeMode)
				}

				Section("Launch Log + Recent App Logs") {
					// No inner ScrollView here on purpose: nesting one inside the
					// Form's own scroll container is what made the whole sheet stop
					// scrolling on macOS. The Form itself scrolls; this just grows
					// with the log's length like any other row.
					Text(logsText.isEmpty ? "(no log entries)" : logsText)
						.font(.system(.footnote, design: .monospaced))
						.frame(maxWidth: .infinity, minHeight: 200, alignment: .topLeading)
						.textSelection(.enabled)
						.accessibilityLabel("In-app logs")
					HStack {
						Button {
							logsText = InAppLogger.shared.joined()
						} label: { Label("Refresh", systemImage: "arrow.clockwise") }
						.buttonStyle(.borderless)
						Spacer()
						#if os(macOS)
						Button {
							copyToPasteboard(logsText)
						} label: { Label("Copy", systemImage: "doc.on.doc") }
						.buttonStyle(.borderless)
						#else
						Button {
							copyToPasteboard(logsText)
						} label: { Label("Copy", systemImage: "doc.on.doc") }
						.buttonStyle(.borderless)
						Button {
							exportLogs(logsText)
						} label: { Label("Share…", systemImage: "square.and.arrow.up") }
						.buttonStyle(.borderless)
						#endif
						Button {
							emailLogs()
						} label: { Label("Email…", systemImage: "envelope") }
						.buttonStyle(.borderless)
						Button(role: .destructive) {
							InAppLogger.shared.clear()
							logsText = ""
						} label: { Label("Clear", systemImage: "trash") }
						.buttonStyle(.borderless)
					}
#if !os(macOS)
					// Five text+icon buttons don't fit across an iPhone-width row and wrap
					// mid-word; icons alone fit (VoiceOver still reads each label).
					.labelStyle(.iconOnly)
#endif
				}

				CloudKitSyncStatusSection()

#if DEBUG
				CloudKitSchemaToolSection()
#endif

				Section("Troubleshooting") {
					Button(role: .destructive) {
						showingResetConfirmation = true
					} label: {
						if isBackingUpForReset {
							HStack {
								ProgressView().controlSize(.small)
								Text("Backing up before reset…")
							}
						} else {
							Label("Reset Local Store", systemImage: "trash")
						}
					}
					.disabled(isBackingUpForReset)
					.help("Backs up, then deletes the local database and exits. Use to simulate a clean reinstall.")
					Text("Deletes every local record on **this device** and quits the app. On next launch, everything re-downloads fresh from iCloud. A backup is made first and kept in Manage Auto-Backups.\n\n⚠️ Changes made on this device that haven't uploaded to iCloud yet won't come back from iCloud after a reset. If the sync popup says an upload is blocked, don't reset — contact support instead; your data is safe on this device until it's resolved.")
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
				
				Section("Notes") {
					Text("• Debug builds sync to the Development CloudKit environment.\n• TestFlight/App Store builds use Production.\n• After changing container/entitlements/bundle IDs, reinstall on devices to avoid stale metadata.")
						.font(.footnote)
						.foregroundStyle(.secondary)
				}
			}
			// macOS defaults to the "columns" form style, which doesn't scroll and clips
			// right-aligned row labels in a narrow sheet. Grouped scrolls and wraps like iOS.
			.formStyle(.grouped)
			.navigationTitle("Debug Tools")
#if os(macOS)
			// Without a bounded frame, a macOS sheet grows to fit all of its content
			// instead of scrolling — with a long log, that means the sheet can exceed
			// the screen with no way to reach the rest of the Form. Fixing the size
			// forces the Form to actually scroll internally, as intended.
			.frame(width: 560, height: 640)
#endif
			.onAppear {
				logsText = InAppLogger.shared.joined()
				hasUnreadCloudKitFailure = false
			}
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Close") { dismiss() }
				}
			}
			.confirmationDialog(
				"Reset Local Store?",
				isPresented: $showingResetConfirmation,
				titleVisibility: .visible
			) {
				Button("Back Up, Then Reset & Quit") {
					backUpThenReset()
				}
				Button("Reset Without Backup", role: .destructive) {
					resetLocalStoreAndExit()
				}
				Button("Cancel", role: .cancel) {}
			} message: {
				Text("This deletes every local record on this device and quits the app. Data already in iCloud re-downloads on next launch, but anything not yet uploaded won't. Backing up first keeps a copy in Manage Auto-Backups.")
			}
			.alert("Couldn\u{2019}t Back Up", isPresented: Binding(
				get: { resetErrorMessage != nil },
				set: { if !$0 { resetErrorMessage = nil } }
			)) {
				Button("OK", role: .cancel) {}
			} message: {
				Text("Nothing was deleted. \(resetErrorMessage ?? "")")
			}
			#if !os(macOS)
			.sheet(item: $shareItem) { item in
				ActivityView(activityItems: [item.url], onDismiss: { shareItem = nil })
			}
			#endif
		}
	}

	private func copyToPasteboard(_ text: String) {
		#if os(macOS)
		NSPasteboard.general.clearContents()
		NSPasteboard.general.setString(text, forType: .string)
		#else
		UIPasteboard.general.string = text
		#endif
	}

	/// Opens a pre-addressed email. A mailto: body is truncated by some mail clients once it gets
	/// long (see FeedbackView), so the full log is copied to the clipboard for pasting and only
	/// the environment plus the latest few entries go in the body itself.
	private func emailLogs() {
		copyToPasteboard(logsText)
		let recent = logsText
			.split(separator: "\n", omittingEmptySubsequences: true)
			.suffix(8)
			.map { String($0.prefix(160)) }
			.joined(separator: "\n")
		let body = """
		The full debug log has been copied to the clipboard - please paste it below.


		--
		Platform: \(platform)
		Version: \(version)
		Bundle ID: \(bundleID)
		Store mode: \(storeMode)

		Most recent entries:
		\(recent)
		"""
		var allowed = CharacterSet.alphanumerics
		allowed.insert(charactersIn: "-._~")
		let subject = "Debug log - \(AppInfo.displayName) \(version)"
		guard let encodedSubject = subject.addingPercentEncoding(withAllowedCharacters: allowed),
			  let encodedBody = body.addingPercentEncoding(withAllowedCharacters: allowed),
			  let url = URL(string: "mailto:\(FeedbackView.supportAddress)?subject=\(encodedSubject)&body=\(encodedBody)") else { return }
		openURL(url)
	}

	private func exportLogs(_ text: String) {
		#if os(macOS)
		copyToPasteboard(text)
		#else
		let url = FileManager.default.temporaryDirectory.appendingPathComponent("LandShip-Logs.txt")
		do {
			try text.data(using: .utf8)?.write(to: url, options: .atomic)
			self.shareItem = LogShareItem(url: url)
		} catch {
			print("Failed to write logs: \(error)")
		}
		#endif
	}
	
	/// Makes a full backup (kept in Documents/Backups, which the reset preserves) and only
	/// then resets. If the backup fails, nothing is deleted.
	private func backUpThenReset() {
		guard !isBackingUpForReset else { return }
		isBackingUpForReset = true
		InAppLogger.shared.log("Backing up before reset")
		Task {
			do {
				let mediaSnapshots = try BackupService.collectMediaSnapshots(context: modelContext)
				let succeeded = await AutoBackupService.run(mediaSnapshots: mediaSnapshots)
				isBackingUpForReset = false
				guard succeeded else {
					resetErrorMessage = "The backup could not be written."
					return
				}
				InAppLogger.shared.log("Pre-reset backup complete")
				resetLocalStoreAndExit()
			} catch {
				isBackingUpForReset = false
				resetErrorMessage = error.localizedDescription
			}
		}
	}

	private func resetLocalStoreAndExit() {
		let fm = FileManager.default
		
		func removeIfExists(_ url: URL) {
			if fm.fileExists(atPath: url.path) {
				do {
					try fm.removeItem(at: url)
					print("[LandShip] Removed: \(url.path)")
					InAppLogger.shared.log("Removed: \(url.path)")
				} catch {
					print("[LandShip] Failed to remove \(url.path): \(error)")
					InAppLogger.shared.log("Failed to remove \(url.path): \(error.localizedDescription)")
				}
			}
		}
		
		// Remove Documents (except the Backups folder, so a pre-reset backup survives)
		// and Application Support.
		if let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first {
			let contents = (try? fm.contentsOfDirectory(at: docs, includingPropertiesForKeys: nil)) ?? []
			for item in contents where item.lastPathComponent != AutoBackupService.backupsFolderName {
				removeIfExists(item)
			}
		}
		if let appSup = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first {
			removeIfExists(appSup)
		}
		
#if os(macOS)
		NSApp.terminate(nil)
#else
		exit(0)
#endif
	}
}

// MARK: - In-app logger

@MainActor
final class InAppLogger {
	static let shared = InAppLogger()
	private let key = "InAppLogs"
	private let maxEntries = 1000
	private let df: DateFormatter = {
		let f = DateFormatter()
		f.dateFormat = "yyyy-MM-dd HH:mm:ss"
		return f
	}()
	private init() {}

	func log(_ message: String) {
		let ts = df.string(from: Date())
		let line = "[\(ts)] \(message)"
		var arr = (UserDefaults.standard.array(forKey: key) as? [String]) ?? []
		arr.append(line)
		if arr.count > maxEntries {
			arr.removeFirst(arr.count - maxEntries)
		}
		UserDefaults.standard.set(arr, forKey: key)
	}

	func all() -> [String] {
		(UserDefaults.standard.array(forKey: key) as? [String]) ?? []
	}

	func joined() -> String {
		all().joined(separator: "\n")
	}

	func clear() {
		UserDefaults.standard.removeObject(forKey: key)
	}
}

#if !os(macOS)
private struct LogShareItem: Identifiable {
	let id = UUID()
	let url: URL
}
#endif

#if canImport(UIKit) && !os(macOS)
private struct ActivityView: UIViewControllerRepresentable {
	let activityItems: [Any]
	var applicationActivities: [UIActivity]? = nil
	// UIActivityViewController dismisses itself (its own "X" / completing an activity)
	// without going through SwiftUI's presentation-dismissal machinery, so the
	// `.sheet(item:)` binding never resets to nil on its own — leaving the sheet
	// "stuck presented" and causing it to reappear on the next unrelated state change.
	var onDismiss: () -> Void = {}

	func makeUIViewController(context: Context) -> UIActivityViewController {
		let controller = UIActivityViewController(activityItems: activityItems, applicationActivities: applicationActivities)
		controller.completionWithItemsHandler = { _, _, _, _ in
			onDismiss()
		}
		return controller
	}

	func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif


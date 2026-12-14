//
//  ActiveTripOverlay.swift
//  LandShip
//
//  A compact bar pinned to the bottom of every iPhone screen while a travel log has been
//  started but not ended. It shows running figures for that day's travel and an
//  "End Travel Day" button that opens the log at its Travel End section.
//
//  An "active" travel log is one that isn't inactive, started within the last 72 hours,
//  and has no ending odometer or engine hours entered yet — a new log is created with both
//  at zero, so entering either one at Travel End finishes the day and removes the bar.
//

import SwiftUI
import SwiftData

/// Hands a "show this travel log at its end section" request from the overlay to the
/// travel log list, which owns the navigation into `EditTripLog`.
@Observable
final class ActiveTripRouter {
	static let shared = ActiveTripRouter()
	/// The travel log to open, until the travel log list has taken it.
	var pendingTripID: PersistentIdentifier?
	/// Scroll the opened log to its Travel End section.
	var scrollToEnd: Bool = false
	private init() {}
}

#if os(iOS)
struct ActiveTripOverlay: View {
	/// Called with the active travel log when "End Travel Day" is tapped.
	let onEndTravelDay: (TripLog2) -> Void

	@Environment(\.modelContext) private var modelContext
	@Query(
		filter: #Predicate<TripLog2> {
			$0.inactive == false && $0.odometerEnd == 0 && $0.odometerEndExact == 0 && $0.engHoursEnd == 0
		},
		sort: \TripLog2.tripDateTimeStart,
		order: .reverse
	) private var openTrips: [TripLog2]
	@Query private var vehicles: [Vehicle8]
	@State private var units: [String] = Array(repeating: "", count: 13)

	private let maxAge: TimeInterval = 72 * 3600

	private func unit(_ index: Int) -> String {
		units.indices.contains(index) ? units[index] : ""
	}

	/// The most recent open travel log that started recently enough to still be "today's".
	private func activeTrip(at now: Date) -> TripLog2? {
		openTrips.first { $0.tripDateTimeStart <= now && now.timeIntervalSince($0.tripDateTimeStart) < maxAge }
	}

	var body: some View {
		TimelineView(.periodic(from: .now, by: 30)) { context in
			if let trip = activeTrip(at: context.date) {
				bar(for: trip, now: context.date)
			}
		}
		.onAppear {
			if let arr = PrefsFunctions().loadSettingsArray(context: modelContext, userName: "primary1") {
				units = arr
			}
		}
	}

	private func bar(for trip: TripLog2, now: Date) -> some View {
		let elapsed = max(0, now.timeIntervalSince(trip.tripDateTimeStart))
		let hours = Int(elapsed) / 3600
		let minutes = (Int(elapsed) % 3600) / 60
		let vehicleMileage = vehicles.first(where: { $0.name == trip.vehicleId })?.mileage ?? 0
		let distance = max(0, vehicleMileage - Int(trip.odometerStartValue.rounded()))
		let fuelAdded = trip.fuelAdded1 + trip.fuelAdded2 + trip.fuelAdded3 + trip.fuelAdded4 + trip.fuelAdded5 + trip.fuelAdded6
		let stops = [trip.fuelAdded1, trip.fuelAdded2, trip.fuelAdded3, trip.fuelAdded4, trip.fuelAdded5, trip.fuelAdded6]
			.enumerated()
			.filter { index, added in
				let reasons = [trip.stopReason1, trip.stopReason2, trip.stopReason3, trip.stopReason4, trip.stopReason5, trip.stopReason6]
				return added > 0 || !reasons[index].isEmpty
			}
			.count

		return HStack(spacing: 10) {
			VStack(alignment: .leading, spacing: 2) {
				HStack(spacing: 6) {
					Image(systemName: "location.fill")
						.foregroundStyle(Color.accentColor)
					Text(trip.logName.isEmpty ? "Travel in progress" : trip.logName)
						.font(.caption.weight(.semibold))
						.lineLimit(1)
				}
				HStack(spacing: 10) {
					Label("\(hours)h \(minutes)m", systemImage: "clock")
					if distance > 0 {
						Label("\(distance.formatted(.number.grouping(.automatic))) \(unit(UnitIndex.distance))", systemImage: "road.lanes")
					}
					if fuelAdded > 0 {
						Label("\(localizedDecimal(fuelAdded, 1)) \(unit(UnitIndex.fuel))", systemImage: "fuelpump.fill")
					}
					if stops > 0 {
						Label("\(stops)", systemImage: "mappin.and.ellipse")
					}
				}
				.font(.caption2)
				.foregroundStyle(.secondary)
				.labelStyle(.titleAndIcon)
				.lineLimit(1)
				.minimumScaleFactor(0.8)
			}
			Spacer(minLength: 4)
			Button {
				onEndTravelDay(trip)
			} label: {
				Text("End Travel Day")
					.font(.caption.weight(.semibold))
			}
			.buttonStyle(.borderedProminent)
			.controlSize(.small)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 8)
		.background(.regularMaterial)
		.overlay(alignment: .top) { Divider() }
		.accessibilityElement(children: .contain)
	}
}
#endif

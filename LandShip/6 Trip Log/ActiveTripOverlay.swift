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

/// Where the travel log form should scroll to when it opens from the active-travel bar.
enum TripFormTarget {
	/// The Travel End section.
	case travelEnd
	/// The first enroute stop that hasn't been filled in yet.
	case nextStop
}

/// Hands a "show this travel log at its end section" request from the overlay to the
/// travel log list, which owns the navigation into `EditTripLog`.
@Observable @MainActor
final class ActiveTripRouter {
	static let shared = ActiveTripRouter()
	/// The travel log to show, held here (not in a view's own state) so whichever travel log
	/// list is on screen presents it — the list can be rebuilt while it slides in.
	var openTrip: TripLog2?
	/// Where to scroll the opened log to.
	var openTarget: TripFormTarget?
	private init() {}
}

#if os(iOS)
import ActivityKit

/// What the bar and the Live Activity show for the active travel log.
struct ActiveTripSnapshot: Equatable, Sendable {
	var logName: String
	var vehicleName: String
	var startDate: Date
	var distanceText: String
	var fuelText: String
	var stops: Int
}

/// Starts, updates and ends the travel-day Live Activity so the Lock Screen and Dynamic Island
/// show a running travel log while the user is in another app. At most one runs at a time.
enum TravelActivityManager {
	nonisolated static func sync(_ snapshot: ActiveTripSnapshot?, symbolName: String) async {
		let existing = Activity<TravelActivityAttributes>.activities
		guard let snapshot else {
			for activity in existing { await activity.end(nil, dismissalPolicy: .immediate) }
			return
		}
		guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

		let state = TravelActivityAttributes.ContentState(
			distanceText: snapshot.distanceText,
			fuelText: snapshot.fuelText,
			stops: snapshot.stops
		)
		let content = ActivityContent(state: state, staleDate: nil)

		// Keep the running activity if it's for this same travel log; otherwise start a new one.
		if let current = existing.first(where: { $0.attributes.startDate == snapshot.startDate && $0.attributes.logName == snapshot.logName }) {
			await current.update(content)
			for other in existing where other.id != current.id { await other.end(nil, dismissalPolicy: .immediate) }
			return
		}
		for activity in existing { await activity.end(nil, dismissalPolicy: .immediate) }
		let attributes = TravelActivityAttributes(
			logName: snapshot.logName,
			vehicleName: snapshot.vehicleName,
			startDate: snapshot.startDate,
			appName: AppInfo.displayName,
			symbolName: symbolName
		)
		// The app also builds without the widget extension (AeroTrax, NauticalTrax); the request
		// then fails, which is fine — the in-app bar still works.
		_ = try? Activity.request(attributes: attributes, content: content, pushType: nil)
	}
}

struct ActiveTripOverlay: View {
	/// Called with the active travel log when "End Travel Day" is tapped.
	let onEndTravelDay: (TripLog2) -> Void
	/// Called with the active travel log when "Add Stop" is tapped.
	let onAddStop: (TripLog2) -> Void

	@Environment(\.modelContext) private var modelContext
	@Query private var openTrips: [TripLog2]
	@Query private var vehicles: [Vehicle8]
	@State private var units: [String] = Array(repeating: "", count: 13)

	private let maxAge: TimeInterval = 72 * 3600
	/// Car, airplane or boat, to match the app.
	private var travelSymbolName: String {
		switch Vertical.current.id {
		case .aviation: return "airplane"
		case .marine: return "ferry.fill"
		default: return "car.fill"
		}
	}
	/// A fixed amber with near-black text (about 11:1 contrast) so a running travel log stands
	/// out and stays readable — identical in light and dark mode.
	private let barColor = Color(red: 1.0, green: 0.72, blue: 0.0)
	private let textColor = Color(red: 0.08, green: 0.08, blue: 0.08)

	init(onEndTravelDay: @escaping (TripLog2) -> Void, onAddStop: @escaping (TripLog2) -> Void) {
		self.onEndTravelDay = onEndTravelDay
		self.onAddStop = onAddStop
		// Only logs with no ending odometer or hours yet; the most recent few are plenty.
		let noEndOdometer = 0
		let noEndHours = Float(0)
		var descriptor = FetchDescriptor<TripLog2>(
			predicate: #Predicate<TripLog2> { trip in
				trip.inactive == false && trip.odometerEnd == noEndOdometer && trip.engHoursEnd == noEndHours
			},
			sortBy: [SortDescriptor(\TripLog2.tripDateTimeStart, order: .reverse)]
		)
		descriptor.fetchLimit = 10
		_openTrips = Query(descriptor)
	}

	private func unit(_ index: Int) -> String {
		units.indices.contains(index) ? units[index] : ""
	}

	/// The most recent open travel log that started recently enough to still be "today's".
	private func activeTrip(at now: Date) -> TripLog2? {
		openTrips.first { $0.odometerEndExact == 0 && $0.tripDateTimeStart <= now && now.timeIntervalSince($0.tripDateTimeStart) < maxAge }
	}

	/// Figures for the active travel log: distance is the vehicle's current odometer less the
	/// start reading, fuel and stops are what's been logged on the trip so far.
	private func snapshot(for trip: TripLog2) -> ActiveTripSnapshot {
		let vehicleMileage = vehicles.first(where: { $0.name == trip.vehicleId })?.mileage ?? 0
		let distance = max(0, vehicleMileage - Int(trip.odometerStartValue.rounded()))
		let fuelAdded = trip.fuelAdded1 + trip.fuelAdded2 + trip.fuelAdded3 + trip.fuelAdded4 + trip.fuelAdded5 + trip.fuelAdded6
		let reasons = [trip.stopReason1, trip.stopReason2, trip.stopReason3, trip.stopReason4, trip.stopReason5, trip.stopReason6]
		let added = [trip.fuelAdded1, trip.fuelAdded2, trip.fuelAdded3, trip.fuelAdded4, trip.fuelAdded5, trip.fuelAdded6]
		let stops = added.indices.filter { added[$0] > 0 || !reasons[$0].isEmpty }.count
		return ActiveTripSnapshot(
			logName: trip.logName,
			vehicleName: Functions().getVehicleDisplayName(vehicleId: trip.vehicleId, context: modelContext),
			startDate: trip.tripDateTimeStart,
			distanceText: distance > 0 ? "\(distance.formatted(.number.grouping(.automatic))) \(unit(UnitIndex.distance))" : "",
			fuelText: fuelAdded > 0 ? "\(localizedDecimal(fuelAdded, 1)) \(unit(UnitIndex.fuel))" : "",
			stops: stops
		)
	}

	var body: some View {
		TimelineView(.periodic(from: .now, by: 30)) { context in
			if let trip = activeTrip(at: context.date) {
				bar(for: trip, now: context.date)
			}
		}
		// Mirror the active travel log to the Live Activity, and end it when the day is ended.
		.task(id: activeTrip(at: Date()).map(snapshot(for:))) {
			await TravelActivityManager.sync(activeTrip(at: Date()).map(snapshot(for:)), symbolName: travelSymbolName)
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
					Image(systemName: travelSymbolName)
					Text(trip.logName.isEmpty ? "Travel in progress" : trip.logName)
						.font(.caption.weight(.bold))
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
				.foregroundStyle(textColor.opacity(0.85))
				.labelStyle(.titleAndIcon)
				.lineLimit(1)
				.minimumScaleFactor(0.8)
			}
			Spacer(minLength: 4)
			VStack(spacing: 4) {
				Button {
					onAddStop(trip)
				} label: {
					Text("Add Stop")
						.font(.caption.weight(.semibold))
						.frame(maxWidth: .infinity)
				}
				.buttonStyle(.bordered)
				.tint(textColor)
				Button {
					onEndTravelDay(trip)
				} label: {
					Text("End Travel Day")
						.font(.caption.weight(.semibold))
						.frame(maxWidth: .infinity)
						.foregroundStyle(.white)
				}
				.buttonStyle(.borderedProminent)
				.tint(textColor)
			}
			.controlSize(.small)
			.fixedSize(horizontal: true, vertical: false)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 8)
		.foregroundStyle(textColor)
		.background(barColor)
		.accessibilityElement(children: .contain)
	}
}
#endif

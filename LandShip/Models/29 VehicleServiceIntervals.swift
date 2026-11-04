//
//  29 VehicleServiceIntervals.swift
//  LandShip
//
//  The manufacturer-recommended (or owner-chosen) service intervals for a vehicle,
//  linked to it by vehicleId. One row per service task (oil change, tire rotation,
//  coolant flush...). The task name is user-definable free text (see
//  EditVehicleServiceInterval.swift); each interval may be expressed in distance,
//  engine hours, months, or any combination — 0 means "not used".
//

import Foundation
import SwiftData

@Model
class VehicleServiceInterval {
	var vehicleId: String = ""
	var serviceName: String = ""
	var intervalMiles: Int = 0
	var intervalHours: Float = 0
	var intervalMonths: Int = 0
	var notes: String = ""
	// Name-based links (LandShip convention) to what the service consumes. Fluids are keyed
	// "componentName<RS>fluidType" against this vehicle's VehicleFluid rows (which carry the
	// quantities); parts are MxParts1.partName values. Packed into one String each because
	// the schema stays CloudKit-friendly with plain defaulted properties.
	var linkedFluidKeysPacked: String = ""
	var linkedPartNamesPacked: String = ""
	var createdAt: Date = Date()
	var updatedAt: Date = Date()

	init(
		vehicleId: String = "",
		serviceName: String = "",
		intervalMiles: Int = 0,
		intervalHours: Float = 0,
		intervalMonths: Int = 0,
		notes: String = "",
		linkedFluidKeysPacked: String = "",
		linkedPartNamesPacked: String = "",
		createdAt: Date = Date(),
		updatedAt: Date = Date()
	) {
		self.vehicleId = vehicleId
		self.serviceName = serviceName
		self.intervalMiles = intervalMiles
		self.intervalHours = intervalHours
		self.intervalMonths = intervalMonths
		self.notes = notes
		self.linkedFluidKeysPacked = linkedFluidKeysPacked
		self.linkedPartNamesPacked = linkedPartNamesPacked
		self.createdAt = createdAt
		self.updatedAt = updatedAt
	}

	private static let fieldSeparator = "\u{1F}"
	static func fluidKey(for fluid: VehicleFluid) -> String { "\(fluid.componentName)\u{1E}\(fluid.fluidType)" }

	var linkedFluidKeys: [String] {
		get { linkedFluidKeysPacked.isEmpty ? [] : linkedFluidKeysPacked.components(separatedBy: Self.fieldSeparator) }
		set { linkedFluidKeysPacked = newValue.joined(separator: Self.fieldSeparator) }
	}
	var linkedPartNames: [String] {
		get { linkedPartNamesPacked.isEmpty ? [] : linkedPartNamesPacked.components(separatedBy: Self.fieldSeparator) }
		set { linkedPartNamesPacked = newValue.joined(separator: Self.fieldSeparator) }
	}

	/// This interval's linked fluids, resolved against the vehicle's current fluid rows.
	func linkedFluids(in fluids: [VehicleFluid]) -> [VehicleFluid] {
		let keys = Set(linkedFluidKeys)
		return fluids.filter { keys.contains(Self.fluidKey(for: $0)) }
	}

	/// One-line summary such as "5,000 mi • 6 mo"; empty when no interval is set.
	/// `distanceUnit` is the user's own distance unit from Settings (e.g. "mi", "km").
	func intervalSummary(distanceUnit: String) -> String {
		var parts: [String] = []
		if intervalMiles > 0 { parts.append("\(intervalMiles.formatted()) \(distanceUnit)".trimmingCharacters(in: .whitespaces)) }
		if intervalHours > 0 { parts.append("\(intervalHours.formatted(.number.precision(.fractionLength(0...1)))) hr") }
		if intervalMonths > 0 { parts.append("\(intervalMonths) mo") }
		return parts.joined(separator: " • ")
	}
}

import SwiftUI
import SwiftData

extension DashboardView {

	// MARK: - Data

	struct ServiceIntervalFluidLine: Identifiable {
		let id = UUID()
		let component: String
		let fluidType: String
		let brand: String
		let quantityText: String
	}

	struct ServiceIntervalRow: Identifiable {
		let id = UUID()
		let serviceName: String
		let miles: Int
		let hours: Float
		let months: Int
		let notes: String
		let fluids: [ServiceIntervalFluidLine]
		let partNames: [String]
	}

	struct ServiceIntervalVehicle: Identifiable {
		let id: String   // Vehicle8.name
		let displayName: String
		let rows: [ServiceIntervalRow]
		let fluids: [ServiceIntervalFluidLine]   // every fluid recorded for the vehicle
	}

	/// Groups each in-scope, active vehicle's service intervals and fluids. Inactive vehicles are skipped.
	func computeServiceIntervals() {
		let intervals = (try? modelContext.fetch(FetchDescriptor<VehicleServiceInterval>())) ?? []
		let allFluids = (try? modelContext.fetch(FetchDescriptor<VehicleFluid>())) ?? []

		func line(_ f: VehicleFluid) -> ServiceIntervalFluidLine {
			let qty = f.quantityRequired > 0
				? "\(f.quantityRequired.formatted(.number.precision(.fractionLength(0...2)))) \(f.quantityUnit)".trimmingCharacters(in: .whitespaces)
				: ""
			return ServiceIntervalFluidLine(component: f.componentName, fluidType: f.fluidType, brand: f.fluidBrand, quantityText: qty)
		}

		let result: [ServiceIntervalVehicle] = scopedVehicles
			.filter { !$0.inactive }
			.compactMap { v in
				let vehicleFluids = allFluids.filter { $0.vehicleId == v.name }
				let vehicleIntervals = intervals.filter { $0.vehicleId == v.name }
				guard !vehicleFluids.isEmpty || !vehicleIntervals.isEmpty else { return nil }

				let rows = vehicleIntervals
					.sorted { $0.serviceName.localizedCaseInsensitiveCompare($1.serviceName) == .orderedAscending }
					.map { i in
						ServiceIntervalRow(
							serviceName: i.serviceName,
							miles: i.intervalMiles,
							hours: i.intervalHours,
							months: i.intervalMonths,
							notes: i.notes,
							fluids: i.linkedFluids(in: vehicleFluids).map(line),
							partNames: i.linkedPartNames
						)
					}
				let fluidLines = vehicleFluids
					.sorted { $0.componentName.localizedCaseInsensitiveCompare($1.componentName) == .orderedAscending }
					.map(line)
				return ServiceIntervalVehicle(
					id: v.name,
					displayName: v.displayName.isEmpty ? v.name : v.displayName,
					rows: rows,
					fluids: fluidLines
				)
			}
			.sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }

		self.serviceIntervalVehicles = result
	}
}

// MARK: - Helpers

private func intervalSummary(_ row: DashboardView.ServiceIntervalRow, distanceUnit: String) -> String {
	var parts: [String] = []
	if row.miles > 0 { parts.append("\(row.miles.formatted()) \(distanceUnit)".trimmingCharacters(in: .whitespaces)) }
	if row.hours > 0 { parts.append("\(row.hours.formatted(.number.precision(.fractionLength(0...1)))) hr") }
	if row.months > 0 { parts.append("\(row.months) mo") }
	return parts.joined(separator: " • ")
}

private func fluidText(_ f: DashboardView.ServiceIntervalFluidLine) -> String {
	var text = f.component
	if !f.fluidType.isEmpty { text += " – \(f.fluidType)" }
	if !f.brand.isEmpty { text += " (\(f.brand))" }
	if !f.quantityText.isEmpty { text += " • \(f.quantityText)" }
	return text
}

// MARK: - Card

struct ServiceIntervalsCard: View {
	let vehicles: [DashboardView.ServiceIntervalVehicle]
	let distanceUnit: String

	var body: some View {
		CardView {
			VStack(alignment: .leading, spacing: 10) {
				HStack(spacing: 8) {
					Image(systemName: "drop.fill")
						.symbolRenderingMode(.hierarchical)
						.foregroundStyle(.cyan)
					Text("FLUIDS & SERVICE INTERVALS")
						.font(.headline)
				}
				if vehicles.isEmpty {
					Text("No service intervals or fluids recorded.")
						.font(.subheadline)
						.foregroundStyle(.secondary)
				} else {
					ForEach(vehicles) { vehicle in
						ServiceIntervalVehicleSection(vehicle: vehicle, distanceUnit: distanceUnit, showsFluidList: false)
						if vehicle.id != vehicles.last?.id { Divider() }
					}
				}
			}
		}
	}
}

struct ServiceIntervalVehicleSection: View {
	let vehicle: DashboardView.ServiceIntervalVehicle
	let distanceUnit: String
	let showsFluidList: Bool

	var body: some View {
		VStack(alignment: .leading, spacing: 6) {
			Text(vehicle.displayName)
				.font(.subheadline)
				.fontWeight(.semibold)
				.foregroundStyle(.blue)
			if vehicle.rows.isEmpty {
				Text("No service intervals recorded.")
					.font(.caption)
					.foregroundStyle(.secondary)
			}
			ForEach(vehicle.rows) { row in
				VStack(alignment: .leading, spacing: 2) {
					HStack(alignment: .firstTextBaseline) {
						Text(row.serviceName)
							.font(.caption)
							.fontWeight(.medium)
							.lineLimit(1)
						Spacer()
						Text(intervalSummary(row, distanceUnit: distanceUnit))
							.font(.caption2.monospacedDigit())
							.foregroundStyle(.secondary)
					}
					ForEach(row.fluids) { f in
						Label(fluidText(f), systemImage: "drop.fill")
							.font(.caption2)
							.foregroundStyle(.cyan)
					}
					if showsFluidList {
						if !row.partNames.isEmpty {
							Label(row.partNames.joined(separator: ", "), systemImage: "shippingbox.fill")
								.font(.caption2)
								.foregroundStyle(.secondary)
						}
						if !row.notes.isEmpty {
							Text(row.notes)
								.font(.caption2)
								.foregroundStyle(.secondary)
						}
					}
				}
			}
			if showsFluidList && !vehicle.fluids.isEmpty {
				Text("FLUIDS")
					.font(.caption2)
					.fontWeight(.semibold)
					.foregroundStyle(.secondary)
					.padding(.top, 4)
				ForEach(vehicle.fluids) { f in
					Text(fluidText(f))
						.font(.caption)
				}
			}
		}
	}
}

// MARK: - Detail

struct ServiceIntervalsDetailView: View {
	let vehicles: [DashboardView.ServiceIntervalVehicle]
	let distanceUnit: String

	var body: some View {
		ScrollView {
			VStack(spacing: 12) {
				if vehicles.isEmpty {
					CardView {
						Text("No service intervals or fluids recorded.")
							.font(.subheadline)
							.foregroundStyle(.secondary)
					}
				}
				ForEach(vehicles) { vehicle in
					CardView {
						ServiceIntervalVehicleSection(vehicle: vehicle, distanceUnit: distanceUnit, showsFluidList: true)
							.frame(maxWidth: .infinity, alignment: .leading)
					}
				}
			}
			.padding()
		}
		.navigationTitle("Fluids & Service Intervals")
	}
}

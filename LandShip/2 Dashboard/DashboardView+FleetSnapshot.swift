import SwiftUI
import SwiftData
import Charts

extension DashboardView {
	struct FleetSnapshot {
		struct VehicleLine: Identifiable, Equatable {
			let id = UUID()
			let name: String
			let displayName: String
			let year: Int
			let manufacturer: String
			let model: String
			let fuelType: String
			let odometer: Int
			let engHours: Float
			let inactive: Bool
			// Virtual (towed) odometer; 0 when the vehicle doesn't track one
			var odometerVirtual: Int = 0
		}

		/// Fuel purchased by one vehicle, with what it cost at the pump and after fleet card discounts.
		struct VehicleFuelLine: Identifiable {
			let id = UUID()
			let displayName: String
			var fuelAdded: Float = 0
			var pumpCost: Float = 0
			var savings: Float = 0
			/// What was actually spent: pump cost less fleet card savings.
			var actualCost: Float { pumpCost - savings }
		}

		/// Totals for one fleet card across every fill it was used on.
		struct FleetCardLine: Identifiable {
			let id = UUID()
			let name: String
			var fills: Int = 0
			var fuelAdded: Float = 0
			var pumpCost: Float = 0
			var savings: Float = 0
			var spent: Float { pumpCost - savings }
		}

		var total: Int = 0
		var active: Int = 0
		var inactive: Int = 0
		var totalMileage: Int = 0
		var totalHours: Double = 0
		var avgMileage: Double = 0
		var avgHours: Double = 0
		var vehicles: [VehicleLine] = []
		// Fuel across the scoped vehicles (all fuel logs)
		var fuelAdded: Float = 0
		var fuelPumpCost: Float = 0
		var fuelSavings: Float = 0
		var fuelActualCost: Float { fuelPumpCost - fuelSavings }
		var avgFuelPrice: Float { fuelAdded > 0 ? fuelActualCost / fuelAdded : 0 }
		var fuelByVehicle: [VehicleFuelLine] = []
		var fleetCards: [FleetCardLine] = []
	}

	func computeFleetSnapshot() {
		// `scopedVehicles` resolves to the DashboardView computed property, which already
		// applies both the toolbar's single-vehicle pick and the saved vehicle scheme.
		guard !scopedVehicles.isEmpty else {
			self.fleetSnapshot = FleetSnapshot()
			return
		}

		let total = scopedVehicles.count
		let inactive = scopedVehicles.filter { $0.inactive }.count
		let active = total - inactive

		let totalMileage = scopedVehicles.reduce(0) { $0 + $1.mileage }
		let totalHours = scopedVehicles.reduce(0.0) { $0 + Double($1.engHours) }

		let avgMileage = Double(totalMileage) / Double(total)
		let avgHours = total == 0 ? 0 : totalHours / Double(total)

		// Active vehicles first, then sorted by odometer descending
		let lines: [FleetSnapshot.VehicleLine] = scopedVehicles
			.sorted { lhs, rhs in
				if lhs.inactive != rhs.inactive { return !lhs.inactive }
				return lhs.mileage > rhs.mileage
			}
			.map {
				let dName = $0.displayName.isEmpty ? $0.name : $0.displayName
				return FleetSnapshot.VehicleLine(
					name: $0.name,
					displayName: dName,
					year: $0.year,
					manufacturer: $0.manufacturer,
					model: $0.model,
					fuelType: $0.fuelType,
					odometer: $0.mileage,
					engHours: $0.engHours,
					inactive: $0.inactive,
					odometerVirtual: $0.mileageVirtual
				)
			}

		var snapshot = FleetSnapshot(
			total: total,
			active: active,
			inactive: inactive,
			totalMileage: totalMileage,
			totalHours: totalHours,
			avgMileage: avgMileage,
			avgHours: avgHours,
			vehicles: lines
		)
		applyFuel(to: &snapshot)
		self.fleetSnapshot = snapshot
	}

	/// Totals fuel per vehicle and per fleet card from the active fuel logs in scope.
	/// Pump cost is each log's `fuelCost`; savings are the fleet card discount, so
	/// actual spend is pump cost less savings.
	private func applyFuel(to snapshot: inout FleetSnapshot) {
		let logs = ((try? modelContext.fetch(FetchDescriptor<FuelLog1>())) ?? [])
			.filter { !$0.inactive && includesVehicle($0.vehicleId) }
		guard !logs.isEmpty else { return }

		var perVehicle: [String: FleetSnapshot.VehicleFuelLine] = [:]
		var perCard: [String: FleetSnapshot.FleetCardLine] = [:]
		for log in logs {
			let name = scopedVehicles.first(where: { $0.name == log.vehicleId }).map { $0.displayName.isEmpty ? $0.name : $0.displayName } ?? log.vehicleId
			var v = perVehicle[log.vehicleId] ?? FleetSnapshot.VehicleFuelLine(displayName: name)
			v.fuelAdded += log.fuelAdded
			v.pumpCost += log.fuelCost
			v.savings += log.fleetSavings
			perVehicle[log.vehicleId] = v
			if !log.fleetCardName.isEmpty {
				var c = perCard[log.fleetCardName] ?? FleetSnapshot.FleetCardLine(name: log.fleetCardName)
				c.fills += 1
				c.fuelAdded += log.fuelAdded
				c.pumpCost += log.fuelCost
				c.savings += log.fleetSavings
				perCard[log.fleetCardName] = c
			}
		}
		snapshot.fuelAdded = perVehicle.values.reduce(0) { $0 + $1.fuelAdded }
		snapshot.fuelPumpCost = perVehicle.values.reduce(0) { $0 + $1.pumpCost }
		snapshot.fuelSavings = perVehicle.values.reduce(0) { $0 + $1.savings }
		snapshot.fuelByVehicle = perVehicle.values.sorted { $0.actualCost > $1.actualCost }
		snapshot.fleetCards = perCard.values.sorted { $0.savings > $1.savings }
	}
}

// MARK: - Donut Chart

fileprivate struct DonutChart: View {
	let active: Int
	let inactive: Int

	var total: Double { Double(max(0, active + inactive)) }
	var activeFrac: Double { total == 0 ? 0 : Double(active) / total }
	var inactiveFrac: Double { 1.0 - activeFrac }

	var body: some View {
		ZStack {
			Circle()
				.trim(from: 0, to: CGFloat(inactiveFrac))
				.stroke(Color.gray.opacity(0.45), style: StrokeStyle(lineWidth: 14, lineCap: .round))
				.rotationEffect(.degrees(-90))
			Circle()
				.trim(from: CGFloat(inactiveFrac), to: 1.0)
				.stroke(Color.green, style: StrokeStyle(lineWidth: 14, lineCap: .round))
				.rotationEffect(.degrees(-90))
			Circle().fill(.background).frame(width: 56, height: 56)
			VStack(spacing: 2) {
				Text("\(active)")
					.font(.headline.monospacedDigit())
				Text("Active").font(.caption2).foregroundStyle(.secondary)
			}
		}
		.snappyAnimationIfAvailable(value: active)
		.snappyAnimationIfAvailable(value: inactive)
	}
}

// MARK: - Fleet Snapshot Card (includes Maintenance Cost Snapshot)

struct FleetSnapshotCard: View {
	let fleetSnapshot: DashboardView.FleetSnapshot
	let distanceUnit: String
	var fuelUnit: String = ""
	let cost: DashboardView.CostSnapshot
	let formatCurrency: (Double) -> String
	let onTapRange: (String, String) -> Void
	let onTapTopItem: (String) -> Void

	var body: some View {
		CardView {
			VStack(alignment: .leading, spacing: 10) {

				// ── Fleet header ─────────────────────────────────────────
				HStack(spacing: 8) {
					Image(systemName: "car.2.fill")
						.symbolRenderingMode(.hierarchical)
						.foregroundStyle(.indigo)
					Text("FLEET SNAPSHOT")
						.font(.headline)
					Spacer()
					if fleetSnapshot.total > 0 {
						Text("\(fleetSnapshot.totalMileage.formatted(.number.grouping(.automatic))) \(distanceUnit) total")
							.font(.caption2)
							.foregroundStyle(.secondary)
					}
				}

				// Donut chart + summary counts
				HStack(alignment: .top, spacing: 16) {
					DonutChart(active: fleetSnapshot.active, inactive: fleetSnapshot.inactive)
						.frame(width: 80, height: 80)

					VStack(alignment: .leading, spacing: 4) {
						HStack(spacing: 6) {
							Circle().fill(Color.green).frame(width: 7, height: 7)
							Text("Active: \(fleetSnapshot.active)")
						}
						HStack(spacing: 6) {
							Circle().fill(Color.gray.opacity(0.5)).frame(width: 7, height: 7)
							Text("Inactive: \(fleetSnapshot.inactive)")
						}
						Text("Total: \(fleetSnapshot.total)")
							.foregroundStyle(.secondary)
						Divider().padding(.vertical, 2)
						Text("Avg: \(localizedDecimal(fleetSnapshot.avgMileage, 0)) \(distanceUnit) • \(localizedDecimal(fleetSnapshot.avgHours, 1)) h")
							.foregroundStyle(.secondary)
					}
					.font(.caption)
				}
				.padding(.top, 2)

				// Per-vehicle rows
				if !fleetSnapshot.vehicles.isEmpty {
					Divider()
					ForEach(fleetSnapshot.vehicles.prefix(5)) { v in
						VehicleSnapshotRow(vehicle: v, distanceUnit: distanceUnit)
					}
					if fleetSnapshot.vehicles.count > 5 {
						Text("+ \(fleetSnapshot.vehicles.count - 5) more…")
							.font(.caption2)
							.foregroundStyle(.secondary)
							.padding(.leading, 15)
					}
				}

				// ── Fuel & fleet card section ─────────────────────────────
				if fleetSnapshot.fuelAdded > 0 || !fleetSnapshot.fleetCards.isEmpty {
					Divider()
						.padding(.vertical, 2)
					FleetFuelSection(snapshot: fleetSnapshot, fuelUnit: fuelUnit, formatCurrency: formatCurrency, compact: true)
				}

				// ── Maintenance Cost section ──────────────────────────────
				Divider()
					.padding(.vertical, 2)

				HStack(spacing: 8) {
					Image(systemName: "dollarsign.circle.fill")
						.symbolRenderingMode(.hierarchical)
						.foregroundStyle(.green)
					Text("MAINTENANCE COSTS")
						.font(.headline)
				}

				HStack {
					VStack(alignment: .leading, spacing: 3) {
						Text("Month to Date")
						Text("Last 90 Days")
						Text("Year to Date")
					}
					Spacer()
					VStack(alignment: .trailing, spacing: 3) {
						Text(formatCurrency(cost.monthToDate))
						Text(formatCurrency(cost.last90Days))
						Text(formatCurrency(cost.yearToDate))
					}
				}
				.font(.caption)

				Chart {
					BarMark(x: .value("Range", "MTD"), y: .value("Total", cost.monthToDate))
						.foregroundStyle(.green.opacity(0.9))
						.annotation(position: .overlay) {
							Color.clear.contentShape(Rectangle())
								.onTapGesture { onTapRange("Costs • Month to Date", "Would navigate to costs filtered to MTD.") }
						}
					BarMark(x: .value("Range", "90D"), y: .value("Total", cost.last90Days))
						.foregroundStyle(.green.opacity(0.6))
						.annotation(position: .overlay) {
							Color.clear.contentShape(Rectangle())
								.onTapGesture { onTapRange("Costs • Last 90 Days", "Would navigate to costs filtered to last 90 days.") }
						}
					BarMark(x: .value("Range", "YTD"), y: .value("Total", cost.yearToDate))
						.foregroundStyle(.green.opacity(0.4))
						.annotation(position: .overlay) {
							Color.clear.contentShape(Rectangle())
								.onTapGesture { onTapRange("Costs • Year to Date", "Would navigate to costs filtered to YTD.") }
						}
				}
				.chartYAxis(.hidden)
				.frame(height: 100)
				.snappyAnimationIfAvailable(value: cost)

				if !cost.topItems.isEmpty {
					Divider()
					Text("Top items (last 90 days)").font(.subheadline)
					Chart(cost.topItems.prefix(3), id: \.name) { item in
						BarMark(x: .value("Cost", item.total), y: .value("Item", item.name))
							.foregroundStyle(.green.gradient)
							.annotation(position: .overlay, alignment: .trailing) {
								Color.clear.contentShape(Rectangle())
									.onTapGesture { onTapTopItem(item.name) }
							}
					}
					.chartXAxis(.hidden)
					.frame(height: 100)
				}
			}
		}
	}
}

// MARK: - Fuel & Fleet Card sections (shared by the card and the detail view)

struct FleetFuelSection: View {
	let snapshot: DashboardView.FleetSnapshot
	let fuelUnit: String
	let formatCurrency: (Double) -> String
	/// The card shows a short list; the detail view shows everything.
	var compact: Bool = true

	private func money(_ value: Float) -> String { formatCurrency(Double(value)) }

	private func headerRow(_ icon: String, _ color: Color, _ title: String) -> some View {
		HStack(spacing: 8) {
			Image(systemName: icon)
				.symbolRenderingMode(.hierarchical)
				.foregroundStyle(color)
			Text(title).font(compact ? .headline : .title3.weight(.semibold))
			Spacer()
		}
	}

	private func line(_ title: String, _ value: String) -> some View {
		HStack {
			Text(title)
			Spacer()
			Text(value).monospacedDigit()
		}
		.font(compact ? .caption : .body)
	}

	var body: some View {
		VStack(alignment: .leading, spacing: 10) {
			if snapshot.fuelAdded > 0 {
				headerRow("fuelpump.fill", .orange, "FUEL")
				StatsBox(title: "FUEL & COST", color: .orange) {
					line("Fuel Added", "\(localizedDecimal(snapshot.fuelAdded, 1)) \(fuelUnit)")
					line("Pump Price Fuel Cost", money(snapshot.fuelPumpCost))
					if snapshot.fuelSavings > 0 {
						line("Discount Fuel Cost", money(snapshot.fuelActualCost))
						line("Fleet Card Savings", money(snapshot.fuelSavings))
					}
					line("Avg Fuel Price/\(fuelUnit)", money(snapshot.avgFuelPrice))
				}
				let vehicles = compact ? Array(snapshot.fuelByVehicle.prefix(5)) : snapshot.fuelByVehicle
				if vehicles.count > 1 || snapshot.fuelByVehicle.count > 1 {
					Divider()
					ForEach(vehicles) { v in
						VStack(alignment: .leading, spacing: 1) {
							HStack {
								Text(v.displayName).font(.caption).fontWeight(.medium).lineLimit(1)
								Spacer()
								Text(money(v.actualCost)).font(.caption).monospacedDigit()
							}
							HStack {
								Text("\(localizedDecimal(v.fuelAdded, 1)) \(fuelUnit)")
								if v.savings > 0 { Text("• saved \(money(v.savings))") }
								Spacer()
								if v.fuelAdded > 0 { Text("\(money(v.actualCost / v.fuelAdded))/\(fuelUnit)") }
							}
							.font(.caption2).foregroundStyle(.secondary)
						}
					}
					if compact && snapshot.fuelByVehicle.count > 5 {
						Text("+ \(snapshot.fuelByVehicle.count - 5) more…").font(.caption2).foregroundStyle(.secondary)
					}
				}
			}
			if !snapshot.fleetCards.isEmpty {
				if snapshot.fuelAdded > 0 { Divider().padding(.vertical, 2) }
				headerRow("creditcard.fill", .blue, "FLEET CARDS")
				ForEach(snapshot.fleetCards) { c in
					VStack(alignment: .leading, spacing: 1) {
						HStack {
							Text(c.name).font(.caption).fontWeight(.medium).lineLimit(1)
							Spacer()
							Text("saved \(money(c.savings))").font(.caption).monospacedDigit().foregroundStyle(.green)
						}
						HStack {
							Text("\(c.fills) fill\(c.fills == 1 ? "" : "s") • \(localizedDecimal(c.fuelAdded, 1)) \(fuelUnit)")
							Spacer()
							Text("spent \(money(c.spent))")
						}
						.font(.caption2).foregroundStyle(.secondary)
					}
				}
			}
		}
	}
}

// MARK: - Per-vehicle row (card)

private struct VehicleSnapshotRow: View {
	let vehicle: DashboardView.FleetSnapshot.VehicleLine
	let distanceUnit: String

	private var subtitleText: String {
		var parts: [String] = []
		if vehicle.year > 0 { parts.append(String(vehicle.year)) }
		if !vehicle.manufacturer.isEmpty { parts.append(vehicle.manufacturer) }
		if !vehicle.model.isEmpty { parts.append(vehicle.model) }
		return parts.joined(separator: " ")
	}

	var body: some View {
		HStack(spacing: 8) {
			Circle()
				.fill(vehicle.inactive ? Color.gray.opacity(0.45) : Color.green)
				.frame(width: 7, height: 7)

			VStack(alignment: .leading, spacing: 1) {
				Text(vehicle.displayName)
					.font(.caption)
					.fontWeight(vehicle.inactive ? .regular : .medium)
					.foregroundStyle(vehicle.inactive ? .secondary : .primary)
					.lineLimit(1)
				if !subtitleText.isEmpty {
					Text(subtitleText)
						.font(.caption2)
						.foregroundStyle(.tertiary)
						.lineLimit(1)
				}
			}

			Spacer()

			VStack(alignment: .trailing, spacing: 1) {
				Text("\(vehicle.odometer.formatted(.number.grouping(.automatic))) \(distanceUnit)")
					.font(.caption2).monospacedDigit()
					.foregroundStyle(.secondary)
				if vehicle.odometerVirtual > 0 {
					Text("\(vehicle.odometerVirtual.formatted(.number.grouping(.automatic))) \(distanceUnit) virtual")
						.font(.caption2).monospacedDigit()
						.foregroundStyle(.secondary)
				}
				if vehicle.engHours > 0 {
					Text("\(localizedDecimal(vehicle.engHours, 0)) h")
						.font(.caption2).monospacedDigit()
						.foregroundStyle(.tertiary)
				}
			}
		}
	}
}

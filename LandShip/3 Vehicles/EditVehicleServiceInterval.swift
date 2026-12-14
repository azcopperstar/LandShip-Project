//
//  EditVehicleServiceInterval.swift
//  LandShip
//
//  Sheet-based form for adding or editing a single VehicleServiceInterval (one row
//  per service task). Presented from EditVehicle whenever the user taps an interval
//  row or the Add button. The service name is user-definable — a Picker offers
//  defaults plus every distinct value entered across all vehicles, with an
//  "Add New..." option that reveals a free-text field.
//

import SwiftUI
import SwiftData

struct EditVehicleServiceInterval: View {
	@Environment(\.modelContext) var modelContext
	@Environment(\.dismiss) var dismiss

	let vehicleId: String
	let interval: VehicleServiceInterval?

	private static let defaultNames = ["Oil & Filter Change", "Tire Rotation", "Air Filter", "Cabin Filter", "Fuel Filter", "Spark Plugs", "Brake Inspection", "Coolant Flush", "Transmission Service", "Differential Service", "Annual Inspection"]

	@State private var nameSelection: String = "Oil & Filter Change"
	@State private var customNameText: String = ""
	@State private var allNames: [String] = EditVehicleServiceInterval.defaultNames
	private let addNewOption = "Add New Service..."
	private var serviceName: String {
		nameSelection == addNewOption ? customNameText.trimmingCharacters(in: .whitespaces) : nameSelection
	}

	@State private var intervalMiles: Int = 0
	@State private var intervalHours: Float = 0
	@State private var intervalMonths: Int = 0
	@State private var notes: String = ""
	@State private var distanceUnit: String = ""

	// Linked fluids (this vehicle's VehicleFluid rows, which hold the quantities) and parts
	// (this vehicle's plus "All Vehicles"/unassigned), chosen from expandable checklists.
	@State private var vehicleFluids: [VehicleFluid] = []
	@State private var partNameOptions: [String] = []
	@State private var selectedFluidKeys: Set<String> = []
	@State private var selectedPartNames: Set<String> = []
	@State private var showFluidList: Bool = false
	@State private var showPartList: Bool = false

	@State private var isPresentingDeleteConfirm: Bool = false
	@State private var showSaveError: Bool = false
	@State private var saveErrorMessage: String?

	init(vehicleId: String, interval: VehicleServiceInterval? = nil) {
		self.vehicleId = vehicleId
		self.interval = interval
		self._nameSelection = State(initialValue: interval?.serviceName.isEmpty == false ? interval!.serviceName : "Oil & Filter Change")
		self._intervalMiles = State(initialValue: interval?.intervalMiles ?? 0)
		self._intervalHours = State(initialValue: interval?.intervalHours ?? 0)
		self._intervalMonths = State(initialValue: interval?.intervalMonths ?? 0)
		self._notes = State(initialValue: interval?.notes ?? "")
		self._selectedFluidKeys = State(initialValue: Set(interval?.linkedFluidKeys ?? []))
		self._selectedPartNames = State(initialValue: Set(interval?.linkedPartNames ?? []))
	}

	var body: some View {
		NavigationStack {
			ScrollView {
				CardView {
					VStack {
						SectionText(label: "SERVICE INTERVAL")
						HStack {
							Text("Service")
								.textLabelModified()
							Picker("", selection: $nameSelection) {
								ForEach(allNames, id: \.self) { name in
									Text(name).tag(name)
								}
								Text(addNewOption).tag(addNewOption)
							}
							.pickerStyle(.automatic)
							.frame(maxWidth: .infinity, alignment: .trailing)
						}
						if nameSelection == addNewOption {
							HStack { LabelDataTextview(label: "New Service Name", data: $customNameText, capitalizeWords: true) }
						}
						HStack { LabelDataTextview_Numberpad_Int(label: distanceUnit.isEmpty ? "Interval Distance" : "Interval Distance (\(distanceUnit))", data: $intervalMiles) }
						HStack { LabelDataTextview_Numberpad_Float(label: "Interval Hours", data: $intervalHours) }
						HStack { LabelDataTextview_Numberpad_Int(label: "Interval Months", data: $intervalMonths) }
						Text("Leave any interval at 0 if it doesn't apply.")
							.font(.caption)
							.foregroundStyle(.secondary)
						HStack { LabelDataTextview(label: "Notes", data: $notes) }
					}
				}

				CardView {
					VStack(alignment: .leading) {
						SectionText(label: "FLUIDS NEEDED")
							.frame(maxWidth: .infinity, alignment: .leading)
						DisclosureGroup(isExpanded: $showFluidList) {
							if vehicleFluids.isEmpty {
								Text("No fluids recorded for this vehicle. Add them under Fluids Used.")
									.font(.caption).foregroundStyle(.secondary)
									.frame(maxWidth: .infinity, alignment: .leading)
							}
							ForEach(vehicleFluids) { fl in
								let key = VehicleServiceInterval.fluidKey(for: fl)
								Toggle(isOn: Binding(
									get: { selectedFluidKeys.contains(key) },
									set: { on in if on { selectedFluidKeys.insert(key) } else { selectedFluidKeys.remove(key) } }
								)) {
									VStack(alignment: .leading, spacing: 1) {
										Text("\(fl.componentName) — \(fl.fluidType)\(fl.fluidBrand.isEmpty ? "" : " (\(fl.fluidBrand))")")
											.font(.subheadline)
										Text("\(fl.quantityRequired.formatted(.number.precision(.fractionLength(0...2)))) \(fl.quantityUnit)")
											.font(.caption).foregroundStyle(.secondary)
									}
									.frame(maxWidth: .infinity, alignment: .leading)
								}
							}
						} label: {
							Text(selectedFluidKeys.isEmpty ? "Select fluids" : "\(selectedFluidKeys.count) selected")
								.frame(maxWidth: .infinity, alignment: .leading)
						}
						SectionText(label: "PARTS NEEDED")
							.frame(maxWidth: .infinity, alignment: .leading)
						DisclosureGroup(isExpanded: $showPartList) {
							if partNameOptions.isEmpty {
								Text("No parts found for this vehicle. Add them in Parts.")
									.font(.caption).foregroundStyle(.secondary)
									.frame(maxWidth: .infinity, alignment: .leading)
							}
							ForEach(partNameOptions, id: \.self) { name in
								Toggle(name, isOn: Binding(
									get: { selectedPartNames.contains(name) },
									set: { on in if on { selectedPartNames.insert(name) } else { selectedPartNames.remove(name) } }
								))
								.font(.subheadline)
								.frame(maxWidth: .infinity, alignment: .leading)
							}
						} label: {
							Text(selectedPartNames.isEmpty ? "Select parts" : "\(selectedPartNames.count) selected")
								.frame(maxWidth: .infinity, alignment: .leading)
						}
					}
				}

				if interval != nil {
					CardView {
						VStack {
							Button("Delete Service Interval", role: .destructive) {
								isPresentingDeleteConfirm = true
							}
							.buttonStyle(GrowingButton(buttonColor: Color.red))
							.confirmationDialog("Delete this service interval?", isPresented: $isPresentingDeleteConfirm) {
								Button("Delete", role: .destructive) {
									if let i = interval {
										modelContext.delete(i)
										do {
											try modelContext.save()
											dismiss()
										} catch {
											saveErrorMessage = error.localizedDescription
											showSaveError = true
										}
									} else {
										dismiss()
									}
								}
							} message: {
								Text("This action cannot be undone.")
							}
						}
					}
				}
			}
			.navigationTitle(interval == nil ? "Add Service Interval" : "Edit Service Interval")
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("Cancel") { dismiss() }
				}
				ToolbarItem(placement: .confirmationAction) {
					Button("Save") { saveInterval() }
						.disabled(serviceName.isEmpty)
				}
			}
			.alert("Couldn't Save", isPresented: $showSaveError) {
				Button("OK", role: .cancel) {}
			} message: {
				Text(saveErrorMessage ?? "")
			}
		}
		.task {
			loadNames()
			loadLinkChoices()
		}
	}

	private func loadNames() {
		let defaults = Self.defaultNames
		let all = (try? modelContext.fetch(FetchDescriptor<VehicleServiceInterval>())) ?? []
		let customs = Set(all.map(\.serviceName)).subtracting(defaults).subtracting([""])
		allNames = defaults + customs.sorted()
		if !allNames.contains(nameSelection) {
			customNameText = nameSelection
			nameSelection = addNewOption
		}
	}

	private func loadLinkChoices() {
		distanceUnit = PrefsFunctions().loadSettings(context: modelContext)?.unitDistance ?? ""
		let id = vehicleId
		vehicleFluids = (try? modelContext.fetch(FetchDescriptor<VehicleFluid>(
			predicate: #Predicate { $0.vehicleId == id },
			sortBy: [SortDescriptor(\.componentName)]
		))) ?? []
		let needle = MxParts1.vehicleMatchNeedle(id)
		let parts = (try? modelContext.fetch(FetchDescriptor<MxParts1>(
			predicate: #Predicate { $0.vehicleId == id || $0.vehicleId == "All Vehicles" || $0.vehicleId == "" || $0.additionalVehicleIds.contains(needle) },
			sortBy: [SortDescriptor(\.partName)]
		))) ?? []
		var seen = Set<String>()
		var names = parts.map(\.partName).filter { !$0.isEmpty && seen.insert($0.lowercased()).inserted }
		// Keep previously linked names visible even if the part was since renamed or removed.
		names += selectedPartNames.filter { !names.contains($0) }.sorted()
		partNameOptions = names
	}

	private func saveInterval() {
		let fluidKeys = vehicleFluids.map(VehicleServiceInterval.fluidKey(for:)).filter { selectedFluidKeys.contains($0) }
		let partNames = partNameOptions.filter { selectedPartNames.contains($0) }
		if let existing = interval {
			existing.serviceName = serviceName
			existing.intervalMiles = intervalMiles
			existing.intervalHours = intervalHours
			existing.intervalMonths = intervalMonths
			existing.notes = notes
			existing.linkedFluidKeys = fluidKeys
			existing.linkedPartNames = partNames
			existing.updatedAt = Date()
		} else {
			modelContext.insert(VehicleServiceInterval(
				vehicleId: vehicleId,
				serviceName: serviceName,
				intervalMiles: intervalMiles,
				intervalHours: intervalHours,
				intervalMonths: intervalMonths,
				notes: notes,
				linkedFluidKeysPacked: fluidKeys.joined(separator: "\u{1F}"),
				linkedPartNamesPacked: partNames.joined(separator: "\u{1F}")
			))
		}
		do {
			try modelContext.save()
			dismiss()
		} catch {
			saveErrorMessage = error.localizedDescription
			showSaveError = true
		}
	}
}

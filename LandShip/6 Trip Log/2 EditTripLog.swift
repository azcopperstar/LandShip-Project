/*
 EditTripLog.swift
 LandShip
 
 Created by JP on 7/20/25
 
 PURPOSE
 -------
 EditTripLog is a SwiftUI view responsible for displaying and editing a single TripLog2 record.
 It provides two primary modes: an editing form (isEditing == true) and a read-only details
 view (isEditing == false). The editing form supports vehicle and towed-vehicle selection via
 ModelPicker, start/end trip attributes, up to six enroute fuel stops (optionally linked to
 FuelLog1 records), image attachments, and a soft-delete (inactive) control.
 
 RESPONSIBILITIES
 ----------------
 - Present and edit TripLog2 fields in a structured, card-based layout.
 - Compute derived trip statistics (duration, distance, fuel, cost, economy) for display.
 - Persist changes to SwiftData (ModelContext) including related FuelLog1 updates/creation.
 - Optionally update Vehicle8 mileage/engine hours, and credit towed vehicle virtual mileage.
 - Respect user unit preferences (distance, fuel, oil, DEF) loaded from Settings1.
 
 DATA FLOW & STATE
 ------------------
 - dataSet: The TripLog2 model being edited/viewed. Many @State properties mirror dataSet to
   drive the editing UI. On save, the mirrored values are written back to dataSet and persisted.
 - selectedVehicle / selectedTowedVehicle: ModelPicker selections that map to vehicleId and
   vehicleIdTowed on the TripLog2 model.
 - createFuelLog[1...6] and associated fields allow inline creation or update of FuelLog1 entries
   which can be linked to the trip via fuelAdded#Log IDs.
 - vehicleDetails caches vehicle stats (fuel capacity, etc.) to compute fuel quantities.
 
 EDITING VS. DETAILS
 --------------------
 - Editing Mode: Form-based input with pickers, text fields, toggles, and image editors.
 - Details Mode: Read-only presentation of the trip with computed statistics and totals.
 
 PERSISTENCE NOTES
 ------------------
 - SwiftData (ModelContext) is used for TripLog2, FuelLog1, Vehicle8, and Settings1.
 - updateItem() handles saving TripLog2, creating/updating FuelLog1, and updating Vehicle8.
 - makeInactive() performs a soft delete by toggling the inactive flag and saving.
 - DeleteRecord() permanently removes the TripLog2 from the store.
 
 PERFORMANCE & SAFETY
 ---------------------
 - Unit strings are cached in an array to avoid repeated preference lookups.
 - Helper functions guard against negative distances and fuel calculations.
 - Array index access uses a safe helper to prevent out-of-bounds errors.
 
 UI ASSUMPTIONS
 --------------
 - Custom subviews like CardView, SectionText, and LabelData* are assumed to be present in the
   project and are used for consistent styling and layout.
 */

import SwiftUI
import SwiftData
#if os(iOS)
import UIKit
#elseif os(macOS)
import AppKit
#endif

/// A SwiftUI view for viewing and editing a single `TripLog2` record.
///
/// This view maintains an internal editing state that toggles between a read-only
/// details presentation and a comprehensive editing form. It also coordinates related
/// `FuelLog1` records and updates `Vehicle8` mileage/hours as needed.
///
/// Dependencies:
/// - `SwiftData` for persistence via `@Environment(\.modelContext)`
/// - `Functions` and `PrefsFunctions` for formatting, unit handling, and lookups
/// - Custom UI components (e.g., `CardView`, `SectionText`, `LabelData*`)
///
/// Behavior highlights:
/// - Supports up to six enroute fuel stops with optional linked `FuelLog1` entries.
/// - Computes trip statistics and vehicle totals for the details view.
/// - Provides soft-delete (inactive) and hard-delete (permanent) actions.
struct EditTripLog: View {
	@State private var dataSet: TripLog2
	@Environment(\.modelContext) var modelContext
	@Environment(\.dismiss) private var dismiss
	@Environment(\.colorScheme) private var colorScheme
    @AppStorage("showInactiveVehicles") private var showInactiveVehicles: Bool = false
	let functions: Functions = Functions()
	let prefsFunc: PrefsFunctions = PrefsFunctions()

	// Cache settings (units) once; keep access helper simple and safe.
	@State private var units: [String] = Array(repeating: "", count: 13)
	private func unit(_ index: Int) -> String {
		units.indices.contains(index) ? units[index] : ""
	}
	
	@State private var isPresentingConfirm: Bool = false /// for confirmation dialog
	@State private var isEditing: Bool = false
	/// Where to scroll once when the form opens (from the active-travel bar).
	@State private var scrollTargetOnOpen: TripFormTarget?
	/// Diverts Save into a rename-cascade confirmation when `logName` changed and
	/// attachments are linked to it by name — see hasLinkedRecords/renameLinkedRecords.
	@State private var showingRenameChoice: Bool = false
	
	@State private var inactive: Bool = false
	@State private var vehicleId: String = ""
	@State private var logName: String = ""
	@State private var tripNotes: String = ""
	@State private var createdAt: Date = Date()
	@State private var updatedAt: Date = Date()
	@State private var tripDateTimeStart: Date = Date()
	@State private var tripDateTimeEnd: Date = Date()
	@State private var odometerStart: Double = 0
	@State private var odometerEnd: Double = 0
	@State private var engHoursStart: Float = 0.0
	@State private var engHoursEnd: Float = 0.0
	@State private var fuelQuantityStart: Float = 0.0
	@State private var fuelQuantityEnd: Float = 0.0
	@State private var fuelConsumed: Float = 0.0
	@State private var fuelLevelStart1: Float = 1.0
	@State private var fuelLevelEnd1: Float = 1.0
	@State private var fuelLevelStart: String = "Full"
	@State private var fuelLevelEnd: String = "Full"
	// Per-tank trip-level fuel state, multi-tank aircraft only — see TripLog2 and
	// vehicleFuelTankCount/tank binding helpers below.
	@State private var fuelTank1LevelStart1: Float = 0
	@State private var fuelTank2LevelStart1: Float = 0
	@State private var fuelTank3LevelStart1: Float = 0
	@State private var fuelTank4LevelStart1: Float = 0
	@State private var fuelTank5LevelStart1: Float = 0
	@State private var fuelTank6LevelStart1: Float = 0
	@State private var fuelTank1QuantityStart: Float = 0
	@State private var fuelTank2QuantityStart: Float = 0
	@State private var fuelTank3QuantityStart: Float = 0
	@State private var fuelTank4QuantityStart: Float = 0
	@State private var fuelTank5QuantityStart: Float = 0
	@State private var fuelTank6QuantityStart: Float = 0
	@State private var fuelTank1LevelEnd1: Float = 0
	@State private var fuelTank2LevelEnd1: Float = 0
	@State private var fuelTank3LevelEnd1: Float = 0
	@State private var fuelTank4LevelEnd1: Float = 0
	@State private var fuelTank5LevelEnd1: Float = 0
	@State private var fuelTank6LevelEnd1: Float = 0
	// Per-engine tach time at departure/arrival — see TripLog2.engineTachStart/End and
	// tachBinding(_:_:) below.
	@State private var engineTachStart: [Float] = Array(repeating: 0, count: 6)
	@State private var engineTachEnd: [Float] = Array(repeating: 0, count: 6)
	@State private var fuelTank1QuantityEnd: Float = 0
	@State private var fuelTank2QuantityEnd: Float = 0
	@State private var fuelTank3QuantityEnd: Float = 0
	@State private var fuelTank4QuantityEnd: Float = 0
	@State private var fuelTank5QuantityEnd: Float = 0
	@State private var fuelTank6QuantityEnd: Float = 0
	@State private var defLevel1: Float = 0.0
	@State private var defLevelFraction: String = ""
	@State private var defLevelEnd1: Float = 0.0
	@State private var defLevelEndFraction: String = ""
	@State private var defQuantityStart: Float = 0.0
	@State private var defQuantityEnd: Float = 0.0
	@State private var fuelAdded1Log: String = ""
	@State private var fuelAdded1: Float = 0.0
	@State private var fuelAdded2Log: String = ""
	@State private var fuelAdded2: Float = 0.0
	@State private var fuelAdded3Log: String = ""
	@State private var fuelAdded3: Float = 0.0
	@State private var fuelAdded4Log: String = ""
	@State private var fuelAdded4: Float = 0.0
	@State private var fuelAdded5Log: String = ""
	@State private var fuelAdded5: Float = 0.0
	@State private var fuelAdded6Log: String = ""
	@State private var fuelAdded6: Float = 0.0
	@State private var locationStart: String = ""
	@State private var locationEnd: String = ""
	@State private var locationStartLat: Double?
	@State private var locationStartLon: Double?
	@State private var locationEndLat: Double?
	@State private var locationEndLon: Double?
	@State private var vehicleTowed: Bool = false
	@State private var vehicleIdTowed: String = ""
	@State private var image1: Data?
	@State private var image2: Data?
	@State private var image3: Data?
	@State private var image1Description: String = ""
	@State private var image2Description: String = ""
	@State private var image3Description: String = ""

	// vehicle stats (centralized via VehicleDetails)
	@State private var vehicleDetails: VehicleDetails? = nil
	/// This vehicle's `ComponentTimes` engine rows — see EditFuelLog.swift's identical
	/// property for the full explanation. Aviation only; empty on land/marine.
	@State private var engineComponents: [ComponentTimes] = []
	
	// create fuel log controls for up to 6 stops
	@State private var createFuelLog1: Bool = false
	@State private var fuelPrice1: Float = 0.0
	@State private var fuelOdometer1: Float = 0.0
	@State private var fuelEngHours1: Float = 0.0
	@State private var fuelLocation1: String = ""
	@State private var fuelLocationLat1: Double?
	@State private var fuelLocationLon1: Double?
	@State private var oilAdded1: Float = 0.0
	// Multi-tank/fluids-added scheme (AeroTrax), stop 1 — see LabelDataTextview_Numberpad_Fuel
	// tankAdded/engineOilAdded and applyTankAndFluidsAdded above.
	@State private var stopTankAdded1: [Float] = Array(repeating: 0, count: 6)
	@State private var stopEngineOilAdded1: [Float] = Array(repeating: 0, count: 6)
	@State private var stopDeiceFluidAdded1: Float = 0.0
	@State private var stopHydraulicFluidAdded1: Float = 0.0
	@State private var stopBrakeFluidAdded1: Float = 0.0
	@State private var stopEngineTach1: [Float] = Array(repeating: 0, count: 6)
	@State private var defAdded1: Float = 0.0
	@State private var oilChecked1: Bool = false
	@State private var engineCoolantChecked1: Bool = false
	@State private var secondaryCoolantChecked1: Bool = false
	@State private var powerSteeringChecked1: Bool = false
	@State private var brakeFluidChecked1: Bool = false
	@State private var transmissionFluidChecked1: Bool = false
	@State private var rearAxleChecked1: Bool = false
	@State private var frontAxleChecked1: Bool = false
	@State private var fuelWaterSeparatorChecked1: Bool = false
	@State private var airSystemWaterBleedChecked1: Bool = false
	/// Aviation/marine fluid checks for this stop — see FluidCheckList in 11 Enums.swift.
	@State private var checkedFluidItems1: Set<String> = []
	@State private var stickDepth1: [Float] = StickDepths.empty
	@State private var createFuelLog2: Bool = false
	@State private var fuelNotes1: String = ""
	@State private var fuelPrice2: Float = 0.0
	@State private var fuelOdometer2: Float = 0.0
	@State private var fuelEngHours2: Float = 0.0
	@State private var fuelLocation2: String = ""
	@State private var fuelLocationLat2: Double?
	@State private var fuelLocationLon2: Double?
	@State private var oilAdded2: Float = 0.0
	@State private var stopTankAdded2: [Float] = Array(repeating: 0, count: 6)
	@State private var stopEngineOilAdded2: [Float] = Array(repeating: 0, count: 6)
	@State private var stopDeiceFluidAdded2: Float = 0.0
	@State private var stopHydraulicFluidAdded2: Float = 0.0
	@State private var stopBrakeFluidAdded2: Float = 0.0
	@State private var stopEngineTach2: [Float] = Array(repeating: 0, count: 6)
	@State private var defAdded2: Float = 0.0
	@State private var oilChecked2: Bool = false
	@State private var engineCoolantChecked2: Bool = false
	@State private var secondaryCoolantChecked2: Bool = false
	@State private var powerSteeringChecked2: Bool = false
	@State private var brakeFluidChecked2: Bool = false
	@State private var transmissionFluidChecked2: Bool = false
	@State private var rearAxleChecked2: Bool = false
	@State private var frontAxleChecked2: Bool = false
	@State private var fuelWaterSeparatorChecked2: Bool = false
	@State private var airSystemWaterBleedChecked2: Bool = false
	@State private var checkedFluidItems2: Set<String> = []
	@State private var stickDepth2: [Float] = StickDepths.empty
	@State private var fuelNotes2: String = ""
	@State private var createFuelLog3: Bool = false
	@State private var fuelPrice3: Float = 0.0
	@State private var fuelOdometer3: Float = 0.0
	@State private var fuelEngHours3: Float = 0.0
	@State private var fuelLocation3: String = ""
	@State private var fuelLocationLat3: Double?
	@State private var fuelLocationLon3: Double?
	@State private var oilAdded3: Float = 0.0
	@State private var stopTankAdded3: [Float] = Array(repeating: 0, count: 6)
	@State private var stopEngineOilAdded3: [Float] = Array(repeating: 0, count: 6)
	@State private var stopDeiceFluidAdded3: Float = 0.0
	@State private var stopHydraulicFluidAdded3: Float = 0.0
	@State private var stopBrakeFluidAdded3: Float = 0.0
	@State private var stopEngineTach3: [Float] = Array(repeating: 0, count: 6)
	@State private var defAdded3: Float = 0.0
	@State private var oilChecked3: Bool = false
	@State private var engineCoolantChecked3: Bool = false
	@State private var secondaryCoolantChecked3: Bool = false
	@State private var powerSteeringChecked3: Bool = false
	@State private var brakeFluidChecked3: Bool = false
	@State private var transmissionFluidChecked3: Bool = false
	@State private var rearAxleChecked3: Bool = false
	@State private var frontAxleChecked3: Bool = false
	@State private var fuelWaterSeparatorChecked3: Bool = false
	@State private var airSystemWaterBleedChecked3: Bool = false
	@State private var checkedFluidItems3: Set<String> = []
	@State private var stickDepth3: [Float] = StickDepths.empty
	@State private var fuelNotes3: String = ""
	@State private var createFuelLog4: Bool = false
	@State private var fuelPrice4: Float = 0.0
	@State private var fuelOdometer4: Float = 0.0
	@State private var fuelEngHours4: Float = 0.0
	@State private var fuelLocation4: String = ""
	@State private var fuelLocationLat4: Double?
	@State private var fuelLocationLon4: Double?
	@State private var oilAdded4: Float = 0.0
	@State private var stopTankAdded4: [Float] = Array(repeating: 0, count: 6)
	@State private var stopEngineOilAdded4: [Float] = Array(repeating: 0, count: 6)
	@State private var stopDeiceFluidAdded4: Float = 0.0
	@State private var stopHydraulicFluidAdded4: Float = 0.0
	@State private var stopBrakeFluidAdded4: Float = 0.0
	@State private var stopEngineTach4: [Float] = Array(repeating: 0, count: 6)
	@State private var defAdded4: Float = 0.0
	@State private var oilChecked4: Bool = false
	@State private var engineCoolantChecked4: Bool = false
	@State private var secondaryCoolantChecked4: Bool = false
	@State private var powerSteeringChecked4: Bool = false
	@State private var brakeFluidChecked4: Bool = false
	@State private var transmissionFluidChecked4: Bool = false
	@State private var rearAxleChecked4: Bool = false
	@State private var frontAxleChecked4: Bool = false
	@State private var fuelWaterSeparatorChecked4: Bool = false
	@State private var airSystemWaterBleedChecked4: Bool = false
	@State private var checkedFluidItems4: Set<String> = []
	@State private var stickDepth4: [Float] = StickDepths.empty
	@State private var fuelNotes4: String = ""
	@State private var createFuelLog5: Bool = false
	@State private var fuelPrice5: Float = 0.0
	@State private var fuelOdometer5: Float = 0.0
	@State private var fuelEngHours5: Float = 0.0
	@State private var fuelLocation5: String = ""
	@State private var fuelLocationLat5: Double?
	@State private var fuelLocationLon5: Double?
	@State private var oilAdded5: Float = 0.0
	@State private var stopTankAdded5: [Float] = Array(repeating: 0, count: 6)
	@State private var stopEngineOilAdded5: [Float] = Array(repeating: 0, count: 6)
	@State private var stopDeiceFluidAdded5: Float = 0.0
	@State private var stopHydraulicFluidAdded5: Float = 0.0
	@State private var stopBrakeFluidAdded5: Float = 0.0
	@State private var stopEngineTach5: [Float] = Array(repeating: 0, count: 6)
	@State private var defAdded5: Float = 0.0
	@State private var oilChecked5: Bool = false
	@State private var engineCoolantChecked5: Bool = false
	@State private var secondaryCoolantChecked5: Bool = false
	@State private var powerSteeringChecked5: Bool = false
	@State private var brakeFluidChecked5: Bool = false
	@State private var transmissionFluidChecked5: Bool = false
	@State private var rearAxleChecked5: Bool = false
	@State private var frontAxleChecked5: Bool = false
	@State private var fuelWaterSeparatorChecked5: Bool = false
	@State private var airSystemWaterBleedChecked5: Bool = false
	@State private var checkedFluidItems5: Set<String> = []
	@State private var stickDepth5: [Float] = StickDepths.empty
	@State private var fuelNotes5: String = ""
	@State private var createFuelLog6: Bool = false
	@State private var fuelPrice6: Float = 0.0
	@State private var fuelOdometer6: Float = 0.0
	@State private var fuelEngHours6: Float = 0.0
	@State private var fuelLocation6: String = ""
	@State private var fuelLocationLat6: Double?
	@State private var fuelLocationLon6: Double?
	@State private var oilAdded6: Float = 0.0
	@State private var stopTankAdded6: [Float] = Array(repeating: 0, count: 6)
	@State private var stopEngineOilAdded6: [Float] = Array(repeating: 0, count: 6)
	@State private var stopDeiceFluidAdded6: Float = 0.0
	@State private var stopHydraulicFluidAdded6: Float = 0.0
	@State private var stopBrakeFluidAdded6: Float = 0.0
	@State private var stopEngineTach6: [Float] = Array(repeating: 0, count: 6)
	@State private var defAdded6: Float = 0.0
	@State private var oilChecked6: Bool = false
	@State private var engineCoolantChecked6: Bool = false
	@State private var secondaryCoolantChecked6: Bool = false
	@State private var powerSteeringChecked6: Bool = false
	@State private var brakeFluidChecked6: Bool = false
	@State private var transmissionFluidChecked6: Bool = false
	@State private var rearAxleChecked6: Bool = false
	@State private var frontAxleChecked6: Bool = false
	@State private var fuelWaterSeparatorChecked6: Bool = false
	@State private var airSystemWaterBleedChecked6: Bool = false
	@State private var checkedFluidItems6: Set<String> = []
	@State private var stickDepth6: [Float] = StickDepths.empty
	@State private var fuelNotes6: String = ""
	@State private var fuelDateTime1: Date = Date()
	@State private var fuelDateTime2: Date = Date()
	@State private var fuelDateTime3: Date = Date()
	@State private var fuelDateTime4: Date = Date()
	@State private var fuelDateTime5: Date = Date()
	@State private var fuelDateTime6: Date = Date()
	@State private var fuelExitTime1: Date = Date()
	@State private var fuelExitTime2: Date = Date()
	@State private var fuelExitTime3: Date = Date()
	@State private var fuelExitTime4: Date = Date()
	@State private var fuelExitTime5: Date = Date()
	@State private var fuelExitTime6: Date = Date()
	@State private var stopReason1: String = ""
	@State private var stopReason2: String = ""
	@State private var stopReason3: String = ""
	@State private var stopReason4: String = ""
	@State private var stopReason5: String = ""
	@State private var stopReason6: String = ""
	@State private var stopComment1: String = ""
	@State private var stopComment2: String = ""
	@State private var stopComment3: String = ""
	@State private var stopComment4: String = ""
	@State private var stopComment5: String = ""
	@State private var stopComment6: String = ""
	@State private var fuelStop1Image1: Data?
	@State private var fuelStop1Image2: Data?
	@State private var fuelStop1Image3: Data?
	@State private var fuelStop2Image1: Data?
	@State private var fuelStop2Image2: Data?
	@State private var fuelStop2Image3: Data?
	@State private var fuelStop3Image1: Data?
	@State private var fuelStop3Image2: Data?
	@State private var fuelStop3Image3: Data?
	@State private var fuelStop4Image1: Data?
	@State private var fuelStop4Image2: Data?
	@State private var fuelStop4Image3: Data?
	@State private var fuelStop5Image1: Data?
	@State private var fuelStop5Image2: Data?
	@State private var fuelStop5Image3: Data?
	@State private var fuelStop6Image1: Data?
	@State private var fuelStop6Image2: Data?
	@State private var fuelStop6Image3: Data?

	// Fuel-log levels and fuel type captured per enroute stop. These are stored on the
	// linked FuelLog1 record rather than on TripLog2.
	@State private var stopFuelLevelStart1: Float = 0.25
	@State private var stopFuelLevelEnd1: Float = 1.0
	@State private var stopDefLevel1: Float = 0.0
	@State private var stopFuelType1: String = ""
	@State private var stopFuelLevelStart2: Float = 0.25
	@State private var stopFuelLevelEnd2: Float = 1.0
	@State private var stopDefLevel2: Float = 0.0
	@State private var stopFuelType2: String = ""
	@State private var stopFuelLevelStart3: Float = 0.25
	@State private var stopFuelLevelEnd3: Float = 1.0
	@State private var stopDefLevel3: Float = 0.0
	@State private var stopFuelType3: String = ""
	@State private var stopFuelLevelStart4: Float = 0.25
	@State private var stopFuelLevelEnd4: Float = 1.0
	@State private var stopDefLevel4: Float = 0.0
	@State private var stopFuelType4: String = ""
	@State private var stopFuelLevelStart5: Float = 0.25
	@State private var stopFuelLevelEnd5: Float = 1.0
	@State private var stopDefLevel5: Float = 0.0
	@State private var stopFuelType5: String = ""
	@State private var stopFuelLevelStart6: Float = 0.25
	@State private var stopFuelLevelEnd6: Float = 1.0
	@State private var stopDefLevel6: Float = 0.0
	@State private var stopFuelType6: String = ""
	// Actual fuel/DEF quantities per stop, stored on the linked FuelLog1 alongside the fractions.
	@State private var stopFuelQtyStart1: Float = 0.0
	@State private var stopFuelQtyEnd1: Float = 0.0
	@State private var stopDefQty1: Float = 0.0
	@State private var stopFuelQtyStart2: Float = 0.0
	@State private var stopFuelQtyEnd2: Float = 0.0
	@State private var stopDefQty2: Float = 0.0
	@State private var stopFuelQtyStart3: Float = 0.0
	@State private var stopFuelQtyEnd3: Float = 0.0
	@State private var stopDefQty3: Float = 0.0
	@State private var stopFuelQtyStart4: Float = 0.0
	@State private var stopFuelQtyEnd4: Float = 0.0
	@State private var stopDefQty4: Float = 0.0
	@State private var stopFuelQtyStart5: Float = 0.0
	@State private var stopFuelQtyEnd5: Float = 0.0
	@State private var stopDefQty5: Float = 0.0
	@State private var stopFuelQtyStart6: Float = 0.0
	@State private var stopFuelQtyEnd6: Float = 0.0
	@State private var stopDefQty6: Float = 0.0
	// DEF level before adding any, per stop. stopDefLevel/stopDefQty above are after adding.
	@State private var stopDefLevelStart1: Float = 0.0
	@State private var stopDefQtyStart1: Float = 0.0
	@State private var stopDefLevelStart2: Float = 0.0
	@State private var stopDefQtyStart2: Float = 0.0
	@State private var stopDefLevelStart3: Float = 0.0
	@State private var stopDefQtyStart3: Float = 0.0
	@State private var stopDefLevelStart4: Float = 0.0
	@State private var stopDefQtyStart4: Float = 0.0
	@State private var stopDefLevelStart5: Float = 0.0
	@State private var stopDefQtyStart5: Float = 0.0
	@State private var stopDefLevelStart6: Float = 0.0
	@State private var stopDefQtyStart6: Float = 0.0
	// Price per unit of DEF added at each stop, stored on the linked FuelLog1.
	@State private var stopDefPrice1: Float = 0.0
	@State private var stopDefPrice2: Float = 0.0
	@State private var stopDefPrice3: Float = 0.0
	@State private var stopDefPrice4: Float = 0.0
	@State private var stopDefPrice5: Float = 0.0
	@State private var stopDefPrice6: Float = 0.0

	// Fluid checks recorded at travel start and travel end
	@State private var startOilChecked: Bool = false
	@State private var startEngineCoolantChecked: Bool = false
	@State private var startSecondaryCoolantChecked: Bool = false
	@State private var startPowerSteeringChecked: Bool = false
	@State private var startBrakeFluidChecked: Bool = false
	@State private var startTransmissionFluidChecked: Bool = false
	@State private var startRearAxleChecked: Bool = false
	@State private var startFrontAxleChecked: Bool = false
	@State private var startFuelWaterSeparatorChecked: Bool = false
	@State private var startAirSystemWaterBleedChecked: Bool = false
	/// Aviation/marine fluid checks at travel start/end — see FluidCheckList in 11 Enums.swift.
	@State private var startCheckedFluidItems: Set<String> = []
	@State private var startStickDepth: [Float] = StickDepths.empty
	@State private var endOilChecked: Bool = false
	@State private var endEngineCoolantChecked: Bool = false
	@State private var endSecondaryCoolantChecked: Bool = false
	@State private var endPowerSteeringChecked: Bool = false
	@State private var endBrakeFluidChecked: Bool = false
	@State private var endTransmissionFluidChecked: Bool = false
	@State private var endRearAxleChecked: Bool = false
	@State private var endFrontAxleChecked: Bool = false
	@State private var endFuelWaterSeparatorChecked: Bool = false
	@State private var endAirSystemWaterBleedChecked: Bool = false
	@State private var endCheckedFluidItems: Set<String> = []
	@State private var endStickDepth: [Float] = StickDepths.empty
	@State private var showStartFluidChecks: Bool = false
	@State private var showEndFluidChecks: Bool = false

	// New: ModelPicker selections
	@State private var selectedVehicle: Vehicle8? = nil
	@State private var showingQuickAddVehicle: Bool = false
	@State private var selectedTowedVehicle: Vehicle8? = nil
	@State private var tripGroup: String = ""
	@State private var availableGroups: [String] = []
	@State private var availableFuelLogs: [FuelLogChoice] = []
	/// Name to give the new fuel log each enroute stop creates (blank = travel log name).
	@State private var stopFuelLogNames: [Int: String] = [:]
	/// Fleet card and discounted per-unit price for each enroute stop, keyed by stop number.
	@State private var stopFleetCards: [Int: String] = [:]
	/// Stops whose Arrive time the user set by hand, and stops already seeded this session —
	/// either way the seed from Departure must never run again and overwrite the time.
	@State private var stopTimeTouched: Set<Int> = []
	@State private var seededStops: Set<Int> = []
	@State private var stopDiscountPrices: [Int: Float] = [:]
	@State private var fleetCardChoices: [String] = FleetCards.defaults
	/// Stops the user explicitly set back to "New Log", so saving must not re-attach the
	/// record they just unlinked by matching on odometer.
	@State private var stopsForcedNew: Set<Int> = []
	@State private var tripGroupSelection: String = "__none__"
	// Overnight stay (lodging/camping) at travel end — see TripLog2.overnightStayType.
	@State private var overnightStayType: String = ""
	@State private var overnightStaySelection: String = "__none__"
	@State private var availableStayTypes: [String] = ["Hotel", "Campground"]
	@State private var overnightStayName: String = ""
	@State private var overnightNameSelection: String = "__none__"
	@State private var availableStayNames: [String] = []
	@State private var overnightStayNotes: String = ""
	@State private var overnightNights: Int = 0
	@State private var overnightCostPerNight: Float = 0.0

	/// Initializes the editor with an existing `TripLog2` record.
	/// - Parameters:
	///   - dataSet: The `TripLog2` model to present.
	///   - startEditing: If `true`, the view opens directly in editing mode.
	///
	/// The initializer seeds local `@State` mirrors from the provided model and optionally
	/// starts the view in edit mode to streamline inline editing workflows.
	init(dataSet: TripLog2, startEditing: Bool = false, scrollTo: TripFormTarget? = nil) {
		self.dataSet = dataSet
		self._scrollTargetOnOpen = State(initialValue: scrollTo)
		vehicleId = dataSet.vehicleId
		
		self._inactive = State.init(initialValue: dataSet.inactive)
		self._vehicleId = State.init(initialValue: dataSet.vehicleId)
		self._logName = State.init(initialValue: dataSet.logName)
		self._tripNotes = State.init(initialValue: dataSet.tripNotes)
		self._createdAt = State.init(initialValue: dataSet.createdAt)
		self._updatedAt = State.init(initialValue: dataSet.updatedAt)
		self._tripDateTimeStart = State.init(initialValue: dataSet.tripDateTimeStart)
		self._tripDateTimeEnd = State.init(initialValue: dataSet.tripDateTimeEnd)
		self._odometerStart = State.init(initialValue: dataSet.odometerStartValue)
		self._odometerEnd = State.init(initialValue: dataSet.odometerEndValue)
		self._engHoursStart = State.init(initialValue: dataSet.engHoursStart)
		self._engHoursEnd = State.init(initialValue: dataSet.engHoursEnd)
		self._fuelQuantityStart = State.init(initialValue: dataSet.fuelQuantityStart)
		self._fuelQuantityEnd = State.init(initialValue: dataSet.fuelQuantityEnd)
		self._fuelConsumed = State.init(initialValue: dataSet.fuelConsumed)
		self._fuelLevelStart1 = State.init(initialValue: dataSet.fuelLevelStart1)
		self._fuelLevelEnd1 = State.init(initialValue: dataSet.fuelLevelEnd1)
		self._fuelLevelStart = State.init(initialValue: dataSet.fuelLevelStart)
		self._fuelLevelEnd = State.init(initialValue: dataSet.fuelLevelEnd)
		self._fuelTank1LevelStart1 = State.init(initialValue: dataSet.fuelTank1LevelStart1)
		self._fuelTank2LevelStart1 = State.init(initialValue: dataSet.fuelTank2LevelStart1)
		self._fuelTank3LevelStart1 = State.init(initialValue: dataSet.fuelTank3LevelStart1)
		self._fuelTank4LevelStart1 = State.init(initialValue: dataSet.fuelTank4LevelStart1)
		self._fuelTank5LevelStart1 = State.init(initialValue: dataSet.fuelTank5LevelStart1)
		self._fuelTank6LevelStart1 = State.init(initialValue: dataSet.fuelTank6LevelStart1)
		self._fuelTank1QuantityStart = State.init(initialValue: dataSet.fuelTank1QuantityStart)
		self._fuelTank2QuantityStart = State.init(initialValue: dataSet.fuelTank2QuantityStart)
		self._fuelTank3QuantityStart = State.init(initialValue: dataSet.fuelTank3QuantityStart)
		self._fuelTank4QuantityStart = State.init(initialValue: dataSet.fuelTank4QuantityStart)
		self._fuelTank5QuantityStart = State.init(initialValue: dataSet.fuelTank5QuantityStart)
		self._fuelTank6QuantityStart = State.init(initialValue: dataSet.fuelTank6QuantityStart)
		self._fuelTank1LevelEnd1 = State.init(initialValue: dataSet.fuelTank1LevelEnd1)
		self._fuelTank2LevelEnd1 = State.init(initialValue: dataSet.fuelTank2LevelEnd1)
		self._fuelTank3LevelEnd1 = State.init(initialValue: dataSet.fuelTank3LevelEnd1)
		self._fuelTank4LevelEnd1 = State.init(initialValue: dataSet.fuelTank4LevelEnd1)
		self._fuelTank5LevelEnd1 = State.init(initialValue: dataSet.fuelTank5LevelEnd1)
		self._fuelTank6LevelEnd1 = State.init(initialValue: dataSet.fuelTank6LevelEnd1)
		self._fuelTank1QuantityEnd = State.init(initialValue: dataSet.fuelTank1QuantityEnd)
		self._fuelTank2QuantityEnd = State.init(initialValue: dataSet.fuelTank2QuantityEnd)
		self._fuelTank3QuantityEnd = State.init(initialValue: dataSet.fuelTank3QuantityEnd)
		self._fuelTank4QuantityEnd = State.init(initialValue: dataSet.fuelTank4QuantityEnd)
		self._fuelTank5QuantityEnd = State.init(initialValue: dataSet.fuelTank5QuantityEnd)
		self._fuelTank6QuantityEnd = State.init(initialValue: dataSet.fuelTank6QuantityEnd)
		self._engineTachStart = State.init(initialValue: dataSet.engineTachStart)
		self._engineTachEnd = State.init(initialValue: dataSet.engineTachEnd)
		self._defLevel1 = State.init(initialValue: dataSet.defLevel1)
		self._defLevelFraction = State.init(initialValue: dataSet.defLevelFraction)
		self._defLevelEnd1 = State.init(initialValue: dataSet.defLevelEnd1)
		self._defLevelEndFraction = State.init(initialValue: dataSet.defLevelEndFraction)
		self._defQuantityStart = State.init(initialValue: dataSet.defQuantityStart)
		self._defQuantityEnd = State.init(initialValue: dataSet.defQuantityEnd)
		self._fuelAdded1Log = State.init(initialValue: dataSet.fuelAdded1Log)
		self._fuelAdded1 = State.init(initialValue: dataSet.fuelAdded1)
		self._fuelAdded2Log = State.init(initialValue: dataSet.fuelAdded2Log)
		self._fuelAdded2 = State.init(initialValue: dataSet.fuelAdded2)
		self._fuelAdded3Log = State.init(initialValue: dataSet.fuelAdded3Log)
		self._fuelAdded3 = State.init(initialValue: dataSet.fuelAdded3)
		self._fuelAdded4Log = State.init(initialValue: dataSet.fuelAdded4Log)
		self._fuelAdded4 = State.init(initialValue: dataSet.fuelAdded4)
		self._fuelAdded5Log = State.init(initialValue: dataSet.fuelAdded5Log)
		self._fuelAdded5 = State.init(initialValue: dataSet.fuelAdded5)
		self._fuelAdded6Log = State.init(initialValue: dataSet.fuelAdded6Log)
		self._fuelAdded6 = State.init(initialValue: dataSet.fuelAdded6)
		self._locationStart = State.init(initialValue: dataSet.locationStart)
		self._locationEnd = State.init(initialValue: dataSet.locationEnd)
		self._locationStartLat = State.init(initialValue: dataSet.locationStartLat)
		self._locationStartLon = State.init(initialValue: dataSet.locationStartLon)
		self._locationEndLat = State.init(initialValue: dataSet.locationEndLat)
		self._locationEndLon = State.init(initialValue: dataSet.locationEndLon)
		self._vehicleTowed = State.init(initialValue: dataSet.vehicleTowed)
		self._vehicleIdTowed = State.init(initialValue: dataSet.vehicleIdTowed)
		self._image1 = State.init(initialValue: dataSet.image1)
		self._image2 = State.init(initialValue: dataSet.image2)
		self._image3 = State.init(initialValue: dataSet.image3)
		self._image1Description = State.init(initialValue: dataSet.image1Description)
		self._image2Description = State.init(initialValue: dataSet.image2Description)
		self._image3Description = State.init(initialValue: dataSet.image3Description)
		// A stop with no recorded entry time is treated as starting now. An entry time with
		// no exit time means no departure was logged, so exit starts out matching entry —
		// for a new stop that makes both "now", and it never reads as a bogus stop duration.
		let stopStart1 = dataSet.fuelDateTime1 ?? Date()
		let stopStart2 = dataSet.fuelDateTime2 ?? Date()
		let stopStart3 = dataSet.fuelDateTime3 ?? Date()
		let stopStart4 = dataSet.fuelDateTime4 ?? Date()
		let stopStart5 = dataSet.fuelDateTime5 ?? Date()
		let stopStart6 = dataSet.fuelDateTime6 ?? Date()
		self._fuelDateTime1 = State.init(initialValue: stopStart1)
		self._fuelDateTime2 = State.init(initialValue: stopStart2)
		self._fuelDateTime3 = State.init(initialValue: stopStart3)
		self._fuelDateTime4 = State.init(initialValue: stopStart4)
		self._fuelDateTime5 = State.init(initialValue: stopStart5)
		self._fuelDateTime6 = State.init(initialValue: stopStart6)
		self._fuelExitTime1 = State.init(initialValue: dataSet.fuelExitTime1 ?? stopStart1)
		self._fuelExitTime2 = State.init(initialValue: dataSet.fuelExitTime2 ?? stopStart2)
		self._fuelExitTime3 = State.init(initialValue: dataSet.fuelExitTime3 ?? stopStart3)
		self._fuelExitTime4 = State.init(initialValue: dataSet.fuelExitTime4 ?? stopStart4)
		self._fuelExitTime5 = State.init(initialValue: dataSet.fuelExitTime5 ?? stopStart5)
		self._fuelExitTime6 = State.init(initialValue: dataSet.fuelExitTime6 ?? stopStart6)
		self._stopReason1 = State.init(initialValue: dataSet.stopReason1)
		self._stopReason2 = State.init(initialValue: dataSet.stopReason2)
		self._stopReason3 = State.init(initialValue: dataSet.stopReason3)
		self._stopReason4 = State.init(initialValue: dataSet.stopReason4)
		self._stopReason5 = State.init(initialValue: dataSet.stopReason5)
		self._stopReason6 = State.init(initialValue: dataSet.stopReason6)
		self._stopComment1 = State.init(initialValue: dataSet.stopComment1)
		self._stopComment2 = State.init(initialValue: dataSet.stopComment2)
		self._stopComment3 = State.init(initialValue: dataSet.stopComment3)
		self._stopComment4 = State.init(initialValue: dataSet.stopComment4)
		self._stopComment5 = State.init(initialValue: dataSet.stopComment5)
		self._stopComment6 = State.init(initialValue: dataSet.stopComment6)
		self._fuelLocation1 = State.init(initialValue: dataSet.fuelLocation1)
		self._fuelLocation2 = State.init(initialValue: dataSet.fuelLocation2)
		self._fuelLocation3 = State.init(initialValue: dataSet.fuelLocation3)
		self._fuelLocation4 = State.init(initialValue: dataSet.fuelLocation4)
		self._fuelLocation5 = State.init(initialValue: dataSet.fuelLocation5)
		self._fuelLocation6 = State.init(initialValue: dataSet.fuelLocation6)
		self._fuelLocationLat1 = State.init(initialValue: dataSet.fuelLocationLat1)
		self._fuelLocationLon1 = State.init(initialValue: dataSet.fuelLocationLon1)
		self._fuelLocationLat2 = State.init(initialValue: dataSet.fuelLocationLat2)
		self._fuelLocationLon2 = State.init(initialValue: dataSet.fuelLocationLon2)
		self._fuelLocationLat3 = State.init(initialValue: dataSet.fuelLocationLat3)
		self._fuelLocationLon3 = State.init(initialValue: dataSet.fuelLocationLon3)
		self._fuelLocationLat4 = State.init(initialValue: dataSet.fuelLocationLat4)
		self._fuelLocationLon4 = State.init(initialValue: dataSet.fuelLocationLon4)
		self._fuelLocationLat5 = State.init(initialValue: dataSet.fuelLocationLat5)
		self._fuelLocationLon5 = State.init(initialValue: dataSet.fuelLocationLon5)
		self._fuelLocationLat6 = State.init(initialValue: dataSet.fuelLocationLat6)
		self._fuelLocationLon6 = State.init(initialValue: dataSet.fuelLocationLon6)
		self._fuelStop1Image1 = State.init(initialValue: dataSet.fuelStop1Image1)
		self._fuelStop1Image2 = State.init(initialValue: dataSet.fuelStop1Image2)
		self._fuelStop1Image3 = State.init(initialValue: dataSet.fuelStop1Image3)
		self._fuelStop2Image1 = State.init(initialValue: dataSet.fuelStop2Image1)
		self._fuelStop2Image2 = State.init(initialValue: dataSet.fuelStop2Image2)
		self._fuelStop2Image3 = State.init(initialValue: dataSet.fuelStop2Image3)
		self._fuelStop3Image1 = State.init(initialValue: dataSet.fuelStop3Image1)
		self._fuelStop3Image2 = State.init(initialValue: dataSet.fuelStop3Image2)
		self._fuelStop3Image3 = State.init(initialValue: dataSet.fuelStop3Image3)
		self._fuelStop4Image1 = State.init(initialValue: dataSet.fuelStop4Image1)
		self._fuelStop4Image2 = State.init(initialValue: dataSet.fuelStop4Image2)
		self._fuelStop4Image3 = State.init(initialValue: dataSet.fuelStop4Image3)
		self._fuelStop5Image1 = State.init(initialValue: dataSet.fuelStop5Image1)
		self._fuelStop5Image2 = State.init(initialValue: dataSet.fuelStop5Image2)
		self._fuelStop5Image3 = State.init(initialValue: dataSet.fuelStop5Image3)
		self._fuelStop6Image1 = State.init(initialValue: dataSet.fuelStop6Image1)
		self._fuelStop6Image2 = State.init(initialValue: dataSet.fuelStop6Image2)
		self._fuelStop6Image3 = State.init(initialValue: dataSet.fuelStop6Image3)
		self._startOilChecked = State.init(initialValue: dataSet.startOilChecked)
		self._startEngineCoolantChecked = State.init(initialValue: dataSet.startEngineCoolantChecked)
		self._startSecondaryCoolantChecked = State.init(initialValue: dataSet.startSecondaryCoolantChecked)
		self._startPowerSteeringChecked = State.init(initialValue: dataSet.startPowerSteeringChecked)
		self._startBrakeFluidChecked = State.init(initialValue: dataSet.startBrakeFluidChecked)
		self._startTransmissionFluidChecked = State.init(initialValue: dataSet.startTransmissionFluidChecked)
		self._startRearAxleChecked = State.init(initialValue: dataSet.startRearAxleChecked)
		self._startFrontAxleChecked = State.init(initialValue: dataSet.startFrontAxleChecked)
		self._startFuelWaterSeparatorChecked = State.init(initialValue: dataSet.startFuelWaterSeparatorChecked)
		self._startAirSystemWaterBleedChecked = State.init(initialValue: dataSet.startAirSystemWaterBleedChecked)
		self._startCheckedFluidItems = State.init(initialValue: FluidCheckList.unpack(dataSet.startCheckedFluidItemsPacked))
		self._startStickDepth = State.init(initialValue: StickDepths.unpack(dataSet.startStickDepthsPacked))
		self._endOilChecked = State.init(initialValue: dataSet.endOilChecked)
		self._endEngineCoolantChecked = State.init(initialValue: dataSet.endEngineCoolantChecked)
		self._endSecondaryCoolantChecked = State.init(initialValue: dataSet.endSecondaryCoolantChecked)
		self._endPowerSteeringChecked = State.init(initialValue: dataSet.endPowerSteeringChecked)
		self._endBrakeFluidChecked = State.init(initialValue: dataSet.endBrakeFluidChecked)
		self._endTransmissionFluidChecked = State.init(initialValue: dataSet.endTransmissionFluidChecked)
		self._endRearAxleChecked = State.init(initialValue: dataSet.endRearAxleChecked)
		self._endFrontAxleChecked = State.init(initialValue: dataSet.endFrontAxleChecked)
		self._endFuelWaterSeparatorChecked = State.init(initialValue: dataSet.endFuelWaterSeparatorChecked)
		self._endAirSystemWaterBleedChecked = State.init(initialValue: dataSet.endAirSystemWaterBleedChecked)
		self._endCheckedFluidItems = State.init(initialValue: FluidCheckList.unpack(dataSet.endCheckedFluidItemsPacked))
		self._endStickDepth = State.init(initialValue: StickDepths.unpack(dataSet.endStickDepthsPacked))
		let group = dataSet.tripGroup
		self._tripGroup = State(initialValue: group)
		self._tripGroupSelection = State(initialValue: group.isEmpty ? "__none__" : group)
		self._overnightStayType = State(initialValue: dataSet.overnightStayType)
		self._overnightStaySelection = State(initialValue: dataSet.overnightStayType.isEmpty ? "__none__" : dataSet.overnightStayType)
		self._overnightStayName = State(initialValue: dataSet.overnightStayName)
		self._overnightNameSelection = State(initialValue: dataSet.overnightStayName.isEmpty ? "__none__" : dataSet.overnightStayName)
		self._overnightStayNotes = State(initialValue: dataSet.overnightStayNotes)
		self._overnightNights = State(initialValue: dataSet.overnightNights)
		self._overnightCostPerNight = State(initialValue: dataSet.overnightCostPerNight)

		// Start in edit mode if requested
		self._isEditing = State(initialValue: startEditing)
	}
	
	// MARK: - Details section visibility
	// Card sections in Details mode are only rendered when at least one of their
	// fields holds data, so a section title never appears above an empty card.

	/// True when at least one enroute stop was recorded (fuel added or a stop reason).
	private var hasStopsEnroute: Bool {
		dataSet.fuelAdded1 > 0 || !stopReason1.isEmpty
			|| dataSet.fuelAdded2 > 0 || !stopReason2.isEmpty
			|| dataSet.fuelAdded3 > 0 || !stopReason3.isEmpty
			|| dataSet.fuelAdded4 > 0 || !stopReason4.isEmpty
			|| dataSet.fuelAdded5 > 0 || !stopReason5.isEmpty
			|| dataSet.fuelAdded6 > 0 || !stopReason6.isEmpty
	}

	/// True when at least one image is attached.
	private var hasGraphics: Bool {
		dataSet.image1 != nil || dataSet.image2 != nil || dataSet.image3 != nil
	}

	/// The main view body that switches between editing and details modes.
	///
	/// - Editing Mode: Presents interactive controls for all major trip fields, vehicle
	///   selection, enroute fuel entries, and image attachments.
	/// - Details Mode: Shows a read-only summary of the trip including computed statistics,
	///   totals, and any linked fuel and image information.
	var body: some View {
		// MARK: - Editing Mode UI
		if isEditing {
			ScrollViewReader { scrollProxy in
			ScrollView {
				CardView {
					VStack {
						SectionText(label: "GENERAL")
						
						LabeledContent {
							HStack {
							ModelPicker(
								selection: $selectedVehicle,
								title: Vertical.current.assetSingular,
								includeEmptyChoice: false,
								emptyChoiceLabel: "—",
								filter: showInactiveVehicles ? nil : #Predicate<Vehicle8> { $0.inactive == false },
								sort: [SortDescriptor(\.displayName, order: .forward)],
								labelProvider: { v in "\(v.year) \(v.displayName)"},
								thumbnailData: { $0.image1 }
							)
							.onChange(of: selectedVehicle) { oldVehicle, newVehicle in
								let name = newVehicle?.name ?? ""
								vehicleId = name
								dataSet.vehicleId = name
								refreshVehicleDetails()
								// Rescale the tanks only when the vehicle genuinely changed. Seeding this picker on
								// appear also fires this handler, and rescaling then would replace exact typed
								// quantities with their eighths equivalents.
								if let previous = oldVehicle, previous.name != name {
									recomputeFuelQuantities()
								}
								loadAvailableFuelLogs()
							}
							.fixedSize(horizontal: true, vertical: true)
							if Vertical.current.id == .aviation {
								Button {
									showingQuickAddVehicle = true
								} label: {
									Image(systemName: "plus.circle")
								}
								.buttonStyle(.borderless)
							}
							}
						} label: {
							Text(Vertical.current.assetSingular)
								.textLabelModified()
						}
						.sheet(isPresented: $showingQuickAddVehicle) {
							QuickAddVehicle(onCreate: { newVehicle in
								selectedVehicle = newVehicle
							})
						}

						HStack{LabelDataTextview(label: "Log Name", data: $logName, capitalizeWords: true)}
						LabeledContent {
							Picker("", selection: $tripGroupSelection) {
								Text("— No Group —").tag("__none__")
								ForEach(availableGroups, id: \.self) { grp in
									Text(grp).tag(grp)
								}
								Text("New Group...").tag("__new__")
							}
							.pickerStyle(.menu)
							.fixedSize()
							.onChange(of: tripGroupSelection) { _, newVal in
								if newVal == "__none__" {
									tripGroup = ""
								} else if newVal != "__new__" {
									tripGroup = newVal
								}
							}
						} label: {
							Text("Trip Group")
								.textLabelModified()
						}
						if tripGroupSelection == "__new__" {
							HStack{LabelDataTextview(label: "Group Name", data: $tripGroup, capitalizeWords: true)}
						}
						if Vertical.current.id != .aviation {
						HStack{LabelDataToggle(label: "Towed \(Vertical.current.assetSingular)", data: $vehicleTowed)}

						if vehicleTowed {
							// Replaced VehiclePickerTripLog_Towed with ModelPicker<Vehicle8>
							let current = vehicleId
							let towedFilter: Predicate<Vehicle8>? = {
									if current.isEmpty {
											return showInactiveVehicles ? nil : #Predicate<Vehicle8> { $0.inactive == false }
									} else {
											return showInactiveVehicles
											? #Predicate<Vehicle8> { $0.name != current }
											: #Predicate<Vehicle8> { $0.name != current && $0.inactive == false }
									}
							}()
							LabeledContent {
								ModelPicker(
									selection: $selectedTowedVehicle,
									title: "",
									includeEmptyChoice: true,
									emptyChoiceLabel: "—",
									autoSelectFirst: false,
									filter: towedFilter,
									sort: [SortDescriptor(\.name, order: .forward)],
									labelProvider: { $0.displayName },
									thumbnailData: { $0.image1 }
								)
								.onChange(of: selectedTowedVehicle) { _, newVehicle in
									let name = newVehicle?.name ?? ""
									vehicleIdTowed = name
									dataSet.vehicleIdTowed = name
								}
								.fixedSize(horizontal: true, vertical: true)
							} label: {
								Text("Towed \(Vertical.current.assetSingular)")
									.textLabelModified()
							}
							.frame(maxWidth: .infinity, alignment: .trailing)
							if selectedTowedVehicle != nil {
								Text("Towed to date: \(towedDistanceToDate(for: selectedTowedVehicle?.name ?? "", includeCurrentTrip: true).formatted()) \(unit(UnitIndex.distance))")
									.font(.caption2)
									.foregroundStyle(.secondary)
									.frame(maxWidth: .infinity, alignment: .trailing)
							}
						}
					}
					}
				}
				
				CardView {
					VStack {
						SectionBanner(label: Vertical.current.id == .aviation ? "DEPARTURE" : "TRAVEL START", color: .tripPhaseStart)
						HStack{LabelDataPicker_DateTime(label: "Depart                       ", data: $tripDateTimeStart)}
						HStack{LabelLocationTextview(label: "Location", data: $locationStart, latitude: $locationStartLat, longitude: $locationStartLon, coordinateLabel: "Departure Coordinates")}
						HStack{
							if Vertical.current.visibleFieldGroups.contains(.odometer) {
								LabelDataTextview_Numberpad_Double(label: Vertical.current.distanceMeterLabel, data: $odometerStart, fixedWidth: true)
							}
							LabelDataTextview_Numberpad_Float(label: Vertical.current.hoursMeterLabel, data: $engHoursStart, fixedWidth: true)
						}
						if Vertical.current.id == .aviation {
							ForEach(1...stopEngineCount, id: \.self) { engineNumber in
								HStack{LabelDataTextview_Numberpad_Float(label: "\(stopEngineNameShort(engineNumber)) Tach", data: tachBinding($engineTachStart, engineNumber), fixedWidth: true)}
							}
						}
						if vehicleFuelTankCount > 1 {
							ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
								VStack(alignment: .leading, spacing: 6) {
									HStack {
										Picker_FuelLevel1(label: "\(fuelTankName(tankNumber)) Level", data: tankLevelStartBinding(tankNumber), data1: fuelTankCapacity(tankNumber), quantity: tankQuantityStartBinding(tankNumber))
									}
									.onChange(of: tankLevelStartBinding(tankNumber).wrappedValue) { _, newFraction in
										tankQuantityStartBinding(tankNumber).wrappedValue = fuelTankCapacity(tankNumber) * newFraction
										reconcileFuelTanksBeforeSave()
										recomputeFuelConsumed()
									}
									.onChange(of: tankQuantityStartBinding(tankNumber).wrappedValue) { _, _ in
										reconcileFuelTanksBeforeSave()
										recomputeFuelConsumed()
									}
								}
								.padding(.vertical, 4)
							}
						} else {
						HStack{
							Picker_FuelLevel1(label: "Fuel Level", data: $fuelLevelStart1, data1: Float(vehicleDetails?.fuelCapacity ?? 0), quantity: $fuelQuantityStart)
								// Choosing an eighth fills in the quantity. Typing a quantity is left alone — it is
								// reconciled back to the nearest eighth on save, so the two can't fight each other.
								.onChange(of: fuelLevelStart1) { _, newFraction in
									fuelQuantityStart = Float(vehicleDetails?.fuelCapacity ?? 0) * newFraction
									fuelLevelStart = functions.getFuelLevel(unit: newFraction)
									recomputeFuelConsumed()
								}
								.onChange(of: fuelQuantityStart) { _, _ in
									recomputeFuelConsumed()
								}
						}
						StickReadout(depths: startStickDepth, tanks: selectedVehicle?.stickTanks ?? [])
						}
						if Vertical.current.id != .aviation && isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
						HStack{
							Picker_FuelLevel1(label: "DEF Level", data: $defLevel1, data1: Float(vehicleDetails?.defCapacity ?? 0), quantity: $defQuantityStart)
								.onChange(of: defLevel1) { _, newFraction in
									defQuantityStart = Float(vehicleDetails?.defCapacity ?? 0) * newFraction
									defLevelFraction = functions.getFuelLevel(unit: newFraction)
								}
						}
						}
						HStack {
							Spacer()
							Button {
								showStartFluidChecks = true
							} label: {
								Label(Vertical.current.id == .land ? fluidChecksTitle(startFluidChecks + [startCheckedFluidItems.contains(FluidCheckList.landFuelStick)]) : "Fluid Checks (\(startCheckedFluidItems.count) completed)", systemImage: "drop.circle")
							}
							.buttonStyle(.bordered)
						}
						.sheet(isPresented: $showStartFluidChecks) {
							if Vertical.current.id == .land {
								FluidCheckSheet(
									oilChecked: $startOilChecked,
									engineCoolantChecked: $startEngineCoolantChecked,
									secondaryCoolantChecked: $startSecondaryCoolantChecked,
									powerSteeringChecked: $startPowerSteeringChecked,
									brakeFluidChecked: $startBrakeFluidChecked,
									transmissionFluidChecked: $startTransmissionFluidChecked,
									rearAxleChecked: $startRearAxleChecked,
									frontAxleChecked: $startFrontAxleChecked,
									fuelWaterSeparatorChecked: $startFuelWaterSeparatorChecked,
									airSystemWaterBleedChecked: $startAirSystemWaterBleedChecked,
									checkedItems: $startCheckedFluidItems,
									stickDepths: $startStickDepth,
									stickTanks: selectedVehicle?.stickTanks ?? []
								)
							} else {
								FluidCheckSheet(checkedItems: $startCheckedFluidItems)
							}
						}
					}
				}
				
				CardView {
					VStack {
						SectionText(label: "ENROUTE STOPS")
						SectionBanner(label: "STOP 1", color: stopReason1.isEmpty ? .tripPhaseStopEmpty : .tripPhaseStop)
						.id("stop1")
						HStack{
							LabelDataTextview_Numberpad_Fuel(
								label: "(\(unit(UnitIndex.fuel)))",
								dataQuantity: $fuelAdded1,
								dataFuelLog: $createFuelLog1,
								fuelEntryValue: fuelAdded1,
								dataPrice: $fuelPrice1,
								fuelOdometer: $fuelOdometer1,
								fuelEngHours: $fuelEngHours1,
								fuelLocation: $fuelLocation1,
									fuelLocationLat: $fuelLocationLat1,
									fuelLocationLon: $fuelLocationLon1,
								fuelNotes: $fuelNotes1,
								oilAdded: $oilAdded1,
								labelOil: "(\(unit(UnitIndex.oil)))",
								defAdded: $defAdded1,
								labelDEF: "(\(unit(UnitIndex.def)))",
								oilChecked: $oilChecked1,
								engineCoolantChecked: $engineCoolantChecked1,
								secondaryCoolantChecked: $secondaryCoolantChecked1,
								powerSteeringChecked: $powerSteeringChecked1,
								brakeFluidChecked: $brakeFluidChecked1,
								transmissionFluidChecked: $transmissionFluidChecked1,
								rearAxleChecked: $rearAxleChecked1,
								frontAxleChecked: $frontAxleChecked1,
								fuelWaterSeparatorChecked: $fuelWaterSeparatorChecked1,
								airSystemWaterBleedChecked: $airSystemWaterBleedChecked1,
								checkedFluidItems: $checkedFluidItems1,
									fuelStickDepths: $stickDepth1,
									stickTanks: selectedVehicle?.stickTanks ?? [],
							fuelDateTime: stopTimeBinding(1),
							fuelImage1: $fuelStop1Image1,
							fuelImage2: $fuelStop1Image2,
							fuelImage3: $fuelStop1Image3,
							fuelExitTime: $fuelExitTime1,
							stopReason: $stopReason1,
							stopComment: $stopComment1,
							fuelLevelStart: $stopFuelLevelStart1,
							fuelLevelEnd: $stopFuelLevelEnd1,
							defLevel: $stopDefLevel1,
							fuelType: $stopFuelType1,
							fuelQuantityStart: $stopFuelQtyStart1,
							fuelQuantityEnd: $stopFuelQtyEnd1,
							defQuantity: $stopDefQty1,
							defLevelStart: $stopDefLevelStart1,
							defQuantityStart: $stopDefQtyStart1,
							defPrice: $stopDefPrice1,
							fleetCard: stopFleetCardBinding(1),
							discountPrice: stopDiscountBinding(1),
							fleetCardChoices: fleetCardChoices,
							tankAdded: $stopTankAdded1,
							tankCount: vehicleFuelTankCount,
							tankName: fuelTankName,
							tankCapacityFor: fuelTankCapacity,
							engineOilAdded: $stopEngineOilAdded1,
							engineCount: stopEngineCount,
							engineNameFor: stopEngineName,
							engineTach: $stopEngineTach1,
							deiceFluidAdded: $stopDeiceFluidAdded1,
							hydraulicFluidAdded: $stopHydraulicFluidAdded1,
							brakeFluidAdded: $stopBrakeFluidAdded1,
							fuelCapacity: Float(vehicleDetails?.fuelCapacity ?? 0),
							defCapacity: Float(vehicleDetails?.defCapacity ?? 0),
							isVehicleDiesel: isDieselFamilyFuelType(vehicleDetails?.fuelType ?? ""),
							linkedLogId: $fuelAdded1Log,
							newLogName: stopLogNameBinding(1),
							fuelLogChoices: fuelLogChoices(currentlyLinked: fuelAdded1Log),
							onLinkFuelLog: { newId in linkStop(1, to: newId) }
							)
						}
						if fuelAdded1 > 0 || !stopReason1.isEmpty {
							Divider()
						SectionBanner(label: "STOP 2", color: stopReason2.isEmpty ? .tripPhaseStopEmpty : .tripPhaseStop)
						.id("stop2")
							HStack{
								LabelDataTextview_Numberpad_Fuel(
									label: "(\(unit(UnitIndex.fuel)))",
									dataQuantity: $fuelAdded2,
									dataFuelLog: $createFuelLog2,
									fuelEntryValue: fuelAdded2,
									dataPrice: $fuelPrice2,
									fuelOdometer: $fuelOdometer2,
									fuelEngHours: $fuelEngHours2,
									fuelLocation: $fuelLocation2,
										fuelLocationLat: $fuelLocationLat2,
										fuelLocationLon: $fuelLocationLon2,
									fuelNotes: $fuelNotes2,
									oilAdded: $oilAdded2,
									labelOil: "(\(unit(UnitIndex.oil)))",
									defAdded: $defAdded2,
									labelDEF: "(\(unit(UnitIndex.def)))",
									oilChecked: $oilChecked2,
									engineCoolantChecked: $engineCoolantChecked2,
									secondaryCoolantChecked: $secondaryCoolantChecked2,
									powerSteeringChecked: $powerSteeringChecked2,
									brakeFluidChecked: $brakeFluidChecked2,
									transmissionFluidChecked: $transmissionFluidChecked2,
									rearAxleChecked: $rearAxleChecked2,
									frontAxleChecked: $frontAxleChecked2,
									fuelWaterSeparatorChecked: $fuelWaterSeparatorChecked2,
									airSystemWaterBleedChecked: $airSystemWaterBleedChecked2,
								checkedFluidItems: $checkedFluidItems2,
									fuelStickDepths: $stickDepth2,
									stickTanks: selectedVehicle?.stickTanks ?? [],
								fuelDateTime: stopTimeBinding(2),
								fuelImage1: $fuelStop2Image1,
								fuelImage2: $fuelStop2Image2,
								fuelImage3: $fuelStop2Image3,
								fuelExitTime: $fuelExitTime2,
								stopReason: $stopReason2,
								stopComment: $stopComment2,
								fuelLevelStart: $stopFuelLevelStart2,
								fuelLevelEnd: $stopFuelLevelEnd2,
								defLevel: $stopDefLevel2,
								fuelType: $stopFuelType2,
								fuelQuantityStart: $stopFuelQtyStart2,
								fuelQuantityEnd: $stopFuelQtyEnd2,
								defQuantity: $stopDefQty2,
								defLevelStart: $stopDefLevelStart2,
								defQuantityStart: $stopDefQtyStart2,
								defPrice: $stopDefPrice2,
								fleetCard: stopFleetCardBinding(2),
								discountPrice: stopDiscountBinding(2),
								fleetCardChoices: fleetCardChoices,
								tankAdded: $stopTankAdded2,
								tankCount: vehicleFuelTankCount,
								tankName: fuelTankName,
								tankCapacityFor: fuelTankCapacity,
								engineOilAdded: $stopEngineOilAdded2,
								engineCount: stopEngineCount,
								engineNameFor: stopEngineName,
								engineTach: $stopEngineTach2,
								deiceFluidAdded: $stopDeiceFluidAdded2,
								hydraulicFluidAdded: $stopHydraulicFluidAdded2,
								brakeFluidAdded: $stopBrakeFluidAdded2,
								fuelCapacity: Float(vehicleDetails?.fuelCapacity ?? 0),
								defCapacity: Float(vehicleDetails?.defCapacity ?? 0),
								isVehicleDiesel: isDieselFamilyFuelType(vehicleDetails?.fuelType ?? ""),
								linkedLogId: $fuelAdded2Log,
								newLogName: stopLogNameBinding(2),
								fuelLogChoices: fuelLogChoices(currentlyLinked: fuelAdded2Log),
								onLinkFuelLog: { newId in linkStop(2, to: newId) }
								)
							}
						}
						if fuelAdded2 > 0 || !stopReason2.isEmpty {
							Divider()
						SectionBanner(label: "STOP 3", color: stopReason3.isEmpty ? .tripPhaseStopEmpty : .tripPhaseStop)
						.id("stop3")
							HStack{
								LabelDataTextview_Numberpad_Fuel(
									label: "(\(unit(UnitIndex.fuel)))",
									dataQuantity: $fuelAdded3,
									dataFuelLog: $createFuelLog3,
									fuelEntryValue: fuelAdded3,
									dataPrice: $fuelPrice3,
									fuelOdometer: $fuelOdometer3,
									fuelEngHours: $fuelEngHours3,
									fuelLocation: $fuelLocation3,
										fuelLocationLat: $fuelLocationLat3,
										fuelLocationLon: $fuelLocationLon3,
									fuelNotes: $fuelNotes3,
									oilAdded: $oilAdded3,
									labelOil: "(\(unit(UnitIndex.oil)))",
									defAdded: $defAdded3,
									labelDEF: "(\(unit(UnitIndex.def)))",
									oilChecked: $oilChecked3,
									engineCoolantChecked: $engineCoolantChecked3,
									secondaryCoolantChecked: $secondaryCoolantChecked3,
									powerSteeringChecked: $powerSteeringChecked3,
									brakeFluidChecked: $brakeFluidChecked3,
									transmissionFluidChecked: $transmissionFluidChecked3,
									rearAxleChecked: $rearAxleChecked3,
									frontAxleChecked: $frontAxleChecked3,
									fuelWaterSeparatorChecked: $fuelWaterSeparatorChecked3,
									airSystemWaterBleedChecked: $airSystemWaterBleedChecked3,
								checkedFluidItems: $checkedFluidItems3,
									fuelStickDepths: $stickDepth3,
									stickTanks: selectedVehicle?.stickTanks ?? [],
								fuelDateTime: stopTimeBinding(3),
								fuelImage1: $fuelStop3Image1,
								fuelImage2: $fuelStop3Image2,
								fuelImage3: $fuelStop3Image3,
								fuelExitTime: $fuelExitTime3,
								stopReason: $stopReason3,
								stopComment: $stopComment3,
								fuelLevelStart: $stopFuelLevelStart3,
								fuelLevelEnd: $stopFuelLevelEnd3,
								defLevel: $stopDefLevel3,
								fuelType: $stopFuelType3,
								fuelQuantityStart: $stopFuelQtyStart3,
								fuelQuantityEnd: $stopFuelQtyEnd3,
								defQuantity: $stopDefQty3,
								defLevelStart: $stopDefLevelStart3,
								defQuantityStart: $stopDefQtyStart3,
								defPrice: $stopDefPrice3,
								fleetCard: stopFleetCardBinding(3),
								discountPrice: stopDiscountBinding(3),
								fleetCardChoices: fleetCardChoices,
								tankAdded: $stopTankAdded3,
								tankCount: vehicleFuelTankCount,
								tankName: fuelTankName,
								tankCapacityFor: fuelTankCapacity,
								engineOilAdded: $stopEngineOilAdded3,
								engineCount: stopEngineCount,
								engineNameFor: stopEngineName,
								engineTach: $stopEngineTach3,
								deiceFluidAdded: $stopDeiceFluidAdded3,
								hydraulicFluidAdded: $stopHydraulicFluidAdded3,
								brakeFluidAdded: $stopBrakeFluidAdded3,
								fuelCapacity: Float(vehicleDetails?.fuelCapacity ?? 0),
								defCapacity: Float(vehicleDetails?.defCapacity ?? 0),
								isVehicleDiesel: isDieselFamilyFuelType(vehicleDetails?.fuelType ?? ""),
								linkedLogId: $fuelAdded3Log,
								newLogName: stopLogNameBinding(3),
								fuelLogChoices: fuelLogChoices(currentlyLinked: fuelAdded3Log),
								onLinkFuelLog: { newId in linkStop(3, to: newId) }
								)
							}
						}
						if fuelAdded3 > 0 || !stopReason3.isEmpty {
							Divider()
						SectionBanner(label: "STOP 4", color: stopReason4.isEmpty ? .tripPhaseStopEmpty : .tripPhaseStop)
						.id("stop4")
							HStack{
								LabelDataTextview_Numberpad_Fuel(
									label: "(\(unit(UnitIndex.fuel)))",
									dataQuantity: $fuelAdded4,
									dataFuelLog: $createFuelLog4,
									fuelEntryValue: fuelAdded4,
									dataPrice: $fuelPrice4,
									fuelOdometer: $fuelOdometer4,
									fuelEngHours: $fuelEngHours4,
									fuelLocation: $fuelLocation4,
										fuelLocationLat: $fuelLocationLat4,
										fuelLocationLon: $fuelLocationLon4,
									fuelNotes: $fuelNotes4,
									oilAdded: $oilAdded4,
									labelOil: "(\(unit(UnitIndex.oil)))",
									defAdded: $defAdded4,
									labelDEF: "(\(unit(UnitIndex.def)))",
									oilChecked: $oilChecked4,
									engineCoolantChecked: $engineCoolantChecked4,
									secondaryCoolantChecked: $secondaryCoolantChecked4,
									powerSteeringChecked: $powerSteeringChecked4,
									brakeFluidChecked: $brakeFluidChecked4,
									transmissionFluidChecked: $transmissionFluidChecked4,
									rearAxleChecked: $rearAxleChecked4,
									frontAxleChecked: $frontAxleChecked4,
									fuelWaterSeparatorChecked: $fuelWaterSeparatorChecked4,
									airSystemWaterBleedChecked: $airSystemWaterBleedChecked4,
								checkedFluidItems: $checkedFluidItems4,
									fuelStickDepths: $stickDepth4,
									stickTanks: selectedVehicle?.stickTanks ?? [],
								fuelDateTime: stopTimeBinding(4),
								fuelImage1: $fuelStop4Image1,
								fuelImage2: $fuelStop4Image2,
								fuelImage3: $fuelStop4Image3,
								fuelExitTime: $fuelExitTime4,
								stopReason: $stopReason4,
								stopComment: $stopComment4,
								fuelLevelStart: $stopFuelLevelStart4,
								fuelLevelEnd: $stopFuelLevelEnd4,
								defLevel: $stopDefLevel4,
								fuelType: $stopFuelType4,
								fuelQuantityStart: $stopFuelQtyStart4,
								fuelQuantityEnd: $stopFuelQtyEnd4,
								defQuantity: $stopDefQty4,
								defLevelStart: $stopDefLevelStart4,
								defQuantityStart: $stopDefQtyStart4,
								defPrice: $stopDefPrice4,
								fleetCard: stopFleetCardBinding(4),
								discountPrice: stopDiscountBinding(4),
								fleetCardChoices: fleetCardChoices,
								tankAdded: $stopTankAdded4,
								tankCount: vehicleFuelTankCount,
								tankName: fuelTankName,
								tankCapacityFor: fuelTankCapacity,
								engineOilAdded: $stopEngineOilAdded4,
								engineCount: stopEngineCount,
								engineNameFor: stopEngineName,
								engineTach: $stopEngineTach4,
								deiceFluidAdded: $stopDeiceFluidAdded4,
								hydraulicFluidAdded: $stopHydraulicFluidAdded4,
								brakeFluidAdded: $stopBrakeFluidAdded4,
								fuelCapacity: Float(vehicleDetails?.fuelCapacity ?? 0),
								defCapacity: Float(vehicleDetails?.defCapacity ?? 0),
								isVehicleDiesel: isDieselFamilyFuelType(vehicleDetails?.fuelType ?? ""),
								linkedLogId: $fuelAdded4Log,
								newLogName: stopLogNameBinding(4),
								fuelLogChoices: fuelLogChoices(currentlyLinked: fuelAdded4Log),
								onLinkFuelLog: { newId in linkStop(4, to: newId) }
								)
							}
						}
						if fuelAdded4 > 0 || !stopReason4.isEmpty {
							Divider()
						SectionBanner(label: "STOP 5", color: stopReason5.isEmpty ? .tripPhaseStopEmpty : .tripPhaseStop)
						.id("stop5")
							HStack{
								LabelDataTextview_Numberpad_Fuel(
									label: "(\(unit(UnitIndex.fuel)))",
									dataQuantity: $fuelAdded5,
									dataFuelLog: $createFuelLog5,
									fuelEntryValue: fuelAdded5,
									dataPrice: $fuelPrice5,
									fuelOdometer: $fuelOdometer5,
									fuelEngHours: $fuelEngHours5,
									fuelLocation: $fuelLocation5,
										fuelLocationLat: $fuelLocationLat5,
										fuelLocationLon: $fuelLocationLon5,
									fuelNotes: $fuelNotes5,
									oilAdded: $oilAdded5,
									labelOil: "(\(unit(UnitIndex.oil)))",
									defAdded: $defAdded5,
									labelDEF: "(\(unit(UnitIndex.def)))",
									oilChecked: $oilChecked5,
									engineCoolantChecked: $engineCoolantChecked5,
									secondaryCoolantChecked: $secondaryCoolantChecked5,
									powerSteeringChecked: $powerSteeringChecked5,
									brakeFluidChecked: $brakeFluidChecked5,
									transmissionFluidChecked: $transmissionFluidChecked5,
									rearAxleChecked: $rearAxleChecked5,
									frontAxleChecked: $frontAxleChecked5,
									fuelWaterSeparatorChecked: $fuelWaterSeparatorChecked5,
									airSystemWaterBleedChecked: $airSystemWaterBleedChecked5,
								checkedFluidItems: $checkedFluidItems5,
									fuelStickDepths: $stickDepth5,
									stickTanks: selectedVehicle?.stickTanks ?? [],
								fuelDateTime: stopTimeBinding(5),
								fuelImage1: $fuelStop5Image1,
								fuelImage2: $fuelStop5Image2,
								fuelImage3: $fuelStop5Image3,
								fuelExitTime: $fuelExitTime5,
								stopReason: $stopReason5,
								stopComment: $stopComment5,
								fuelLevelStart: $stopFuelLevelStart5,
								fuelLevelEnd: $stopFuelLevelEnd5,
								defLevel: $stopDefLevel5,
								fuelType: $stopFuelType5,
								fuelQuantityStart: $stopFuelQtyStart5,
								fuelQuantityEnd: $stopFuelQtyEnd5,
								defQuantity: $stopDefQty5,
								defLevelStart: $stopDefLevelStart5,
								defQuantityStart: $stopDefQtyStart5,
								defPrice: $stopDefPrice5,
								fleetCard: stopFleetCardBinding(5),
								discountPrice: stopDiscountBinding(5),
								fleetCardChoices: fleetCardChoices,
								tankAdded: $stopTankAdded5,
								tankCount: vehicleFuelTankCount,
								tankName: fuelTankName,
								tankCapacityFor: fuelTankCapacity,
								engineOilAdded: $stopEngineOilAdded5,
								engineCount: stopEngineCount,
								engineNameFor: stopEngineName,
								engineTach: $stopEngineTach5,
								deiceFluidAdded: $stopDeiceFluidAdded5,
								hydraulicFluidAdded: $stopHydraulicFluidAdded5,
								brakeFluidAdded: $stopBrakeFluidAdded5,
								fuelCapacity: Float(vehicleDetails?.fuelCapacity ?? 0),
								defCapacity: Float(vehicleDetails?.defCapacity ?? 0),
								isVehicleDiesel: isDieselFamilyFuelType(vehicleDetails?.fuelType ?? ""),
								linkedLogId: $fuelAdded5Log,
								newLogName: stopLogNameBinding(5),
								fuelLogChoices: fuelLogChoices(currentlyLinked: fuelAdded5Log),
								onLinkFuelLog: { newId in linkStop(5, to: newId) }
								)
							}
						}
						if fuelAdded5 > 0 || !stopReason5.isEmpty {
							Divider()
						SectionBanner(label: "STOP 6", color: stopReason6.isEmpty ? .tripPhaseStopEmpty : .tripPhaseStop)
						.id("stop6")
							HStack{
								LabelDataTextview_Numberpad_Fuel(
									label: "(\(unit(UnitIndex.fuel)))",
									dataQuantity: $fuelAdded6,
									dataFuelLog: $createFuelLog6,
									fuelEntryValue: fuelAdded6,
									dataPrice: $fuelPrice6,
									fuelOdometer: $fuelOdometer6,
									fuelEngHours: $fuelEngHours6,
									fuelLocation: $fuelLocation6,
										fuelLocationLat: $fuelLocationLat6,
										fuelLocationLon: $fuelLocationLon6,
									fuelNotes: $fuelNotes6,
									oilAdded: $oilAdded6,
									labelOil: "(\(unit(UnitIndex.oil)))",
									defAdded: $defAdded6,
									labelDEF: "(\(unit(UnitIndex.def)))",
									oilChecked: $oilChecked6,
									engineCoolantChecked: $engineCoolantChecked6,
									secondaryCoolantChecked: $secondaryCoolantChecked6,
									powerSteeringChecked: $powerSteeringChecked6,
									brakeFluidChecked: $brakeFluidChecked6,
									transmissionFluidChecked: $transmissionFluidChecked6,
									rearAxleChecked: $rearAxleChecked6,
									frontAxleChecked: $frontAxleChecked6,
									fuelWaterSeparatorChecked: $fuelWaterSeparatorChecked6,
									airSystemWaterBleedChecked: $airSystemWaterBleedChecked6,
								checkedFluidItems: $checkedFluidItems6,
									fuelStickDepths: $stickDepth6,
									stickTanks: selectedVehicle?.stickTanks ?? [],
								fuelDateTime: stopTimeBinding(6),
								fuelImage1: $fuelStop6Image1,
								fuelImage2: $fuelStop6Image2,
								fuelImage3: $fuelStop6Image3,
								fuelExitTime: $fuelExitTime6,
								stopReason: $stopReason6,
								stopComment: $stopComment6,
								fuelLevelStart: $stopFuelLevelStart6,
								fuelLevelEnd: $stopFuelLevelEnd6,
								defLevel: $stopDefLevel6,
								fuelType: $stopFuelType6,
								fuelQuantityStart: $stopFuelQtyStart6,
								fuelQuantityEnd: $stopFuelQtyEnd6,
								defQuantity: $stopDefQty6,
								defLevelStart: $stopDefLevelStart6,
								defQuantityStart: $stopDefQtyStart6,
								defPrice: $stopDefPrice6,
								fleetCard: stopFleetCardBinding(6),
								discountPrice: stopDiscountBinding(6),
								fleetCardChoices: fleetCardChoices,
								tankAdded: $stopTankAdded6,
								tankCount: vehicleFuelTankCount,
								tankName: fuelTankName,
								tankCapacityFor: fuelTankCapacity,
								engineOilAdded: $stopEngineOilAdded6,
								engineCount: stopEngineCount,
								engineNameFor: stopEngineName,
								engineTach: $stopEngineTach6,
								deiceFluidAdded: $stopDeiceFluidAdded6,
								hydraulicFluidAdded: $stopHydraulicFluidAdded6,
								brakeFluidAdded: $stopBrakeFluidAdded6,
								fuelCapacity: Float(vehicleDetails?.fuelCapacity ?? 0),
								defCapacity: Float(vehicleDetails?.defCapacity ?? 0),
								isVehicleDiesel: isDieselFamilyFuelType(vehicleDetails?.fuelType ?? ""),
								linkedLogId: $fuelAdded6Log,
								newLogName: stopLogNameBinding(6),
								fuelLogChoices: fuelLogChoices(currentlyLinked: fuelAdded6Log),
								onLinkFuelLog: { newId in linkStop(6, to: newId) }
								)
							}
						}
					}
				}
				
				CardView {
					VStack {
						SectionBanner(label: Vertical.current.id == .aviation ? "ARRIVAL" : "TRAVEL END", color: .tripPhaseEnd)
						HStack{LabelDataPicker_DateTime(label: "Arrive                       ", data: $tripDateTimeEnd)}
						HStack{LabelLocationTextview(label: "Location", data: $locationEnd, latitude: $locationEndLat, longitude: $locationEndLon, coordinateLabel: "Arrival Coordinates")}
						HStack{
							if Vertical.current.visibleFieldGroups.contains(.odometer) {
								LabelDataTextview_Numberpad_Double(label: Vertical.current.distanceMeterLabel, data: $odometerEnd, fixedWidth: true, minValue: odometerStart)
							}
							LabelDataTextview_Numberpad_Float(label: Vertical.current.hoursMeterLabel, data: $engHoursEnd, fixedWidth: true, minValue: engHoursStart)
						}
						Text("Start: \(Vertical.current.visibleFieldGroups.contains(.odometer) ? "\(localizedDecimal(odometerStart, 1)) \(unit(UnitIndex.distance)) • " : "")\(localizedDecimal(engHoursStart, 1)) \(Vertical.current.hoursMeterLabel)")
							.font(.caption2)
							.foregroundStyle(.secondary)
							.frame(maxWidth: .infinity, alignment: .trailing)
						if let distanceNM = departureArrivalDistanceNM {
							Text("Direct Distance: \("\(localizedDecimal(distanceNM, 1)) nm")")
								.font(.caption2)
								.foregroundStyle(.secondary)
								.frame(maxWidth: .infinity, alignment: .trailing)
							if let avgSpeedKts = departureArrivalAvgSpeedKts {
								Text("Avg Speed: \("\(localizedDecimal(avgSpeedKts, 1)) kts")")
									.font(.caption2)
									.foregroundStyle(.secondary)
									.frame(maxWidth: .infinity, alignment: .trailing)
							}
						}
						if Vertical.current.id == .aviation {
							ForEach(1...stopEngineCount, id: \.self) { engineNumber in
								HStack{LabelDataTextview_Numberpad_Float(label: "\(stopEngineNameShort(engineNumber)) Tach", data: tachBinding($engineTachEnd, engineNumber), fixedWidth: true)}
							}
						}
						if vehicleFuelTankCount > 1 {
							ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
								VStack(alignment: .leading, spacing: 6) {
									HStack {
										Picker_FuelLevel1(label: "\(fuelTankName(tankNumber)) Level", data: tankLevelEndBinding(tankNumber), data1: fuelTankCapacity(tankNumber), quantity: tankQuantityEndBinding(tankNumber))
									}
									.onChange(of: tankLevelEndBinding(tankNumber).wrappedValue) { _, newFraction in
										tankQuantityEndBinding(tankNumber).wrappedValue = fuelTankCapacity(tankNumber) * newFraction
										reconcileFuelTanksBeforeSave()
										recomputeFuelConsumed()
									}
									.onChange(of: tankQuantityEndBinding(tankNumber).wrappedValue) { _, _ in
										reconcileFuelTanksBeforeSave()
										recomputeFuelConsumed()
									}
								}
								.padding(.vertical, 4)
							}
						} else {
						HStack{
							Picker_FuelLevel1(label: "Fuel Level", data: $fuelLevelEnd1, data1: Float(vehicleDetails?.fuelCapacity ?? 0), quantity: $fuelQuantityEnd)
								.onChange(of: fuelLevelEnd1) { _, newFraction in
									fuelQuantityEnd = Float(vehicleDetails?.fuelCapacity ?? 0) * newFraction
									fuelLevelEnd = functions.getFuelLevel(unit: newFraction)
									recomputeFuelConsumed()
								}
								.onChange(of: fuelQuantityEnd) { _, _ in
									recomputeFuelConsumed()
								}
						}
						StickReadout(depths: endStickDepth, tanks: selectedVehicle?.stickTanks ?? [])
						}
						if Vertical.current.id != .aviation && isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
						HStack{
							Picker_FuelLevel1(label: "DEF Level", data: $defLevelEnd1, data1: Float(vehicleDetails?.defCapacity ?? 0), quantity: $defQuantityEnd)
								.onChange(of: defLevelEnd1) { _, newFraction in
									defQuantityEnd = Float(vehicleDetails?.defCapacity ?? 0) * newFraction
									defLevelEndFraction = functions.getFuelLevel(unit: newFraction)
								}
						}
						}
						HStack {
							Spacer()
							Button {
								showEndFluidChecks = true
							} label: {
								Label(Vertical.current.id == .land ? fluidChecksTitle(endFluidChecks + [endCheckedFluidItems.contains(FluidCheckList.landFuelStick)]) : "Fluid Checks (\(endCheckedFluidItems.count) completed)", systemImage: "drop.circle")
							}
							.buttonStyle(.bordered)
						}
						.sheet(isPresented: $showEndFluidChecks) {
							if Vertical.current.id == .land {
								FluidCheckSheet(
									oilChecked: $endOilChecked,
									engineCoolantChecked: $endEngineCoolantChecked,
									secondaryCoolantChecked: $endSecondaryCoolantChecked,
									powerSteeringChecked: $endPowerSteeringChecked,
									brakeFluidChecked: $endBrakeFluidChecked,
									transmissionFluidChecked: $endTransmissionFluidChecked,
									rearAxleChecked: $endRearAxleChecked,
									frontAxleChecked: $endFrontAxleChecked,
									fuelWaterSeparatorChecked: $endFuelWaterSeparatorChecked,
									airSystemWaterBleedChecked: $endAirSystemWaterBleedChecked,
									checkedItems: $endCheckedFluidItems,
									stickDepths: $endStickDepth,
									stickTanks: selectedVehicle?.stickTanks ?? []
								)
							} else {
								FluidCheckSheet(checkedItems: $endCheckedFluidItems)
							}
						}
						LabeledContent {
							Picker("", selection: $overnightStaySelection) {
								Text("— None —").tag("__none__")
								ForEach(availableStayTypes, id: \.self) { type in
									Text(type).tag(type)
								}
								Text("New Category...").tag("__new__")
							}
							.pickerStyle(.menu)
							.fixedSize()
							.onChange(of: overnightStaySelection) { _, newVal in
								// Choosing a type implies at least one night.
								if newVal != "__none__" && overnightNights == 0 {
									overnightNights = 1
								}
								if newVal == "__none__" || newVal == "__new__" {
									overnightStayType = ""
								} else {
									overnightStayType = newVal
								}
							}
						} label: {
							Text("Overnight Stay")
								.textLabelModified()
						}
						if overnightStaySelection == "__new__" {
							HStack{LabelDataTextview(label: "Category Name", data: $overnightStayType, capitalizeWords: true)}
						}
						if overnightStaySelection != "__none__" {
							LabeledContent {
								Picker("", selection: $overnightNights) {
									ForEach(0...60, id: \.self) { n in
										Text("\(n)").tag(n)
									}
								}
								.pickerStyle(.menu)
								.fixedSize()
							} label: {
								Text("Number of Nights")
									.textLabelModified()
							}
							LabeledContent {
								Picker("", selection: $overnightNameSelection) {
									Text("— None —").tag("__none__")
									ForEach(availableStayNames, id: \.self) { name in
										Text(name).tag(name)
									}
									Text("New Name...").tag("__new__")
								}
								.pickerStyle(.menu)
								.fixedSize()
								.onChange(of: overnightNameSelection) { _, newVal in
									if newVal == "__none__" || newVal == "__new__" {
										overnightStayName = ""
									} else {
										overnightStayName = newVal
									}
								}
							} label: {
								Text("Name")
									.textLabelModified()
							}
							if overnightNameSelection == "__new__" {
								HStack{LabelDataTextview(label: "New Name", data: $overnightStayName, capitalizeWords: true)}
							}
							HStack{LabelDataTextview(label: "Stay Notes", data: $overnightStayNotes)}
							HStack{LabelDataTextview_Numberpad_Currency(label: "Cost per Night", data: $overnightCostPerNight, fixedWidth: true)}
							if overnightNights > 0 && overnightCostPerNight > 0 {
								Text("Total: \((Float(overnightNights) * overnightCostPerNight).formatted(.currency(code: AppCurrency.code)))")
									.font(.caption2)
									.foregroundStyle(.secondary)
									.frame(maxWidth: .infinity, alignment: .trailing)
							}
						}
					}
				}
				.id("travelEndSection")
				
				CardView {
					TextFieldNote_FullWidth_3lines(sectionText: "TRAVEL LOG NOTES", prompt: "Enter notes...", data: $tripNotes)
				}
				
				CardView {
					AttachmentsSection(ownerType: "TripLog2", ownerKey: dataSet.logName)
				}

				CardView {
					VStack {
#if os(macOS)
						SectionText(label: "TRAVEL GRAPHICS")
#elseif os(iOS)
						SectionText(label: "  TRAVEL GRAPHICS\n(Click Image to Change)")
#endif
						HStack {Image_Edit(label: "1", imageData: $image1, imageDescription: $image1Description)}
						HStack {Image_Edit(label: "2", imageData: $image2, imageDescription: $image2Description)}
						HStack {Image_Edit(label: "3", imageData: $image3, imageDescription: $image3Description)}
					}
				}
				CardView {
					VStack {
						SectionText(label: "STATUS")
						HStack{LabelDataToggle(label: "Deactivate \(Vertical.current.travelLogLabel) Record", data: $inactive)}
						Text("When selected, this record is marked as inactive. It will be hidden in lists and pickers, but its data remains available for viewing and editing, and can be un-hidden by selecting 'View Inactive' on the 'Settings' screen.")
							.font(.caption)
							.foregroundStyle(.secondary)
							.frame(maxWidth: .infinity, alignment: .leading)
					}
				}

			}// end of form
			
			.frame(maxWidth: .infinity, maxHeight: .infinity)

			.safeAreaInset(edge: .top) {
				PageTitle_Col3_Photo(
					label: "",
					action: "edit",
					dbRecord: "travel log")
			}

			.onAppear {
				if let target = scrollTargetOnOpen {
					scrollTargetOnOpen = nil
					let newStop = (1...6).first { !stopIsActive($0) } ?? 6
					let now = Date()
					if target == .travelEnd {
						// "End Travel Day": arrival is now.
						tripDateTimeEnd = now
					} else {
						// "Add Stop": arrival at the new stop is now. Marked as set so typing fuel
						// or a reason later doesn't reseed it from the departure time.
						setStopArrival(newStop, to: now)
						stopTimeTouched.insert(newStop)
						seededStops.insert(newStop)
					}
					let anchorID = target == .travelEnd ? "travelEndSection" : "stop\(newStop)"
					Task { @MainActor in
						try? await Task.sleep(nanoseconds: 500_000_000)
						withAnimation { scrollProxy.scrollTo(anchorID, anchor: .top) }
					}
				}
				loadUnitsIfNeeded()
				loadAvailableGroups()
				loadAvailableFuelLogs()
				// Seed vehicle picker from existing vehicleId
				if selectedVehicle == nil, !vehicleId.isEmpty {
					let name = vehicleId
					var fd = FetchDescriptor<Vehicle8>(predicate: #Predicate { $0.name == name })
					fd.fetchLimit = 1
					if let v = try? modelContext.fetch(fd).first {
						selectedVehicle = v
					}
				}
				// Seed towed vehicle picker if needed
				if selectedTowedVehicle == nil, !vehicleIdTowed.isEmpty {
					let name = vehicleIdTowed
					var fd = FetchDescriptor<Vehicle8>(predicate: #Predicate { $0.name == name })
					fd.fetchLimit = 1
					if let v = try? modelContext.fetch(fd).first {
						selectedTowedVehicle = v
					}
				}
				refreshVehicleDetails()
				backfillDefQuantities()
				seedStopQuantities()
				// Only the consumed estimate: the stored quantities may be typed exact figures.
				recomputeFuelConsumed()
				// Load fuel log data for enroute stops so fields are pre-populated in edit mode
				if fuelAdded1Log != "" {
					let d = getFuelLogData(saveLogId: fuelAdded1Log)
					fuelPrice1 = d.fuelPrice; fuelOdometer1 = d.fuelOdometer; fuelEngHours1 = d.fuelEngHours
					fuelLocation1 = d.fuelLocation; oilAdded1 = d.oilAdded; defAdded1 = d.defAdded
					stopTankAdded1 = d.tankAdded; stopEngineOilAdded1 = d.engineOilAdded; stopDeiceFluidAdded1 = d.deiceFluidAdded; stopHydraulicFluidAdded1 = d.hydraulicFluidAdded; stopBrakeFluidAdded1 = d.brakeFluidAdded; stopEngineTach1 = d.engineTach
					fuelNotes1 = d.fuelNotes; oilChecked1 = d.oilChecked; engineCoolantChecked1 = d.engineCoolantChecked; secondaryCoolantChecked1 = d.secondaryCoolantChecked; powerSteeringChecked1 = d.powerSteeringChecked; brakeFluidChecked1 = d.brakeFluidChecked; transmissionFluidChecked1 = d.transmissionFluidChecked; rearAxleChecked1 = d.rearAxleChecked; frontAxleChecked1 = d.frontAxleChecked; fuelWaterSeparatorChecked1 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked1 = d.airSystemWaterBleedChecked; checkedFluidItems1 = Set(d.checkedFluidItems); stickDepth1 = d.stickDepth; fuelDateTime1 = d.fuelDateTime
					fuelStop1Image1 = d.image1; fuelStop1Image2 = d.image2; fuelStop1Image3 = d.image3
					stopFuelLevelStart1 = d.fuelLevelStart; stopFuelLevelEnd1 = d.fuelLevelEnd; stopDefLevel1 = d.defLevel; stopFuelType1 = d.fuelType
					stopFuelQtyStart1 = d.fuelQuantityStart; stopFuelQtyEnd1 = d.fuelQuantityEnd; stopDefQty1 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
					stopDefLevelStart1 = d.defLevelStart; stopDefQtyStart1 = d.defQuantityStart
					stopDefPrice1 = d.defPrice; loadStopFleet(1, d)
					if let exit = d.fuelExitTime { fuelExitTime1 = max(exit, fuelDateTime1) }
					createFuelLog1 = true
				}
				if fuelAdded2Log != "" {
					let d = getFuelLogData(saveLogId: fuelAdded2Log)
					fuelPrice2 = d.fuelPrice; fuelOdometer2 = d.fuelOdometer; fuelEngHours2 = d.fuelEngHours
					fuelLocation2 = d.fuelLocation; oilAdded2 = d.oilAdded; defAdded2 = d.defAdded
					stopTankAdded2 = d.tankAdded; stopEngineOilAdded2 = d.engineOilAdded; stopDeiceFluidAdded2 = d.deiceFluidAdded; stopHydraulicFluidAdded2 = d.hydraulicFluidAdded; stopBrakeFluidAdded2 = d.brakeFluidAdded; stopEngineTach2 = d.engineTach
					fuelNotes2 = d.fuelNotes; oilChecked2 = d.oilChecked; engineCoolantChecked2 = d.engineCoolantChecked; secondaryCoolantChecked2 = d.secondaryCoolantChecked; powerSteeringChecked2 = d.powerSteeringChecked; brakeFluidChecked2 = d.brakeFluidChecked; transmissionFluidChecked2 = d.transmissionFluidChecked; rearAxleChecked2 = d.rearAxleChecked; frontAxleChecked2 = d.frontAxleChecked; fuelWaterSeparatorChecked2 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked2 = d.airSystemWaterBleedChecked; checkedFluidItems2 = Set(d.checkedFluidItems); stickDepth2 = d.stickDepth; fuelDateTime2 = d.fuelDateTime
					fuelStop2Image1 = d.image1; fuelStop2Image2 = d.image2; fuelStop2Image3 = d.image3
					stopFuelLevelStart2 = d.fuelLevelStart; stopFuelLevelEnd2 = d.fuelLevelEnd; stopDefLevel2 = d.defLevel; stopFuelType2 = d.fuelType
					stopFuelQtyStart2 = d.fuelQuantityStart; stopFuelQtyEnd2 = d.fuelQuantityEnd; stopDefQty2 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
					stopDefLevelStart2 = d.defLevelStart; stopDefQtyStart2 = d.defQuantityStart
					stopDefPrice2 = d.defPrice; loadStopFleet(2, d)
					if let exit = d.fuelExitTime { fuelExitTime2 = max(exit, fuelDateTime2) }
					createFuelLog2 = true
				}
				if fuelAdded3Log != "" {
					let d = getFuelLogData(saveLogId: fuelAdded3Log)
					fuelPrice3 = d.fuelPrice; fuelOdometer3 = d.fuelOdometer; fuelEngHours3 = d.fuelEngHours
					fuelLocation3 = d.fuelLocation; oilAdded3 = d.oilAdded; defAdded3 = d.defAdded
					stopTankAdded3 = d.tankAdded; stopEngineOilAdded3 = d.engineOilAdded; stopDeiceFluidAdded3 = d.deiceFluidAdded; stopHydraulicFluidAdded3 = d.hydraulicFluidAdded; stopBrakeFluidAdded3 = d.brakeFluidAdded; stopEngineTach3 = d.engineTach
					fuelNotes3 = d.fuelNotes; oilChecked3 = d.oilChecked; engineCoolantChecked3 = d.engineCoolantChecked; secondaryCoolantChecked3 = d.secondaryCoolantChecked; powerSteeringChecked3 = d.powerSteeringChecked; brakeFluidChecked3 = d.brakeFluidChecked; transmissionFluidChecked3 = d.transmissionFluidChecked; rearAxleChecked3 = d.rearAxleChecked; frontAxleChecked3 = d.frontAxleChecked; fuelWaterSeparatorChecked3 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked3 = d.airSystemWaterBleedChecked; checkedFluidItems3 = Set(d.checkedFluidItems); stickDepth3 = d.stickDepth; fuelDateTime3 = d.fuelDateTime
					fuelStop3Image1 = d.image1; fuelStop3Image2 = d.image2; fuelStop3Image3 = d.image3
					stopFuelLevelStart3 = d.fuelLevelStart; stopFuelLevelEnd3 = d.fuelLevelEnd; stopDefLevel3 = d.defLevel; stopFuelType3 = d.fuelType
					stopFuelQtyStart3 = d.fuelQuantityStart; stopFuelQtyEnd3 = d.fuelQuantityEnd; stopDefQty3 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
					stopDefLevelStart3 = d.defLevelStart; stopDefQtyStart3 = d.defQuantityStart
					stopDefPrice3 = d.defPrice; loadStopFleet(3, d)
					if let exit = d.fuelExitTime { fuelExitTime3 = max(exit, fuelDateTime3) }
					createFuelLog3 = true
				}
				if fuelAdded4Log != "" {
					let d = getFuelLogData(saveLogId: fuelAdded4Log)
					fuelPrice4 = d.fuelPrice; fuelOdometer4 = d.fuelOdometer; fuelEngHours4 = d.fuelEngHours
					fuelLocation4 = d.fuelLocation; oilAdded4 = d.oilAdded; defAdded4 = d.defAdded
					stopTankAdded4 = d.tankAdded; stopEngineOilAdded4 = d.engineOilAdded; stopDeiceFluidAdded4 = d.deiceFluidAdded; stopHydraulicFluidAdded4 = d.hydraulicFluidAdded; stopBrakeFluidAdded4 = d.brakeFluidAdded; stopEngineTach4 = d.engineTach
					fuelNotes4 = d.fuelNotes; oilChecked4 = d.oilChecked; engineCoolantChecked4 = d.engineCoolantChecked; secondaryCoolantChecked4 = d.secondaryCoolantChecked; powerSteeringChecked4 = d.powerSteeringChecked; brakeFluidChecked4 = d.brakeFluidChecked; transmissionFluidChecked4 = d.transmissionFluidChecked; rearAxleChecked4 = d.rearAxleChecked; frontAxleChecked4 = d.frontAxleChecked; fuelWaterSeparatorChecked4 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked4 = d.airSystemWaterBleedChecked; checkedFluidItems4 = Set(d.checkedFluidItems); stickDepth4 = d.stickDepth; fuelDateTime4 = d.fuelDateTime
					fuelStop4Image1 = d.image1; fuelStop4Image2 = d.image2; fuelStop4Image3 = d.image3
					stopFuelLevelStart4 = d.fuelLevelStart; stopFuelLevelEnd4 = d.fuelLevelEnd; stopDefLevel4 = d.defLevel; stopFuelType4 = d.fuelType
					stopFuelQtyStart4 = d.fuelQuantityStart; stopFuelQtyEnd4 = d.fuelQuantityEnd; stopDefQty4 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
					stopDefLevelStart4 = d.defLevelStart; stopDefQtyStart4 = d.defQuantityStart
					stopDefPrice4 = d.defPrice; loadStopFleet(4, d)
					if let exit = d.fuelExitTime { fuelExitTime4 = max(exit, fuelDateTime4) }
					createFuelLog4 = true
				}
				if fuelAdded5Log != "" {
					let d = getFuelLogData(saveLogId: fuelAdded5Log)
					fuelPrice5 = d.fuelPrice; fuelOdometer5 = d.fuelOdometer; fuelEngHours5 = d.fuelEngHours
					fuelLocation5 = d.fuelLocation; oilAdded5 = d.oilAdded; defAdded5 = d.defAdded
					stopTankAdded5 = d.tankAdded; stopEngineOilAdded5 = d.engineOilAdded; stopDeiceFluidAdded5 = d.deiceFluidAdded; stopHydraulicFluidAdded5 = d.hydraulicFluidAdded; stopBrakeFluidAdded5 = d.brakeFluidAdded; stopEngineTach5 = d.engineTach
					fuelNotes5 = d.fuelNotes; oilChecked5 = d.oilChecked; engineCoolantChecked5 = d.engineCoolantChecked; secondaryCoolantChecked5 = d.secondaryCoolantChecked; powerSteeringChecked5 = d.powerSteeringChecked; brakeFluidChecked5 = d.brakeFluidChecked; transmissionFluidChecked5 = d.transmissionFluidChecked; rearAxleChecked5 = d.rearAxleChecked; frontAxleChecked5 = d.frontAxleChecked; fuelWaterSeparatorChecked5 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked5 = d.airSystemWaterBleedChecked; checkedFluidItems5 = Set(d.checkedFluidItems); stickDepth5 = d.stickDepth; fuelDateTime5 = d.fuelDateTime
					fuelStop5Image1 = d.image1; fuelStop5Image2 = d.image2; fuelStop5Image3 = d.image3
					stopFuelLevelStart5 = d.fuelLevelStart; stopFuelLevelEnd5 = d.fuelLevelEnd; stopDefLevel5 = d.defLevel; stopFuelType5 = d.fuelType
					stopFuelQtyStart5 = d.fuelQuantityStart; stopFuelQtyEnd5 = d.fuelQuantityEnd; stopDefQty5 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
					stopDefLevelStart5 = d.defLevelStart; stopDefQtyStart5 = d.defQuantityStart
					stopDefPrice5 = d.defPrice; loadStopFleet(5, d)
					if let exit = d.fuelExitTime { fuelExitTime5 = max(exit, fuelDateTime5) }
					createFuelLog5 = true
				}
				if fuelAdded6Log != "" {
					let d = getFuelLogData(saveLogId: fuelAdded6Log)
					fuelPrice6 = d.fuelPrice; fuelOdometer6 = d.fuelOdometer; fuelEngHours6 = d.fuelEngHours
					fuelLocation6 = d.fuelLocation; oilAdded6 = d.oilAdded; defAdded6 = d.defAdded
					stopTankAdded6 = d.tankAdded; stopEngineOilAdded6 = d.engineOilAdded; stopDeiceFluidAdded6 = d.deiceFluidAdded; stopHydraulicFluidAdded6 = d.hydraulicFluidAdded; stopBrakeFluidAdded6 = d.brakeFluidAdded; stopEngineTach6 = d.engineTach
					fuelNotes6 = d.fuelNotes; oilChecked6 = d.oilChecked; engineCoolantChecked6 = d.engineCoolantChecked; secondaryCoolantChecked6 = d.secondaryCoolantChecked; powerSteeringChecked6 = d.powerSteeringChecked; brakeFluidChecked6 = d.brakeFluidChecked; transmissionFluidChecked6 = d.transmissionFluidChecked; rearAxleChecked6 = d.rearAxleChecked; frontAxleChecked6 = d.frontAxleChecked; fuelWaterSeparatorChecked6 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked6 = d.airSystemWaterBleedChecked; checkedFluidItems6 = Set(d.checkedFluidItems); stickDepth6 = d.stickDepth; fuelDateTime6 = d.fuelDateTime
					fuelStop6Image1 = d.image1; fuelStop6Image2 = d.image2; fuelStop6Image3 = d.image3
					stopFuelLevelStart6 = d.fuelLevelStart; stopFuelLevelEnd6 = d.fuelLevelEnd; stopDefLevel6 = d.defLevel; stopFuelType6 = d.fuelType
					stopFuelQtyStart6 = d.fuelQuantityStart; stopFuelQtyEnd6 = d.fuelQuantityEnd; stopDefQty6 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
					stopDefLevelStart6 = d.defLevelStart; stopDefQtyStart6 = d.defQuantityStart
					stopDefPrice6 = d.defPrice; loadStopFleet(6, d)
					if let exit = d.fuelExitTime { fuelExitTime6 = max(exit, fuelDateTime6) }
					createFuelLog6 = true
				}
			}
			// Transfer Hobbs/Tach/fuel level in as each stop's starting point, the moment the
			// pilot actually creates it — `createFuelLogN` turns out to only ever get set to
			// true when *reading back* an already-linked fuel log (or via the Stop Reason
			// picker's own "Fuel" case, in `Custom Views/9 TextView_Field Mods.swift`), never
			// as a direct reaction to typing a quantity for a brand-new non-fuel stop, so it
			// can't be relied on alone. The real "stop now exists" signal (matching
			// `stopIsActive`) is `fuelAddedN` going positive or `stopReasonN` going non-empty.
			// The stop's own Arrival Time is seeded from Departure's time too, but only on the
			// true 0->positive/empty->non-empty transition (using the onChange closure's old
			// value) — unlike the numeric chains, a timestamp has no "still unset" sentinel to
			// test on every call, so re-running it on every later edit would keep stomping a
			// time the pilot had already corrected.
			//
			// IMPORTANT: this must live on the EDIT-mode branch's view (the one above, closed
			// by the `.onAppear` right before this) — `EditTripLog`'s body is `if isEditing {
			// ...edit form... } else { ...read-only details... }`, and a first attempt at this
			// wired these same handlers onto the details-mode container below by mistake, where
			// they can never fire while the pilot is actually editing a stop.
			.modifier(StopSeedModifier(
				fuelAdded: [fuelAdded1, fuelAdded2, fuelAdded3, fuelAdded4, fuelAdded5, fuelAdded6],
				stopReason: [stopReason1, stopReason2, stopReason3, stopReason4, stopReason5, stopReason6],
				seed: { seedStopDateTime($0) },
				sync: { syncSequentialTripValues() }
			))
			.toolbar {
				ToolbarItem(placement: .automatic) {
					Button(isEditing ? "Cancel" : "Edit") {isEditing.toggle()}
						.buttonStyle(GrowingButton(buttonColor: Color.green))
				}
				ToolbarItem(placement: .automatic) {
					Button("Save") {
						// End editing so any field the user was still typing in writes
						// its value to the binding before it is read below.
						commitPendingTextEdits()
						// Give the field one run-loop turn to publish its committed
						// value into @State, then persist and leave edit mode.
						DispatchQueue.main.async {
							let oldName = dataSet.logName
							if oldName != logName && hasLinkedRecords(oldName) {
								showingRenameChoice = true
							} else {
								updateItem()
								isEditing = false
							}
						}
					}
					.buttonStyle(GrowingButton(buttonColor: Color.red))
					.confirmationDialog(
						"Travel Log Name Changed",
						isPresented: $showingRenameChoice,
						titleVisibility: .visible
					) {
						Button("Update Linked Attachments") {
							renameLinkedRecords(from: dataSet.logName, to: logName)
							updateItem()
							isEditing = false
						}
						Button("Save Without Updating Links", role: .destructive) {
							updateItem()
							isEditing = false
						}
						Button("Cancel", role: .cancel) { }
					} message: {
						Text("Renaming \"\(dataSet.logName)\" to \"\(logName)\" will break its link to any attachments unless they're updated to the new name. Update them now?")
					}
				}
			}
			
			}
		} else {
			
			// MARK: - Details Mode UI
			ScrollView {
				VStack{CreatedUpdatedText(created: createdAt, updated: updatedAt)}
				CardView {
					VStack {
						SectionText(label: "GENERAL")
							.onAppear {
								loadUnitsIfNeeded()
								refreshVehicleDetails()
								// get fuel log data if available
								if fuelAdded1Log != "" {
									let fuelLogData = getFuelLogData(saveLogId: fuelAdded1Log)
									fuelPrice1 = fuelLogData.fuelPrice
									fuelOdometer1 = fuelLogData.fuelOdometer
									fuelEngHours1 = fuelLogData.fuelEngHours
									fuelLocation1 = fuelLogData.fuelLocation
									oilAdded1 = fuelLogData.oilAdded
									stopTankAdded1 = fuelLogData.tankAdded; stopEngineOilAdded1 = fuelLogData.engineOilAdded; stopDeiceFluidAdded1 = fuelLogData.deiceFluidAdded; stopHydraulicFluidAdded1 = fuelLogData.hydraulicFluidAdded; stopBrakeFluidAdded1 = fuelLogData.brakeFluidAdded; stopEngineTach1 = fuelLogData.engineTach
									defAdded1 = fuelLogData.defAdded
									fuelNotes1 = fuelLogData.fuelNotes
									oilChecked1 = fuelLogData.oilChecked
									fuelDateTime1 = fuelLogData.fuelDateTime
									fuelStop1Image1 = fuelLogData.image1
									fuelStop1Image2 = fuelLogData.image2
									fuelStop1Image3 = fuelLogData.image3
									stopFuelLevelStart1 = fuelLogData.fuelLevelStart
									stopFuelLevelEnd1 = fuelLogData.fuelLevelEnd
									stopDefLevel1 = fuelLogData.defLevel
									stopFuelType1 = fuelLogData.fuelType
									stopFuelQtyStart1 = fuelLogData.fuelQuantityStart
									stopFuelQtyEnd1 = fuelLogData.fuelQuantityEnd
									stopDefQty1 = defQuantityOrDerived(fuelLogData, capacity: Float(vehicleDetails?.defCapacity ?? 0))
									stopDefLevelStart1 = fuelLogData.defLevelStart
									stopDefQtyStart1 = fuelLogData.defQuantityStart
									stopDefPrice1 = fuelLogData.defPrice; loadStopFleet(1, fuelLogData)
									if let exit = fuelLogData.fuelExitTime { fuelExitTime1 = max(exit, fuelDateTime1) }
									createFuelLog1 = true
								}
								if fuelAdded2Log != "" {
									let fuelLogData = getFuelLogData(saveLogId: fuelAdded2Log)
									fuelPrice2 = fuelLogData.fuelPrice
									fuelOdometer2 = fuelLogData.fuelOdometer
									fuelEngHours2 = fuelLogData.fuelEngHours
									fuelLocation2 = fuelLogData.fuelLocation
									oilAdded2 = fuelLogData.oilAdded
									stopTankAdded2 = fuelLogData.tankAdded; stopEngineOilAdded2 = fuelLogData.engineOilAdded; stopDeiceFluidAdded2 = fuelLogData.deiceFluidAdded; stopHydraulicFluidAdded2 = fuelLogData.hydraulicFluidAdded; stopBrakeFluidAdded2 = fuelLogData.brakeFluidAdded; stopEngineTach2 = fuelLogData.engineTach
									defAdded2 = fuelLogData.defAdded
									fuelNotes2 = fuelLogData.fuelNotes
									oilChecked2 = fuelLogData.oilChecked
									fuelDateTime2 = fuelLogData.fuelDateTime
									fuelStop2Image1 = fuelLogData.image1
									fuelStop2Image2 = fuelLogData.image2
									fuelStop2Image3 = fuelLogData.image3
									stopFuelLevelStart2 = fuelLogData.fuelLevelStart
									stopFuelLevelEnd2 = fuelLogData.fuelLevelEnd
									stopDefLevel2 = fuelLogData.defLevel
									stopFuelType2 = fuelLogData.fuelType
									stopFuelQtyStart2 = fuelLogData.fuelQuantityStart
									stopFuelQtyEnd2 = fuelLogData.fuelQuantityEnd
									stopDefQty2 = defQuantityOrDerived(fuelLogData, capacity: Float(vehicleDetails?.defCapacity ?? 0))
									stopDefLevelStart2 = fuelLogData.defLevelStart
									stopDefQtyStart2 = fuelLogData.defQuantityStart
									stopDefPrice2 = fuelLogData.defPrice; loadStopFleet(2, fuelLogData)
									if let exit = fuelLogData.fuelExitTime { fuelExitTime2 = max(exit, fuelDateTime2) }
									createFuelLog2 = true
								}
								if fuelAdded3Log != "" {
									let fuelLogData = getFuelLogData(saveLogId: fuelAdded3Log)
									fuelPrice3 = fuelLogData.fuelPrice
									fuelOdometer3 = fuelLogData.fuelOdometer
									fuelEngHours3 = fuelLogData.fuelEngHours
									fuelLocation3 = fuelLogData.fuelLocation
									oilAdded3 = fuelLogData.oilAdded
									stopTankAdded3 = fuelLogData.tankAdded; stopEngineOilAdded3 = fuelLogData.engineOilAdded; stopDeiceFluidAdded3 = fuelLogData.deiceFluidAdded; stopHydraulicFluidAdded3 = fuelLogData.hydraulicFluidAdded; stopBrakeFluidAdded3 = fuelLogData.brakeFluidAdded; stopEngineTach3 = fuelLogData.engineTach
									defAdded3 = fuelLogData.defAdded
									fuelNotes3 = fuelLogData.fuelNotes
									oilChecked3 = fuelLogData.oilChecked
									fuelDateTime3 = fuelLogData.fuelDateTime
									fuelStop3Image1 = fuelLogData.image1
									fuelStop3Image2 = fuelLogData.image2
									fuelStop3Image3 = fuelLogData.image3
									stopFuelLevelStart3 = fuelLogData.fuelLevelStart
									stopFuelLevelEnd3 = fuelLogData.fuelLevelEnd
									stopDefLevel3 = fuelLogData.defLevel
									stopFuelType3 = fuelLogData.fuelType
									stopFuelQtyStart3 = fuelLogData.fuelQuantityStart
									stopFuelQtyEnd3 = fuelLogData.fuelQuantityEnd
									stopDefQty3 = defQuantityOrDerived(fuelLogData, capacity: Float(vehicleDetails?.defCapacity ?? 0))
									stopDefLevelStart3 = fuelLogData.defLevelStart
									stopDefQtyStart3 = fuelLogData.defQuantityStart
									stopDefPrice3 = fuelLogData.defPrice; loadStopFleet(3, fuelLogData)
									if let exit = fuelLogData.fuelExitTime { fuelExitTime3 = max(exit, fuelDateTime3) }
									createFuelLog3 = true
								}
								if fuelAdded4Log != "" {
									let fuelLogData = getFuelLogData(saveLogId: fuelAdded4Log)
									fuelPrice4 = fuelLogData.fuelPrice
									fuelOdometer4 = fuelLogData.fuelOdometer
									fuelEngHours4 = fuelLogData.fuelEngHours
									fuelLocation4 = fuelLogData.fuelLocation
									oilAdded4 = fuelLogData.oilAdded
									stopTankAdded4 = fuelLogData.tankAdded; stopEngineOilAdded4 = fuelLogData.engineOilAdded; stopDeiceFluidAdded4 = fuelLogData.deiceFluidAdded; stopHydraulicFluidAdded4 = fuelLogData.hydraulicFluidAdded; stopBrakeFluidAdded4 = fuelLogData.brakeFluidAdded; stopEngineTach4 = fuelLogData.engineTach
									defAdded4 = fuelLogData.defAdded
									fuelNotes4 = fuelLogData.fuelNotes
									oilChecked4 = fuelLogData.oilChecked
									fuelDateTime4 = fuelLogData.fuelDateTime
									fuelStop4Image1 = fuelLogData.image1
									fuelStop4Image2 = fuelLogData.image2
									fuelStop4Image3 = fuelLogData.image3
									stopFuelLevelStart4 = fuelLogData.fuelLevelStart
									stopFuelLevelEnd4 = fuelLogData.fuelLevelEnd
									stopDefLevel4 = fuelLogData.defLevel
									stopFuelType4 = fuelLogData.fuelType
									stopFuelQtyStart4 = fuelLogData.fuelQuantityStart
									stopFuelQtyEnd4 = fuelLogData.fuelQuantityEnd
									stopDefQty4 = defQuantityOrDerived(fuelLogData, capacity: Float(vehicleDetails?.defCapacity ?? 0))
									stopDefLevelStart4 = fuelLogData.defLevelStart
									stopDefQtyStart4 = fuelLogData.defQuantityStart
									stopDefPrice4 = fuelLogData.defPrice; loadStopFleet(4, fuelLogData)
									if let exit = fuelLogData.fuelExitTime { fuelExitTime4 = max(exit, fuelDateTime4) }
									createFuelLog4 = true
								}
								if fuelAdded5Log != "" {
									let fuelLogData = getFuelLogData(saveLogId: fuelAdded5Log)
									fuelPrice5 = fuelLogData.fuelPrice
									fuelOdometer5 = fuelLogData.fuelOdometer
									fuelEngHours5 = fuelLogData.fuelEngHours
									fuelLocation5 = fuelLogData.fuelLocation
									oilAdded5 = fuelLogData.oilAdded
									stopTankAdded5 = fuelLogData.tankAdded; stopEngineOilAdded5 = fuelLogData.engineOilAdded; stopDeiceFluidAdded5 = fuelLogData.deiceFluidAdded; stopHydraulicFluidAdded5 = fuelLogData.hydraulicFluidAdded; stopBrakeFluidAdded5 = fuelLogData.brakeFluidAdded; stopEngineTach5 = fuelLogData.engineTach
									defAdded5 = fuelLogData.defAdded
									fuelNotes5 = fuelLogData.fuelNotes
									oilChecked5 = fuelLogData.oilChecked
									fuelDateTime5 = fuelLogData.fuelDateTime
									fuelStop5Image1 = fuelLogData.image1
									fuelStop5Image2 = fuelLogData.image2
									fuelStop5Image3 = fuelLogData.image3
									stopFuelLevelStart5 = fuelLogData.fuelLevelStart
									stopFuelLevelEnd5 = fuelLogData.fuelLevelEnd
									stopDefLevel5 = fuelLogData.defLevel
									stopFuelType5 = fuelLogData.fuelType
									stopFuelQtyStart5 = fuelLogData.fuelQuantityStart
									stopFuelQtyEnd5 = fuelLogData.fuelQuantityEnd
									stopDefQty5 = defQuantityOrDerived(fuelLogData, capacity: Float(vehicleDetails?.defCapacity ?? 0))
									stopDefLevelStart5 = fuelLogData.defLevelStart
									stopDefQtyStart5 = fuelLogData.defQuantityStart
									stopDefPrice5 = fuelLogData.defPrice; loadStopFleet(5, fuelLogData)
									if let exit = fuelLogData.fuelExitTime { fuelExitTime5 = max(exit, fuelDateTime5) }
									createFuelLog5 = true
								}
								if fuelAdded6Log != "" {
									let fuelLogData = getFuelLogData(saveLogId: fuelAdded6Log)
									fuelPrice6 = fuelLogData.fuelPrice
									fuelOdometer6 = fuelLogData.fuelOdometer
									fuelEngHours6 = fuelLogData.fuelEngHours
									fuelLocation6 = fuelLogData.fuelLocation
									oilAdded6 = fuelLogData.oilAdded
									stopTankAdded6 = fuelLogData.tankAdded; stopEngineOilAdded6 = fuelLogData.engineOilAdded; stopDeiceFluidAdded6 = fuelLogData.deiceFluidAdded; stopHydraulicFluidAdded6 = fuelLogData.hydraulicFluidAdded; stopBrakeFluidAdded6 = fuelLogData.brakeFluidAdded; stopEngineTach6 = fuelLogData.engineTach
									defAdded6 = fuelLogData.defAdded
									fuelNotes6 = fuelLogData.fuelNotes
									oilChecked6 = fuelLogData.oilChecked
									fuelDateTime6 = fuelLogData.fuelDateTime
									fuelStop6Image1 = fuelLogData.image1
									fuelStop6Image2 = fuelLogData.image2
									fuelStop6Image3 = fuelLogData.image3
									stopFuelLevelStart6 = fuelLogData.fuelLevelStart
									stopFuelLevelEnd6 = fuelLogData.fuelLevelEnd
									stopDefLevel6 = fuelLogData.defLevel
									stopFuelType6 = fuelLogData.fuelType
									stopFuelQtyStart6 = fuelLogData.fuelQuantityStart
									stopFuelQtyEnd6 = fuelLogData.fuelQuantityEnd
									stopDefQty6 = defQuantityOrDerived(fuelLogData, capacity: Float(vehicleDetails?.defCapacity ?? 0))
									stopDefLevelStart6 = fuelLogData.defLevelStart
									stopDefQtyStart6 = fuelLogData.defQuantityStart
									stopDefPrice6 = fuelLogData.defPrice; loadStopFleet(6, fuelLogData)
									if let exit = fuelLogData.fuelExitTime { fuelExitTime6 = max(exit, fuelDateTime6) }
									createFuelLog6 = true
								}
							}
						HStack{LabelDataText(label: "Name", data: dataSet.logName)}
						if !tripGroup.isEmpty {
							HStack{LabelDataText(label: "Trip Group", data: tripGroup)}
						}
						HStack{LabelDataText(label: Vertical.current.assetSingular, data: Functions().getVehicleDisplayName(vehicleId: dataSet.vehicleId, context: modelContext))}
						if dataSet.vehicleTowed && Vertical.current.id != .aviation {
							HStack{LabelDataText(label: "Towed \(Vertical.current.assetSingular)", data: Functions().getVehicleDisplayName(vehicleId: dataSet.vehicleIdTowed, context: modelContext))}
							HStack{LabelDataText(label: "Towed to Date", data: "\(towedDistanceToDate(for: dataSet.vehicleIdTowed, includeCurrentTrip: false).formatted()) \(unit(UnitIndex.distance))")}
						}
							HStack{ LabelDataText(label: "Status", data: dataSet.inactive ? "Inactive" : "Active") }
					}
				}
				
				CardView {
					VStack {
						SectionBanner(label: Vertical.current.id == .aviation ? "DEPARTURE" : "TRAVEL START", color: .tripPhaseStart)
						HStack{LabelDataText(label: "Depart", data: "\(functions.formatDate_DDMMMyy_HHmm(date:dataSet.tripDateTimeStart))")}
						if dataSet.locationStart != "" {
							HStack{LabelDataText(label: "Location", data: "\(dataSet.locationStart)")}
						}
						if Vertical.current.visibleFieldGroups.contains(.odometer) {
							HStack{LabelDataText(label: Vertical.current.distanceMeterLabel, data: "\(localizedDecimal(dataSet.odometerStartValue, 1)) \(unit(UnitIndex.distance))")}
						}
						if dataSet.engHoursStart > 0 {
							HStack{LabelDataNumber(label: "\(Vertical.current.hoursMeterLabel):", data: dataSet.engHoursStart, fractionalLength: 1)}
						}
						if Vertical.current.id == .aviation {
							ForEach(1...stopEngineCount, id: \.self) { engineNumber in
								let tach = engineNumber <= dataSet.engineTachStart.count ? dataSet.engineTachStart[engineNumber - 1] : 0
								if tach > 0 {
									HStack{LabelDataNumber(label: "\(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)}
								}
							}
						}
						if vehicleFuelTankCount > 1 {
							ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
								HStack{LabelDataText(label: fuelTankName(tankNumber), data: quantityText(tankQuantityStartBinding(tankNumber).wrappedValue, unitLabel: unit(UnitIndex.fuel)))}
							}
						} else if dataSet.fuelLevelStart != "" {
							HStack{LabelDataText(label: "Fuel Level", data: quantityText(dataSet.fuelQuantityStart, unitLabel: unit(UnitIndex.fuel)))}
							StickReadout(depths: StickDepths.unpack(dataSet.startStickDepthsPacked), tanks: selectedVehicle?.stickTanks ?? [])
						}
						if Vertical.current.id != .aviation {
							let defQtyStart = dataSet.defQuantityStart > 0
							? dataSet.defQuantityStart
							: dataSet.defLevel1 * Float(vehicleDetails?.defCapacity ?? 0)
							if defQtyStart > 0 {
								HStack{LabelDataText(label: "DEF Level", data: quantityText(defQtyStart, unitLabel: unit(UnitIndex.def)))}
							}
						}
						let startChecks = Vertical.current.id == .land
							? checkedFluidList([
								("Engine Oil", dataSet.startOilChecked),
								("Engine Coolant", dataSet.startEngineCoolantChecked),
								("Secondary Coolant", dataSet.startSecondaryCoolantChecked),
								("Power Steering", dataSet.startPowerSteeringChecked),
								("Brake", dataSet.startBrakeFluidChecked),
								("Transmission", dataSet.startTransmissionFluidChecked),
								("Rear Axle", dataSet.startRearAxleChecked),
								("Front Axle", dataSet.startFrontAxleChecked),
								("Fuel/Water Separator", dataSet.startFuelWaterSeparatorChecked),
								("Air System Water Bleed", dataSet.startAirSystemWaterBleedChecked)
							])
							: FluidCheckList.currentLabels.filter { FluidCheckList.unpack(dataSet.startCheckedFluidItemsPacked).contains($0) }.joined(separator: ", ")
						if !startChecks.isEmpty {
							HStack{LabelDataText(label: "Fluids Checked", data: startChecks)}
						}
						if Vertical.current.id == .land, let stick = stickText(packed: dataSet.startCheckedFluidItemsPacked, depths: StickDepths.unpack(dataSet.startStickDepthsPacked)) {
							HStack{LabelDataText(label: "Fuel Tank Stick", data: stick)}
						}
					}
				}
				
				// Hidden when no enroute stops were recorded
				if hasStopsEnroute {
					CardView {
					VStack {
						SectionBanner(label: "ENROUTE STOPS", color: .tripPhaseStop)
						if dataSet.fuelAdded1 > 0 || !stopReason1.isEmpty {
						VStack(alignment: .leading, spacing: 4) {
							StatsBox(title: stopReason1.isEmpty ? "STOP DETAILS" : "STOP DETAILS - \(stopReason1.uppercased())", color: Color.blue) {
								if !fuelLocation1.isEmpty { HStack{LabelDataText(label: "Location", data: fuelLocation1)} }
								HStack{LabelDataText(label: "Arrive", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelDateTime1))")}
								if fuelExitTime1 > fuelDateTime1 {
									HStack{LabelDataText(label: "Depart", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelExitTime1))")}
									HStack{LabelDataText(label: "Stopped Time", data: stoppedTimeText(from: fuelDateTime1, to: fuelExitTime1))}
								}
								if !stopComment1.isEmpty { HStack{LabelDataText(label: "Notes", data: stopComment1)} }
								if !fuelAdded1Log.isEmpty, Vertical.current.visibleFieldGroups.contains(.odometer), fuelOdometer1 > 0 { HStack{LabelDataText(label: "Odometer", data: "\(Int(fuelOdometer1)) \(unit(UnitIndex.distance))")} }
							}
							if (stopReason1 == "Fuel" && dataSet.fuelAdded1 > 0) || !fuelAdded1Log.isEmpty {
								StatsBox(title: "FUEL", color: Color.orange) {
								if stopReason1 == "Fuel" && dataSet.fuelAdded1 > 0 {
									HStack{LabelDataNumber(label: "Fuel (\(unit(UnitIndex.fuel)))", data: dataSet.fuelAdded1, fractionalLength: 1)}
								}
								if !fuelAdded1Log.isEmpty {
									if !stopFuelType1.isEmpty { HStack{LabelDataText(label: "  Fuel Type", data: stopFuelType1)} }
									ForEach(1...stopEngineCount, id: \.self) { engineNumber in let tach = engineNumber <= stopEngineTach1.count ? stopEngineTach1[engineNumber - 1] : 0; if tach > 0 { HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)} } }
									let fuelStartText1 = quantityText(stopFuelQtyStart1, unitLabel: unit(UnitIndex.fuel))
									let fuelEndText1 = quantityText(stopFuelQtyEnd1, unitLabel: unit(UnitIndex.fuel))
									HStack{LabelDataText(label: "  Fuel Level", data: "\(fuelStartText1) to \(fuelEndText1)")}
									StickReadout(depths: stickDepth1, tanks: selectedVehicle?.stickTanks ?? [])
									if vehicleFuelTankCount > 1 {
										ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
											let added = tankNumber <= stopTankAdded1.count ? stopTankAdded1[tankNumber - 1] : 0
											if added > 0 {
												HStack{LabelDataNumber(label: "  \(fuelTankName(tankNumber)) Added", data: added, fractionalLength: 1)}
											}
										}
									}
								}
								}
							}
							if fuelPrice1 > 0 || !(stopFleetCards[1] ?? "").isEmpty {
								StatsBox(title: "COST", color: Color.green) {
								if fuelPrice1 > 0 { HStack{LabelDataCurrency(label: "Pump Price", data: fuelPrice1, unit: "/ \(unit(UnitIndex.fuel))")} }
								stopFleetDetails(1)
								}
							}
							if !fuelAdded1Log.isEmpty && stopHasFluids(1) {
								StatsBox(title: "FLUIDS", color: Color.gray) {
								ForEach(1...stopEngineCount, id: \.self) { engineNumber in
									let amount = engineNumber <= stopEngineOilAdded1.count ? stopEngineOilAdded1[engineNumber - 1] : 0
									if amount > 0 {
										HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Oil Added", data: amount, fractionalLength: 1)}
									}
								}
								if stopDeiceFluidAdded1 > 0 {
									HStack{LabelDataNumber(label: "  Deice Fluid Added", data: stopDeiceFluidAdded1, fractionalLength: 1)}
								}
								if stopHydraulicFluidAdded1 > 0 {
									HStack{LabelDataNumber(label: "  Hydraulic Fluid Added", data: stopHydraulicFluidAdded1, fractionalLength: 1)}
								}
								if stopBrakeFluidAdded1 > 0 {
									HStack{LabelDataNumber(label: "  Brake Fluid Added", data: stopBrakeFluidAdded1, fractionalLength: 1)}
								}
								if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
									if defAdded1 > 0 {
										if stopDefLevelStart1 > 0 || stopDefQtyStart1 > 0 {
											HStack{LabelDataText(label: "  DEF Level Start", data: quantityText(stopDefQtyStart1, unitLabel: unit(UnitIndex.def)))}
										}
										if stopDefPrice1 > 0 {
											HStack{LabelDataCurrency(label: "  DEF Price", data: stopDefPrice1, unit: "/ \(unit(UnitIndex.def))")}
											HStack{LabelDataCurrency(label: "  DEF Cost", data: stopDefPrice1 * defAdded1, unit: "")}
										}
										if stopDefLevel1 > 0 || stopDefQty1 > 0 {
											HStack{LabelDataText(label: "  DEF Level End", data: quantityText(stopDefQty1, unitLabel: unit(UnitIndex.def)))}
										}
									} else if stopDefLevel1 > 0 || stopDefQty1 > 0 {
										HStack{LabelDataText(label: "  DEF Level", data: quantityText(stopDefQty1, unitLabel: unit(UnitIndex.def)))}
									}
								}
														}
							}
							if fuelStop1Image1 != nil || fuelStop1Image2 != nil || fuelStop1Image3 != nil {
								HStack(spacing: 8) {
									FuelStop_ImageThumb(imageData: fuelStop1Image1)
									FuelStop_ImageThumb(imageData: fuelStop1Image2)
									FuelStop_ImageThumb(imageData: fuelStop1Image3)
								}
							}
						}
						.cardStyle(backgroundColor: Color.accentColor.opacity(0.5))
						// .ultraThinMaterial reads as barely-there against a dark background —
						// add a visible tinted border in dark mode only so the card still reads
						// as its own surface; light mode already has enough contrast.
						.overlay(
							RoundedRectangle(cornerRadius: 14, style: .continuous)
								.stroke(colorScheme == .dark ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1.5)
						)
						.overlay(alignment: .topLeading) { stopNumberBadge(1) }
						}
						if dataSet.fuelAdded2 > 0 || !stopReason2.isEmpty {
						VStack(alignment: .leading, spacing: 4) {
							StatsBox(title: stopReason2.isEmpty ? "STOP DETAILS" : "STOP DETAILS - \(stopReason2.uppercased())", color: Color.blue) {
								if !fuelLocation2.isEmpty { HStack{LabelDataText(label: "Location", data: fuelLocation2)} }
								HStack{LabelDataText(label: "Arrive", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelDateTime2))")}
								if fuelExitTime2 > fuelDateTime2 {
									HStack{LabelDataText(label: "Depart", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelExitTime2))")}
									HStack{LabelDataText(label: "Stopped Time", data: stoppedTimeText(from: fuelDateTime2, to: fuelExitTime2))}
								}
								if !stopComment2.isEmpty { HStack{LabelDataText(label: "Notes", data: stopComment2)} }
								if !fuelAdded2Log.isEmpty, Vertical.current.visibleFieldGroups.contains(.odometer), fuelOdometer2 > 0 { HStack{LabelDataText(label: "Odometer", data: "\(Int(fuelOdometer2)) \(unit(UnitIndex.distance))")} }
							}
							if (stopReason2 == "Fuel" && dataSet.fuelAdded2 > 0) || !fuelAdded2Log.isEmpty {
								StatsBox(title: "FUEL", color: Color.orange) {
								if stopReason2 == "Fuel" && dataSet.fuelAdded2 > 0 {
									HStack{LabelDataNumber(label: "Fuel (\(unit(UnitIndex.fuel)))", data: dataSet.fuelAdded2, fractionalLength: 1)}
								}
								if !fuelAdded2Log.isEmpty {
									if !stopFuelType2.isEmpty { HStack{LabelDataText(label: "  Fuel Type", data: stopFuelType2)} }
									ForEach(1...stopEngineCount, id: \.self) { engineNumber in let tach = engineNumber <= stopEngineTach2.count ? stopEngineTach2[engineNumber - 1] : 0; if tach > 0 { HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)} } }
									let fuelStartText2 = quantityText(stopFuelQtyStart2, unitLabel: unit(UnitIndex.fuel))
									let fuelEndText2 = quantityText(stopFuelQtyEnd2, unitLabel: unit(UnitIndex.fuel))
									HStack{LabelDataText(label: "  Fuel Level", data: "\(fuelStartText2) to \(fuelEndText2)")}
									StickReadout(depths: stickDepth2, tanks: selectedVehicle?.stickTanks ?? [])
									if vehicleFuelTankCount > 1 {
										ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
											let added = tankNumber <= stopTankAdded2.count ? stopTankAdded2[tankNumber - 1] : 0
											if added > 0 {
												HStack{LabelDataNumber(label: "  \(fuelTankName(tankNumber)) Added", data: added, fractionalLength: 1)}
											}
										}
									}
								}
								}
							}
							if fuelPrice2 > 0 || !(stopFleetCards[2] ?? "").isEmpty {
								StatsBox(title: "COST", color: Color.green) {
								if fuelPrice2 > 0 { HStack{LabelDataCurrency(label: "Pump Price", data: fuelPrice2, unit: "/ \(unit(UnitIndex.fuel))")} }
								stopFleetDetails(2)
								}
							}
							if !fuelAdded2Log.isEmpty && stopHasFluids(2) {
								StatsBox(title: "FLUIDS", color: Color.gray) {
								ForEach(1...stopEngineCount, id: \.self) { engineNumber in
									let amount = engineNumber <= stopEngineOilAdded2.count ? stopEngineOilAdded2[engineNumber - 1] : 0
									if amount > 0 {
										HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Oil Added", data: amount, fractionalLength: 1)}
									}
								}
								if stopDeiceFluidAdded2 > 0 {
									HStack{LabelDataNumber(label: "  Deice Fluid Added", data: stopDeiceFluidAdded2, fractionalLength: 1)}
								}
								if stopHydraulicFluidAdded2 > 0 {
									HStack{LabelDataNumber(label: "  Hydraulic Fluid Added", data: stopHydraulicFluidAdded2, fractionalLength: 1)}
								}
								if stopBrakeFluidAdded2 > 0 {
									HStack{LabelDataNumber(label: "  Brake Fluid Added", data: stopBrakeFluidAdded2, fractionalLength: 1)}
								}
								if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
									if defAdded2 > 0 {
										if stopDefLevelStart2 > 0 || stopDefQtyStart2 > 0 {
											HStack{LabelDataText(label: "  DEF Level Start", data: quantityText(stopDefQtyStart2, unitLabel: unit(UnitIndex.def)))}
										}
										if stopDefPrice2 > 0 {
											HStack{LabelDataCurrency(label: "  DEF Price", data: stopDefPrice2, unit: "/ \(unit(UnitIndex.def))")}
											HStack{LabelDataCurrency(label: "  DEF Cost", data: stopDefPrice2 * defAdded2, unit: "")}
										}
										if stopDefLevel2 > 0 || stopDefQty2 > 0 {
											HStack{LabelDataText(label: "  DEF Level End", data: quantityText(stopDefQty2, unitLabel: unit(UnitIndex.def)))}
										}
									} else if stopDefLevel2 > 0 || stopDefQty2 > 0 {
										HStack{LabelDataText(label: "  DEF Level", data: quantityText(stopDefQty2, unitLabel: unit(UnitIndex.def)))}
									}
								}
														}
							}
							if fuelStop2Image1 != nil || fuelStop2Image2 != nil || fuelStop2Image3 != nil {
								HStack(spacing: 8) {
									FuelStop_ImageThumb(imageData: fuelStop2Image1)
									FuelStop_ImageThumb(imageData: fuelStop2Image2)
									FuelStop_ImageThumb(imageData: fuelStop2Image3)
								}
							}
						}
						.cardStyle(backgroundColor: Color.accentColor.opacity(0.5))
						// .ultraThinMaterial reads as barely-there against a dark background —
						// add a visible tinted border in dark mode only so the card still reads
						// as its own surface; light mode already has enough contrast.
						.overlay(
							RoundedRectangle(cornerRadius: 14, style: .continuous)
								.stroke(colorScheme == .dark ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1.5)
						)
						.overlay(alignment: .topLeading) { stopNumberBadge(2) }
						}
						if dataSet.fuelAdded3 > 0 || !stopReason3.isEmpty {
						VStack(alignment: .leading, spacing: 4) {
							StatsBox(title: stopReason3.isEmpty ? "STOP DETAILS" : "STOP DETAILS - \(stopReason3.uppercased())", color: Color.blue) {
								if !fuelLocation3.isEmpty { HStack{LabelDataText(label: "Location", data: fuelLocation3)} }
								HStack{LabelDataText(label: "Arrive", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelDateTime3))")}
								if fuelExitTime3 > fuelDateTime3 {
									HStack{LabelDataText(label: "Depart", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelExitTime3))")}
									HStack{LabelDataText(label: "Stopped Time", data: stoppedTimeText(from: fuelDateTime3, to: fuelExitTime3))}
								}
								if !stopComment3.isEmpty { HStack{LabelDataText(label: "Notes", data: stopComment3)} }
								if !fuelAdded3Log.isEmpty, Vertical.current.visibleFieldGroups.contains(.odometer), fuelOdometer3 > 0 { HStack{LabelDataText(label: "Odometer", data: "\(Int(fuelOdometer3)) \(unit(UnitIndex.distance))")} }
							}
							if (stopReason3 == "Fuel" && dataSet.fuelAdded3 > 0) || !fuelAdded3Log.isEmpty {
								StatsBox(title: "FUEL", color: Color.orange) {
								if stopReason3 == "Fuel" && dataSet.fuelAdded3 > 0 {
									HStack{LabelDataNumber(label: "Fuel (\(unit(UnitIndex.fuel)))", data: dataSet.fuelAdded3, fractionalLength: 1)}
								}
								if !fuelAdded3Log.isEmpty {
									if !stopFuelType3.isEmpty { HStack{LabelDataText(label: "  Fuel Type", data: stopFuelType3)} }
									ForEach(1...stopEngineCount, id: \.self) { engineNumber in let tach = engineNumber <= stopEngineTach3.count ? stopEngineTach3[engineNumber - 1] : 0; if tach > 0 { HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)} } }
									let fuelStartText3 = quantityText(stopFuelQtyStart3, unitLabel: unit(UnitIndex.fuel))
									let fuelEndText3 = quantityText(stopFuelQtyEnd3, unitLabel: unit(UnitIndex.fuel))
									HStack{LabelDataText(label: "  Fuel Level", data: "\(fuelStartText3) to \(fuelEndText3)")}
									StickReadout(depths: stickDepth3, tanks: selectedVehicle?.stickTanks ?? [])
									if vehicleFuelTankCount > 1 {
										ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
											let added = tankNumber <= stopTankAdded3.count ? stopTankAdded3[tankNumber - 1] : 0
											if added > 0 {
												HStack{LabelDataNumber(label: "  \(fuelTankName(tankNumber)) Added", data: added, fractionalLength: 1)}
											}
										}
									}
								}
								}
							}
							if fuelPrice3 > 0 || !(stopFleetCards[3] ?? "").isEmpty {
								StatsBox(title: "COST", color: Color.green) {
								if fuelPrice3 > 0 { HStack{LabelDataCurrency(label: "Pump Price", data: fuelPrice3, unit: "/ \(unit(UnitIndex.fuel))")} }
								stopFleetDetails(3)
								}
							}
							if !fuelAdded3Log.isEmpty && stopHasFluids(3) {
								StatsBox(title: "FLUIDS", color: Color.gray) {
								ForEach(1...stopEngineCount, id: \.self) { engineNumber in
									let amount = engineNumber <= stopEngineOilAdded3.count ? stopEngineOilAdded3[engineNumber - 1] : 0
									if amount > 0 {
										HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Oil Added", data: amount, fractionalLength: 1)}
									}
								}
								if stopDeiceFluidAdded3 > 0 {
									HStack{LabelDataNumber(label: "  Deice Fluid Added", data: stopDeiceFluidAdded3, fractionalLength: 1)}
								}
								if stopHydraulicFluidAdded3 > 0 {
									HStack{LabelDataNumber(label: "  Hydraulic Fluid Added", data: stopHydraulicFluidAdded3, fractionalLength: 1)}
								}
								if stopBrakeFluidAdded3 > 0 {
									HStack{LabelDataNumber(label: "  Brake Fluid Added", data: stopBrakeFluidAdded3, fractionalLength: 1)}
								}
								if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
									if defAdded3 > 0 {
										if stopDefLevelStart3 > 0 || stopDefQtyStart3 > 0 {
											HStack{LabelDataText(label: "  DEF Level Start", data: quantityText(stopDefQtyStart3, unitLabel: unit(UnitIndex.def)))}
										}
										if stopDefPrice3 > 0 {
											HStack{LabelDataCurrency(label: "  DEF Price", data: stopDefPrice3, unit: "/ \(unit(UnitIndex.def))")}
											HStack{LabelDataCurrency(label: "  DEF Cost", data: stopDefPrice3 * defAdded3, unit: "")}
										}
										if stopDefLevel3 > 0 || stopDefQty3 > 0 {
											HStack{LabelDataText(label: "  DEF Level End", data: quantityText(stopDefQty3, unitLabel: unit(UnitIndex.def)))}
										}
									} else if stopDefLevel3 > 0 || stopDefQty3 > 0 {
										HStack{LabelDataText(label: "  DEF Level", data: quantityText(stopDefQty3, unitLabel: unit(UnitIndex.def)))}
									}
								}
														}
							}
							if fuelStop3Image1 != nil || fuelStop3Image2 != nil || fuelStop3Image3 != nil {
								HStack(spacing: 8) {
									FuelStop_ImageThumb(imageData: fuelStop3Image1)
									FuelStop_ImageThumb(imageData: fuelStop3Image2)
									FuelStop_ImageThumb(imageData: fuelStop3Image3)
								}
							}
						}
						.cardStyle(backgroundColor: Color.accentColor.opacity(0.5))
						// .ultraThinMaterial reads as barely-there against a dark background —
						// add a visible tinted border in dark mode only so the card still reads
						// as its own surface; light mode already has enough contrast.
						.overlay(
							RoundedRectangle(cornerRadius: 14, style: .continuous)
								.stroke(colorScheme == .dark ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1.5)
						)
						.overlay(alignment: .topLeading) { stopNumberBadge(3) }
						}
						if dataSet.fuelAdded4 > 0 || !stopReason4.isEmpty {
						VStack(alignment: .leading, spacing: 4) {
							StatsBox(title: stopReason4.isEmpty ? "STOP DETAILS" : "STOP DETAILS - \(stopReason4.uppercased())", color: Color.blue) {
								if !fuelLocation4.isEmpty { HStack{LabelDataText(label: "Location", data: fuelLocation4)} }
								HStack{LabelDataText(label: "Arrive", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelDateTime4))")}
								if fuelExitTime4 > fuelDateTime4 {
									HStack{LabelDataText(label: "Depart", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelExitTime4))")}
									HStack{LabelDataText(label: "Stopped Time", data: stoppedTimeText(from: fuelDateTime4, to: fuelExitTime4))}
								}
								if !stopComment4.isEmpty { HStack{LabelDataText(label: "Notes", data: stopComment4)} }
								if !fuelAdded4Log.isEmpty, Vertical.current.visibleFieldGroups.contains(.odometer), fuelOdometer4 > 0 { HStack{LabelDataText(label: "Odometer", data: "\(Int(fuelOdometer4)) \(unit(UnitIndex.distance))")} }
							}
							if (stopReason4 == "Fuel" && dataSet.fuelAdded4 > 0) || !fuelAdded4Log.isEmpty {
								StatsBox(title: "FUEL", color: Color.orange) {
								if stopReason4 == "Fuel" && dataSet.fuelAdded4 > 0 {
									HStack{LabelDataNumber(label: "Fuel (\(unit(UnitIndex.fuel)))", data: dataSet.fuelAdded4, fractionalLength: 1)}
								}
								if !fuelAdded4Log.isEmpty {
									if !stopFuelType4.isEmpty { HStack{LabelDataText(label: "  Fuel Type", data: stopFuelType4)} }
									ForEach(1...stopEngineCount, id: \.self) { engineNumber in let tach = engineNumber <= stopEngineTach4.count ? stopEngineTach4[engineNumber - 1] : 0; if tach > 0 { HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)} } }
									let fuelStartText4 = quantityText(stopFuelQtyStart4, unitLabel: unit(UnitIndex.fuel))
									let fuelEndText4 = quantityText(stopFuelQtyEnd4, unitLabel: unit(UnitIndex.fuel))
									HStack{LabelDataText(label: "  Fuel Level", data: "\(fuelStartText4) to \(fuelEndText4)")}
									StickReadout(depths: stickDepth4, tanks: selectedVehicle?.stickTanks ?? [])
									if vehicleFuelTankCount > 1 {
										ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
											let added = tankNumber <= stopTankAdded4.count ? stopTankAdded4[tankNumber - 1] : 0
											if added > 0 {
												HStack{LabelDataNumber(label: "  \(fuelTankName(tankNumber)) Added", data: added, fractionalLength: 1)}
											}
										}
									}
								}
								}
							}
							if fuelPrice4 > 0 || !(stopFleetCards[4] ?? "").isEmpty {
								StatsBox(title: "COST", color: Color.green) {
								if fuelPrice4 > 0 { HStack{LabelDataCurrency(label: "Pump Price", data: fuelPrice4, unit: "/ \(unit(UnitIndex.fuel))")} }
								stopFleetDetails(4)
								}
							}
							if !fuelAdded4Log.isEmpty && stopHasFluids(4) {
								StatsBox(title: "FLUIDS", color: Color.gray) {
								ForEach(1...stopEngineCount, id: \.self) { engineNumber in
									let amount = engineNumber <= stopEngineOilAdded4.count ? stopEngineOilAdded4[engineNumber - 1] : 0
									if amount > 0 {
										HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Oil Added", data: amount, fractionalLength: 1)}
									}
								}
								if stopDeiceFluidAdded4 > 0 {
									HStack{LabelDataNumber(label: "  Deice Fluid Added", data: stopDeiceFluidAdded4, fractionalLength: 1)}
								}
								if stopHydraulicFluidAdded4 > 0 {
									HStack{LabelDataNumber(label: "  Hydraulic Fluid Added", data: stopHydraulicFluidAdded4, fractionalLength: 1)}
								}
								if stopBrakeFluidAdded4 > 0 {
									HStack{LabelDataNumber(label: "  Brake Fluid Added", data: stopBrakeFluidAdded4, fractionalLength: 1)}
								}
								if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
									if defAdded4 > 0 {
										if stopDefLevelStart4 > 0 || stopDefQtyStart4 > 0 {
											HStack{LabelDataText(label: "  DEF Level Start", data: quantityText(stopDefQtyStart4, unitLabel: unit(UnitIndex.def)))}
										}
										if stopDefPrice4 > 0 {
											HStack{LabelDataCurrency(label: "  DEF Price", data: stopDefPrice4, unit: "/ \(unit(UnitIndex.def))")}
											HStack{LabelDataCurrency(label: "  DEF Cost", data: stopDefPrice4 * defAdded4, unit: "")}
										}
										if stopDefLevel4 > 0 || stopDefQty4 > 0 {
											HStack{LabelDataText(label: "  DEF Level End", data: quantityText(stopDefQty4, unitLabel: unit(UnitIndex.def)))}
										}
									} else if stopDefLevel4 > 0 || stopDefQty4 > 0 {
										HStack{LabelDataText(label: "  DEF Level", data: quantityText(stopDefQty4, unitLabel: unit(UnitIndex.def)))}
									}
								}
														}
							}
							if fuelStop4Image1 != nil || fuelStop4Image2 != nil || fuelStop4Image3 != nil {
								HStack(spacing: 8) {
									FuelStop_ImageThumb(imageData: fuelStop4Image1)
									FuelStop_ImageThumb(imageData: fuelStop4Image2)
									FuelStop_ImageThumb(imageData: fuelStop4Image3)
								}
							}
						}
						.cardStyle(backgroundColor: Color.accentColor.opacity(0.5))
						// .ultraThinMaterial reads as barely-there against a dark background —
						// add a visible tinted border in dark mode only so the card still reads
						// as its own surface; light mode already has enough contrast.
						.overlay(
							RoundedRectangle(cornerRadius: 14, style: .continuous)
								.stroke(colorScheme == .dark ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1.5)
						)
						.overlay(alignment: .topLeading) { stopNumberBadge(4) }
						}
						if dataSet.fuelAdded5 > 0 || !stopReason5.isEmpty {
						VStack(alignment: .leading, spacing: 4) {
							StatsBox(title: stopReason5.isEmpty ? "STOP DETAILS" : "STOP DETAILS - \(stopReason5.uppercased())", color: Color.blue) {
								if !fuelLocation5.isEmpty { HStack{LabelDataText(label: "Location", data: fuelLocation5)} }
								HStack{LabelDataText(label: "Arrive", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelDateTime5))")}
								if fuelExitTime5 > fuelDateTime5 {
									HStack{LabelDataText(label: "Depart", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelExitTime5))")}
									HStack{LabelDataText(label: "Stopped Time", data: stoppedTimeText(from: fuelDateTime5, to: fuelExitTime5))}
								}
								if !stopComment5.isEmpty { HStack{LabelDataText(label: "Notes", data: stopComment5)} }
								if !fuelAdded5Log.isEmpty, Vertical.current.visibleFieldGroups.contains(.odometer), fuelOdometer5 > 0 { HStack{LabelDataText(label: "Odometer", data: "\(Int(fuelOdometer5)) \(unit(UnitIndex.distance))")} }
							}
							if (stopReason5 == "Fuel" && dataSet.fuelAdded5 > 0) || !fuelAdded5Log.isEmpty {
								StatsBox(title: "FUEL", color: Color.orange) {
								if stopReason5 == "Fuel" && dataSet.fuelAdded5 > 0 {
									HStack{LabelDataNumber(label: "Fuel (\(unit(UnitIndex.fuel)))", data: dataSet.fuelAdded5, fractionalLength: 1)}
								}
								if !fuelAdded5Log.isEmpty {
									if !stopFuelType5.isEmpty { HStack{LabelDataText(label: "  Fuel Type", data: stopFuelType5)} }
									ForEach(1...stopEngineCount, id: \.self) { engineNumber in let tach = engineNumber <= stopEngineTach5.count ? stopEngineTach5[engineNumber - 1] : 0; if tach > 0 { HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)} } }
									let fuelStartText5 = quantityText(stopFuelQtyStart5, unitLabel: unit(UnitIndex.fuel))
									let fuelEndText5 = quantityText(stopFuelQtyEnd5, unitLabel: unit(UnitIndex.fuel))
									HStack{LabelDataText(label: "  Fuel Level", data: "\(fuelStartText5) to \(fuelEndText5)")}
									StickReadout(depths: stickDepth5, tanks: selectedVehicle?.stickTanks ?? [])
									if vehicleFuelTankCount > 1 {
										ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
											let added = tankNumber <= stopTankAdded5.count ? stopTankAdded5[tankNumber - 1] : 0
											if added > 0 {
												HStack{LabelDataNumber(label: "  \(fuelTankName(tankNumber)) Added", data: added, fractionalLength: 1)}
											}
										}
									}
								}
								}
							}
							if fuelPrice5 > 0 || !(stopFleetCards[5] ?? "").isEmpty {
								StatsBox(title: "COST", color: Color.green) {
								if fuelPrice5 > 0 { HStack{LabelDataCurrency(label: "Pump Price", data: fuelPrice5, unit: "/ \(unit(UnitIndex.fuel))")} }
								stopFleetDetails(5)
								}
							}
							if !fuelAdded5Log.isEmpty && stopHasFluids(5) {
								StatsBox(title: "FLUIDS", color: Color.gray) {
								ForEach(1...stopEngineCount, id: \.self) { engineNumber in
									let amount = engineNumber <= stopEngineOilAdded5.count ? stopEngineOilAdded5[engineNumber - 1] : 0
									if amount > 0 {
										HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Oil Added", data: amount, fractionalLength: 1)}
									}
								}
								if stopDeiceFluidAdded5 > 0 {
									HStack{LabelDataNumber(label: "  Deice Fluid Added", data: stopDeiceFluidAdded5, fractionalLength: 1)}
								}
								if stopHydraulicFluidAdded5 > 0 {
									HStack{LabelDataNumber(label: "  Hydraulic Fluid Added", data: stopHydraulicFluidAdded5, fractionalLength: 1)}
								}
								if stopBrakeFluidAdded5 > 0 {
									HStack{LabelDataNumber(label: "  Brake Fluid Added", data: stopBrakeFluidAdded5, fractionalLength: 1)}
								}
								if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
									if defAdded5 > 0 {
										if stopDefLevelStart5 > 0 || stopDefQtyStart5 > 0 {
											HStack{LabelDataText(label: "  DEF Level Start", data: quantityText(stopDefQtyStart5, unitLabel: unit(UnitIndex.def)))}
										}
										if stopDefPrice5 > 0 {
											HStack{LabelDataCurrency(label: "  DEF Price", data: stopDefPrice5, unit: "/ \(unit(UnitIndex.def))")}
											HStack{LabelDataCurrency(label: "  DEF Cost", data: stopDefPrice5 * defAdded5, unit: "")}
										}
										if stopDefLevel5 > 0 || stopDefQty5 > 0 {
											HStack{LabelDataText(label: "  DEF Level End", data: quantityText(stopDefQty5, unitLabel: unit(UnitIndex.def)))}
										}
									} else if stopDefLevel5 > 0 || stopDefQty5 > 0 {
										HStack{LabelDataText(label: "  DEF Level", data: quantityText(stopDefQty5, unitLabel: unit(UnitIndex.def)))}
									}
								}
														}
							}
							if fuelStop5Image1 != nil || fuelStop5Image2 != nil || fuelStop5Image3 != nil {
								HStack(spacing: 8) {
									FuelStop_ImageThumb(imageData: fuelStop5Image1)
									FuelStop_ImageThumb(imageData: fuelStop5Image2)
									FuelStop_ImageThumb(imageData: fuelStop5Image3)
								}
							}
						}
						.cardStyle(backgroundColor: Color.accentColor.opacity(0.5))
						// .ultraThinMaterial reads as barely-there against a dark background —
						// add a visible tinted border in dark mode only so the card still reads
						// as its own surface; light mode already has enough contrast.
						.overlay(
							RoundedRectangle(cornerRadius: 14, style: .continuous)
								.stroke(colorScheme == .dark ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1.5)
						)
						.overlay(alignment: .topLeading) { stopNumberBadge(5) }
						}
						if dataSet.fuelAdded6 > 0 || !stopReason6.isEmpty {
						VStack(alignment: .leading, spacing: 4) {
							StatsBox(title: stopReason6.isEmpty ? "STOP DETAILS" : "STOP DETAILS - \(stopReason6.uppercased())", color: Color.blue) {
								if !fuelLocation6.isEmpty { HStack{LabelDataText(label: "Location", data: fuelLocation6)} }
								HStack{LabelDataText(label: "Arrive", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelDateTime6))")}
								if fuelExitTime6 > fuelDateTime6 {
									HStack{LabelDataText(label: "Depart", data: "\(functions.formatDate_DDMMMyy_HHmm(date: fuelExitTime6))")}
									HStack{LabelDataText(label: "Stopped Time", data: stoppedTimeText(from: fuelDateTime6, to: fuelExitTime6))}
								}
								if !stopComment6.isEmpty { HStack{LabelDataText(label: "Notes", data: stopComment6)} }
								if !fuelAdded6Log.isEmpty, Vertical.current.visibleFieldGroups.contains(.odometer), fuelOdometer6 > 0 { HStack{LabelDataText(label: "Odometer", data: "\(Int(fuelOdometer6)) \(unit(UnitIndex.distance))")} }
							}
							if (stopReason6 == "Fuel" && dataSet.fuelAdded6 > 0) || !fuelAdded6Log.isEmpty {
								StatsBox(title: "FUEL", color: Color.orange) {
								if stopReason6 == "Fuel" && dataSet.fuelAdded6 > 0 {
									HStack{LabelDataNumber(label: "Fuel (\(unit(UnitIndex.fuel)))", data: dataSet.fuelAdded6, fractionalLength: 1)}
								}
								if !fuelAdded6Log.isEmpty {
									if !stopFuelType6.isEmpty { HStack{LabelDataText(label: "  Fuel Type", data: stopFuelType6)} }
									ForEach(1...stopEngineCount, id: \.self) { engineNumber in let tach = engineNumber <= stopEngineTach6.count ? stopEngineTach6[engineNumber - 1] : 0; if tach > 0 { HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)} } }
									let fuelStartText6 = quantityText(stopFuelQtyStart6, unitLabel: unit(UnitIndex.fuel))
									let fuelEndText6 = quantityText(stopFuelQtyEnd6, unitLabel: unit(UnitIndex.fuel))
									HStack{LabelDataText(label: "  Fuel Level", data: "\(fuelStartText6) to \(fuelEndText6)")}
									StickReadout(depths: stickDepth6, tanks: selectedVehicle?.stickTanks ?? [])
									if vehicleFuelTankCount > 1 {
										ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
											let added = tankNumber <= stopTankAdded6.count ? stopTankAdded6[tankNumber - 1] : 0
											if added > 0 {
												HStack{LabelDataNumber(label: "  \(fuelTankName(tankNumber)) Added", data: added, fractionalLength: 1)}
											}
										}
									}
								}
								}
							}
							if fuelPrice6 > 0 || !(stopFleetCards[6] ?? "").isEmpty {
								StatsBox(title: "COST", color: Color.green) {
								if fuelPrice6 > 0 { HStack{LabelDataCurrency(label: "Pump Price", data: fuelPrice6, unit: "/ \(unit(UnitIndex.fuel))")} }
								stopFleetDetails(6)
								}
							}
							if !fuelAdded6Log.isEmpty && stopHasFluids(6) {
								StatsBox(title: "FLUIDS", color: Color.gray) {
								ForEach(1...stopEngineCount, id: \.self) { engineNumber in
									let amount = engineNumber <= stopEngineOilAdded6.count ? stopEngineOilAdded6[engineNumber - 1] : 0
									if amount > 0 {
										HStack{LabelDataNumber(label: "  \(stopEngineNameShort(engineNumber)) Oil Added", data: amount, fractionalLength: 1)}
									}
								}
								if stopDeiceFluidAdded6 > 0 {
									HStack{LabelDataNumber(label: "  Deice Fluid Added", data: stopDeiceFluidAdded6, fractionalLength: 1)}
								}
								if stopHydraulicFluidAdded6 > 0 {
									HStack{LabelDataNumber(label: "  Hydraulic Fluid Added", data: stopHydraulicFluidAdded6, fractionalLength: 1)}
								}
								if stopBrakeFluidAdded6 > 0 {
									HStack{LabelDataNumber(label: "  Brake Fluid Added", data: stopBrakeFluidAdded6, fractionalLength: 1)}
								}
								if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") {
									if defAdded6 > 0 {
										if stopDefLevelStart6 > 0 || stopDefQtyStart6 > 0 {
											HStack{LabelDataText(label: "  DEF Level Start", data: quantityText(stopDefQtyStart6, unitLabel: unit(UnitIndex.def)))}
										}
										if stopDefPrice6 > 0 {
											HStack{LabelDataCurrency(label: "  DEF Price", data: stopDefPrice6, unit: "/ \(unit(UnitIndex.def))")}
											HStack{LabelDataCurrency(label: "  DEF Cost", data: stopDefPrice6 * defAdded6, unit: "")}
										}
										if stopDefLevel6 > 0 || stopDefQty6 > 0 {
											HStack{LabelDataText(label: "  DEF Level End", data: quantityText(stopDefQty6, unitLabel: unit(UnitIndex.def)))}
										}
									} else if stopDefLevel6 > 0 || stopDefQty6 > 0 {
										HStack{LabelDataText(label: "  DEF Level", data: quantityText(stopDefQty6, unitLabel: unit(UnitIndex.def)))}
									}
								}
														}
							}
							if fuelStop6Image1 != nil || fuelStop6Image2 != nil || fuelStop6Image3 != nil {
								HStack(spacing: 8) {
									FuelStop_ImageThumb(imageData: fuelStop6Image1)
									FuelStop_ImageThumb(imageData: fuelStop6Image2)
									FuelStop_ImageThumb(imageData: fuelStop6Image3)
								}
							}
						}
						.cardStyle(backgroundColor: Color.accentColor.opacity(0.5))
						// .ultraThinMaterial reads as barely-there against a dark background —
						// add a visible tinted border in dark mode only so the card still reads
						// as its own surface; light mode already has enough contrast.
						.overlay(
							RoundedRectangle(cornerRadius: 14, style: .continuous)
								.stroke(colorScheme == .dark ? Color.accentColor.opacity(0.45) : Color.clear, lineWidth: 1.5)
						)
						.overlay(alignment: .topLeading) { stopNumberBadge(6) }
						}
						let tripTotalSecs = dataSet.tripDateTimeEnd.timeIntervalSince(dataSet.tripDateTimeStart)
						let stopTotalSecs: TimeInterval = {
							var t: TimeInterval = 0
							if (dataSet.fuelAdded1 > 0 || !dataSet.stopReason1.isEmpty) && fuelExitTime1 > fuelDateTime1 { t += fuelExitTime1.timeIntervalSince(fuelDateTime1) }
							if (dataSet.fuelAdded2 > 0 || !dataSet.stopReason2.isEmpty) && fuelExitTime2 > fuelDateTime2 { t += fuelExitTime2.timeIntervalSince(fuelDateTime2) }
							if (dataSet.fuelAdded3 > 0 || !dataSet.stopReason3.isEmpty) && fuelExitTime3 > fuelDateTime3 { t += fuelExitTime3.timeIntervalSince(fuelDateTime3) }
							if (dataSet.fuelAdded4 > 0 || !dataSet.stopReason4.isEmpty) && fuelExitTime4 > fuelDateTime4 { t += fuelExitTime4.timeIntervalSince(fuelDateTime4) }
							if (dataSet.fuelAdded5 > 0 || !dataSet.stopReason5.isEmpty) && fuelExitTime5 > fuelDateTime5 { t += fuelExitTime5.timeIntervalSince(fuelDateTime5) }
							if (dataSet.fuelAdded6 > 0 || !dataSet.stopReason6.isEmpty) && fuelExitTime6 > fuelDateTime6 { t += fuelExitTime6.timeIntervalSince(fuelDateTime6) }
							return t
						}()
						if stopTotalSecs > 0 {
							let movingSecs = max(0, tripTotalSecs - stopTotalSecs)
							let sH = Int(stopTotalSecs) / 3600; let sM = (Int(stopTotalSecs) % 3600) / 60
							let mH = Int(movingSecs) / 3600; let mM = (Int(movingSecs) % 3600) / 60
							Divider()
							HStack{LabelDataText(label: "Stop Time", data: "\(sH)h \(String(format: "%02d", sM))m")}
							HStack{LabelDataText(label: "Time Moving", data: "\(mH)h \(String(format: "%02d", mM))m")}
						}
						if Vertical.current.id == .aviation {
							Divider()
							ForEach(tripLegs) { leg in
								if let distanceNM = leg.distanceNM {
									Text("\(leg.fromLabel) \u{2192} \(leg.toLabel): \("\(localizedDecimal(distanceNM, 1)) nm")\(leg.speedKts.map { ", \(localizedDecimal($0, 1)) kts" } ?? "")")
										.font(.caption2)
										.foregroundStyle(.secondary)
										.frame(maxWidth: .infinity, alignment: .trailing)
								}
							}
							if let totalNM = totalLegDistanceNM {
								Text("Total Departure to Destination: \("\(localizedDecimal(totalNM, 1)) nm")")
									.font(.caption2)
									.foregroundStyle(.secondary)
									.frame(maxWidth: .infinity, alignment: .trailing)
							}
						}
					}
					}
				}
				
				CardView {
					VStack {
						SectionBanner(label: Vertical.current.id == .aviation ? "ARRIVAL" : "TRAVEL END", color: .tripPhaseEnd)
						HStack{LabelDataText(label: "Arrive", data: "\(functions.formatDate_DDMMMyy_HHmm(date:dataSet.tripDateTimeEnd))")}
						if dataSet.locationEnd != "" {
							HStack{LabelDataText(label: "Location", data: "\(dataSet.locationEnd)")}
						}
						if Vertical.current.visibleFieldGroups.contains(.odometer) {
							HStack{LabelDataText(label: Vertical.current.distanceMeterLabel, data: "\(localizedDecimal(dataSet.odometerEndValue, 1)) \(unit(UnitIndex.distance))")}
						}
						if dataSet.engHoursEnd > 0 {
							HStack{LabelDataNumber(label: "\(Vertical.current.hoursMeterLabel):", data: dataSet.engHoursEnd, fractionalLength: 1)}
						}
						if !dataSet.overnightStayType.isEmpty {
							HStack{LabelDataText(label: "Overnight Stay", data: dataSet.overnightStayType)}
							if !dataSet.overnightStayName.isEmpty {
								HStack{LabelDataText(label: "Name", data: dataSet.overnightStayName)}
							}
							if !dataSet.overnightStayNotes.isEmpty {
								HStack{LabelDataText(label: "Stay Notes", data: dataSet.overnightStayNotes)}
							}
							if dataSet.overnightNights > 0 {
								HStack{LabelDataText(label: "Nights", data: "\(dataSet.overnightNights)")}
							}
							if dataSet.overnightCostPerNight > 0 {
								HStack{LabelDataCurrency(label: "Cost per Night", data: dataSet.overnightCostPerNight, unit: "")}
							}
						}
						if let distanceNM = departureArrivalDistanceNM {
							Text("Direct Distance: \("\(localizedDecimal(distanceNM, 1)) nm")")
								.font(.caption2)
								.foregroundStyle(.secondary)
								.frame(maxWidth: .infinity, alignment: .trailing)
							if let avgSpeedKts = departureArrivalAvgSpeedKts {
								Text("Avg Speed: \("\(localizedDecimal(avgSpeedKts, 1)) kts")")
									.font(.caption2)
									.foregroundStyle(.secondary)
									.frame(maxWidth: .infinity, alignment: .trailing)
							}
						}
						if Vertical.current.id == .aviation {
							ForEach(1...stopEngineCount, id: \.self) { engineNumber in
								let tach = engineNumber <= dataSet.engineTachEnd.count ? dataSet.engineTachEnd[engineNumber - 1] : 0
								if tach > 0 {
									HStack{LabelDataNumber(label: "\(stopEngineNameShort(engineNumber)) Tach", data: tach, fractionalLength: 1)}
								}
							}
						}
						if vehicleFuelTankCount > 1 {
							ForEach(1...vehicleFuelTankCount, id: \.self) { tankNumber in
								HStack{LabelDataText(label: fuelTankName(tankNumber), data: quantityText(tankQuantityEndBinding(tankNumber).wrappedValue, unitLabel: unit(UnitIndex.fuel)))}
							}
						} else if dataSet.fuelLevelEnd != "" {
							HStack{LabelDataText(label: "Fuel Level", data: quantityText(dataSet.fuelQuantityEnd, unitLabel: unit(UnitIndex.fuel)))}
							StickReadout(depths: StickDepths.unpack(dataSet.endStickDepthsPacked), tanks: selectedVehicle?.stickTanks ?? [])
						}
						if Vertical.current.id != .aviation {
							let defQtyEnd = dataSet.defQuantityEnd > 0
							? dataSet.defQuantityEnd
							: dataSet.defLevelEnd1 * Float(vehicleDetails?.defCapacity ?? 0)
							if defQtyEnd > 0 {
								HStack{LabelDataText(label: "DEF Level", data: quantityText(defQtyEnd, unitLabel: unit(UnitIndex.def)))}
							}
						}
						let endChecks = Vertical.current.id == .land
							? checkedFluidList([
								("Engine Oil", dataSet.endOilChecked),
								("Engine Coolant", dataSet.endEngineCoolantChecked),
								("Secondary Coolant", dataSet.endSecondaryCoolantChecked),
								("Power Steering", dataSet.endPowerSteeringChecked),
								("Brake", dataSet.endBrakeFluidChecked),
								("Transmission", dataSet.endTransmissionFluidChecked),
								("Rear Axle", dataSet.endRearAxleChecked),
								("Front Axle", dataSet.endFrontAxleChecked),
								("Fuel/Water Separator", dataSet.endFuelWaterSeparatorChecked),
								("Air System Water Bleed", dataSet.endAirSystemWaterBleedChecked)
							])
							: FluidCheckList.currentLabels.filter { FluidCheckList.unpack(dataSet.endCheckedFluidItemsPacked).contains($0) }.joined(separator: ", ")
						if !endChecks.isEmpty {
							HStack{LabelDataText(label: "Fluids Checked", data: endChecks)}
						}
						if Vertical.current.id == .land, let stick = stickText(packed: dataSet.endCheckedFluidItemsPacked, depths: StickDepths.unpack(dataSet.endStickDepthsPacked)) {
							HStack{LabelDataText(label: "Fuel Tank Stick", data: stick)}
						}
					}
				}

				if dataSet.tripNotes != "" {CardView {
					TextNoteDisplay_FullWidth(sectionText: "TRAVEL LOG NOTES", data: dataSet.tripNotes)}
				}
				
				CardView {
					VStack {
						SectionText(label: "TRAVEL STATISTICS")
						let stats = computeTripStats()
						StatsBox(title: "TIME & DISTANCE", color: Color.blue) {
							HStack{ LabelDataText(label: "Total Elapsed", data: stats.totalElapsedString) }
							HStack{ LabelDataText(label: "Time Underway", data: stats.durationString) }
							HStack{ LabelDataNumber(label: "Underway (hrs)", data: Float(stats.durationHours), fractionalLength: 2) }
							if stats.engineTime > 0 {
								HStack{ LabelDataNumber(label: "Engine Time (hrs)", data: stats.engineTime, fractionalLength: 2) }
							}
							// Distance
							HStack{ LabelDataText(label: "Distance (\(unit(UnitIndex.distance)))", data: "\(stats.distance)") }
							// Average speed
							if stats.avgSpeed > 0 {
								HStack{ LabelDataNumber(label: "Average Speed (\(unit(UnitIndex.distance))/Hr)", data: Float(stats.avgSpeed), fractionalLength: 1) }
							}
						}
						StatsBox(title: "FUEL", color: Color.orange) {
							// Fuel added (new)
							// Start + added - end = used, shown so the math can be checked.
							HStack{ LabelDataNumber(label: "Fuel at Start (\(unit(UnitIndex.fuel)))", data: dataSet.fuelQuantityStart, fractionalLength: 1) }
							HStack{ LabelDataNumber(label: "Added Enroute (\(unit(UnitIndex.fuel)))", data: stats.totalFuelAdded, fractionalLength: 1) }
							HStack{ LabelDataNumber(label: "Fuel at End (\(unit(UnitIndex.fuel)))", data: dataSet.fuelQuantityEnd, fractionalLength: 1) }
							// Fuel burned and economy
							HStack{ LabelDataNumber(label: "Fuel Used (\(unit(UnitIndex.fuel)))", data: stats.fuelBurned, fractionalLength: 1) }
							if stats.fuelEconomy > 0 {
								HStack{
									LabelDataText(label: "Fuel Economy (\(unit(UnitIndex.distance))/\(unit(UnitIndex.fuel)))", data: "\(stats.fuelEconomy.formatted(.number.precision(.fractionLength(1))))")
								}
							}
						}
						if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") || stats.defStart > 0 || stats.defAddedDuringTrip > 0 || stats.defEnd > 0 {
							StatsBox(title: "DEF", color: Color.cyan) {
								HStack{ LabelDataNumber(label: "DEF at Start (\(unit(UnitIndex.def)))", data: stats.defStart, fractionalLength: 1) }
								HStack{ LabelDataNumber(label: "DEF Added (\(unit(UnitIndex.def)))", data: stats.defAddedDuringTrip, fractionalLength: 1) }
								HStack{ LabelDataNumber(label: "DEF at End (\(unit(UnitIndex.def)))", data: stats.defEnd, fractionalLength: 1) }
								HStack{ LabelDataNumber(label: "DEF Used (\(unit(UnitIndex.def)))", data: stats.defStart + stats.defAddedDuringTrip - stats.defEnd, fractionalLength: 1) }
								HStack{ LabelDataText(label: "DEF per Fuel (\(unit(UnitIndex.fuel)))", data: defRateText(defUsed: stats.defStart + stats.defAddedDuringTrip - stats.defEnd, fuelUsed: stats.fuelBurned)) }
								HStack{ LabelDataText(label: "\(distanceUnitName) per DEF (\(unit(UnitIndex.def)))", data: distancePerDefText(distance: stats.distance, defUsed: stats.defStart + stats.defAddedDuringTrip - stats.defEnd)) }
							}
						}
						if stats.totalFuelCost > 0 || stats.totalFleetSavings > 0 || dataSet.overnightNights > 0 || stats.weightedAvgFuelPrice > 0 {
							StatsBox(title: "COST & STAY", color: Color.green) {
								// Fuel cost and price
								if stats.totalFuelCost > 0 {
									HStack{ LabelDataCurrency(label: "Pump Price Fuel Cost", data: stats.totalFuelCost, unit: "") }
								}
								if stats.totalFleetSavings > 0 {
									HStack{ LabelDataCurrency(label: "Discount Fuel Cost", data: stats.totalFuelCost - stats.totalFleetSavings, unit: "") }
									HStack{ LabelDataCurrency(label: "Fleet Card Savings", data: stats.totalFleetSavings, unit: "") }
								}
								if dataSet.overnightNights > 0 {
									HStack{ LabelDataText(label: "Overnight Nights", data: "\(dataSet.overnightNights)") }
									if dataSet.overnightCostPerNight > 0 {
										HStack{ LabelDataCurrency(label: "Overnight Cost", data: Float(dataSet.overnightNights) * dataSet.overnightCostPerNight, unit: "") }
									}
								}
								if stats.weightedAvgFuelPrice > 0 {
									HStack{ LabelDataCurrency(label: "Avg Fuel Price/\(unit(UnitIndex.fuel))", data: stats.weightedAvgFuelPrice, unit: "") }
								}
							}
						}
						if stats.oilAdded > 0 || stats.imagesCount > 0 || (dataSet.vehicleTowed && stats.distance > 0 && Vertical.current.id != .aviation) {
							StatsBox(title: "FLUIDS & OTHER", color: Color.gray) {
								// Fluids
								if stats.oilAdded > 0 {
									HStack{ LabelDataNumber(label: "Oil Added (\(unit(UnitIndex.oil)))", data: stats.oilAdded, fractionalLength: 1) }
								}
								// Images
								if stats.imagesCount > 0 {
									HStack{ LabelDataText(label: "Images Attached", data: "\(stats.imagesCount)") }
								}
								// Towed distance
								if dataSet.vehicleTowed, stats.distance > 0, Vertical.current.id != .aviation {
									HStack{ LabelDataText(label: "Towed Distance Credited (\(unit(UnitIndex.distance)))", data: "\(stats.distance)") }
								}
							}
						}
					}
				}
				
				CardView {
					VStack {
						SectionText(label: "\(Vertical.current.assetSingular.uppercased()) TOTALS")
						Text("Totals are calculated from all travel logs that have been created for this \(Vertical.current.assetSingular.lowercased()) up to and including the current travel log.")
							.font(.caption)
							.foregroundStyle(.secondary)
							.frame(maxWidth: .infinity, alignment: .center)
						let totals = computeVehicleTotals()
						StatsBox(title: "TIME & DISTANCE", color: Color.blue) {
							HStack{ LabelDataText(label: "Trips Counted", data: "\(totals.tripCount)") }
							HStack{ LabelDataText(label: "Distance (\(unit(UnitIndex.distance)))", data: "\(totals.totalDistance)") }
							HStack{ LabelDataNumber(label: "Total Elapsed (hrs)", data: Float(totals.totalElapsedHours), fractionalLength: 1) }
							HStack{ LabelDataNumber(label: "Underway (hours)", data: Float(totals.totalHours), fractionalLength: 1) }
							if totals.totalEngineTime > 0 {
								HStack{ LabelDataNumber(label: "Engine Time (hrs)", data: totals.totalEngineTime, fractionalLength: 1) }
							}
						}
						StatsBox(title: "FUEL", color: Color.orange) {
							HStack{ LabelDataNumber(label: "Fuel at Start (\(unit(UnitIndex.fuel)))", data: totals.totalFuelStart, fractionalLength: 1) }
							HStack{ LabelDataNumber(label: "Fuel Added (\(unit(UnitIndex.fuel)))", data: totals.totalFuelAddedEnroute, fractionalLength: 1) }
							HStack{ LabelDataNumber(label: "Fuel at End (\(unit(UnitIndex.fuel)))", data: totals.totalFuelEnd, fractionalLength: 1) }
							HStack{ LabelDataNumber(label: "Fuel Used (\(unit(UnitIndex.fuel)))", data: totals.totalFuelBurned, fractionalLength: 1) }
							if totals.avgEconomy > 0 {
								HStack{ LabelDataText(label: "Average (\(unit(UnitIndex.distance))/\(unit(UnitIndex.fuel)))", data: "\(totals.avgEconomy.formatted(.number.precision(.fractionLength(1))))") }
							}
						}
						if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") || totals.totalDefStart > 0 || totals.totalDefAddedEnroute > 0 || totals.totalDefEnd > 0 {
							StatsBox(title: "DEF", color: Color.cyan) {
								HStack{ LabelDataNumber(label: "DEF at Start (\(unit(UnitIndex.def)))", data: totals.totalDefStart, fractionalLength: 1) }
								HStack{ LabelDataNumber(label: "DEF Added (\(unit(UnitIndex.def)))", data: totals.totalDefAddedEnroute, fractionalLength: 1) }
								HStack{ LabelDataNumber(label: "DEF at End (\(unit(UnitIndex.def)))", data: totals.totalDefEnd, fractionalLength: 1) }
								HStack{ LabelDataNumber(label: "DEF Used (\(unit(UnitIndex.def)))", data: totals.totalDefStart + totals.totalDefAddedEnroute - totals.totalDefEnd, fractionalLength: 1) }
								HStack{ LabelDataText(label: "DEF per Fuel (\(unit(UnitIndex.fuel)))", data: defRateText(defUsed: totals.totalDefStart + totals.totalDefAddedEnroute - totals.totalDefEnd, fuelUsed: totals.totalFuelAllLogs)) }
								HStack{ LabelDataText(label: "\(distanceUnitName) per DEF (\(unit(UnitIndex.def)))", data: distancePerDefText(distance: totals.totalDistance, defUsed: totals.totalDefStart + totals.totalDefAddedEnroute - totals.totalDefEnd)) }
							}
						}
						if totals.totalFuelCost > 0 || totals.totalFleetSavings > 0 || totals.avgFuelPrice > 0 || totals.totalOvernightNights > 0 || totals.totalOvernightCost > 0 {
							StatsBox(title: "COST & STAY", color: Color.green) {
								if totals.totalFuelCost > 0 {
									HStack{ LabelDataCurrency(label: "Pump Price Fuel Cost", data: totals.totalFuelCost, unit: "") }
								}
								if totals.totalFleetSavings > 0 {
									HStack{ LabelDataCurrency(label: "Discount Fuel Cost", data: totals.totalFuelCost - totals.totalFleetSavings, unit: "") }
									HStack{ LabelDataCurrency(label: "Fleet Card Savings", data: totals.totalFleetSavings, unit: "") }
								}
								if totals.avgFuelPrice > 0 {
									HStack{ LabelDataCurrency(label: "Avg Fuel Price/\(unit(UnitIndex.fuel))", data: totals.avgFuelPrice, unit: "") }
								}
								if totals.totalOvernightNights > 0 {
									HStack{ LabelDataText(label: "Overnight Nights", data: "\(totals.totalOvernightNights)") }
								}
								if totals.totalOvernightCost > 0 {
									HStack{ LabelDataCurrency(label: "Overnight Cost", data: totals.totalOvernightCost, unit: "") }
								}
							}
						}
						if totals.totalOilAdded > 0 {
							StatsBox(title: "FLUIDS & OTHER", color: Color.gray) {
								if totals.totalOilAdded > 0 {
									HStack{ LabelDataNumber(label: "Oil Added (\(unit(UnitIndex.oil)))", data: totals.totalOilAdded, fractionalLength: 1) }
								}
							}
						}
					}
				}
				
				if !tripGroup.isEmpty {
					CardView {
						VStack {
							SectionText(label: "GROUP TOTALS")
							Text("Totals for all travel logs in the \"\(tripGroup)\" group.")
								.font(.caption)
								.foregroundStyle(.secondary)
								.frame(maxWidth: .infinity, alignment: .center)
							if let groupTotals = computeGroupTotals() {
								StatsBox(title: "TIME & DISTANCE", color: Color.blue) {
									HStack{ LabelDataText(label: "Trips in Group", data: "\(groupTotals.tripCount)") }
									HStack{ LabelDataText(label: "Distance (\(unit(UnitIndex.distance)))", data: "\(groupTotals.totalDistance)") }
									HStack{ LabelDataNumber(label: "Total Elapsed (hrs)", data: Float(groupTotals.totalElapsedHours), fractionalLength: 1) }
								}
								StatsBox(title: "FUEL", color: Color.orange) {
									HStack{ LabelDataNumber(label: "Fuel at Start (\(unit(UnitIndex.fuel)))", data: groupTotals.totalFuelStart, fractionalLength: 1) }
									HStack{ LabelDataNumber(label: "Fuel Added (\(unit(UnitIndex.fuel)))", data: groupTotals.totalFuelAddedEnroute, fractionalLength: 1) }
									HStack{ LabelDataNumber(label: "Fuel at End (\(unit(UnitIndex.fuel)))", data: groupTotals.totalFuelEnd, fractionalLength: 1) }
									HStack{ LabelDataNumber(label: "Fuel Used (\(unit(UnitIndex.fuel)))", data: groupTotals.totalFuelBurned, fractionalLength: 1) }
									if groupTotals.avgEconomy > 0 {
										HStack{ LabelDataText(label: "Average (\(unit(UnitIndex.distance))/\(unit(UnitIndex.fuel)))", data: "\(groupTotals.avgEconomy.formatted(.number.precision(.fractionLength(1))))") }
									}
								}
								if isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") || groupTotals.totalDefStart > 0 || groupTotals.totalDefAddedEnroute > 0 || groupTotals.totalDefEnd > 0 {
									StatsBox(title: "DEF", color: Color.cyan) {
										HStack{ LabelDataNumber(label: "DEF at Start (\(unit(UnitIndex.def)))", data: groupTotals.totalDefStart, fractionalLength: 1) }
										HStack{ LabelDataNumber(label: "DEF Added (\(unit(UnitIndex.def)))", data: groupTotals.totalDefAddedEnroute, fractionalLength: 1) }
										HStack{ LabelDataNumber(label: "DEF at End (\(unit(UnitIndex.def)))", data: groupTotals.totalDefEnd, fractionalLength: 1) }
										HStack{ LabelDataNumber(label: "DEF Used (\(unit(UnitIndex.def)))", data: groupTotals.totalDefStart + groupTotals.totalDefAddedEnroute - groupTotals.totalDefEnd, fractionalLength: 1) }
										HStack{ LabelDataText(label: "DEF per Fuel (\(unit(UnitIndex.fuel)))", data: defRateText(defUsed: groupTotals.totalDefStart + groupTotals.totalDefAddedEnroute - groupTotals.totalDefEnd, fuelUsed: groupTotals.totalFuelBurned)) }
										HStack{ LabelDataText(label: "\(distanceUnitName) per DEF (\(unit(UnitIndex.def)))", data: distancePerDefText(distance: groupTotals.totalDistance, defUsed: groupTotals.totalDefStart + groupTotals.totalDefAddedEnroute - groupTotals.totalDefEnd)) }
									}
								}
								if groupTotals.totalFuelCost > 0 || groupTotals.totalFleetSavings > 0 || groupTotals.avgFuelPrice > 0 || groupTotals.totalOvernightNights > 0 || groupTotals.totalOvernightCost > 0 {
									StatsBox(title: "COST & STAY", color: Color.green) {
										if groupTotals.totalFuelCost > 0 {
											HStack{ LabelDataCurrency(label: "Pump Price Fuel Cost", data: groupTotals.totalFuelCost, unit: "") }
										}
										if groupTotals.totalFleetSavings > 0 {
											HStack{ LabelDataCurrency(label: "Discount Fuel Cost", data: groupTotals.totalFuelCost - groupTotals.totalFleetSavings, unit: "") }
											HStack{ LabelDataCurrency(label: "Fleet Card Savings", data: groupTotals.totalFleetSavings, unit: "") }
										}
										if groupTotals.avgFuelPrice > 0 {
											HStack{ LabelDataCurrency(label: "Avg Fuel Price/\(unit(UnitIndex.fuel))", data: groupTotals.avgFuelPrice, unit: "") }
										}
										if groupTotals.totalOvernightNights > 0 {
											HStack{ LabelDataText(label: "Overnight Nights", data: "\(groupTotals.totalOvernightNights)") }
										}
										if groupTotals.totalOvernightCost > 0 {
											HStack{ LabelDataCurrency(label: "Overnight Cost", data: groupTotals.totalOvernightCost, unit: "") }
										}
									}
								}
								if groupTotals.totalOilAdded > 0 {
									StatsBox(title: "FLUIDS & OTHER", color: Color.gray) {
										if groupTotals.totalOilAdded > 0 {
											HStack{ LabelDataNumber(label: "Oil Added (\(unit(UnitIndex.oil)))", data: groupTotals.totalOilAdded, fractionalLength: 1) }
										}
									}
								}
							}
						}
					}
				}
				CardView {
					AttachmentsSection(ownerType: "TripLog2", ownerKey: dataSet.logName)
				}

				// Hidden when no images are attached
				if hasGraphics {
					CardView {
					VStack {
						SectionText(label: "TRAVEL GRAPHICS")
						Image_View_Details(label:"1", imageData: dataSet.image1, imageDescription: dataSet.image1Description)
						Image_View_Details(label:"2", imageData: dataSet.image2, imageDescription: dataSet.image2Description)
						Image_View_Details(label:"3", imageData: dataSet.image3, imageDescription: dataSet.image3Description)
					}
					}
				}

			}//end of list
			
			.frame(maxWidth: .infinity, maxHeight: .infinity)

			.safeAreaInset(edge: .top) {
				PageTitle_Col3_Photo(
					label: "",
					action: "details",
					dbRecord: "travel log")
			}

			.toolbar {
				ToolbarItem(placement: .automatic) {
					Button(isEditing ? "Cancel" : "Edit") {
						isEditing.toggle()
					}
					.buttonStyle(GrowingButton(buttonColor: Color.green))
				}
				ToolbarItem(placement: .automatic) {
					Button("Delete", role: .destructive) {
						isPresentingConfirm = true
					}
					.confirmationDialog("Confirm action", isPresented: $isPresentingConfirm) {
						Button("Delete record?", role: .destructive) {
							DeleteRecord()
						}
						Button("Make Inactive") {
							makeInactive()
						}
					} message: {
						Text("Confirm either deletion or deactivation of this service record.  Deactivated records will still be available for reference, but will not be included in any reports or calculations.")
					}
					.buttonStyle(GrowingButton(buttonColor: Color.gray))
				}
			}
			.onAppear {
				loadUnitsIfNeeded()
				// Seed vehicle picker from existing vehicleId — mirrors the details-mode onAppear
				// above. Without this, a trip opened straight into edit mode (e.g. a brand-new
				// trip pre-assigned to the fleet's only/default aircraft) leaves `selectedVehicle`
				// nil until the pilot actually touches the picker, which silently breaks every
				// helper keyed off it (`vehicleFuelTankCount`, `fuelTankCapacity`, etc.) — including
				// the multi-tank Departure fuel UI even showing up correctly.
				if selectedVehicle == nil, !vehicleId.isEmpty {
					let name = vehicleId
					var fd = FetchDescriptor<Vehicle8>(predicate: #Predicate { $0.name == name })
					fd.fetchLimit = 1
					if let v = try? modelContext.fetch(fd).first {
						selectedVehicle = v
					}
				}
				refreshVehicleDetails()
			}
		}
	}

	/// Whether any RecordAttachment is linked to this travel log by name.
	private func hasLinkedRecords(_ name: String) -> Bool {
		guard !name.isEmpty else { return false }
		var fd = FetchDescriptor<RecordAttachment>(predicate: #Predicate { $0.ownerType == "TripLog2" && $0.ownerKey == name })
		fd.fetchLimit = 1
		return ((try? modelContext.fetch(fd)) ?? []).isEmpty == false
	}

	/// Updates attachments that reference this travel log by name (LandShip's string-based
	/// linking convention) so they survive a logName rename instead of silently orphaning.
	private func renameLinkedRecords(from oldName: String, to newName: String) {
		guard !oldName.isEmpty, oldName != newName else { return }
		let fd = FetchDescriptor<RecordAttachment>(predicate: #Predicate { $0.ownerType == "TripLog2" && $0.ownerKey == oldName })
		guard let records = try? modelContext.fetch(fd), !records.isEmpty else { return }
		records.forEach { $0.ownerKey = newName }
		do {
			try modelContext.save()
		} catch {
			print("Failed to update linked attachments after travel log rename: \(error.localizedDescription)")
		}
	}

	/// Permanently deletes the current `TripLog2` and dismisses the view.
	///
	/// - Warning: This action cannot be undone. Use `makeInactive()` for a reversible,
	///   non-destructive alternative.
	private func DeleteRecord(){
		do {
			modelContext.delete(dataSet)
			try modelContext.save()
		} catch {print(error.localizedDescription)}
		dismiss()
	}
	
	/// Marks the current trip log as inactive (soft delete) and persists the change.
	///
	/// - Note: Inactive records remain available for historical reference but are excluded
	///   from reports and calculations.
	/// - Side Effects: Updates `updatedAt`, saves the model context, and dismisses the view.
	private func makeInactive() {
		dataSet.inactive = true
		inactive = true
		dataSet.updatedAt = Date()
		do {
			try modelContext.save()
		} catch {
			print("Failed to mark inactive: \(error.localizedDescription)")
		}
		dismiss()
	}

	/// Writes the editing state back to `dataSet` and persists changes.
	///
	/// This method also:
	/// - Creates or updates up to six related `FuelLog1` entries.
	/// - Updates `Vehicle8` mileage/engine hours if the trip extends them.
	/// - Credits towed vehicle virtual mileage when applicable.
	private func updateItem() {
		// Multi-tank aircraft: fold each tank's own reading into the aggregate fields below
		// before the single-tank reconciliation runs, so it sees final summed numbers.
		reconcileFuelTanksBeforeSave()
		// Final integrity pass: Hobbs/Tach can never go backwards Departure -> stops ->
		// Arrival, and a still-zero fuel reading picks up the previous leg's value.
		syncSequentialTripValues()
		// The quantity fields are authoritative — a digital readout can be typed straight in.
		// Bring the eighths dropdown and its fraction label back into line with whatever the
		// quantities ended up as, so the record reopens self-consistent.
		var levelStartFraction = fuelLevelStart1
		var levelEndFraction = fuelLevelEnd1
		var levelStartText = fuelLevelStart
		var levelEndText = fuelLevelEnd
		let tankCapacity = Float(vehicleDetails?.fuelCapacity ?? 0)
		if tankCapacity > 0 {
			levelStartFraction = nearestFuelEighth(fuelQuantityStart / tankCapacity)
			levelEndFraction = nearestFuelEighth(fuelQuantityEnd / tankCapacity)
			levelStartText = functions.getFuelLevel(unit: levelStartFraction)
			levelEndText = functions.getFuelLevel(unit: levelEndFraction)
		}
		var defStartFraction = defLevel1
		var defEndFraction = defLevelEnd1
		var defStartText = defLevelFraction
		var defEndText = defLevelEndFraction
		let defTankCapacity = Float(vehicleDetails?.defCapacity ?? 0)
		if defTankCapacity > 0 {
			defStartFraction = nearestFuelEighth(defQuantityStart / defTankCapacity)
			defEndFraction = nearestFuelEighth(defQuantityEnd / defTankCapacity)
			defStartText = functions.getFuelLevel(unit: defStartFraction)
			defEndText = functions.getFuelLevel(unit: defEndFraction)
		}
		// Each stop's quantities are authoritative too. Snap its dropdowns to match, and hand
		// both the quantity and the reconciled fraction down to the linked fuel log.
		let stopFuelCapacity = Float(vehicleDetails?.fuelCapacity ?? 0)
		let stopDefCapacity = Float(vehicleDetails?.defCapacity ?? 0)
		let stopLevelStart1 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyStart1 / stopFuelCapacity) : stopFuelLevelStart1
		let stopLevelEnd1 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyEnd1 / stopFuelCapacity) : stopFuelLevelEnd1
		let stopDefLevelFinal1 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQty1 / stopDefCapacity) : stopDefLevel1
		let stopDefLevelStartFinal1 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQtyStart1 / stopDefCapacity) : stopDefLevelStart1
		let stopLevelStart2 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyStart2 / stopFuelCapacity) : stopFuelLevelStart2
		let stopLevelEnd2 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyEnd2 / stopFuelCapacity) : stopFuelLevelEnd2
		let stopDefLevelFinal2 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQty2 / stopDefCapacity) : stopDefLevel2
		let stopDefLevelStartFinal2 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQtyStart2 / stopDefCapacity) : stopDefLevelStart2
		let stopLevelStart3 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyStart3 / stopFuelCapacity) : stopFuelLevelStart3
		let stopLevelEnd3 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyEnd3 / stopFuelCapacity) : stopFuelLevelEnd3
		let stopDefLevelFinal3 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQty3 / stopDefCapacity) : stopDefLevel3
		let stopDefLevelStartFinal3 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQtyStart3 / stopDefCapacity) : stopDefLevelStart3
		let stopLevelStart4 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyStart4 / stopFuelCapacity) : stopFuelLevelStart4
		let stopLevelEnd4 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyEnd4 / stopFuelCapacity) : stopFuelLevelEnd4
		let stopDefLevelFinal4 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQty4 / stopDefCapacity) : stopDefLevel4
		let stopDefLevelStartFinal4 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQtyStart4 / stopDefCapacity) : stopDefLevelStart4
		let stopLevelStart5 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyStart5 / stopFuelCapacity) : stopFuelLevelStart5
		let stopLevelEnd5 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyEnd5 / stopFuelCapacity) : stopFuelLevelEnd5
		let stopDefLevelFinal5 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQty5 / stopDefCapacity) : stopDefLevel5
		let stopDefLevelStartFinal5 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQtyStart5 / stopDefCapacity) : stopDefLevelStart5
		let stopLevelStart6 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyStart6 / stopFuelCapacity) : stopFuelLevelStart6
		let stopLevelEnd6 = stopFuelCapacity > 0 ? nearestFuelEighth(stopFuelQtyEnd6 / stopFuelCapacity) : stopFuelLevelEnd6
		let stopDefLevelFinal6 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQty6 / stopDefCapacity) : stopDefLevel6
		let stopDefLevelStartFinal6 = stopDefCapacity > 0 ? nearestFuelEighth(stopDefQtyStart6 / stopDefCapacity) : stopDefLevelStart6
		// A stop's exit time can never precede its entry time.
		let stopExit1 = max(fuelExitTime1, fuelDateTime1)
		let stopExit2 = max(fuelExitTime2, fuelDateTime2)
		let stopExit3 = max(fuelExitTime3, fuelDateTime3)
		let stopExit4 = max(fuelExitTime4, fuelDateTime4)
		let stopExit5 = max(fuelExitTime5, fuelDateTime5)
		let stopExit6 = max(fuelExitTime6, fuelDateTime6)
		// save fuel log(s) first to return the fuel log id(s) for saving
		if createFuelLog1 {
			fuelAdded1Log = add_editFuelRecord(saveOdometer: Int(fuelOdometer1), saveEngineHours: fuelEngHours1, saveQuantity: fuelAdded1, savePrice: fuelPrice1, saveLocation: fuelLocation1, saveLogId: fuelAdded1Log, saveOil: oilAdded1, saveDEF: defAdded1, saveNotes: fuelNotes1, saveOilChecked: oilChecked1, saveEngineCoolantChecked: engineCoolantChecked1, saveSecondaryCoolantChecked: secondaryCoolantChecked1, savePowerSteeringChecked: powerSteeringChecked1, saveBrakeFluidChecked: brakeFluidChecked1, saveTransmissionFluidChecked: transmissionFluidChecked1, saveRearAxleChecked: rearAxleChecked1, saveFrontAxleChecked: frontAxleChecked1, saveFuelWaterSeparatorChecked: fuelWaterSeparatorChecked1, saveAirSystemWaterBleedChecked: airSystemWaterBleedChecked1, saveCheckedFluidItems: FluidCheckList.currentLabels.filter { checkedFluidItems1.contains($0) }, saveStickDepth: stickDepth1, saveDateTime: fuelDateTime1, saveImage1: fuelStop1Image1, saveImage2: fuelStop1Image2, saveImage3: fuelStop1Image3, saveFuelLevelStart: stopLevelStart1, saveFuelLevelEnd: stopLevelEnd1, saveDefLevel: stopDefLevelFinal1, saveFuelType: stopFuelType1, saveMatchByOdometer: !stopsForcedNew.contains(1), saveExitTime: stopExit1, saveFuelQuantityStart: stopFuelQtyStart1, saveFuelQuantityEnd: stopFuelQtyEnd1, saveDefQuantity: stopDefQty1, saveDefLevelStart: stopDefLevelStartFinal1, saveDefQuantityStart: stopDefQtyStart1, saveDefPrice: stopDefPrice1, saveTankAdded: stopTankAdded1, saveEngineOilAdded: stopEngineOilAdded1, saveDeiceFluidAdded: stopDeiceFluidAdded1, saveHydraulicFluidAdded: stopHydraulicFluidAdded1, saveBrakeFluidAdded: stopBrakeFluidAdded1, saveEngineTach: stopEngineTach1, saveLogName: stopFuelLogNames[1] ?? "", saveFleetCard: stopFleetCards[1] ?? "", saveDiscountPrice: stopDiscountPrices[1] ?? 0)
		}
		if createFuelLog2 {
			fuelAdded2Log = add_editFuelRecord(saveOdometer: Int(fuelOdometer2), saveEngineHours: fuelEngHours2, saveQuantity: fuelAdded2, savePrice: fuelPrice2, saveLocation: fuelLocation2, saveLogId: fuelAdded2Log, saveOil: oilAdded2, saveDEF: defAdded2, saveNotes: fuelNotes2, saveOilChecked: oilChecked2, saveEngineCoolantChecked: engineCoolantChecked2, saveSecondaryCoolantChecked: secondaryCoolantChecked2, savePowerSteeringChecked: powerSteeringChecked2, saveBrakeFluidChecked: brakeFluidChecked2, saveTransmissionFluidChecked: transmissionFluidChecked2, saveRearAxleChecked: rearAxleChecked2, saveFrontAxleChecked: frontAxleChecked2, saveFuelWaterSeparatorChecked: fuelWaterSeparatorChecked2, saveAirSystemWaterBleedChecked: airSystemWaterBleedChecked2, saveCheckedFluidItems: FluidCheckList.currentLabels.filter { checkedFluidItems2.contains($0) }, saveStickDepth: stickDepth2, saveDateTime: fuelDateTime2, saveImage1: fuelStop2Image1, saveImage2: fuelStop2Image2, saveImage3: fuelStop2Image3, saveFuelLevelStart: stopLevelStart2, saveFuelLevelEnd: stopLevelEnd2, saveDefLevel: stopDefLevelFinal2, saveFuelType: stopFuelType2, saveMatchByOdometer: !stopsForcedNew.contains(2), saveExitTime: stopExit2, saveFuelQuantityStart: stopFuelQtyStart2, saveFuelQuantityEnd: stopFuelQtyEnd2, saveDefQuantity: stopDefQty2, saveDefLevelStart: stopDefLevelStartFinal2, saveDefQuantityStart: stopDefQtyStart2, saveDefPrice: stopDefPrice2, saveTankAdded: stopTankAdded2, saveEngineOilAdded: stopEngineOilAdded2, saveDeiceFluidAdded: stopDeiceFluidAdded2, saveHydraulicFluidAdded: stopHydraulicFluidAdded2, saveBrakeFluidAdded: stopBrakeFluidAdded2, saveEngineTach: stopEngineTach2, saveLogName: stopFuelLogNames[2] ?? "", saveFleetCard: stopFleetCards[2] ?? "", saveDiscountPrice: stopDiscountPrices[2] ?? 0)
		}
		if createFuelLog3 {
			fuelAdded3Log = add_editFuelRecord(saveOdometer: Int(fuelOdometer3), saveEngineHours: fuelEngHours3, saveQuantity: fuelAdded3, savePrice: fuelPrice3, saveLocation: fuelLocation3, saveLogId: fuelAdded3Log, saveOil: oilAdded3, saveDEF: defAdded3, saveNotes: fuelNotes3, saveOilChecked: oilChecked3, saveEngineCoolantChecked: engineCoolantChecked3, saveSecondaryCoolantChecked: secondaryCoolantChecked3, savePowerSteeringChecked: powerSteeringChecked3, saveBrakeFluidChecked: brakeFluidChecked3, saveTransmissionFluidChecked: transmissionFluidChecked3, saveRearAxleChecked: rearAxleChecked3, saveFrontAxleChecked: frontAxleChecked3, saveFuelWaterSeparatorChecked: fuelWaterSeparatorChecked3, saveAirSystemWaterBleedChecked: airSystemWaterBleedChecked3, saveCheckedFluidItems: FluidCheckList.currentLabels.filter { checkedFluidItems3.contains($0) }, saveStickDepth: stickDepth3, saveDateTime: fuelDateTime3, saveImage1: fuelStop3Image1, saveImage2: fuelStop3Image2, saveImage3: fuelStop3Image3, saveFuelLevelStart: stopLevelStart3, saveFuelLevelEnd: stopLevelEnd3, saveDefLevel: stopDefLevelFinal3, saveFuelType: stopFuelType3, saveMatchByOdometer: !stopsForcedNew.contains(3), saveExitTime: stopExit3, saveFuelQuantityStart: stopFuelQtyStart3, saveFuelQuantityEnd: stopFuelQtyEnd3, saveDefQuantity: stopDefQty3, saveDefLevelStart: stopDefLevelStartFinal3, saveDefQuantityStart: stopDefQtyStart3, saveDefPrice: stopDefPrice3, saveTankAdded: stopTankAdded3, saveEngineOilAdded: stopEngineOilAdded3, saveDeiceFluidAdded: stopDeiceFluidAdded3, saveHydraulicFluidAdded: stopHydraulicFluidAdded3, saveBrakeFluidAdded: stopBrakeFluidAdded3, saveEngineTach: stopEngineTach3, saveLogName: stopFuelLogNames[3] ?? "", saveFleetCard: stopFleetCards[3] ?? "", saveDiscountPrice: stopDiscountPrices[3] ?? 0)
		}
		if createFuelLog4 {
			fuelAdded4Log = add_editFuelRecord(saveOdometer: Int(fuelOdometer4), saveEngineHours: fuelEngHours4, saveQuantity: fuelAdded4, savePrice: fuelPrice4, saveLocation: fuelLocation4, saveLogId: fuelAdded4Log, saveOil: oilAdded4, saveDEF: defAdded4, saveNotes: fuelNotes4, saveOilChecked: oilChecked4, saveEngineCoolantChecked: engineCoolantChecked4, saveSecondaryCoolantChecked: secondaryCoolantChecked4, savePowerSteeringChecked: powerSteeringChecked4, saveBrakeFluidChecked: brakeFluidChecked4, saveTransmissionFluidChecked: transmissionFluidChecked4, saveRearAxleChecked: rearAxleChecked4, saveFrontAxleChecked: frontAxleChecked4, saveFuelWaterSeparatorChecked: fuelWaterSeparatorChecked4, saveAirSystemWaterBleedChecked: airSystemWaterBleedChecked4, saveCheckedFluidItems: FluidCheckList.currentLabels.filter { checkedFluidItems4.contains($0) }, saveStickDepth: stickDepth4, saveDateTime: fuelDateTime4, saveImage1: fuelStop4Image1, saveImage2: fuelStop4Image2, saveImage3: fuelStop4Image3, saveFuelLevelStart: stopLevelStart4, saveFuelLevelEnd: stopLevelEnd4, saveDefLevel: stopDefLevelFinal4, saveFuelType: stopFuelType4, saveMatchByOdometer: !stopsForcedNew.contains(4), saveExitTime: stopExit4, saveFuelQuantityStart: stopFuelQtyStart4, saveFuelQuantityEnd: stopFuelQtyEnd4, saveDefQuantity: stopDefQty4, saveDefLevelStart: stopDefLevelStartFinal4, saveDefQuantityStart: stopDefQtyStart4, saveDefPrice: stopDefPrice4, saveTankAdded: stopTankAdded4, saveEngineOilAdded: stopEngineOilAdded4, saveDeiceFluidAdded: stopDeiceFluidAdded4, saveHydraulicFluidAdded: stopHydraulicFluidAdded4, saveBrakeFluidAdded: stopBrakeFluidAdded4, saveEngineTach: stopEngineTach4, saveLogName: stopFuelLogNames[4] ?? "", saveFleetCard: stopFleetCards[4] ?? "", saveDiscountPrice: stopDiscountPrices[4] ?? 0)
		}
		if createFuelLog5 {
			fuelAdded5Log = add_editFuelRecord(saveOdometer: Int(fuelOdometer5), saveEngineHours: fuelEngHours5, saveQuantity: fuelAdded5, savePrice: fuelPrice5, saveLocation: fuelLocation5, saveLogId: fuelAdded5Log, saveOil: oilAdded5, saveDEF: defAdded5, saveNotes: fuelNotes5, saveOilChecked: oilChecked5, saveEngineCoolantChecked: engineCoolantChecked5, saveSecondaryCoolantChecked: secondaryCoolantChecked5, savePowerSteeringChecked: powerSteeringChecked5, saveBrakeFluidChecked: brakeFluidChecked5, saveTransmissionFluidChecked: transmissionFluidChecked5, saveRearAxleChecked: rearAxleChecked5, saveFrontAxleChecked: frontAxleChecked5, saveFuelWaterSeparatorChecked: fuelWaterSeparatorChecked5, saveAirSystemWaterBleedChecked: airSystemWaterBleedChecked5, saveCheckedFluidItems: FluidCheckList.currentLabels.filter { checkedFluidItems5.contains($0) }, saveStickDepth: stickDepth5, saveDateTime: fuelDateTime5, saveImage1: fuelStop5Image1, saveImage2: fuelStop5Image2, saveImage3: fuelStop5Image3, saveFuelLevelStart: stopLevelStart5, saveFuelLevelEnd: stopLevelEnd5, saveDefLevel: stopDefLevelFinal5, saveFuelType: stopFuelType5, saveMatchByOdometer: !stopsForcedNew.contains(5), saveExitTime: stopExit5, saveFuelQuantityStart: stopFuelQtyStart5, saveFuelQuantityEnd: stopFuelQtyEnd5, saveDefQuantity: stopDefQty5, saveDefLevelStart: stopDefLevelStartFinal5, saveDefQuantityStart: stopDefQtyStart5, saveDefPrice: stopDefPrice5, saveTankAdded: stopTankAdded5, saveEngineOilAdded: stopEngineOilAdded5, saveDeiceFluidAdded: stopDeiceFluidAdded5, saveHydraulicFluidAdded: stopHydraulicFluidAdded5, saveBrakeFluidAdded: stopBrakeFluidAdded5, saveEngineTach: stopEngineTach5, saveLogName: stopFuelLogNames[5] ?? "", saveFleetCard: stopFleetCards[5] ?? "", saveDiscountPrice: stopDiscountPrices[5] ?? 0)
		}
		if createFuelLog6 {
			fuelAdded6Log = add_editFuelRecord(saveOdometer: Int(fuelOdometer6), saveEngineHours: fuelEngHours6, saveQuantity: fuelAdded6, savePrice: fuelPrice6, saveLocation: fuelLocation6, saveLogId: fuelAdded6Log, saveOil: oilAdded6, saveDEF: defAdded6, saveNotes: fuelNotes6, saveOilChecked: oilChecked6, saveEngineCoolantChecked: engineCoolantChecked6, saveSecondaryCoolantChecked: secondaryCoolantChecked6, savePowerSteeringChecked: powerSteeringChecked6, saveBrakeFluidChecked: brakeFluidChecked6, saveTransmissionFluidChecked: transmissionFluidChecked6, saveRearAxleChecked: rearAxleChecked6, saveFrontAxleChecked: frontAxleChecked6, saveFuelWaterSeparatorChecked: fuelWaterSeparatorChecked6, saveAirSystemWaterBleedChecked: airSystemWaterBleedChecked6, saveCheckedFluidItems: FluidCheckList.currentLabels.filter { checkedFluidItems6.contains($0) }, saveStickDepth: stickDepth6, saveDateTime: fuelDateTime6, saveImage1: fuelStop6Image1, saveImage2: fuelStop6Image2, saveImage3: fuelStop6Image3, saveFuelLevelStart: stopLevelStart6, saveFuelLevelEnd: stopLevelEnd6, saveDefLevel: stopDefLevelFinal6, saveFuelType: stopFuelType6, saveMatchByOdometer: !stopsForcedNew.contains(6), saveExitTime: stopExit6, saveFuelQuantityStart: stopFuelQtyStart6, saveFuelQuantityEnd: stopFuelQtyEnd6, saveDefQuantity: stopDefQty6, saveDefLevelStart: stopDefLevelStartFinal6, saveDefQuantityStart: stopDefQtyStart6, saveDefPrice: stopDefPrice6, saveTankAdded: stopTankAdded6, saveEngineOilAdded: stopEngineOilAdded6, saveDeiceFluidAdded: stopDeiceFluidAdded6, saveHydraulicFluidAdded: stopHydraulicFluidAdded6, saveBrakeFluidAdded: stopBrakeFluidAdded6, saveEngineTach: stopEngineTach6, saveLogName: stopFuelLogNames[6] ?? "", saveFleetCard: stopFleetCards[6] ?? "", saveDiscountPrice: stopDiscountPrices[6] ?? 0)
		}

		dataSet.inactive = inactive
		dataSet.vehicleId = vehicleId
		dataSet.logName = logName
		// Refresh the stop pickers so a log just created here shows by name.
		loadAvailableFuelLogs()
		dataSet.tripGroup = tripGroup
		dataSet.overnightStayType = overnightStayType.trimmingCharacters(in: .whitespacesAndNewlines)
		dataSet.overnightStayName = overnightStayName.trimmingCharacters(in: .whitespacesAndNewlines)
		dataSet.overnightStayNotes = overnightStayNotes.trimmingCharacters(in: .whitespacesAndNewlines)
		dataSet.overnightNights = overnightNights
		dataSet.overnightCostPerNight = overnightCostPerNight
		dataSet.tripNotes = tripNotes
		dataSet.createdAt = createdAt
		dataSet.updatedAt = Date()
		dataSet.tripDateTimeStart = tripDateTimeStart
		dataSet.tripDateTimeEnd = tripDateTimeEnd
		dataSet.odometerStartExact = odometerStart
		dataSet.odometerEndExact = odometerEnd
		dataSet.odometerStart = Int(odometerStart.rounded())
		dataSet.odometerEnd = Int(odometerEnd.rounded())
		dataSet.engHoursStart = engHoursStart
		dataSet.engHoursEnd = engHoursEnd
		dataSet.fuelQuantityStart = fuelQuantityStart
		dataSet.fuelQuantityEnd = fuelQuantityEnd
		dataSet.fuelConsumed = fuelConsumed
		dataSet.fuelLevelStart1 = levelStartFraction
		dataSet.fuelLevelEnd1 = levelEndFraction
		dataSet.fuelLevelStart = levelStartText
		dataSet.fuelTank1LevelStart1 = fuelTank1LevelStart1
		dataSet.fuelTank2LevelStart1 = fuelTank2LevelStart1
		dataSet.fuelTank3LevelStart1 = fuelTank3LevelStart1
		dataSet.fuelTank4LevelStart1 = fuelTank4LevelStart1
		dataSet.fuelTank5LevelStart1 = fuelTank5LevelStart1
		dataSet.fuelTank6LevelStart1 = fuelTank6LevelStart1
		dataSet.fuelTank1QuantityStart = fuelTank1QuantityStart
		dataSet.fuelTank2QuantityStart = fuelTank2QuantityStart
		dataSet.fuelTank3QuantityStart = fuelTank3QuantityStart
		dataSet.fuelTank4QuantityStart = fuelTank4QuantityStart
		dataSet.fuelTank5QuantityStart = fuelTank5QuantityStart
		dataSet.fuelTank6QuantityStart = fuelTank6QuantityStart
		dataSet.fuelTank1LevelEnd1 = fuelTank1LevelEnd1
		dataSet.fuelTank2LevelEnd1 = fuelTank2LevelEnd1
		dataSet.fuelTank3LevelEnd1 = fuelTank3LevelEnd1
		dataSet.fuelTank4LevelEnd1 = fuelTank4LevelEnd1
		dataSet.fuelTank5LevelEnd1 = fuelTank5LevelEnd1
		dataSet.fuelTank6LevelEnd1 = fuelTank6LevelEnd1
		dataSet.fuelTank1QuantityEnd = fuelTank1QuantityEnd
		dataSet.fuelTank2QuantityEnd = fuelTank2QuantityEnd
		dataSet.fuelTank3QuantityEnd = fuelTank3QuantityEnd
		dataSet.fuelTank4QuantityEnd = fuelTank4QuantityEnd
		dataSet.fuelTank5QuantityEnd = fuelTank5QuantityEnd
		dataSet.fuelTank6QuantityEnd = fuelTank6QuantityEnd
			dataSet.engineTachStart = engineTachStart
			dataSet.engineTachEnd = engineTachEnd
		dataSet.fuelLevelEnd = levelEndText
		dataSet.defLevel1 = defStartFraction
		dataSet.defLevelFraction = defStartText
		dataSet.defLevelEnd1 = defEndFraction
		dataSet.defLevelEndFraction = defEndText
		dataSet.defQuantityStart = defQuantityStart
		dataSet.defQuantityEnd = defQuantityEnd
		dataSet.fuelAdded1Log = fuelAdded1Log
		dataSet.fuelAdded1 = fuelAdded1
		dataSet.fuelAdded2Log = fuelAdded2Log
		dataSet.fuelAdded2 = fuelAdded2
		dataSet.fuelAdded3Log = fuelAdded3Log
		dataSet.fuelAdded3 = fuelAdded3
		dataSet.fuelAdded4Log = fuelAdded4Log
		dataSet.fuelAdded4 = fuelAdded4
		dataSet.fuelAdded5Log = fuelAdded5Log
		dataSet.fuelAdded5 = fuelAdded5
		dataSet.fuelAdded6Log = fuelAdded6Log
		dataSet.fuelAdded6 = fuelAdded6
		dataSet.fuelDateTime1 = fuelDateTime1
		dataSet.fuelDateTime2 = fuelDateTime2
		dataSet.fuelDateTime3 = fuelDateTime3
		dataSet.fuelDateTime4 = fuelDateTime4
		dataSet.fuelDateTime5 = fuelDateTime5
		dataSet.fuelDateTime6 = fuelDateTime6
		dataSet.fuelExitTime1 = stopExit1
		dataSet.fuelExitTime2 = stopExit2
		dataSet.fuelExitTime3 = stopExit3
		dataSet.fuelExitTime4 = stopExit4
		dataSet.fuelExitTime5 = stopExit5
		dataSet.fuelExitTime6 = stopExit6
		dataSet.stopReason1 = stopReason1
		dataSet.stopReason2 = stopReason2
		dataSet.stopReason3 = stopReason3
		dataSet.stopReason4 = stopReason4
		dataSet.stopReason5 = stopReason5
		dataSet.stopReason6 = stopReason6
		dataSet.stopComment1 = stopComment1
		dataSet.stopComment2 = stopComment2
		dataSet.stopComment3 = stopComment3
		dataSet.stopComment4 = stopComment4
		dataSet.stopComment5 = stopComment5
		dataSet.stopComment6 = stopComment6
		dataSet.fuelLocation1 = fuelLocation1
		dataSet.fuelLocation2 = fuelLocation2
		dataSet.fuelLocation3 = fuelLocation3
		dataSet.fuelLocation4 = fuelLocation4
		dataSet.fuelLocation5 = fuelLocation5
		dataSet.fuelLocation6 = fuelLocation6
			dataSet.fuelLocationLat1 = fuelLocationLat1
			dataSet.fuelLocationLon1 = fuelLocationLon1
			dataSet.fuelLocationLat2 = fuelLocationLat2
			dataSet.fuelLocationLon2 = fuelLocationLon2
			dataSet.fuelLocationLat3 = fuelLocationLat3
			dataSet.fuelLocationLon3 = fuelLocationLon3
			dataSet.fuelLocationLat4 = fuelLocationLat4
			dataSet.fuelLocationLon4 = fuelLocationLon4
			dataSet.fuelLocationLat5 = fuelLocationLat5
			dataSet.fuelLocationLon5 = fuelLocationLon5
			dataSet.fuelLocationLat6 = fuelLocationLat6
			dataSet.fuelLocationLon6 = fuelLocationLon6
		dataSet.fuelStop1Image1 = fuelStop1Image1
		dataSet.fuelStop1Image2 = fuelStop1Image2
		dataSet.fuelStop1Image3 = fuelStop1Image3
		dataSet.fuelStop2Image1 = fuelStop2Image1
		dataSet.fuelStop2Image2 = fuelStop2Image2
		dataSet.fuelStop2Image3 = fuelStop2Image3
		dataSet.fuelStop3Image1 = fuelStop3Image1
		dataSet.fuelStop3Image2 = fuelStop3Image2
		dataSet.fuelStop3Image3 = fuelStop3Image3
		dataSet.fuelStop4Image1 = fuelStop4Image1
		dataSet.fuelStop4Image2 = fuelStop4Image2
		dataSet.fuelStop4Image3 = fuelStop4Image3
		dataSet.fuelStop5Image1 = fuelStop5Image1
		dataSet.fuelStop5Image2 = fuelStop5Image2
		dataSet.fuelStop5Image3 = fuelStop5Image3
		dataSet.fuelStop6Image1 = fuelStop6Image1
		dataSet.fuelStop6Image2 = fuelStop6Image2
		dataSet.fuelStop6Image3 = fuelStop6Image3
		dataSet.locationStart = locationStart
		dataSet.locationEnd = locationEnd
			dataSet.locationStartLat = locationStartLat
			dataSet.locationStartLon = locationStartLon
			dataSet.locationEndLat = locationEndLat
			dataSet.locationEndLon = locationEndLon
		dataSet.startOilChecked = startOilChecked
		dataSet.startEngineCoolantChecked = startEngineCoolantChecked
		dataSet.startSecondaryCoolantChecked = startSecondaryCoolantChecked
		dataSet.startPowerSteeringChecked = startPowerSteeringChecked
		dataSet.startBrakeFluidChecked = startBrakeFluidChecked
		dataSet.startTransmissionFluidChecked = startTransmissionFluidChecked
		dataSet.startRearAxleChecked = startRearAxleChecked
		dataSet.startFrontAxleChecked = startFrontAxleChecked
		dataSet.startFuelWaterSeparatorChecked = startFuelWaterSeparatorChecked
		dataSet.startAirSystemWaterBleedChecked = startAirSystemWaterBleedChecked
		dataSet.startCheckedFluidItemsPacked = FluidCheckList.pack(FluidCheckList.currentLabels.filter { startCheckedFluidItems.contains($0) })
		dataSet.startStickDepthsPacked = startCheckedFluidItems.contains(FluidCheckList.landFuelStick) ? StickDepths.pack(startStickDepth) : ""
		dataSet.endOilChecked = endOilChecked
		dataSet.endEngineCoolantChecked = endEngineCoolantChecked
		dataSet.endSecondaryCoolantChecked = endSecondaryCoolantChecked
		dataSet.endPowerSteeringChecked = endPowerSteeringChecked
		dataSet.endBrakeFluidChecked = endBrakeFluidChecked
		dataSet.endTransmissionFluidChecked = endTransmissionFluidChecked
		dataSet.endRearAxleChecked = endRearAxleChecked
		dataSet.endFrontAxleChecked = endFrontAxleChecked
		dataSet.endFuelWaterSeparatorChecked = endFuelWaterSeparatorChecked
		dataSet.endAirSystemWaterBleedChecked = endAirSystemWaterBleedChecked
		dataSet.endCheckedFluidItemsPacked = FluidCheckList.pack(FluidCheckList.currentLabels.filter { endCheckedFluidItems.contains($0) })
		dataSet.endStickDepthsPacked = endCheckedFluidItems.contains(FluidCheckList.landFuelStick) ? StickDepths.pack(endStickDepth) : ""
		dataSet.vehicleTowed = vehicleTowed
		dataSet.image1 = image1
		dataSet.image2 = image2
		dataSet.image3 = image3
		dataSet.image1Description = image1Description
		dataSet.image2Description = image2Description
		dataSet.image3Description = image3Description

		if vehicleTowed {
			dataSet.vehicleIdTowed = vehicleIdTowed
		} else {
			dataSet.vehicleIdTowed = ""
		}
		
		fuelLevelStart1 = levelStartFraction
		fuelLevelEnd1 = levelEndFraction
		fuelLevelStart = levelStartText
		fuelLevelEnd = levelEndText
		defLevel1 = defStartFraction
		defLevelEnd1 = defEndFraction
		defLevelFraction = defStartText
		defLevelEndFraction = defEndText
		stopFuelLevelStart1 = stopLevelStart1
		stopFuelLevelStart2 = stopLevelStart2
		stopFuelLevelStart3 = stopLevelStart3
		stopFuelLevelStart4 = stopLevelStart4
		stopFuelLevelStart5 = stopLevelStart5
		stopFuelLevelStart6 = stopLevelStart6
		stopFuelLevelEnd1 = stopLevelEnd1
		stopFuelLevelEnd2 = stopLevelEnd2
		stopFuelLevelEnd3 = stopLevelEnd3
		stopFuelLevelEnd4 = stopLevelEnd4
		stopFuelLevelEnd5 = stopLevelEnd5
		stopFuelLevelEnd6 = stopLevelEnd6
		stopDefLevel1 = stopDefLevelFinal1
		stopDefLevel2 = stopDefLevelFinal2
		stopDefLevel3 = stopDefLevelFinal3
		stopDefLevel4 = stopDefLevelFinal4
		stopDefLevel5 = stopDefLevelFinal5
		stopDefLevel6 = stopDefLevelFinal6
		stopDefLevelStart1 = stopDefLevelStartFinal1
		stopDefLevelStart2 = stopDefLevelStartFinal2
		stopDefLevelStart3 = stopDefLevelStartFinal3
		stopDefLevelStart4 = stopDefLevelStartFinal4
		stopDefLevelStart5 = stopDefLevelStartFinal5
		stopDefLevelStart6 = stopDefLevelStartFinal6

		// update the record
		do {
			try modelContext.save()
		} catch {print(error.localizedDescription)}
		
		// Update the primary vehicle data with the travelLog data if greater
		do {
			var fetchDescriptor = FetchDescriptor<Vehicle8>(
				predicate: #Predicate { fetchModel in fetchModel.name == vehicleId }
			)
			fetchDescriptor.fetchLimit = 1
			if let vehicleRecord = try modelContext.fetch(fetchDescriptor).first {
				if Int(odometerEnd.rounded()) > vehicleRecord.mileage {
					vehicleRecord.updatedAt = Date()
					vehicleRecord.mileage = Int(odometerEnd.rounded())
				}
				if engHoursEnd > vehicleRecord.engHours {
					vehicleRecord.engHours = engHoursEnd
				}
				// Carry each engine's ending Tach back to its ComponentTimes record. Skipped for an
				// engine that derives its time from the Hobbs meter (`derivesFromMeter`) — its
				// `totalTime` is a computed snapshot-plus-accrual value maintained elsewhere (see
				// `importCurrentHobbsAndTachIfNeeded`), not something a trip should overwrite by hand.
				//
				// A tach gauge can be replaced with one reading a different, unrelated value, so
				// `totalTime` is never set *from* the tach directly — instead each save advances
				// `totalTime` by only the *change* in tach since the last known reading
				// (`currentTachTime`), then moves `currentTachTime` up to match. That keeps a tach
				// swap from corrupting accumulated engine time (just correct `currentTachTime` once
				// in EditComponentTimes.swift to the new gauge's reading).
				//
				// `currentTachTime == 0` means this engine has never been tach-tracked under this
				// scheme yet (existing data, or a brand-new engine) — fall back to `totalTime` as
				// the baseline so the first tach-tracked save doesn't count the engine's entire
				// pre-existing life as "this flight's" accrual.
				//
				// The baseline never moves backward, so re-saving an older trip (whose tach
				// reading has since been superseded by a later trip) is a safe no-op rather than
				// dragging engine time or currentTachTime back down.
				if Vertical.current.id == .aviation {
					for (index, engine) in engineComponents.enumerated() {
						guard !engine.derivesFromMeter else { continue }
						let slot = engineSlotNumber(engine, fallback: index + 1)
						guard (1...6).contains(slot) else { continue }
						let newTachEnd = tachBinding($engineTachEnd, slot).wrappedValue
						let baseline = engine.currentTachTime > 0 ? engine.currentTachTime : engine.totalTime
						guard newTachEnd > baseline else { continue }
						engine.totalTime += newTachEnd - baseline
						engine.currentTachTime = newTachEnd
					}
				}
				try? modelContext.save()
			}
		} catch {}
		
		// Update the towed vehicle virtual odometer if applicable
		if vehicleTowed {
			do {
				var fetchDescriptor = FetchDescriptor<Vehicle8>(
					predicate: #Predicate { fetchModel in fetchModel.name == vehicleIdTowed }
				)
				fetchDescriptor.fetchLimit = 1
				if let towedVehicle = try modelContext.fetch(fetchDescriptor).first {
					// An unfinished trip (end odometer not entered yet) has no distance; leave the virtual odometer alone.
					let distanceTraveled = max(0, Int((odometerEnd - odometerStart).rounded()))
					// Apply only the change since this trip was last saved, so edits never double-count.
					let delta = distanceTraveled - dataSet.towedDistanceApplied
					if delta != 0 {
						// A towed vehicle with no virtual odometer yet starts from its actual odometer.
						let base = towedVehicle.mileageVirtual > 0 ? towedVehicle.mileageVirtual : towedVehicle.mileage
						towedVehicle.mileageVirtual = max(0, base + delta)
						dataSet.towedDistanceApplied = distanceTraveled
						towedVehicle.updatedAt = Date()
						try? modelContext.save()
					}
				}
			} catch {}
		}
	}
	
	/// Total distance credited to the towed vehicle across all travel logs that towed it.
	///
	/// Other trips contribute the distance already applied to its virtual odometer. This trip
	/// contributes its saved amount, or — while editing, with `includeCurrentTrip` — its live
	/// start/end distance, so the figure moves as the odometer fields are filled in.
	func towedDistanceToDate(for towedName: String, includeCurrentTrip: Bool) -> Int {
		guard !towedName.isEmpty else { return 0 }
		let trips = (try? modelContext.fetch(FetchDescriptor<TripLog2>(predicate: #Predicate { $0.vehicleIdTowed == towedName }))) ?? []
		let others = trips
			.filter { $0.persistentModelID != dataSet.persistentModelID && $0.vehicleTowed }
			.reduce(0) { $0 + $1.towedDistanceApplied }
		let current = includeCurrentTrip ? max(0, Int((odometerEnd - odometerStart).rounded())) : dataSet.towedDistanceApplied
		return others + current
	}
	
	/// Attempts to locate an existing `FuelLog1` for this trip.
	///
	/// Search order:
	/// 1. By explicit `logId` if provided.
	/// 2. By `(odometer, vehicleId)` pair, assigning a new `logId` if found. Skipped when
	///    `matchByOdometer` is `false`, which the caller uses to force a brand new record.
	///
	/// - Returns: The resolved `logId` if a record is found, or an empty string if not.
	private func searchFuelRecord(saveOdometer: Int, saveLogId: String, matchByOdometer: Bool = true) -> String {
		// Prefer explicit logId if provided
		if !saveLogId.isEmpty {
			do {
				var fd = FetchDescriptor<FuelLog1>(predicate: #Predicate { $0.logId == saveLogId })
				fd.fetchLimit = 1
				if let found = try modelContext.fetch(fd).first {
					return found.logId
				}
			} catch {}
		}
		// Try by odometer + vehicle, unless the caller unlinked this stop on purpose
		guard matchByOdometer else { return "" }
		do {
			var fd = FetchDescriptor<FuelLog1>(predicate: #Predicate { $0.odometer == saveOdometer && $0.vehicleId == vehicleId })
			fd.fetchLimit = 1
			if let found = try modelContext.fetch(fd).first {
				// create a new logId from timestamp and assign
				let newId = functions.formatDate_DDMMMyy_HHmmss(date: Date())
				found.logId = newId
				try? modelContext.save()
				return newId
			}
		} catch {}
		// not found
		return ""
	}
	
	/// Creates or updates a `FuelLog1` record for an enroute fuel stop.
	///
	/// - Parameters mirror the data captured inline on the editing form.
	/// - If an existing record is found (via `searchFuelRecord`), it is updated; otherwise,
	///   a new record is created and inserted.
	/// - Returns: The `logId` of the created/updated record.
	private func add_editFuelRecord(saveOdometer: Int, saveEngineHours: Float, saveQuantity: Float, savePrice: Float, saveLocation: String, saveLogId: String, saveOil: Float, saveDEF: Float, saveNotes: String, saveOilChecked: Bool, saveEngineCoolantChecked: Bool = false, saveSecondaryCoolantChecked: Bool = false, savePowerSteeringChecked: Bool = false, saveBrakeFluidChecked: Bool = false, saveTransmissionFluidChecked: Bool = false, saveRearAxleChecked: Bool = false, saveFrontAxleChecked: Bool = false, saveFuelWaterSeparatorChecked: Bool = false, saveAirSystemWaterBleedChecked: Bool = false, saveCheckedFluidItems: [String] = [], saveStickDepth: [Float] = StickDepths.empty, saveDateTime: Date = Date(), saveImage1: Data? = nil, saveImage2: Data? = nil, saveImage3: Data? = nil, saveFuelLevelStart: Float = 0.25, saveFuelLevelEnd: Float = 1.0, saveDefLevel: Float = 0.0, saveFuelType: String = "", saveMatchByOdometer: Bool = true, saveExitTime: Date? = nil, saveFuelQuantityStart: Float = 0, saveFuelQuantityEnd: Float = 0, saveDefQuantity: Float = 0, saveDefLevelStart: Float = 0, saveDefQuantityStart: Float = 0, saveDefPrice: Float = 0, saveTankAdded: [Float] = [], saveEngineOilAdded: [Float] = [], saveDeiceFluidAdded: Float = 0, saveHydraulicFluidAdded: Float = 0, saveBrakeFluidAdded: Float = 0, saveEngineTach: [Float] = [], saveLogName: String = "", saveFleetCard: String = "", saveDiscountPrice: Float = 0) -> String {
		var logId: String = ""
		
		// get vehicle details (via Vehicle8)
		var fuelTypeVehicle: String = ""
		do {
			var fd = FetchDescriptor<Vehicle8>(predicate: #Predicate { $0.name == vehicleId })
			fd.fetchLimit = 1
			if let v = try modelContext.fetch(fd).first {
				fuelTypeVehicle = v.fuelType
			}
		} catch {}
		
		// see if there is already a fuel log for this travel log
		logId = searchFuelRecord(saveOdometer: saveOdometer, saveLogId: saveLogId, matchByOdometer: saveMatchByOdometer)
		if !logId.isEmpty {
			// update existing record (by logId if possible, else fallback to odometer+vehicle)
			do {
				var fdById = FetchDescriptor<FuelLog1>(predicate: #Predicate { $0.logId == logId })
				fdById.fetchLimit = 1
				if let existing = try modelContext.fetch(fdById).first {
					existing.logId = logId
					existing.fuelAdded = saveQuantity
					existing.fuelPrice = savePrice
					existing.fuelCost = savePrice * saveQuantity
					existing.location = saveLocation
					existing.odometer = saveOdometer
					existing.engHours = saveEngineHours
					existing.oilAdded = saveOil
					existing.defAdded = saveDEF
					existing.fuelNotes = saveNotes
					existing.oilChecked = saveOilChecked
					existing.engineCoolantChecked = saveEngineCoolantChecked
					existing.secondaryCoolantChecked = saveSecondaryCoolantChecked
					existing.powerSteeringChecked = savePowerSteeringChecked
					existing.brakeFluidChecked = saveBrakeFluidChecked
					existing.transmissionFluidChecked = saveTransmissionFluidChecked
					existing.rearAxleChecked = saveRearAxleChecked
					existing.frontAxleChecked = saveFrontAxleChecked
					existing.fuelWaterSeparatorChecked = saveFuelWaterSeparatorChecked
					existing.airSystemWaterBleedChecked = saveAirSystemWaterBleedChecked
					existing.checkedFluidItemsPacked = FluidCheckList.pack(saveCheckedFluidItems)
						existing.fuelStickDepthsPacked = StickDepths.pack(saveStickDepth)
					existing.fuelLevelStart1 = saveFuelLevelStart
					existing.fuelLevelEnd1 = saveFuelLevelEnd
					existing.fuelLevelStartFraction = functions.getFuelLevel(unit: saveFuelLevelStart)
					existing.fuelLevelEndFraction = functions.getFuelLevel(unit: saveFuelLevelEnd)
					existing.fuelQuantityStart = saveFuelQuantityStart
					existing.fuelQuantityEnd = saveFuelQuantityEnd
					existing.defLevel1 = saveDefLevel
					existing.defQuantity = saveDefQuantity
					existing.defLevelStart1 = saveDefLevelStart
					existing.defLevelStartFraction = functions.getFuelLevel(unit: saveDefLevelStart)
					existing.defQuantityStart = saveDefQuantityStart
					existing.defPrice = saveDefPrice
					existing.fleetCardName = saveFleetCard.trimmingCharacters(in: .whitespacesAndNewlines)
					existing.fleetDiscountPrice = saveFleetCard.isEmpty ? 0 : saveDiscountPrice
					existing.defLevelFraction = functions.getFuelLevel(unit: saveDefLevel)
					existing.fuelType = saveFuelType.isEmpty ? fuelTypeVehicle : saveFuelType
					existing.fuelDateTime = saveDateTime
					existing.fuelExitTime = saveExitTime
					existing.image1 = saveImage1
					existing.image2 = saveImage2
					existing.image3 = saveImage3
					existing.updatedAt = Date()
					applyTankAndFluidsAdded(to: existing, tank: saveTankAdded, engineOil: saveEngineOilAdded, deice: saveDeiceFluidAdded, hydraulic: saveHydraulicFluidAdded, brake: saveBrakeFluidAdded, engineTach: saveEngineTach)
					try? modelContext.save()
					return logId
				}
				// fallback fetch
				var fd = FetchDescriptor<FuelLog1>(predicate: #Predicate { $0.odometer == saveOdometer && $0.vehicleId == vehicleId })
				fd.fetchLimit = 1
				if let existing = try modelContext.fetch(fd).first {
					existing.logId = logId
					existing.fuelAdded = saveQuantity
					existing.fuelPrice = savePrice
					existing.fuelCost = savePrice * saveQuantity
					existing.location = saveLocation
					existing.odometer = saveOdometer
					existing.engHours = saveEngineHours
					existing.oilAdded = saveOil
					existing.defAdded = saveDEF
					existing.fuelNotes = saveNotes
					existing.oilChecked = saveOilChecked
					existing.engineCoolantChecked = saveEngineCoolantChecked
					existing.secondaryCoolantChecked = saveSecondaryCoolantChecked
					existing.powerSteeringChecked = savePowerSteeringChecked
					existing.brakeFluidChecked = saveBrakeFluidChecked
					existing.transmissionFluidChecked = saveTransmissionFluidChecked
					existing.rearAxleChecked = saveRearAxleChecked
					existing.frontAxleChecked = saveFrontAxleChecked
					existing.fuelWaterSeparatorChecked = saveFuelWaterSeparatorChecked
					existing.airSystemWaterBleedChecked = saveAirSystemWaterBleedChecked
					existing.checkedFluidItemsPacked = FluidCheckList.pack(saveCheckedFluidItems)
						existing.fuelStickDepthsPacked = StickDepths.pack(saveStickDepth)
					existing.fuelLevelStart1 = saveFuelLevelStart
					existing.fuelLevelEnd1 = saveFuelLevelEnd
					existing.fuelLevelStartFraction = functions.getFuelLevel(unit: saveFuelLevelStart)
					existing.fuelLevelEndFraction = functions.getFuelLevel(unit: saveFuelLevelEnd)
					existing.fuelQuantityStart = saveFuelQuantityStart
					existing.fuelQuantityEnd = saveFuelQuantityEnd
					existing.defLevel1 = saveDefLevel
					existing.defQuantity = saveDefQuantity
					existing.defLevelStart1 = saveDefLevelStart
					existing.defLevelStartFraction = functions.getFuelLevel(unit: saveDefLevelStart)
					existing.defQuantityStart = saveDefQuantityStart
					existing.defPrice = saveDefPrice
					existing.fleetCardName = saveFleetCard.trimmingCharacters(in: .whitespacesAndNewlines)
					existing.fleetDiscountPrice = saveFleetCard.isEmpty ? 0 : saveDiscountPrice
					existing.defLevelFraction = functions.getFuelLevel(unit: saveDefLevel)
					existing.fuelType = saveFuelType.isEmpty ? fuelTypeVehicle : saveFuelType
					existing.fuelDateTime = saveDateTime
					existing.fuelExitTime = saveExitTime
					existing.image1 = saveImage1
					existing.image2 = saveImage2
					existing.image3 = saveImage3
					existing.updatedAt = Date()
					applyTankAndFluidsAdded(to: existing, tank: saveTankAdded, engineOil: saveEngineOilAdded, deice: saveDeiceFluidAdded, hydraulic: saveHydraulicFluidAdded, brake: saveBrakeFluidAdded, engineTach: saveEngineTach)
					try? modelContext.save()
					return logId
				}
			} catch {}
		}
		
		// not found, create new fuel record
		logId = functions.formatDate_DDMMMyy_HHmmss(date: Date())
		let newFuelQuantityStart: Float = saveFuelQuantityStart
		let newFuelQuantityEnd: Float = saveFuelQuantityEnd
		let newDefQuantity: Float = saveDefQuantity
		let newDefStartText: String = functions.getFuelLevel(unit: saveDefLevelStart)
		let newDefFractionText: String = functions.getFuelLevel(unit: saveDefLevel)
		let newFuelStartText: String = functions.getFuelLevel(unit: saveFuelLevelStart)
		let newFuelEndText: String = functions.getFuelLevel(unit: saveFuelLevelEnd)
		let newFuelCost: Float = savePrice * saveQuantity
		let newFuelType: String = saveFuelType.isEmpty ? fuelTypeVehicle : saveFuelType
		let newFuelNotes: String = "Travel log: \(logName)"
		let newRecord = FuelLog1(
			logId: logId,
			vehicleId: vehicleId,
			logName: saveLogName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? logName : saveLogName.trimmingCharacters(in: .whitespacesAndNewlines),
			fuelNotes: newFuelNotes,
			createdAt: Date(),
			updatedAt: Date(),
			fuelDateTime: saveDateTime,
			fuelExitTime: saveExitTime,
			odometer: saveOdometer,
			location: saveLocation,
			engHours: saveEngineHours,
			fuelQuantityStart: newFuelQuantityStart,
			fuelQuantityEnd: newFuelQuantityEnd,
			fuelAdded: saveQuantity,
			defAdded: saveDEF,
			defPrice: saveDefPrice,
			defLevelStart1: saveDefLevelStart,
			defLevelStartFraction: newDefStartText,
			defQuantityStart: saveDefQuantityStart,
			defLevel1: saveDefLevel,
			defLevelFraction: newDefFractionText,
			defQuantity: newDefQuantity,
			oilAdded: saveOil,
			oilChecked: saveOilChecked,
			engineCoolantChecked: saveEngineCoolantChecked,
			secondaryCoolantChecked: saveSecondaryCoolantChecked,
			powerSteeringChecked: savePowerSteeringChecked,
			brakeFluidChecked: saveBrakeFluidChecked,
			transmissionFluidChecked: saveTransmissionFluidChecked,
			rearAxleChecked: saveRearAxleChecked,
			frontAxleChecked: saveFrontAxleChecked,
			fuelWaterSeparatorChecked: saveFuelWaterSeparatorChecked,
			airSystemWaterBleedChecked: saveAirSystemWaterBleedChecked,
			fuelLevelStart1: saveFuelLevelStart,
			fuelLevelEnd1: saveFuelLevelEnd,
			fuelLevelStart: newFuelStartText,
			fuelLevelEnd: newFuelEndText,
			fuelPrice: savePrice,
			fuelCost: newFuelCost,
			fuelType: newFuelType,
			image1: saveImage1,
			image2: saveImage2,
			image3: saveImage3
		)
		applyTankAndFluidsAdded(to: newRecord, tank: saveTankAdded, engineOil: saveEngineOilAdded, deice: saveDeiceFluidAdded, hydraulic: saveHydraulicFluidAdded, brake: saveBrakeFluidAdded, engineTach: saveEngineTach)
		newRecord.checkedFluidItemsPacked = FluidCheckList.pack(saveCheckedFluidItems)
		newRecord.fuelStickDepthsPacked = StickDepths.pack(saveStickDepth)
		newRecord.fleetCardName = saveFleetCard.trimmingCharacters(in: .whitespacesAndNewlines)
		newRecord.fleetDiscountPrice = saveFleetCard.isEmpty ? 0 : saveDiscountPrice
		modelContext.insert(newRecord)
		do { try modelContext.save() } catch {}
		return logId
	}
	
	/// Values loaded from a linked `FuelLog1` when populating an enroute stop.
	///
	/// Fuel levels, DEF level and fuel type live on the fuel log rather than on
	/// `TripLog2`, so they are read back through here whenever a stop is displayed.
	struct FuelStopData {
		var fuelAdded: Float = 0
		var fuelPrice: Float = 0
		var fuelCost: Float = 0
		var fuelOdometer: Float = 0
		var fuelEngHours: Float = 0
		var fuelLocation: String = ""
		var oilAdded: Float = 0
		var defAdded: Float = 0
		var fuelNotes: String = ""
		var oilChecked: Bool = false
		var engineCoolantChecked: Bool = false
		var secondaryCoolantChecked: Bool = false
		var powerSteeringChecked: Bool = false
		var brakeFluidChecked: Bool = false
		var transmissionFluidChecked: Bool = false
		var rearAxleChecked: Bool = false
		var frontAxleChecked: Bool = false
		var fuelWaterSeparatorChecked: Bool = false
		var airSystemWaterBleedChecked: Bool = false
		var checkedFluidItems: [String] = []
			var stickDepth: [Float] = StickDepths.empty
		var fuelDateTime: Date = Date()
		var fuelExitTime: Date? = nil
		var image1: Data? = nil
		var image2: Data? = nil
		var image3: Data? = nil
		var fuelLevelStart: Float = 0.25
		var fuelLevelEnd: Float = 1.0
		var defLevel: Float = 0
		var fuelQuantityStart: Float = 0
		var fuelQuantityEnd: Float = 0
		var defQuantity: Float = 0
		var defLevelStart: Float = 0
		var defQuantityStart: Float = 0
		var defPrice: Float = 0
		var fleetCardName: String = ""
		var fleetDiscountPrice: Float = 0
		var fuelType: String = ""
		var tankAdded: [Float] = []
		var engineOilAdded: [Float] = []
		var deiceFluidAdded: Float = 0
		var hydraulicFluidAdded: Float = 0
		var brakeFluidAdded: Float = 0
		var engineTach: [Float] = []
	}
	
	/// Loads persisted fuel stop attributes for a linked `FuelLog1`.
	/// - Parameter saveLogId: The `logId` of the `FuelLog1` to fetch.
	/// - Returns: The stop's stored values, or defaults when no matching log exists.
	func getFuelLogData(saveLogId: String) -> FuelStopData {
		var data = FuelStopData()
		do {
			var fd = FetchDescriptor<FuelLog1>(predicate: #Predicate { $0.logId == saveLogId })
			fd.fetchLimit = 1
			if let fetchModel = try modelContext.fetch(fd).first {
				data.fuelAdded = fetchModel.fuelAdded
				data.fuelPrice = fetchModel.fuelPrice
				data.fuelCost = fetchModel.fuelCost
				data.fuelOdometer = Float(fetchModel.odometer)
				data.fuelEngHours = fetchModel.engHours
				data.fuelLocation = fetchModel.location
				data.oilAdded = fetchModel.oilAdded
				data.defAdded = fetchModel.defAdded
				data.fuelNotes = fetchModel.fuelNotes
				data.oilChecked = fetchModel.oilChecked
				data.engineCoolantChecked = fetchModel.engineCoolantChecked
				data.secondaryCoolantChecked = fetchModel.secondaryCoolantChecked
				data.powerSteeringChecked = fetchModel.powerSteeringChecked
				data.brakeFluidChecked = fetchModel.brakeFluidChecked
				data.transmissionFluidChecked = fetchModel.transmissionFluidChecked
				data.rearAxleChecked = fetchModel.rearAxleChecked
				data.frontAxleChecked = fetchModel.frontAxleChecked
				data.fuelWaterSeparatorChecked = fetchModel.fuelWaterSeparatorChecked
				data.airSystemWaterBleedChecked = fetchModel.airSystemWaterBleedChecked
				data.checkedFluidItems = FluidCheckList.currentLabels.filter { FluidCheckList.unpack(fetchModel.checkedFluidItemsPacked).contains($0) }
					data.stickDepth = StickDepths.unpack(fetchModel.fuelStickDepthsPacked)
				data.fuelDateTime = fetchModel.fuelDateTime
				data.fuelExitTime = fetchModel.fuelExitTime
				data.image1 = fetchModel.image1
				data.image2 = fetchModel.image2
				data.image3 = fetchModel.image3
				data.fuelLevelStart = fetchModel.fuelLevelStart1
				data.fuelLevelEnd = fetchModel.fuelLevelEnd1
				data.defLevel = fetchModel.defLevel1
				data.fuelQuantityStart = fetchModel.fuelQuantityStart
				data.fuelQuantityEnd = fetchModel.fuelQuantityEnd
				data.defQuantity = fetchModel.defQuantity
				data.defLevelStart = fetchModel.defLevelStart1
				data.defQuantityStart = fetchModel.defQuantityStart
				data.defPrice = fetchModel.defPrice
				data.fleetCardName = fetchModel.fleetCardName
				data.fleetDiscountPrice = fetchModel.fleetDiscountPrice
				data.fuelType = fetchModel.fuelType
				data.tankAdded = [fetchModel.fuelTank1Added, fetchModel.fuelTank2Added, fetchModel.fuelTank3Added, fetchModel.fuelTank4Added, fetchModel.fuelTank5Added, fetchModel.fuelTank6Added]
				data.engineOilAdded = [fetchModel.oilAddedEngine1, fetchModel.oilAddedEngine2, fetchModel.oilAddedEngine3, fetchModel.oilAddedEngine4, fetchModel.oilAddedEngine5, fetchModel.oilAddedEngine6]
				data.deiceFluidAdded = fetchModel.deiceFluidAdded
				data.hydraulicFluidAdded = fetchModel.hydraulicFluidAdded
				data.brakeFluidAdded = fetchModel.brakeFluidAdded
				data.engineTach = fetchModel.engineTach
			}
		} catch {}
		return data
	}
	
	/// Fluid check flags recorded at travel start, in the sheet's display order.
	private var startFluidChecks: [Bool] {
		[startOilChecked, startEngineCoolantChecked, startSecondaryCoolantChecked,
		 startPowerSteeringChecked, startBrakeFluidChecked, startTransmissionFluidChecked,
		 startRearAxleChecked, startFrontAxleChecked,
		 startFuelWaterSeparatorChecked, startAirSystemWaterBleedChecked]
	}
	
	/// Fluid check flags recorded at travel end, in the sheet's display order.
	private var endFluidChecks: [Bool] {
		[endOilChecked, endEngineCoolantChecked, endSecondaryCoolantChecked,
		 endPowerSteeringChecked, endBrakeFluidChecked, endTransmissionFluidChecked,
		 endRearAxleChecked, endFrontAxleChecked,
		 endFuelWaterSeparatorChecked, endAirSystemWaterBleedChecked]
	}
	
	/// "Fluid Checks" with a running count, so the button says how many were done
	/// without having to open the sheet.
	private func fluidChecksTitle(_ flags: [Bool]) -> String {
		"Fluid Checks (\(flags.filter { $0 }.count) completed)"
	}
	
	/// "12.5 in" for a recorded fuel tank stick check, nil when the check wasn't done.
	private func stickText(packed: String, depths: [Float]) -> String? {
		guard FluidCheckList.unpack(packed).contains(FluidCheckList.landFuelStick), !depths.contains(where: { $0 > 0 }) else { return nil }
		return "Checked"
	}
	
	/// Seconds spent at an enroute stop.
	/// - Returns: 0 when the stop is unused, or when either time was never recorded.
	private func stopDuration(active: Bool, enter: Date?, exit: Date?) -> TimeInterval {
		guard active, let enter, let exit, exit > enter else { return 0 }
		return exit.timeIntervalSince(enter)
	}
	
	/// Comma-separated list of the fluids marked checked, for the details view.
	/// - Parameter flags: Fluid name / checked pairs, in display order.
	/// - Returns: The checked names joined with commas, or an empty string when none were checked.
	private func checkedFluidList(_ flags: [(String, Bool)]) -> String {
		flags.filter { $0.1 }.map { $0.0 }.joined(separator: ", ")
	}
	
	/// Loads the vehicle's fuel logs so an enroute stop can be linked to a record that
	/// already exists instead of always creating a new one.
	/// The stop's Arrive time; a change made through the picker marks it as set by hand.
	private func stopTimeBinding(_ stop: Int) -> Binding<Date> {
		Binding(
			get: {
				switch stop {
				case 1: return fuelDateTime1
				case 2: return fuelDateTime2
				case 3: return fuelDateTime3
				case 4: return fuelDateTime4
				case 5: return fuelDateTime5
				default: return fuelDateTime6
				}
			},
			set: { newValue in
				stopTimeTouched.insert(stop)
				switch stop {
				case 1: fuelDateTime1 = newValue
				case 2: fuelDateTime2 = newValue
				case 3: fuelDateTime3 = newValue
				case 4: fuelDateTime4 = newValue
				case 5: fuelDateTime5 = newValue
				default: fuelDateTime6 = newValue
				}
			}
		)
	}
	
	private func stopFleetCardBinding(_ stop: Int) -> Binding<String> {
		Binding(get: { stopFleetCards[stop] ?? "" }, set: { stopFleetCards[stop] = $0 })
	}
	
	private func stopDiscountBinding(_ stop: Int) -> Binding<Float> {
		Binding(get: { stopDiscountPrices[stop] ?? 0 }, set: { stopDiscountPrices[stop] = $0 })
	}
	
	/// Copies a fuel log's fleet card and discounted price into a stop's state.
	private func loadStopFleet(_ stop: Int, _ d: FuelStopData) {
		stopFleetCards[stop] = d.fleetCardName
		stopDiscountPrices[stop] = d.fleetDiscountPrice
	}
	
	/// True when an enroute stop recorded any oil, deice, hydraulic or brake fluid, or DEF.
	private func stopHasFluids(_ stop: Int) -> Bool {
		let oil = [stopEngineOilAdded1, stopEngineOilAdded2, stopEngineOilAdded3, stopEngineOilAdded4, stopEngineOilAdded5, stopEngineOilAdded6][stop - 1]
		let deice = [stopDeiceFluidAdded1, stopDeiceFluidAdded2, stopDeiceFluidAdded3, stopDeiceFluidAdded4, stopDeiceFluidAdded5, stopDeiceFluidAdded6][stop - 1]
		let hydraulic = [stopHydraulicFluidAdded1, stopHydraulicFluidAdded2, stopHydraulicFluidAdded3, stopHydraulicFluidAdded4, stopHydraulicFluidAdded5, stopHydraulicFluidAdded6][stop - 1]
		let brake = [stopBrakeFluidAdded1, stopBrakeFluidAdded2, stopBrakeFluidAdded3, stopBrakeFluidAdded4, stopBrakeFluidAdded5, stopBrakeFluidAdded6][stop - 1]
		if oil.contains(where: { $0 > 0 }) || deice > 0 || hydraulic > 0 || brake > 0 { return true }
		guard isDieselFamilyFuelType(vehicleDetails?.fuelType ?? "") else { return false }
		let defAdded = [defAdded1, defAdded2, defAdded3, defAdded4, defAdded5, defAdded6][stop - 1]
		let defLevel = [stopDefLevel1, stopDefLevel2, stopDefLevel3, stopDefLevel4, stopDefLevel5, stopDefLevel6][stop - 1]
		let defQty = [stopDefQty1, stopDefQty2, stopDefQty3, stopDefQty4, stopDefQty5, stopDefQty6][stop - 1]
		return defAdded > 0 || defLevel > 0 || defQty > 0
	}
	
	/// Read-only fleet card rows for an enroute stop; nothing when no card was used.
	@ViewBuilder
	private func stopFleetDetails(_ stop: Int) -> some View {
		let card = stopFleetCards[stop] ?? ""
		let discount = stopDiscountPrices[stop] ?? 0
		let quantities = [fuelAdded1, fuelAdded2, fuelAdded3, fuelAdded4, fuelAdded5, fuelAdded6]
		let prices = [fuelPrice1, fuelPrice2, fuelPrice3, fuelPrice4, fuelPrice5, fuelPrice6]
		if !card.isEmpty {
			let qty = quantities[stop - 1]
			let pumpTotal = prices[stop - 1] * qty
			HStack{LabelDataText(label: "Fleet Card", data: card)}
			if discount > 0 {
				HStack{LabelDataCurrency(label: "Discount Price", data: discount, unit: "/ \(unit(UnitIndex.fuel))")}
				HStack{LabelDataCurrency(label: "Pump Total", data: pumpTotal, unit: "")}
				HStack{LabelDataCurrency(label: "Discount Total", data: discount * qty, unit: "")}
				HStack{LabelDataCurrency(label: "Savings", data: pumpTotal - discount * qty, unit: "")}
			}
		}
	}
	
	private func stopLogNameBinding(_ stop: Int) -> Binding<String> {
		Binding(get: { stopFuelLogNames[stop] ?? "" }, set: { stopFuelLogNames[stop] = $0 })
	}
	
	private func loadAvailableFuelLogs() {
		fleetCardChoices = FleetCards.choices(in: modelContext)
		let vid = vehicleId
		guard !vid.isEmpty else {
			availableFuelLogs = []
			return
		}
		do {
			var fd = FetchDescriptor<FuelLog1>(
				predicate: #Predicate { $0.vehicleId == vid && $0.inactive == false },
				sortBy: [SortDescriptor(\.fuelDateTime, order: .reverse)]
			)
			fd.fetchLimit = 200
			let rows = try modelContext.fetch(fd)
				.filter { !$0.logId.isEmpty }
				.map { log in
					let qty = log.fuelAdded.formatted(.number.precision(.fractionLength(1)))
					// Prefer the log's own name; a log without one falls back to day, station and
					// quantity (station ahead of quantity — the menu label truncates at the tail).
					let name = log.logName.trimmingCharacters(in: .whitespacesAndNewlines)
					let parts = [
						functions.formatDate_DDMMM(date: log.fuelDateTime),
						log.location.trimmingCharacters(in: .whitespacesAndNewlines),
						"\(qty)\(unit(UnitIndex.fuel))"
					]
					return (log: log, name: name, fallback: parts.filter { !$0.isEmpty }.joined(separator: " • "))
				}
			// Fuel log names aren't unique, so a repeated name gets its day appended to tell the logs apart.
			let nameCounts = Dictionary(grouping: rows.filter { !$0.name.isEmpty }, by: { $0.name }).mapValues(\.count)
			availableFuelLogs = rows.map { row in
				let label = row.name.isEmpty ? row.fallback
					: (nameCounts[row.name, default: 0] > 1 ? "\(row.name) • \(functions.formatDate_DDMMM(date: row.log.fuelDateTime))" : row.name)
				return FuelLogChoice(id: row.log.logId, label: label)
			}
		} catch {
			availableFuelLogs = []
		}
	}
	
	/// Fuel logs a stop may pick from: the vehicle's logs, less any already linked to another
	/// stop on this trip, plus this stop's own link so the picker always has a valid selection.
	/// - Parameter currentlyLinked: The `logId` this stop is linked to, or an empty string.
	private func fuelLogChoices(currentlyLinked: String) -> [FuelLogChoice] {
		let taken = Set([fuelAdded1Log, fuelAdded2Log, fuelAdded3Log, fuelAdded4Log, fuelAdded5Log, fuelAdded6Log]
			.filter { !$0.isEmpty && $0 != currentlyLinked })
		var choices = availableFuelLogs.filter { !taken.contains($0.id) }
		if !currentlyLinked.isEmpty, !choices.contains(where: { $0.id == currentlyLinked }) {
			choices.insert(FuelLogChoice(id: currentlyLinked, label: "Linked log \(currentlyLinked)"), at: 0)
		}
		return choices
	}
	
	/// Populates an enroute stop from the fuel log the user picked for it.
	///
	/// Choosing "New Log" clears the link and leaves the typed values alone, so a fresh
	/// record is created on save. Choosing an existing log overwrites the stop's fields with
	/// that record's values; saving afterwards writes any further edits back to it.
	/// - Parameters:
	///   - index: Stop number, 1 through 6.
	///   - logId: The chosen `FuelLog1.logId`, or an empty string for a new log.
	private func linkStop(_ index: Int, to logId: String) {
		guard !logId.isEmpty else {
			stopsForcedNew.insert(index)
			return
		}
		stopsForcedNew.remove(index)
		let d = getFuelLogData(saveLogId: logId)
		switch index {
		case 1:
			fuelAdded1 = d.fuelAdded; fuelPrice1 = d.fuelPrice; fuelOdometer1 = d.fuelOdometer; fuelEngHours1 = d.fuelEngHours
			fuelLocation1 = d.fuelLocation; oilAdded1 = d.oilAdded; defAdded1 = d.defAdded; fuelNotes1 = d.fuelNotes
			stopTankAdded1 = d.tankAdded; stopEngineOilAdded1 = d.engineOilAdded; stopDeiceFluidAdded1 = d.deiceFluidAdded; stopHydraulicFluidAdded1 = d.hydraulicFluidAdded; stopBrakeFluidAdded1 = d.brakeFluidAdded; stopEngineTach1 = d.engineTach
			oilChecked1 = d.oilChecked; engineCoolantChecked1 = d.engineCoolantChecked; secondaryCoolantChecked1 = d.secondaryCoolantChecked; powerSteeringChecked1 = d.powerSteeringChecked; brakeFluidChecked1 = d.brakeFluidChecked; transmissionFluidChecked1 = d.transmissionFluidChecked; rearAxleChecked1 = d.rearAxleChecked; frontAxleChecked1 = d.frontAxleChecked; fuelWaterSeparatorChecked1 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked1 = d.airSystemWaterBleedChecked; checkedFluidItems1 = Set(d.checkedFluidItems); stickDepth1 = d.stickDepth
			fuelDateTime1 = d.fuelDateTime
			fuelStop1Image1 = d.image1; fuelStop1Image2 = d.image2; fuelStop1Image3 = d.image3
			stopFuelLevelStart1 = d.fuelLevelStart; stopFuelLevelEnd1 = d.fuelLevelEnd; stopDefLevel1 = d.defLevel; stopFuelType1 = d.fuelType
			stopFuelQtyStart1 = d.fuelQuantityStart; stopFuelQtyEnd1 = d.fuelQuantityEnd; stopDefQty1 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
			stopDefLevelStart1 = d.defLevelStart; stopDefQtyStart1 = d.defQuantityStart
			stopDefPrice1 = d.defPrice; loadStopFleet(1, d)
			if let exit = d.fuelExitTime { fuelExitTime1 = max(exit, fuelDateTime1) }
			createFuelLog1 = true
			if stopReason1.isEmpty { stopReason1 = "Fuel" }
		case 2:
			fuelAdded2 = d.fuelAdded; fuelPrice2 = d.fuelPrice; fuelOdometer2 = d.fuelOdometer; fuelEngHours2 = d.fuelEngHours
			fuelLocation2 = d.fuelLocation; oilAdded2 = d.oilAdded; defAdded2 = d.defAdded; fuelNotes2 = d.fuelNotes
			stopTankAdded2 = d.tankAdded; stopEngineOilAdded2 = d.engineOilAdded; stopDeiceFluidAdded2 = d.deiceFluidAdded; stopHydraulicFluidAdded2 = d.hydraulicFluidAdded; stopBrakeFluidAdded2 = d.brakeFluidAdded; stopEngineTach2 = d.engineTach
			oilChecked2 = d.oilChecked; engineCoolantChecked2 = d.engineCoolantChecked; secondaryCoolantChecked2 = d.secondaryCoolantChecked; powerSteeringChecked2 = d.powerSteeringChecked; brakeFluidChecked2 = d.brakeFluidChecked; transmissionFluidChecked2 = d.transmissionFluidChecked; rearAxleChecked2 = d.rearAxleChecked; frontAxleChecked2 = d.frontAxleChecked; fuelWaterSeparatorChecked2 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked2 = d.airSystemWaterBleedChecked; checkedFluidItems2 = Set(d.checkedFluidItems); stickDepth2 = d.stickDepth
			fuelDateTime2 = d.fuelDateTime
			fuelStop2Image1 = d.image1; fuelStop2Image2 = d.image2; fuelStop2Image3 = d.image3
			stopFuelLevelStart2 = d.fuelLevelStart; stopFuelLevelEnd2 = d.fuelLevelEnd; stopDefLevel2 = d.defLevel; stopFuelType2 = d.fuelType
			stopFuelQtyStart2 = d.fuelQuantityStart; stopFuelQtyEnd2 = d.fuelQuantityEnd; stopDefQty2 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
			stopDefLevelStart2 = d.defLevelStart; stopDefQtyStart2 = d.defQuantityStart
			stopDefPrice2 = d.defPrice; loadStopFleet(2, d)
			if let exit = d.fuelExitTime { fuelExitTime2 = max(exit, fuelDateTime2) }
			createFuelLog2 = true
			if stopReason2.isEmpty { stopReason2 = "Fuel" }
		case 3:
			fuelAdded3 = d.fuelAdded; fuelPrice3 = d.fuelPrice; fuelOdometer3 = d.fuelOdometer; fuelEngHours3 = d.fuelEngHours
			fuelLocation3 = d.fuelLocation; oilAdded3 = d.oilAdded; defAdded3 = d.defAdded; fuelNotes3 = d.fuelNotes
			stopTankAdded3 = d.tankAdded; stopEngineOilAdded3 = d.engineOilAdded; stopDeiceFluidAdded3 = d.deiceFluidAdded; stopHydraulicFluidAdded3 = d.hydraulicFluidAdded; stopBrakeFluidAdded3 = d.brakeFluidAdded; stopEngineTach3 = d.engineTach
			oilChecked3 = d.oilChecked; engineCoolantChecked3 = d.engineCoolantChecked; secondaryCoolantChecked3 = d.secondaryCoolantChecked; powerSteeringChecked3 = d.powerSteeringChecked; brakeFluidChecked3 = d.brakeFluidChecked; transmissionFluidChecked3 = d.transmissionFluidChecked; rearAxleChecked3 = d.rearAxleChecked; frontAxleChecked3 = d.frontAxleChecked; fuelWaterSeparatorChecked3 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked3 = d.airSystemWaterBleedChecked; checkedFluidItems3 = Set(d.checkedFluidItems); stickDepth3 = d.stickDepth
			fuelDateTime3 = d.fuelDateTime
			fuelStop3Image1 = d.image1; fuelStop3Image2 = d.image2; fuelStop3Image3 = d.image3
			stopFuelLevelStart3 = d.fuelLevelStart; stopFuelLevelEnd3 = d.fuelLevelEnd; stopDefLevel3 = d.defLevel; stopFuelType3 = d.fuelType
			stopFuelQtyStart3 = d.fuelQuantityStart; stopFuelQtyEnd3 = d.fuelQuantityEnd; stopDefQty3 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
			stopDefLevelStart3 = d.defLevelStart; stopDefQtyStart3 = d.defQuantityStart
			stopDefPrice3 = d.defPrice; loadStopFleet(3, d)
			if let exit = d.fuelExitTime { fuelExitTime3 = max(exit, fuelDateTime3) }
			createFuelLog3 = true
			if stopReason3.isEmpty { stopReason3 = "Fuel" }
		case 4:
			fuelAdded4 = d.fuelAdded; fuelPrice4 = d.fuelPrice; fuelOdometer4 = d.fuelOdometer; fuelEngHours4 = d.fuelEngHours
			fuelLocation4 = d.fuelLocation; oilAdded4 = d.oilAdded; defAdded4 = d.defAdded; fuelNotes4 = d.fuelNotes
			stopTankAdded4 = d.tankAdded; stopEngineOilAdded4 = d.engineOilAdded; stopDeiceFluidAdded4 = d.deiceFluidAdded; stopHydraulicFluidAdded4 = d.hydraulicFluidAdded; stopBrakeFluidAdded4 = d.brakeFluidAdded; stopEngineTach4 = d.engineTach
			oilChecked4 = d.oilChecked; engineCoolantChecked4 = d.engineCoolantChecked; secondaryCoolantChecked4 = d.secondaryCoolantChecked; powerSteeringChecked4 = d.powerSteeringChecked; brakeFluidChecked4 = d.brakeFluidChecked; transmissionFluidChecked4 = d.transmissionFluidChecked; rearAxleChecked4 = d.rearAxleChecked; frontAxleChecked4 = d.frontAxleChecked; fuelWaterSeparatorChecked4 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked4 = d.airSystemWaterBleedChecked; checkedFluidItems4 = Set(d.checkedFluidItems); stickDepth4 = d.stickDepth
			fuelDateTime4 = d.fuelDateTime
			fuelStop4Image1 = d.image1; fuelStop4Image2 = d.image2; fuelStop4Image3 = d.image3
			stopFuelLevelStart4 = d.fuelLevelStart; stopFuelLevelEnd4 = d.fuelLevelEnd; stopDefLevel4 = d.defLevel; stopFuelType4 = d.fuelType
			stopFuelQtyStart4 = d.fuelQuantityStart; stopFuelQtyEnd4 = d.fuelQuantityEnd; stopDefQty4 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
			stopDefLevelStart4 = d.defLevelStart; stopDefQtyStart4 = d.defQuantityStart
			stopDefPrice4 = d.defPrice; loadStopFleet(4, d)
			if let exit = d.fuelExitTime { fuelExitTime4 = max(exit, fuelDateTime4) }
			createFuelLog4 = true
			if stopReason4.isEmpty { stopReason4 = "Fuel" }
		case 5:
			fuelAdded5 = d.fuelAdded; fuelPrice5 = d.fuelPrice; fuelOdometer5 = d.fuelOdometer; fuelEngHours5 = d.fuelEngHours
			fuelLocation5 = d.fuelLocation; oilAdded5 = d.oilAdded; defAdded5 = d.defAdded; fuelNotes5 = d.fuelNotes
			stopTankAdded5 = d.tankAdded; stopEngineOilAdded5 = d.engineOilAdded; stopDeiceFluidAdded5 = d.deiceFluidAdded; stopHydraulicFluidAdded5 = d.hydraulicFluidAdded; stopBrakeFluidAdded5 = d.brakeFluidAdded; stopEngineTach5 = d.engineTach
			oilChecked5 = d.oilChecked; engineCoolantChecked5 = d.engineCoolantChecked; secondaryCoolantChecked5 = d.secondaryCoolantChecked; powerSteeringChecked5 = d.powerSteeringChecked; brakeFluidChecked5 = d.brakeFluidChecked; transmissionFluidChecked5 = d.transmissionFluidChecked; rearAxleChecked5 = d.rearAxleChecked; frontAxleChecked5 = d.frontAxleChecked; fuelWaterSeparatorChecked5 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked5 = d.airSystemWaterBleedChecked; checkedFluidItems5 = Set(d.checkedFluidItems); stickDepth5 = d.stickDepth
			fuelDateTime5 = d.fuelDateTime
			fuelStop5Image1 = d.image1; fuelStop5Image2 = d.image2; fuelStop5Image3 = d.image3
			stopFuelLevelStart5 = d.fuelLevelStart; stopFuelLevelEnd5 = d.fuelLevelEnd; stopDefLevel5 = d.defLevel; stopFuelType5 = d.fuelType
			stopFuelQtyStart5 = d.fuelQuantityStart; stopFuelQtyEnd5 = d.fuelQuantityEnd; stopDefQty5 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
			stopDefLevelStart5 = d.defLevelStart; stopDefQtyStart5 = d.defQuantityStart
			stopDefPrice5 = d.defPrice; loadStopFleet(5, d)
			if let exit = d.fuelExitTime { fuelExitTime5 = max(exit, fuelDateTime5) }
			createFuelLog5 = true
			if stopReason5.isEmpty { stopReason5 = "Fuel" }
		case 6:
			fuelAdded6 = d.fuelAdded; fuelPrice6 = d.fuelPrice; fuelOdometer6 = d.fuelOdometer; fuelEngHours6 = d.fuelEngHours
			fuelLocation6 = d.fuelLocation; oilAdded6 = d.oilAdded; defAdded6 = d.defAdded; fuelNotes6 = d.fuelNotes
			stopTankAdded6 = d.tankAdded; stopEngineOilAdded6 = d.engineOilAdded; stopDeiceFluidAdded6 = d.deiceFluidAdded; stopHydraulicFluidAdded6 = d.hydraulicFluidAdded; stopBrakeFluidAdded6 = d.brakeFluidAdded; stopEngineTach6 = d.engineTach
			oilChecked6 = d.oilChecked; engineCoolantChecked6 = d.engineCoolantChecked; secondaryCoolantChecked6 = d.secondaryCoolantChecked; powerSteeringChecked6 = d.powerSteeringChecked; brakeFluidChecked6 = d.brakeFluidChecked; transmissionFluidChecked6 = d.transmissionFluidChecked; rearAxleChecked6 = d.rearAxleChecked; frontAxleChecked6 = d.frontAxleChecked; fuelWaterSeparatorChecked6 = d.fuelWaterSeparatorChecked; airSystemWaterBleedChecked6 = d.airSystemWaterBleedChecked; checkedFluidItems6 = Set(d.checkedFluidItems); stickDepth6 = d.stickDepth
			fuelDateTime6 = d.fuelDateTime
			fuelStop6Image1 = d.image1; fuelStop6Image2 = d.image2; fuelStop6Image3 = d.image3
			stopFuelLevelStart6 = d.fuelLevelStart; stopFuelLevelEnd6 = d.fuelLevelEnd; stopDefLevel6 = d.defLevel; stopFuelType6 = d.fuelType
			stopFuelQtyStart6 = d.fuelQuantityStart; stopFuelQtyEnd6 = d.fuelQuantityEnd; stopDefQty6 = defQuantityOrDerived(d, capacity: Float(vehicleDetails?.defCapacity ?? 0))
			stopDefLevelStart6 = d.defLevelStart; stopDefQtyStart6 = d.defQuantityStart
			stopDefPrice6 = d.defPrice; loadStopFleet(6, d)
			if let exit = d.fuelExitTime { fuelExitTime6 = max(exit, fuelDateTime6) }
			createFuelLog6 = true
			if stopReason6.isEmpty { stopReason6 = "Fuel" }
		default:
			break
		}
		// Linking changes the fuel added at the stop, not what's in the tank at either end.
		recomputeFuelConsumed()
	}
	
	/// Ends text editing so an in-flight field commits its value to its binding.
	///
	/// `TextField(value:formatter:)` — used by the fuel-stop quantity, price, odometer,
	/// engine-hours, oil and DEF fields — only writes to its binding when it loses focus.
	/// Tapping Save while such a field is still focused would otherwise read the previous
	/// value and appear to discard the edit.
	private func commitPendingTextEdits() {
#if os(iOS)
		UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
#elseif os(macOS)
		NSApp.keyWindow?.makeFirstResponder(nil)
#endif
	}

	/// Loads and caches user unit preferences if not already loaded.
	///
	/// Preferences are fetched via `PrefsFunctions` and cached locally for fast, safe access.
	private func loadUnitsIfNeeded() {
		if let arr = prefsFunc.loadSettingsArray(context: modelContext, userName: "primary1") {
			self.units = arr
		}
	}
	/// Refreshes cached `vehicleDetails` from the current `vehicleId`.
	///
	/// Used to derive fuel quantities and other vehicle-specific computations.
	/// Loads this vehicle's `ComponentTimes` engine rows for the per-engine Oil Added
	/// fields at each enroute stop. Aviation only — mirrors EditFuelLog.swift exactly.
	private func loadEngineComponents() {
		guard Vertical.current.id == .aviation else { return }
		let vid = vehicleId
		let fd = FetchDescriptor<ComponentTimes>(
			predicate: #Predicate { $0.vehicleId == vid && $0.componentType == "Engine" },
			sortBy: [SortDescriptor(\.componentName, order: .forward)]
		)
		engineComponents = (try? modelContext.fetch(fd)) ?? []
	}

	/// Prefills Departure Hobbs and each engine's Departure Tach from the aircraft's
	/// current readings — called whenever the vehicle picker changes and once on first
	/// appear (both already route through `refreshVehicleDetails()`). Only ever fills a
	/// field that's still 0; never overwrites a value the pilot already typed, so
	/// reopening an existing trip is unaffected. Mirrors EditComponentTimes' own
	/// `derivesFromMeter` accrual so an engine tracking off the aircraft's Hobbs meter
	/// shows its true current tach rather than a stale hand-entered `totalTime`.
	private func importCurrentHobbsAndTachIfNeeded() {
		guard Vertical.current.id == .aviation else { return }
		let meter = functions.loadVehicleMeter(context: modelContext, vehicleId: vehicleId)
		if engHoursStart == 0, meter.known, meter.hours > 0 {
			engHoursStart = meter.hours
		}
		for (index, engine) in engineComponents.enumerated() {
			let slot = engineSlotNumber(engine, fallback: index + 1)
			guard (1...6).contains(slot) else { continue }
			let binding = tachBinding($engineTachStart, slot)
			guard binding.wrappedValue == 0 else { continue }
			let currentTach: Float
			if engine.derivesFromMeter {
				let accrued = PartTimeMath.accruedHours(installMeter: engine.snapshotMeterHours, installMeterKnown: true, currentMeter: meter).hours
				currentTach = engine.totalTimeAtSnapshot + accrued
			} else {
				// Prefer the engine's own last-known tach reading over `totalTime` once one
				// exists, since a tach swap can leave the two on unrelated scales.
				currentTach = engine.currentTachTime > 0 ? engine.currentTachTime : engine.totalTime
			}
			guard currentTach > 0 else { continue }
			binding.wrappedValue = currentTach
		}
	}

	/// Prefills Departure fuel quantity from the most recent previous trip's ending
	/// quantity for this aircraft — there's no live "fuel onboard" field on the vehicle
	/// record itself (unlike Hobbs), so the last trip's `fuelQuantityEnd` is the closest
	/// thing to a current reading. Only fires when Departure is still 0, and excludes
	/// this trip itself so reopening an existing (possibly all-zero) trip is unaffected.
	/// A multi-tank aircraft (`vehicleFuelTankCount > 1`) shows per-tank Departure fields
	/// instead of the aggregate ones, so each tank is seeded from its own last-trip ending
	/// reading too — seeding only the aggregate silently did nothing on those aircraft.
	/// When there's no previous trip at all yet (a freshly added aircraft), falls back to
	/// full tanks — there's nothing else to assume a brand-new aircraft's fuel state from.
	private func importCurrentFuelIfNeeded() {
		guard Vertical.current.id == .aviation else { return }
		let vid = vehicleId
		var fetchDescriptor = FetchDescriptor<TripLog2>(
			predicate: #Predicate { $0.vehicleId == vid },
			sortBy: [SortDescriptor(\.tripDateTimeEnd, order: .reverse)]
		)
		fetchDescriptor.fetchLimit = 2
		let last = (try? modelContext.fetch(fetchDescriptor))?.first(where: { $0 !== dataSet })

		if fuelQuantityStart == 0 {
			if let last, last.fuelQuantityEnd > 0 {
				fuelQuantityStart = last.fuelQuantityEnd
				fuelLevelStart1 = last.fuelLevelEnd1
				fuelLevelStart = last.fuelLevelEnd
			} else if vehicleFuelTankCount <= 1, let capacity = vehicleDetails?.fuelCapacity, capacity > 0 {
				fuelQuantityStart = Float(capacity)
				fuelLevelStart1 = 1.0
				fuelLevelStart = functions.getFuelLevel(unit: 1.0)
			}
		}

		let tankEndings: [(quantity: Float, level: Float)] = [
			(last?.fuelTank1QuantityEnd ?? 0, last?.fuelTank1LevelEnd1 ?? 0),
			(last?.fuelTank2QuantityEnd ?? 0, last?.fuelTank2LevelEnd1 ?? 0),
			(last?.fuelTank3QuantityEnd ?? 0, last?.fuelTank3LevelEnd1 ?? 0),
			(last?.fuelTank4QuantityEnd ?? 0, last?.fuelTank4LevelEnd1 ?? 0),
			(last?.fuelTank5QuantityEnd ?? 0, last?.fuelTank5LevelEnd1 ?? 0),
			(last?.fuelTank6QuantityEnd ?? 0, last?.fuelTank6LevelEnd1 ?? 0),
		]
		for tankNumber in 1...6 {
			let quantityBinding = tankQuantityStartBinding(tankNumber)
			guard quantityBinding.wrappedValue == 0 else { continue }
			let ending = tankEndings[tankNumber - 1]
			if ending.quantity > 0 {
				quantityBinding.wrappedValue = ending.quantity
				tankLevelStartBinding(tankNumber).wrappedValue = ending.level
			} else {
				let capacity = fuelTankCapacity(tankNumber)
				guard capacity > 0 else { continue }
				quantityBinding.wrappedValue = capacity
				tankLevelStartBinding(tankNumber).wrappedValue = 1.0
			}
		}
	}

	/// Whether enroute stop N has actually been used — mirrors the predicate
	/// `tripWaypoints`/`tripLegs` use, but reads the live `@State` so it stays correct
	/// while the pilot is still typing (those two read back from `dataSet` instead).
	/// Also true the moment the pilot flips "Create Fuel Log" on for a stop, even before
	/// they've typed a quantity or reason — that toggle *is* the act of creating the stop,
	/// and is what the Hobbs/Tach/fuel starting-point transfer below hooks into.
	private func stopIsActive(_ n: Int) -> Bool {
		switch n {
		case 1: return createFuelLog1 || fuelAdded1 > 0 || !stopReason1.isEmpty
		case 2: return createFuelLog2 || fuelAdded2 > 0 || !stopReason2.isEmpty
		case 3: return createFuelLog3 || fuelAdded3 > 0 || !stopReason3.isEmpty
		case 4: return createFuelLog4 || fuelAdded4 > 0 || !stopReason4.isEmpty
		case 5: return createFuelLog5 || fuelAdded5 > 0 || !stopReason5.isEmpty
		default: return createFuelLog6 || fuelAdded6 > 0 || !stopReason6.isEmpty
		}
	}

	/// Sets a stop's arrival (and matching departure) time directly.
	private func setStopArrival(_ n: Int, to date: Date) {
		switch n {
		case 1: fuelDateTime1 = date; fuelExitTime1 = date
		case 2: fuelDateTime2 = date; fuelExitTime2 = date
		case 3: fuelDateTime3 = date; fuelExitTime3 = date
		case 4: fuelDateTime4 = date; fuelExitTime4 = date
		case 5: fuelDateTime5 = date; fuelExitTime5 = date
		default: fuelDateTime6 = date; fuelExitTime6 = date
		}
	}

	/// Seeds a freshly-created stop's Arrival Time from Departure's time, as a starting
	/// point the pilot then adjusts — called once, right on the creation transition, never
	/// on later edits (see the onChange handlers that call this).
	private func seedStopDateTime(_ n: Int) {
		// Only a stop that is genuinely new: no saved time, no linked fuel log, not set by hand,
		// and not already seeded. Otherwise typing fuel, clearing the field and typing again
		// (or linking a log whose Reason fills in) would snap a correct time back to Departure.
		let storedTimes: [Date?] = [dataSet.fuelDateTime1, dataSet.fuelDateTime2, dataSet.fuelDateTime3, dataSet.fuelDateTime4, dataSet.fuelDateTime5, dataSet.fuelDateTime6]
		let linkedLogs = [fuelAdded1Log, fuelAdded2Log, fuelAdded3Log, fuelAdded4Log, fuelAdded5Log, fuelAdded6Log]
		guard !stopTimeTouched.contains(n), !seededStops.contains(n),
			  storedTimes[n - 1] == nil, linkedLogs[n - 1].isEmpty else { return }
		seededStops.insert(n)
		switch n {
		case 1: fuelDateTime1 = tripDateTimeStart
		case 2: fuelDateTime2 = tripDateTimeStart
		case 3: fuelDateTime3 = tripDateTimeStart
		case 4: fuelDateTime4 = tripDateTimeStart
		case 5: fuelDateTime5 = tripDateTimeStart
		default: fuelDateTime6 = tripDateTimeStart
		}
	}

	/// Hobbs readings in flight order — Departure, each stop actually used (in order),
	/// then Arrival. Unlike Tach there's only one Hobbs meter (no per-engine dimension).
	private func hobbsChain() -> [Binding<Float>] {
		var chain = [$engHoursStart]
		let stopBindings: [(Bool, Binding<Float>)] = [
			(stopIsActive(1), $fuelEngHours1), (stopIsActive(2), $fuelEngHours2),
			(stopIsActive(3), $fuelEngHours3), (stopIsActive(4), $fuelEngHours4),
			(stopIsActive(5), $fuelEngHours5), (stopIsActive(6), $fuelEngHours6),
		]
		for (active, binding) in stopBindings where active {
			chain.append(binding)
		}
		chain.append($engHoursEnd)
		return chain
	}

	/// One engine's Tach readings in flight order — Departure, each stop actually
	/// used (in order), then Arrival.
	private func tachChain(engine slot: Int) -> [Binding<Float>] {
		var chain = [tachBinding($engineTachStart, slot)]
		let stopArrays: [(Bool, Binding<[Float]>)] = [
			(stopIsActive(1), $stopEngineTach1), (stopIsActive(2), $stopEngineTach2),
			(stopIsActive(3), $stopEngineTach3), (stopIsActive(4), $stopEngineTach4),
			(stopIsActive(5), $stopEngineTach5), (stopIsActive(6), $stopEngineTach6),
		]
		for (active, array) in stopArrays where active {
			chain.append(tachBinding(array, slot))
		}
		chain.append(tachBinding($engineTachEnd, slot))
		return chain
	}

	/// The aggregate fuel quantity readings in flight order — Departure, each active
	/// stop's arrival/departure quantity, then Arrival. Per-tank quantities aren't
	/// chained here: a stop only ever records how much was *added* to each tank, not
	/// a per-tank running level, so the aggregate is the only true start/end sequence.
	private func fuelQuantityChain() -> [Binding<Float>] {
		var chain = [$fuelQuantityStart]
		let stops: [(Bool, Binding<Float>, Binding<Float>)] = [
			(stopIsActive(1), $stopFuelQtyStart1, $stopFuelQtyEnd1),
			(stopIsActive(2), $stopFuelQtyStart2, $stopFuelQtyEnd2),
			(stopIsActive(3), $stopFuelQtyStart3, $stopFuelQtyEnd3),
			(stopIsActive(4), $stopFuelQtyStart4, $stopFuelQtyEnd4),
			(stopIsActive(5), $stopFuelQtyStart5, $stopFuelQtyEnd5),
			(stopIsActive(6), $stopFuelQtyStart6, $stopFuelQtyEnd6),
		]
		for (active, start, end) in stops where active {
			chain.append(start)
			chain.append(end)
		}
		chain.append($fuelQuantityEnd)
		return chain
	}

	/// Walks a chain of same-meter readings forward (Hobbs, or one engine's Tach)
	/// raising any reading that's below the one before it. This both fills in a
	/// still-unentered (0) field and stops a lower entry from sticking, since these
	/// meters only ever count up across a single flight.
	private func syncAscendingChain(_ chain: [Binding<Float>]) {
		var minimum: Float = 0
		for binding in chain {
			if binding.wrappedValue < minimum {
				binding.wrappedValue = minimum
			}
			minimum = max(minimum, binding.wrappedValue)
		}
	}

	/// Walks a chain of fuel readings forward, filling a still-unentered (0) reading
	/// from the one before it. Unlike `syncAscendingChain`, later values are free to
	/// drop below earlier ones — fuel burns down between stops — so this only ever
	/// carries a starting point forward, never clamps a typed value.
	private func syncForwardChain(_ chain: [Binding<Float>]) {
		var carry: Float = 0
		for binding in chain {
			if binding.wrappedValue == 0 {
				binding.wrappedValue = carry
			} else {
				carry = binding.wrappedValue
			}
		}
	}

	/// Enforces the Hobbs/Tach/fuel sequencing across Departure -> enroute stops ->
	/// Arrival in one pass — called on load/vehicle-change (so newly-revealed stop
	/// fields start from a sensible value) and again right before save (so the
	/// invariant holds no matter what order the pilot filled fields in).
	private func syncSequentialTripValues() {
		guard Vertical.current.id == .aviation else { return }
		syncAscendingChain(hobbsChain())
		for slot in 1...6 {
			syncAscendingChain(tachChain(engine: slot))
		}
		syncForwardChain(fuelQuantityChain())
	}

	/// The engine's slot number (1-6) parsed from its `componentName` ("Engine 3" -> 3),
	/// falling back to array position if that ever doesn't parse. Mirrors EditFuelLog.swift.
	private func engineSlotNumber(_ engine: ComponentTimes, fallback: Int) -> Int {
		if let last = engine.componentName.split(separator: " ").last, let n = Int(last), (1...6).contains(n) {
			return n
		}
		return fallback
	}

	/// Engine count for the per-stop "Fluids Added" section — at least 1 so a single-engine
	/// aircraft (or one with no ComponentTimes rows yet) still gets a plain "Oil Added" field.
	private var stopEngineCount: Int {
		guard Vertical.current.id == .aviation else { return 1 }
		return max(1, engineComponents.count)
	}

	/// "Engine 1 (Lycoming O-360)" for the given stop slot, falling back to just the slot
	/// name when the engine's make hasn't been entered, or it doesn't exist yet.
	private func stopEngineName(_ slot: Int) -> String {
		guard let engine = engineComponents.first(where: { engineSlotNumber($0, fallback: 0) == slot }) else {
			return "Engine \(slot)"
		}
		let suffix = engine.make.isEmpty ? "" : " (\(engine.make))"
		return "\(engine.componentName)\(suffix)"
	}

	/// Same slot lookup as `stopEngineName`, without the "(manufacturer)" suffix — used for
	/// Tach labels, which only need "Engine 1", not "Engine 1 (Lycoming O-360)".
	private func stopEngineNameShort(_ slot: Int) -> String {
		guard let engine = engineComponents.first(where: { engineSlotNumber($0, fallback: 0) == slot }) else {
			return "Engine \(slot)"
		}
		return engine.componentName
	}

	private func refreshVehicleDetails() {
		self.vehicleDetails = functions.loadVehicleDetails(context: modelContext, vehicleId: vehicleId)
		loadEngineComponents()
		importCurrentHobbsAndTachIfNeeded()
		importCurrentFuelIfNeeded()
		syncSequentialTripValues()
		// Start each stop's fuel type off at the vehicle's own fuel type. A stop that already
		// carries a value (typed here or read back from its fuel log) is left alone.
		let type = vehicleDetails?.fuelType ?? ""
		guard !type.isEmpty else { return }
		if stopFuelType1.isEmpty { stopFuelType1 = type }
		if stopFuelType2.isEmpty { stopFuelType2 = type }
		if stopFuelType3.isEmpty { stopFuelType3 = type }
		if stopFuelType4.isEmpty { stopFuelType4 = type }
		if stopFuelType5.isEmpty { stopFuelType5 = type }
		if stopFuelType6.isEmpty { stopFuelType6 = type }
	}
	
	/// Seeds a stop's fuel/DEF quantities from its eighths dropdown when it hasn't got one
	/// yet — a brand new stop, or a linked log saved before the quantity fields existed —
	/// so the figure and the dropdown never disagree on screen.
	private func seedStopQuantities() {
		let fuelCap = Float(vehicleDetails?.fuelCapacity ?? 0)
		let defCap = Float(vehicleDetails?.defCapacity ?? 0)
		if fuelCap > 0, stopFuelQtyStart1 == 0 { stopFuelQtyStart1 = fuelCap * stopFuelLevelStart1 }
		if fuelCap > 0, stopFuelQtyEnd1 == 0 { stopFuelQtyEnd1 = fuelCap * stopFuelLevelEnd1 }
		if defCap > 0, stopDefQty1 == 0 { stopDefQty1 = defCap * stopDefLevel1 }
		if defCap > 0, stopDefQtyStart1 == 0 { stopDefQtyStart1 = defCap * stopDefLevelStart1 }
		if fuelCap > 0, stopFuelQtyStart2 == 0 { stopFuelQtyStart2 = fuelCap * stopFuelLevelStart2 }
		if fuelCap > 0, stopFuelQtyEnd2 == 0 { stopFuelQtyEnd2 = fuelCap * stopFuelLevelEnd2 }
		if defCap > 0, stopDefQty2 == 0 { stopDefQty2 = defCap * stopDefLevel2 }
		if defCap > 0, stopDefQtyStart2 == 0 { stopDefQtyStart2 = defCap * stopDefLevelStart2 }
		if fuelCap > 0, stopFuelQtyStart3 == 0 { stopFuelQtyStart3 = fuelCap * stopFuelLevelStart3 }
		if fuelCap > 0, stopFuelQtyEnd3 == 0 { stopFuelQtyEnd3 = fuelCap * stopFuelLevelEnd3 }
		if defCap > 0, stopDefQty3 == 0 { stopDefQty3 = defCap * stopDefLevel3 }
		if defCap > 0, stopDefQtyStart3 == 0 { stopDefQtyStart3 = defCap * stopDefLevelStart3 }
		if fuelCap > 0, stopFuelQtyStart4 == 0 { stopFuelQtyStart4 = fuelCap * stopFuelLevelStart4 }
		if fuelCap > 0, stopFuelQtyEnd4 == 0 { stopFuelQtyEnd4 = fuelCap * stopFuelLevelEnd4 }
		if defCap > 0, stopDefQty4 == 0 { stopDefQty4 = defCap * stopDefLevel4 }
		if defCap > 0, stopDefQtyStart4 == 0 { stopDefQtyStart4 = defCap * stopDefLevelStart4 }
		if fuelCap > 0, stopFuelQtyStart5 == 0 { stopFuelQtyStart5 = fuelCap * stopFuelLevelStart5 }
		if fuelCap > 0, stopFuelQtyEnd5 == 0 { stopFuelQtyEnd5 = fuelCap * stopFuelLevelEnd5 }
		if defCap > 0, stopDefQty5 == 0 { stopDefQty5 = defCap * stopDefLevel5 }
		if defCap > 0, stopDefQtyStart5 == 0 { stopDefQtyStart5 = defCap * stopDefLevelStart5 }
		if fuelCap > 0, stopFuelQtyStart6 == 0 { stopFuelQtyStart6 = fuelCap * stopFuelLevelStart6 }
		if fuelCap > 0, stopFuelQtyEnd6 == 0 { stopFuelQtyEnd6 = fuelCap * stopFuelLevelEnd6 }
		if defCap > 0, stopDefQty6 == 0 { stopDefQty6 = defCap * stopDefLevel6 }
		if defCap > 0, stopDefQtyStart6 == 0 { stopDefQtyStart6 = defCap * stopDefLevelStart6 }
	}
	/// Recomputes the running consumed estimate from the current start/end quantities.
	///
	/// Kept separate from `recomputeFuelQuantities()` so a quantity the user typed by hand
	/// is never overwritten just because the estimate needed refreshing.
	private func recomputeFuelConsumed() {
		fuelConsumed = max(0, (fuelQuantityStart - fuelQuantityEnd) + fuelAdded1 + fuelAdded2 + fuelAdded3 + fuelAdded4 + fuelAdded5 + fuelAdded6)
	}
	
	/// Recomputes start/end fuel quantities from the eighths pickers, then the consumed estimate.
	///
	/// Used when the vehicle changes, since the tank capacity the quantities derive from
	/// changes with it. Not called on appear, where a typed exact quantity must survive.
	private func recomputeFuelQuantities() {
		let capacity = Float(vehicleDetails?.fuelCapacity ?? 0)
		fuelQuantityStart = capacity * fuelLevelStart1
		fuelQuantityEnd = capacity * fuelLevelEnd1
		let defCapacity = Float(vehicleDetails?.defCapacity ?? 0)
		defQuantityStart = defCapacity * defLevel1
		defQuantityEnd = defCapacity * defLevelEnd1
		recomputeFuelConsumed()
	}
	
	/// Derives a DEF quantity for a record saved before the field existed, so the editable
	/// field doesn't read zero next to a dropdown saying "1/2 Tank".
	private func backfillDefQuantities() {
		let capacity = Float(vehicleDetails?.defCapacity ?? 0)
		guard capacity > 0 else { return }
		if defQuantityStart == 0, defLevel1 > 0 { defQuantityStart = capacity * defLevel1 }
		if defQuantityEnd == 0, defLevelEnd1 > 0 { defQuantityEnd = capacity * defLevelEnd1 }
	}
	
	/// How long a stop lasted, from arrival to departure — mirrors the days/hours/minutes
	/// breakdown used for the trip's own total elapsed time.
	private func stoppedTimeText(from start: Date, to end: Date) -> String {
		let secs = Int(max(0, end.timeIntervalSince(start)))
		let days = secs / 86400
		let hours = (secs % 86400) / 3600
		let mins = (secs % 3600) / 60
		if days != 0 {
			return "\(days) days, \(hours) hours, \(mins) minutes"
		} else if hours != 0 {
			return "\(hours) hours, \(mins) minutes"
		} else {
			return "\(mins) minutes"
		}
	}

	/// A quantity alone, with no eighths fraction label. The details view shows fuel/DEF
	/// levels as a plain amount.
	private func quantityText(_ quantity: Float, unitLabel: String) -> String {
		"\(quantity.formatted(.number.precision(.fractionLength(1))))\(unitLabel)"
	}

	/// Small numbered badge overlaid on a stop card's top-left corner, replacing the
	/// "(N)" that used to be inline in the stop's title text.
	private func stopNumberBadge(_ number: Int) -> some View {
		Text("\(number)")
			.font(.caption2.bold())
			.foregroundStyle(.white)
			.frame(width: 20, height: 20)
			.background(Circle().fill(Color.accentColor))
			.offset(x: -8, y: -8)
	}

	/// A stop's DEF quantity, derived from its fraction when the linked log predates the
	/// quantity field, so a stop never opens showing zero next to "1/2 Tank".
	private func defQuantityOrDerived(_ data: FuelStopData, capacity: Float) -> Float {
		data.defQuantity > 0 ? data.defQuantity : capacity * data.defLevel
	}
	
	/// Snaps a 0...1 tank ratio to the nearest eighth, matching the dropdown's choices.
	/// - Note: `Functions.getFuelLevel(unit:)` only labels exact eighths, so a raw ratio
	///   has to be snapped before it can be turned into a fraction label.
	/// Writes the per-tank Added and per-engine fluids-added arrays onto a `FuelLog1`'s
	/// own fuelTankNAdded/oilAddedEngineN/deice/hydraulic/brake fields — shared by
	/// add_editFuelRecord's update and create branches so the mapping lives in one place.
	private func applyTankAndFluidsAdded(to record: FuelLog1, tank: [Float], engineOil: [Float], deice: Float, hydraulic: Float, brake: Float, engineTach: [Float]) {
		record.engineTach = engineTach
		func value(_ array: [Float], _ index: Int) -> Float { index < array.count ? array[index] : 0 }
		record.fuelTank1Added = value(tank, 0)
		record.fuelTank2Added = value(tank, 1)
		record.fuelTank3Added = value(tank, 2)
		record.fuelTank4Added = value(tank, 3)
		record.fuelTank5Added = value(tank, 4)
		record.fuelTank6Added = value(tank, 5)
		record.oilAddedEngine1 = value(engineOil, 0)
		record.oilAddedEngine2 = value(engineOil, 1)
		record.oilAddedEngine3 = value(engineOil, 2)
		record.oilAddedEngine4 = value(engineOil, 3)
		record.oilAddedEngine5 = value(engineOil, 4)
		record.oilAddedEngine6 = value(engineOil, 5)
		record.deiceFluidAdded = deice
		record.hydraulicFluidAdded = hydraulic
		record.brakeFluidAdded = brake
	}

	private func nearestFuelEighth(_ ratio: Float) -> Float {
		let clamped = min(1, max(0, ratio))
		return (clamped * 8).rounded() / 8
	}

	// MARK: - Multi-tank fuel (AeroTrax) — trip-level start/end reading, mirrors
	// EditFuelLog's equivalent helpers exactly, scoped to this view's own tank @State.

	private var vehicleFuelTankCount: Int {
		guard Vertical.current.id == .aviation else { return 1 }
		return max(1, min(6, selectedVehicle?.numberOfFuelTanks ?? 1))
	}

	private func fuelTankName(_ tankNumber: Int) -> String {
		let raw: String
		switch tankNumber {
		case 1: raw = selectedVehicle?.fuelTank1Name ?? ""
		case 2: raw = selectedVehicle?.fuelTank2Name ?? ""
		case 3: raw = selectedVehicle?.fuelTank3Name ?? ""
		case 4: raw = selectedVehicle?.fuelTank4Name ?? ""
		case 5: raw = selectedVehicle?.fuelTank5Name ?? ""
		default: raw = selectedVehicle?.fuelTank6Name ?? ""
		}
		return raw.isEmpty ? "Tank \(tankNumber)" : raw
	}

	private func fuelTankCapacity(_ tankNumber: Int) -> Float {
		switch tankNumber {
		case 1: return Float(selectedVehicle?.fuelTank1Capacity ?? 0)
		case 2: return Float(selectedVehicle?.fuelTank2Capacity ?? 0)
		case 3: return Float(selectedVehicle?.fuelTank3Capacity ?? 0)
		case 4: return Float(selectedVehicle?.fuelTank4Capacity ?? 0)
		case 5: return Float(selectedVehicle?.fuelTank5Capacity ?? 0)
		default: return Float(selectedVehicle?.fuelTank6Capacity ?? 0)
		}
	}

	private func tankLevelStartBinding(_ tankNumber: Int) -> Binding<Float> {
		switch tankNumber {
		case 1: return $fuelTank1LevelStart1
		case 2: return $fuelTank2LevelStart1
		case 3: return $fuelTank3LevelStart1
		case 4: return $fuelTank4LevelStart1
		case 5: return $fuelTank5LevelStart1
		default: return $fuelTank6LevelStart1
		}
	}

	private func tankQuantityStartBinding(_ tankNumber: Int) -> Binding<Float> {
		switch tankNumber {
		case 1: return $fuelTank1QuantityStart
		case 2: return $fuelTank2QuantityStart
		case 3: return $fuelTank3QuantityStart
		case 4: return $fuelTank4QuantityStart
		case 5: return $fuelTank5QuantityStart
		default: return $fuelTank6QuantityStart
		}
	}

	private func tankLevelEndBinding(_ tankNumber: Int) -> Binding<Float> {
		switch tankNumber {
		case 1: return $fuelTank1LevelEnd1
		case 2: return $fuelTank2LevelEnd1
		case 3: return $fuelTank3LevelEnd1
		case 4: return $fuelTank4LevelEnd1
		case 5: return $fuelTank5LevelEnd1
		default: return $fuelTank6LevelEnd1
		}
	}

	private func tankQuantityEndBinding(_ tankNumber: Int) -> Binding<Float> {
		switch tankNumber {
		case 1: return $fuelTank1QuantityEnd
		case 2: return $fuelTank2QuantityEnd
		case 3: return $fuelTank3QuantityEnd
		case 4: return $fuelTank4QuantityEnd
		case 5: return $fuelTank5QuantityEnd
		default: return $fuelTank6QuantityEnd
		}
	}

	/// Straight-line (great-circle) distance between the departure and arrival
	/// coordinates, when both are known — independent of the odometer-based `stats.distance`,
	/// which aviation never populates (odometer is hidden for that vertical). `nil` until
	/// both ends have a coordinate, from either a "Use" tap or a resolved airport code.
	private var departureArrivalDistanceNM: Double? {
		guard let lat1 = locationStartLat, let lon1 = locationStartLon,
			  let lat2 = locationEndLat, let lon2 = locationEndLon else { return nil }
		return AirportDatabase.greatCircleNM(lat1, lon1, lat2, lon2)
	}

	/// Average groundspeed implied by `departureArrivalDistanceNM` and the departure/
	/// arrival timestamps — `nil` unless the distance is known and positive and the
	/// elapsed time is positive (guards the divide and skips showing a speed for a
	/// same-instant or backwards-dated trip).
	private var departureArrivalAvgSpeedKts: Double? {
		guard let distanceNM = departureArrivalDistanceNM, distanceNM > 0 else { return nil }
		let hours = tripDateTimeEnd.timeIntervalSince(tripDateTimeStart) / 3600.0
		guard hours > 0 else { return nil }
		return distanceNM / hours
	}

	/// One point along the trip — Departure, an active enroute stop, or Destination —
	/// with the coordinate and times `tripLegs` needs to compute the leg on either side.
	/// `arrivalTime` ends the leg coming in; `departureTime` starts the leg going out.
	/// Equal for Departure/Destination themselves (each only has one adjoining leg).
	private struct TripWaypoint {
		let label: String
		let lat: Double?
		let lon: Double?
		let arrivalTime: Date
		let departureTime: Date
	}

	/// Departure, every *active* enroute stop (matching `hasStopsEnroute`'s own per-stop
	/// check) in order, then Destination — the backbone `tripLegs` walks pairwise.
	private var tripWaypoints: [TripWaypoint] {
		var points = [TripWaypoint(label: "Departure", lat: locationStartLat, lon: locationStartLon, arrivalTime: tripDateTimeStart, departureTime: tripDateTimeStart)]
		let stops: [(active: Bool, label: String, lat: Double?, lon: Double?, arrival: Date, departure: Date)] = [
			(dataSet.fuelAdded1 > 0 || !stopReason1.isEmpty, "Stop 1", fuelLocationLat1, fuelLocationLon1, fuelDateTime1, fuelExitTime1),
			(dataSet.fuelAdded2 > 0 || !stopReason2.isEmpty, "Stop 2", fuelLocationLat2, fuelLocationLon2, fuelDateTime2, fuelExitTime2),
			(dataSet.fuelAdded3 > 0 || !stopReason3.isEmpty, "Stop 3", fuelLocationLat3, fuelLocationLon3, fuelDateTime3, fuelExitTime3),
			(dataSet.fuelAdded4 > 0 || !stopReason4.isEmpty, "Stop 4", fuelLocationLat4, fuelLocationLon4, fuelDateTime4, fuelExitTime4),
			(dataSet.fuelAdded5 > 0 || !stopReason5.isEmpty, "Stop 5", fuelLocationLat5, fuelLocationLon5, fuelDateTime5, fuelExitTime5),
			(dataSet.fuelAdded6 > 0 || !stopReason6.isEmpty, "Stop 6", fuelLocationLat6, fuelLocationLon6, fuelDateTime6, fuelExitTime6)
		]
		for stop in stops where stop.active {
			points.append(TripWaypoint(label: stop.label, lat: stop.lat, lon: stop.lon, arrivalTime: stop.arrival, departureTime: stop.departure))
		}
		points.append(TripWaypoint(label: "Destination", lat: locationEndLat, lon: locationEndLon, arrivalTime: tripDateTimeEnd, departureTime: tripDateTimeEnd))
		return points
	}

	private struct TripLeg: Identifiable {
		var id: String { "\(fromLabel)-\(toLabel)" }
		let fromLabel: String
		let toLabel: String
		let distanceNM: Double?
		let speedKts: Double?
	}

	/// Distance/speed for Departure→1st stop, each stop→next stop, and last stop→
	/// Destination — `nil` distance on a leg missing either endpoint's coordinate; `nil`
	/// speed additionally when the elapsed time isn't positive.
	private var tripLegs: [TripLeg] {
		let points = tripWaypoints
		guard points.count >= 2 else { return [] }
		var legs: [TripLeg] = []
		for i in 0..<(points.count - 1) {
			let from = points[i]
			let to = points[i + 1]
			var distance: Double? = nil
			if let lat1 = from.lat, let lon1 = from.lon, let lat2 = to.lat, let lon2 = to.lon {
				distance = AirportDatabase.greatCircleNM(lat1, lon1, lat2, lon2)
			}
			var speed: Double? = nil
			if let distance, distance > 0 {
				let hours = to.arrivalTime.timeIntervalSince(from.departureTime) / 3600.0
				if hours > 0 { speed = distance / hours }
			}
			legs.append(TripLeg(fromLabel: from.label, toLabel: to.label, distanceNM: distance, speedKts: speed))
		}
		return legs
	}

	/// Sum of every leg's known distance — the actual flown distance via all stops, as
	/// opposed to `departureArrivalDistanceNM`'s straight line ignoring them. `nil` when
	/// no leg has a computable distance yet.
	private var totalLegDistanceNM: Double? {
		let distances = tripLegs.compactMap { $0.distanceNM }
		guard !distances.isEmpty else { return nil }
		return distances.reduce(0, +)
	}

	/// Binding into one slot of a fixed per-engine tach array (departure/arrival or a
	/// stop's own) — mirrors LabelDataTextview_Numberpad_Fuel's tankAddedBinding(_:_:).
	private func tachBinding(_ array: Binding<[Float]>, _ engineNumber: Int) -> Binding<Float> {
		Binding(
			get: { engineNumber - 1 < array.wrappedValue.count ? array.wrappedValue[engineNumber - 1] : 0 },
			set: { newValue in
				var values = array.wrappedValue
				while values.count < engineNumber { values.append(0) }
				values[engineNumber - 1] = newValue
				array.wrappedValue = values
			}
		)
	}

	/// Multi-tank aircraft only — mirrors EditFuelLog's recomputeAggregateFuelFromTanks:
	/// reconciles each tank's eighths dropdown to its quantity, then sums the tanks into
	/// the aggregate fuelQuantityStart/End so the existing single-tank math (economy,
	/// fuel burned, etc.) keeps working unchanged for a multi-tank aircraft.
	private func reconcileFuelTanksBeforeSave() {
		guard vehicleFuelTankCount > 1 else { return }
		let tanks = 1...vehicleFuelTankCount
		for tankNumber in tanks {
			let capacity = fuelTankCapacity(tankNumber)
			guard capacity > 0 else { continue }
			tankLevelStartBinding(tankNumber).wrappedValue = nearestFuelEighth(tankQuantityStartBinding(tankNumber).wrappedValue / capacity)
			tankLevelEndBinding(tankNumber).wrappedValue = nearestFuelEighth(tankQuantityEndBinding(tankNumber).wrappedValue / capacity)
		}
		fuelQuantityStart = tanks.reduce(0) { $0 + tankQuantityStartBinding($1).wrappedValue }
		fuelQuantityEnd = tanks.reduce(0) { $0 + tankQuantityEndBinding($1).wrappedValue }
	}
}

// MARK: - Statistics helpers
private extension EditTripLog {
	/// Aggregated statistics for a single trip, derived from `TripLog2` and linked fuel logs.
	struct TripStats {
		let totalElapsedString: String
		let totalElapsedHours: Double
		let durationString: String
		let durationHours: Double
		let engineTime: Float
		let distance: Int
		let avgSpeed: Double
		let fuelBurned: Float
		let fuelEconomy: Double
		let totalFuelCost: Float
		let totalDiscountCost: Float
		let totalFleetSavings: Float
		let weightedAvgFuelPrice: Float
		let oilAdded: Float
		let defAdded: Float
		let imagesCount: Int
		let totalFuelAdded: Float
		let defAddedDuringTrip: Float
		let defStart: Float
		let defEnd: Float
	}
	
	/// Computes trip duration, distance, fuel usage, economy, costs, and attachments count.
	///
	/// - Returns: A `TripStats` value summarizing core metrics for the current `dataSet`.
	func computeTripStats() -> TripStats {
		// Total elapsed (raw start to end)
		let tripTotalInterval = dataSet.tripDateTimeEnd.timeIntervalSince(dataSet.tripDateTimeStart)
		let elapsedSecs = Int(max(0, tripTotalInterval))
		let daysE = elapsedSecs / 86400
		let hoursE = (elapsedSecs % 86400) / 3600
		let minsE = (elapsedSecs % 3600) / 60
		let totalElapsedString: String = {
			if daysE != 0 {
				return "\(daysE) days, \(hoursE) hours, \(minsE) minutes"
			} else if hoursE != 0 {
				return "\(hoursE) hours, \(minsE) minutes"
			} else {
				return "\(minsE) minutes"
			}
		}()
		let totalElapsedHours = max(0.0, (Double(daysE) * 24.0) + Double(hoursE) + Double(minsE)/60.0)
		// Time underway = total elapsed - time at fuel stops
		var stopTotalInterval: TimeInterval = 0
		if (dataSet.fuelAdded1 > 0 || !dataSet.stopReason1.isEmpty) && fuelExitTime1 > fuelDateTime1 { stopTotalInterval += fuelExitTime1.timeIntervalSince(fuelDateTime1) }
		if (dataSet.fuelAdded2 > 0 || !dataSet.stopReason2.isEmpty) && fuelExitTime2 > fuelDateTime2 { stopTotalInterval += fuelExitTime2.timeIntervalSince(fuelDateTime2) }
		if (dataSet.fuelAdded3 > 0 || !dataSet.stopReason3.isEmpty) && fuelExitTime3 > fuelDateTime3 { stopTotalInterval += fuelExitTime3.timeIntervalSince(fuelDateTime3) }
		if (dataSet.fuelAdded4 > 0 || !dataSet.stopReason4.isEmpty) && fuelExitTime4 > fuelDateTime4 { stopTotalInterval += fuelExitTime4.timeIntervalSince(fuelDateTime4) }
		if (dataSet.fuelAdded5 > 0 || !dataSet.stopReason5.isEmpty) && fuelExitTime5 > fuelDateTime5 { stopTotalInterval += fuelExitTime5.timeIntervalSince(fuelDateTime5) }
		if (dataSet.fuelAdded6 > 0 || !dataSet.stopReason6.isEmpty) && fuelExitTime6 > fuelDateTime6 { stopTotalInterval += fuelExitTime6.timeIntervalSince(fuelDateTime6) }
		let movingInterval = max(0, tripTotalInterval - stopTotalInterval)
		let movingSecs = Int(movingInterval)
		let days = movingSecs / 86400
		let hours = (movingSecs % 86400) / 3600
		let mins = (movingSecs % 3600) / 60
		let durationString: String = {
			if days != 0 {
				return "\(days) days, \(hours) hours, \(mins) minutes"
			} else if hours != 0 {
				return "\(hours) hours, \(mins) minutes"
			} else {
				return "\(mins) minutes"
			}
		}()
		let durationHours = max(0.0, (Double(days) * 24.0) + Double(hours) + Double(mins)/60.0)
		// Engine time
		let engineTime = max(0, engHoursEnd - engHoursStart)
		
		// Distance
		let distance = dataSet.tripDistance
		
		// Total fuel added across all stops
		let totalAdded = dataSet.fuelAdded1 + dataSet.fuelAdded2 + dataSet.fuelAdded3 + dataSet.fuelAdded4 + dataSet.fuelAdded5 + dataSet.fuelAdded6
		
		// fuelBurned = (Starting fuel + Fuel added) - Ending fuel
		let fuelBurned = (dataSet.fuelQuantityStart + dataSet.fuelAdded1 + dataSet.fuelAdded2 + dataSet.fuelAdded3 + dataSet.fuelAdded4 + dataSet.fuelAdded5 + dataSet.fuelAdded6) - dataSet.fuelQuantityEnd
		
		// Economy and avg speed
		let fuelEconomy: Double = fuelBurned > 0 ? Double(distance) / Double(fuelBurned) : 0
		let avgSpeed: Double = durationHours > 0 ? Double(distance) / durationHours : 0
		
		// Linked fuel logs (cost, price, oil, DEF) - weighted price by quantity
		var totalCost: Float = 0
		var totalQty: Float = 0
		var discountCost: Float = 0
		var fleetSavings: Float = 0
		var priceQtyProduct: Float = 0
		var oilTotal: Float = 0
		var defTotal: Float = 0
		let logIds = [fuelAdded1Log, fuelAdded2Log, fuelAdded3Log, fuelAdded4Log, fuelAdded5Log, fuelAdded6Log].filter { !$0.isEmpty }
		if !logIds.isEmpty {
			do {
				let fd = FetchDescriptor<FuelLog1>(predicate: #Predicate { logIds.contains($0.logId) })
				let logs = try modelContext.fetch(fd)
				for l in logs {
					totalCost += l.fuelCost
					discountCost += l.fleetDiscountTotal
					fleetSavings += l.fleetSavings
					// Average price uses what was actually paid per unit: the fleet card discount price when one applies.
					priceQtyProduct += (l.hasFleetDiscount ? l.fleetDiscountPrice : l.fuelPrice) * l.fuelAdded
					totalQty += l.fuelAdded
					oilTotal += l.oilAdded
					defTotal += l.defAdded
				}
			} catch {}
		}
		let weightedAvgPrice: Float = totalQty > 0 ? priceQtyProduct / totalQty : 0
		
		// Images count
		let imagesCount = [dataSet.image1, dataSet.image2, dataSet.image3].compactMap { $0 }.count
		
		return TripStats(
			totalElapsedString: totalElapsedString,
			totalElapsedHours: totalElapsedHours,
			durationString: durationString,
			durationHours: durationHours,
			engineTime: engineTime,
			distance: distance,
			avgSpeed: avgSpeed,
			fuelBurned: fuelBurned,
			fuelEconomy: fuelEconomy,
			totalFuelCost: totalCost,
			totalDiscountCost: discountCost,
			totalFleetSavings: fleetSavings,
			weightedAvgFuelPrice: weightedAvgPrice,
			oilAdded: oilTotal,
			defAdded: defTotal,
			imagesCount: imagesCount,
			totalFuelAdded: totalAdded,
			defAddedDuringTrip: defAddedDuringTrips([dataSet]),
			defStart: tripDefLevels(dataSet, capacity: Float(vehicleDetails?.defCapacity ?? 0)).start,
			defEnd: tripDefLevels(dataSet, capacity: Float(vehicleDetails?.defCapacity ?? 0)).end
		)
	}
	
	/// DEF consumed per unit of fuel as a ratio to 1 and a percent, e.g. ".05:1 (5.0%)".
	func defRateText(defUsed: Float, fuelUsed: Float) -> String {
		guard defUsed > 0, fuelUsed > 0 else { return "—" }
		let ratio = defUsed / fuelUsed
		var number = localizedDecimal(ratio, 2)
		// ".05" rather than "0.05" (or "0,05" in a comma-decimal region)
		if number.hasPrefix("0") && number.count > 1 { number.removeFirst() }
		return "\(number):1 (\(localizedDecimal(ratio * 100, 1))%)"
	}
	
	/// The distance unit spelled out, e.g. "Miles" for "mi", for labels that read as a sentence.
	var distanceUnitName: String {
		let raw = unit(UnitIndex.distance)
		switch raw.lowercased() {
		case "mi", "mile", "miles": return "Miles"
		case "km", "kilometer", "kilometers", "kilometre", "kilometres": return "Kilometers"
		case "nm", "nmi": return "Nautical Miles"
		default: return raw.isEmpty ? "Distance" : raw.capitalized
		}
	}
	
	/// Distance covered per unit of DEF used, e.g. "512.4".
	func distancePerDefText(distance: Int, defUsed: Float) -> String {
		guard defUsed > 0, distance > 0 else { return "—" }
		return localizedDecimal(Float(distance) / defUsed, 1)
	}
	
	/// DEF quantity at a trip's departure and arrival. Falls back to the eighths level times the
	/// vehicle's DEF capacity when the exact quantity was never recorded.
	func tripDefLevels(_ t: TripLog2, capacity: Float) -> (start: Float, end: Float) {
		let start = t.defQuantityStart > 0 ? t.defQuantityStart : capacity * t.defLevel1
		let end = t.defQuantityEnd > 0 ? t.defQuantityEnd : capacity * t.defLevelEnd1
		return (start, end)
	}
	
	/// DEF tank capacity by vehicle name.
	func defCapacityByVehicle() -> [String: Float] {
		let all = (try? modelContext.fetch(FetchDescriptor<Vehicle8>())) ?? []
		return Dictionary(all.map { ($0.name, Float($0.defCapacity)) }, uniquingKeysWith: { first, _ in first })
	}
	
	/// DEF added for a set of trips: DEF at their enroute stops, plus any fuel log entry (fueling
	/// or DEF only) for the same vehicle dated within a trip's departure-to-arrival window.
	/// Each fuel log counts once, however many trips or stops it falls under.
	func defAddedDuringTrips(_ trips: [TripLog2]) -> Float {
		let linkedIds = Set(trips.flatMap { [$0.fuelAdded1Log, $0.fuelAdded2Log, $0.fuelAdded3Log, $0.fuelAdded4Log, $0.fuelAdded5Log, $0.fuelAdded6Log] }.filter { !$0.isEmpty })
		let candidates = (try? modelContext.fetch(FetchDescriptor<FuelLog1>(predicate: #Predicate { $0.defAdded > 0 }))) ?? []
		var total: Float = 0
		for log in candidates where !log.inactive {
			let linked = linkedIds.contains(log.logId)
			let inWindow = trips.contains { $0.vehicleId == log.vehicleId && $0.tripDateTimeEnd >= $0.tripDateTimeStart && log.fuelDateTime >= $0.tripDateTimeStart && log.fuelDateTime <= $0.tripDateTimeEnd }
			if linked || inWindow { total += log.defAdded }
		}
		return total
	}
	
	/// Aggregated totals across trips for the current vehicle up to this record's end date.
	struct VehicleTotals {
		let tripCount: Int
		let totalDistance: Int
		let totalElapsedHours: Double
		let totalHours: Double
		let totalEngineTime: Float
		let totalFuelBurned: Float
		let avgEconomy: Double
		let totalOvernightNights: Int
		let totalOvernightCost: Float
		let totalFuelCost: Float
		let totalDiscountCost: Float
		let totalFleetSavings: Float
		let totalOilAdded: Float
		let totalDEFAdded: Float
			let avgFuelPrice: Float
		let totalFuelStart: Float
		let totalFuelAddedEnroute: Float
		let totalFuelEnd: Float
		let totalDefStart: Float
		let totalDefAddedEnroute: Float
		let totalDefEnd: Float
		let totalFuelAllLogs: Float
}
	/// Computes cumulative distance, duration, fuel consumption, economy, and fluid totals.
	///
	/// The query includes all `TripLog2` entries for the same vehicle with an end date
	/// less than or equal to the current trip's end date.
	func computeVehicleTotals() -> VehicleTotals {
		var trips: [TripLog2] = []
		do {
			// Use captured constants to satisfy #Predicate
			let currentVehicleId = vehicleId
			let cutoff = dataSet.tripDateTimeEnd
			let fd = FetchDescriptor<TripLog2>(predicate: #Predicate { $0.vehicleId == currentVehicleId && $0.tripDateTimeEnd <= cutoff })
			trips = try modelContext.fetch(fd)
		} catch {}
		
		let tripCount = trips.count
		var totalDistance = 0
		var totalElapsedHours: Double = 0
		var totalHours: Double = 0
		var totalEngineTime: Float = 0
		var totalFuelBurned: Float = 0
		var totalFuelStart: Float = 0
		var totalFuelAddedEnroute: Float = 0
		var totalFuelEnd: Float = 0
		// DEF across every record for this vehicle: the level before the earliest record, all DEF
		// added (trips and fuel logs, including DEF-only entries), and the level after the latest.
		let defCapacity = defCapacityByVehicle()[vehicleId] ?? 0
		var defStartPoint: (date: Date, qty: Float)? = nil
		var defEndPoint: (date: Date, qty: Float)? = nil
		func noteDefStart(_ date: Date, _ qty: Float) {
			guard qty > 0 else { return }
			if defStartPoint == nil || date < defStartPoint!.date { defStartPoint = (date, qty) }
		}
		func noteDefEnd(_ date: Date, _ qty: Float) {
			guard qty > 0 else { return }
			if defEndPoint == nil || date > defEndPoint!.date { defEndPoint = (date, qty) }
		}
		var totalOvernightNights = 0
		var totalOvernightCost: Float = 0
		
		for t in trips {
			totalOvernightNights += t.overnightNights
			totalOvernightCost += Float(t.overnightNights) * t.overnightCostPerNight
			let distance = t.tripDistance
			totalDistance += distance
			let rawInterval = t.tripDateTimeEnd.timeIntervalSince(t.tripDateTimeStart)
			totalElapsedHours += max(0, rawInterval) / 3600.0
			var stopSecs: TimeInterval = 0
			stopSecs += stopDuration(active: t.fuelAdded1 > 0 || !t.stopReason1.isEmpty, enter: t.fuelDateTime1, exit: t.fuelExitTime1)
			stopSecs += stopDuration(active: t.fuelAdded2 > 0 || !t.stopReason2.isEmpty, enter: t.fuelDateTime2, exit: t.fuelExitTime2)
			stopSecs += stopDuration(active: t.fuelAdded3 > 0 || !t.stopReason3.isEmpty, enter: t.fuelDateTime3, exit: t.fuelExitTime3)
			stopSecs += stopDuration(active: t.fuelAdded4 > 0 || !t.stopReason4.isEmpty, enter: t.fuelDateTime4, exit: t.fuelExitTime4)
			stopSecs += stopDuration(active: t.fuelAdded5 > 0 || !t.stopReason5.isEmpty, enter: t.fuelDateTime5, exit: t.fuelExitTime5)
			stopSecs += stopDuration(active: t.fuelAdded6 > 0 || !t.stopReason6.isEmpty, enter: t.fuelDateTime6, exit: t.fuelExitTime6)
			totalHours += max(0, rawInterval - stopSecs) / 3600.0
			totalEngineTime += max(0, t.engHoursEnd - t.engHoursStart)
			totalFuelStart += t.fuelQuantityStart
			totalFuelAddedEnroute += t.fuelAdded1 + t.fuelAdded2 + t.fuelAdded3 + t.fuelAdded4 + t.fuelAdded5 + t.fuelAdded6
			totalFuelEnd += t.fuelQuantityEnd
			let defLevels = tripDefLevels(t, capacity: defCapacity)
			noteDefStart(t.tripDateTimeStart, defLevels.start)
			noteDefEnd(t.tripDateTimeEnd, defLevels.end)
			let burned = (t.fuelQuantityStart + t.fuelAdded1 + t.fuelAdded2 + t.fuelAdded3 + t.fuelAdded4 + t.fuelAdded5 + t.fuelAdded6) - t.fuelQuantityEnd
			totalFuelBurned += burned
		}
		let avgEconomy: Double = (totalFuelBurned > 0) ? Double(totalDistance) / Double(totalFuelBurned) : 0
		
		// Aggregate all fuel logs for this vehicle up to this record's end date for total cost and fluids
		var totalFuelCost: Float = 0
		var totalDiscountCost: Float = 0
		var totalFleetSavings: Float = 0
		var totalFuelQty: Float = 0
		var effectiveFuelCost: Float = 0
		var totalOilAdded: Float = 0
		var totalDEFAdded: Float = 0
		do {
			let currentVehicleId = dataSet.vehicleId
			let cutoff = dataSet.tripDateTimeEnd
			let fd = FetchDescriptor<FuelLog1>(predicate: #Predicate { $0.vehicleId == currentVehicleId && $0.fuelDateTime <= cutoff })
			let logs = try modelContext.fetch(fd)
			for l in logs {
				totalFuelCost += l.fuelCost
				totalDiscountCost += l.fleetDiscountTotal
				totalFleetSavings += l.fleetSavings
				totalFuelQty += l.fuelAdded
				effectiveFuelCost += l.hasFleetDiscount ? l.fleetDiscountTotal : l.fuelPrice * l.fuelAdded
				totalOilAdded += l.oilAdded
				totalDEFAdded += l.defAdded
				noteDefStart(l.fuelDateTime, l.defQuantityStart > 0 ? l.defQuantityStart : defCapacity * l.defLevelStart1)
				noteDefEnd(l.fuelExitTime ?? l.fuelDateTime, l.defQuantity > 0 ? l.defQuantity : defCapacity * l.defLevel1)
			}
		} catch {}
		
		let totalDefStart = defStartPoint?.qty ?? 0
		let totalDefEnd = defEndPoint?.qty ?? 0
		let totalDefAddedEnroute = totalDEFAdded
		
		return VehicleTotals(
			tripCount: tripCount,
			totalDistance: totalDistance,
			totalElapsedHours: totalElapsedHours,
			totalHours: totalHours,
			totalEngineTime: totalEngineTime,
			totalFuelBurned: totalFuelBurned,
			avgEconomy: avgEconomy,
			totalOvernightNights: totalOvernightNights,
			totalOvernightCost: totalOvernightCost,
			totalFuelCost: totalFuelCost,
			totalDiscountCost: totalDiscountCost,
			totalFleetSavings: totalFleetSavings,
			totalOilAdded: totalOilAdded,
			totalDEFAdded: totalDEFAdded,
			avgFuelPrice: totalFuelQty > 0 ? effectiveFuelCost / totalFuelQty : 0,
			totalFuelStart: totalFuelStart,
			totalFuelAddedEnroute: totalFuelAddedEnroute,
			totalFuelEnd: totalFuelEnd,
			totalDefStart: totalDefStart,
			totalDefAddedEnroute: totalDefAddedEnroute,
			totalDefEnd: totalDefEnd,
			totalFuelAllLogs: totalFuelQty
		)
	}

	struct GroupTotals {
		let tripCount: Int
		let totalDistance: Int
		let totalElapsedHours: Double
		let totalFuelBurned: Float
		let avgEconomy: Double
		let totalOvernightNights: Int
		let totalOvernightCost: Float
		let totalFuelCost: Float
		let totalDiscountCost: Float
		let totalFleetSavings: Float
		let totalOilAdded: Float
		let totalDEFAdded: Float
			let avgFuelPrice: Float
		let totalFuelStart: Float
		let totalFuelAddedEnroute: Float
		let totalFuelEnd: Float
		let totalDefStart: Float
		let totalDefAddedEnroute: Float
		let totalDefEnd: Float
}

	func computeGroupTotals() -> GroupTotals? {
		guard !tripGroup.isEmpty else { return nil }
		var trips: [TripLog2] = []
		do {
			let groupName = tripGroup
			let fd = FetchDescriptor<TripLog2>(predicate: #Predicate { $0.tripGroup == groupName })
			trips = try modelContext.fetch(fd)
		} catch {}

		var totalDistance = 0
		var totalElapsedHours: Double = 0
		var totalFuelBurned: Float = 0
		var totalFuelStart: Float = 0
		var totalFuelAddedEnroute: Float = 0
		var totalFuelEnd: Float = 0
		let defCapacities = defCapacityByVehicle()
		var totalDefStart: Float = 0
		var totalDefEnd: Float = 0
		var totalOvernightNights = 0
		var totalOvernightCost: Float = 0
		for t in trips {
			totalOvernightNights += t.overnightNights
			totalOvernightCost += Float(t.overnightNights) * t.overnightCostPerNight
			totalDistance += t.tripDistance
			let rawInterval = t.tripDateTimeEnd.timeIntervalSince(t.tripDateTimeStart)
			totalElapsedHours += max(0, rawInterval) / 3600.0
			totalFuelStart += t.fuelQuantityStart
			totalFuelAddedEnroute += t.fuelAdded1 + t.fuelAdded2 + t.fuelAdded3 + t.fuelAdded4 + t.fuelAdded5 + t.fuelAdded6
			totalFuelEnd += t.fuelQuantityEnd
			let defLevels = tripDefLevels(t, capacity: defCapacities[t.vehicleId] ?? 0)
			totalDefStart += defLevels.start
			totalDefEnd += defLevels.end
			let burned = (t.fuelQuantityStart + t.fuelAdded1 + t.fuelAdded2 + t.fuelAdded3 + t.fuelAdded4 + t.fuelAdded5 + t.fuelAdded6) - t.fuelQuantityEnd
			totalFuelBurned += burned
		}
		let avgEconomy: Double = totalFuelBurned > 0 ? Double(totalDistance) / Double(totalFuelBurned) : 0

		var totalFuelCost: Float = 0
		var totalDiscountCost: Float = 0
		var totalFleetSavings: Float = 0
		var totalFuelQty: Float = 0
		var effectiveFuelCost: Float = 0
		var totalOilAdded: Float = 0
		var totalDEFAdded: Float = 0
		do {
			var logIds: [String] = []
			for t in trips {
				for id in [t.fuelAdded1Log, t.fuelAdded2Log, t.fuelAdded3Log, t.fuelAdded4Log, t.fuelAdded5Log, t.fuelAdded6Log] {
					if !id.isEmpty { logIds.append(id) }
				}
			}
			if !logIds.isEmpty {
				let fd = FetchDescriptor<FuelLog1>(predicate: #Predicate { logIds.contains($0.logId) })
				let logs = try modelContext.fetch(fd)
				for l in logs {
					totalFuelCost += l.fuelCost
					totalDiscountCost += l.fleetDiscountTotal
					totalFleetSavings += l.fleetSavings
					totalFuelQty += l.fuelAdded
					effectiveFuelCost += l.hasFleetDiscount ? l.fleetDiscountTotal : l.fuelPrice * l.fuelAdded
					totalOilAdded += l.oilAdded
					totalDEFAdded += l.defAdded
				}
			}
		} catch {}

		return GroupTotals(
			tripCount: trips.count,
			totalDistance: totalDistance,
			totalElapsedHours: totalElapsedHours,
			totalFuelBurned: totalFuelBurned,
			avgEconomy: avgEconomy,
			totalOvernightNights: totalOvernightNights,
			totalOvernightCost: totalOvernightCost,
			totalFuelCost: totalFuelCost,
			totalDiscountCost: totalDiscountCost,
			totalFleetSavings: totalFleetSavings,
			totalOilAdded: totalOilAdded,
			totalDEFAdded: totalDEFAdded,
			avgFuelPrice: totalFuelQty > 0 ? effectiveFuelCost / totalFuelQty : 0,
			totalFuelStart: totalFuelStart,
			totalFuelAddedEnroute: totalFuelAddedEnroute,
			totalFuelEnd: totalFuelEnd,
			totalDefStart: totalDefStart,
			totalDefAddedEnroute: defAddedDuringTrips(trips),
			totalDefEnd: totalDefEnd
		)
	}

	private func loadAvailableGroups() {
		do {
			let fd = FetchDescriptor<TripLog2>()
			let all = try modelContext.fetch(fd)
			var groups = Array(Set(all.compactMap { t in
				t.tripGroup.isEmpty ? nil : t.tripGroup
			})).sorted()
			if !tripGroup.isEmpty && !groups.contains(tripGroup) {
				groups.insert(tripGroup, at: 0)
			}
			availableGroups = groups
			// Overnight-stay categories: the two defaults plus any the user has added before.
			var stayTypes = ["Hotel", "Campground"]
			stayTypes += Set(all.map { $0.overnightStayType }).subtracting(stayTypes + [""]).sorted()
			if !overnightStayType.isEmpty && !stayTypes.contains(overnightStayType) {
				stayTypes.append(overnightStayType)
			}
			availableStayTypes = stayTypes
			var stayNames = Array(Set(all.map { $0.overnightStayName }).subtracting([""])).sorted()
			if !overnightStayName.isEmpty && !stayNames.contains(overnightStayName) {
				stayNames.insert(overnightStayName, at: 0)
			}
			availableStayNames = stayNames
			if !tripGroup.isEmpty && groups.contains(tripGroup) && tripGroupSelection == "__none__" {
				tripGroupSelection = tripGroup
			}
		} catch {}
	}
}

/// Seeds a stop's arrival time, and re-syncs sequential trip values, when a stop first gains
/// fuel or a reason. Kept out of `EditTripLog.body` so that body's long modifier chain stays
/// within what the compiler can type-check.
private struct StopSeedModifier: ViewModifier {
	let fuelAdded: [Float]
	let stopReason: [String]
	let seed: (Int) -> Void
	let sync: () -> Void

	func body(content: Content) -> some View {
		content
			.onChange(of: fuelAdded) { old, new in
				for i in new.indices where i < old.count && new[i] != old[i] {
					if old[i] == 0, new[i] > 0 { seed(i + 1) }
					if new[i] > 0 { sync() }
				}
			}
			.onChange(of: stopReason) { old, new in
				for i in new.indices where i < old.count && new[i] != old[i] {
					if old[i].isEmpty, !new[i].isEmpty { seed(i + 1) }
					if !new[i].isEmpty { sync() }
				}
			}
	}
}

#Preview {
	// In-memory SwiftData container for this preview
	let config = ModelConfiguration(isStoredInMemoryOnly: true)
	let container = try! ModelContainer(for: Vehicle8.self, TripLog2.self, FuelLog1.self, Settings1.self, RecordAttachment.self, configurations: config)

	let context = container.mainContext

	// Seed a vehicle
	let vehicle = Vehicle8(
		name: "Demo Truck",
		year: 2021,
		mileage: 15000,
		engHours: 320.5,
		fuelType: "Diesel",
		fuelCapacity: 100
	)
	context.insert(vehicle)

	// Seed settings so units load nicely
	let settings = Settings1()
	settings.userName = "primary1"
	settings.unitVolumeFuel = "gal"
	settings.unitVolumeOil = "qt"
	settings.unitVolumeDEF = "gal"
	settings.unitTemp = "F"
	settings.unitSpeed = "mph"
	settings.unitPressure = "PSI"
	settings.unitMass = "lb"
	settings.unitDistance = "mi"
	settings.unitArea = "ft²"
	settings.unitLength = "ft"
	settings.unitWidth = "ft"
	settings.unitHeight = "ft"
	settings.unitWheelBase = "in"
	context.insert(settings)

	// Seed a sample trip log that references the vehicle
	let start = Calendar.current.date(byAdding: .day, value: -2, to: Date()) ?? Date()
	let end = Calendar.current.date(byAdding: .hour, value: 6, to: start) ?? start
	let trip = TripLog2(
		vehicleId: vehicle.name,
		logName: "Weekend Run",
		tripNotes: "Light traffic, one refuel enroute.",
		createdAt: start,
		updatedAt: end,
		tripDateTimeStart: start,
		tripDateTimeEnd: end,
		odometerStart: vehicle.mileage,
		odometerEnd: vehicle.mileage + 235,
		engHoursStart: vehicle.engHours,
		engHoursEnd: vehicle.engHours + 6.0,
		fuelQuantityStart: 60,
		fuelQuantityEnd: 35,
		fuelConsumed: 0, // let UI compute from quantities + adds
		fuelLevelStart1: 0.6,
		fuelLevelEnd1: 0.35,
		fuelLevelStart: "3/5",
		fuelLevelEnd: "1/3",
		fuelAdded1Log: "",
		fuelAdded1: 10.0,
		fuelAdded2Log: "",
		fuelAdded2: 0.0,
		fuelAdded3Log: "",
		fuelAdded3: 0.0,
		fuelAdded4Log: "",
		fuelAdded4: 0.0,
		fuelAdded5Log: "",
		fuelAdded5: 0.0,
		fuelAdded6Log: "",
		fuelAdded6: 0.0,
		locationStart: "Depot",
		locationEnd: "Harbor",
		vehicleTowed: true,
		vehicleIdTowed: "Trailer 1",
		image1: nil,
		image1Description: "",
		image2: nil,
		image2Description: "",
		image3: nil,
		image3Description: ""
	)
	context.insert(trip)

	try? context.save()

	return EditTripLog(dataSet: trip)
		.modelContainer(container)
}


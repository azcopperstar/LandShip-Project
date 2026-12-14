//
//  TravelActivityAttributes.swift
//  TravelDay
//
//  The data shown by the travel-day Live Activity. This file is duplicated, identically, in the
//  app (LandShip/6 Trip Log/TravelActivityAttributes.swift) and in this extension — ActivityKit
//  matches the two by type name and Codable shape, so keep them in sync.
//

#if os(iOS)
import ActivityKit
import Foundation

struct TravelActivityAttributes: ActivityAttributes {
	struct ContentState: Codable, Hashable {
		/// Distance so far, already formatted with its unit ("" when unknown).
		var distanceText: String
		/// Fuel added so far, already formatted with its unit ("" when none).
		var fuelText: String
		var stops: Int
	}

	var logName: String
	var vehicleName: String
	var startDate: Date
	/// The app's display name, shown beside the timer in the compact Dynamic Island.
	var appName: String
	/// SF Symbol for the vehicle type (car, airplane, boat).
	var symbolName: String
}
#endif

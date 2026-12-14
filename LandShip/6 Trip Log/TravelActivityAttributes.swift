//
//  TravelActivityAttributes.swift
//  LandShip
//
//  The data shown by the travel-day Live Activity. This file is duplicated, identically, in the
//  extension (TravelDay/TravelActivityAttributes.swift) and in the app — ActivityKit matches the
//  two by type name and Codable shape, so keep them in sync.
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
}
#endif

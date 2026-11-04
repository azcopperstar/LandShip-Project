//
//  Additions.swift
//  VehicleTrax
//
//  Created by JP on 2/14/26.
//

import Foundation
import SwiftData

@Model
class CheckList {
	var inactive: Bool = false
	var createdAt: Date = Date()
	var updatedAt: Date = Date()
	var vehicleId: String = ""
	var category: String = ""
	var categoryOrder: Int = 0
	var checklistName: String = ""
	var checklistDescription: String = ""
	var checklistNotes: String = ""
	var checklistCompleted: Bool = false //
	var completedAt: Date = Date()
	var checklistOrder: Int = 0
	var completionLog: [Date] = []
	var headerBgColorHex: String = ""
	var headerFgColorHex: String = ""
	// PDF report styling
	var headerFontSize: Double = 18
	var itemFontSize: Double = 11
	var itemBold: Bool = false
	var itemColorHex: String = ""
	var subItemFontSize: Double = 10
	var subItemBold: Bool = false
	var subItemColorHex: String = ""
	var reportWidthInches: Double = 8.5
	var showCompletionHistory: Bool = true

	init(
			inactive: Bool = false,
			createdAt: Date = Date(),
			updatedAt: Date = Date(),
			vehicleId: String = "",
			category: String = "",
			categoryOrder: Int = 0,
			checklistName: String = "",
			checklistDescription: String = "",
			checklistNotes: String = "",
			checklistCompleted: Bool = false,
			completedAt: Date,
			checklistOrder: Int = 0,
			completionLog: [Date] = [],
			headerBgColorHex: String = "",
			headerFgColorHex: String = "",
			headerFontSize: Double = 18,
			itemFontSize: Double = 11,
			itemBold: Bool = false,
			itemColorHex: String = "",
			subItemFontSize: Double = 10,
			subItemBold: Bool = false,
			subItemColorHex: String = "",
			reportWidthInches: Double = 8.5,
			showCompletionHistory: Bool = true
	) {
			self.inactive = inactive
			self.createdAt = createdAt
			self.updatedAt = updatedAt
			self.vehicleId = vehicleId
			self.category = category
			self.categoryOrder = categoryOrder
			self.checklistName = checklistName
			self.checklistDescription = checklistDescription
			self.checklistNotes = checklistNotes
			self.checklistCompleted = checklistCompleted
		self.completedAt = completedAt
		self.checklistOrder = checklistOrder
		self.completionLog = completionLog
		self.headerBgColorHex = headerBgColorHex
		self.headerFgColorHex = headerFgColorHex
		self.headerFontSize = headerFontSize
		self.itemFontSize = itemFontSize
		self.itemBold = itemBold
		self.itemColorHex = itemColorHex
		self.subItemFontSize = subItemFontSize
		self.subItemBold = subItemBold
		self.subItemColorHex = subItemColorHex
		self.reportWidthInches = reportWidthInches
		self.showCompletionHistory = showCompletionHistory
	}
}

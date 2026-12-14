//
//  Additions.swift
//  VehicleTrax
//
//  Created by JP on 2/14/26.
//

import Foundation
import SwiftData

@Model
class CheckListItem {
	var inactive: Bool = false
	var createdAt: Date = Date()
	var updatedAt: Date = Date()
	var checklistName: String = ""
	var itemName: String = ""   // the challenge, e.g. "Park Brake"
	// Response to the challenge (e.g. "SET"), the optional separator drawn between them
	// (e.g. ":"), and independent colors (hex, "" = default) for challenge and response.
	var itemResponse: String = ""
	var itemSeparator: String = ""
	var challengeColorHex: String = ""
	var responseColorHex: String = ""
	var challengeBold: Bool = false
	var responseBold: Bool = false
	var itemDescription: String = ""
	var itemNotes: String = ""
	var itemCompleted: Bool = false //
	var completedAt: Date = Date()
	var orderIndex: Int = 0
	@Attribute(.externalStorage)
	var image1: Data?
	var image1Description: String = ""
	
	// Parent-child relationship for sub-items using UUID strings
	var itemID: String = ""
	var parentItemUUID: String? = nil
	var hasSubItems: Bool = false
	var subItemsSectionName: String = "Sub-Items"

    init(
        inactive: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
				checklistName: String = "",
				itemName: String = "",
				itemResponse: String = "",
				itemSeparator: String = "",
				challengeColorHex: String = "",
				responseColorHex: String = "",
				challengeBold: Bool = false,
				responseBold: Bool = false,
				itemDescription: String = "",
				itemNotes: String = "",
				itemCompleted: Bool = false,
				completedAt: Date,
				orderIndex: Int = 0,
				image1: Data? = nil,
				image1Description: String = "",
				itemID: String = UUID().uuidString,
				parentItemUUID: String? = nil,
				hasSubItems: Bool = false,
				subItemsSectionName: String = "Sub-Items"

    ) {
        self.inactive = inactive
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.checklistName = checklistName
			self.itemName = itemName
			self.itemResponse = itemResponse
			self.itemSeparator = itemSeparator
			self.challengeColorHex = challengeColorHex
			self.responseColorHex = responseColorHex
			self.challengeBold = challengeBold
			self.responseBold = responseBold
        self.itemDescription = itemDescription
        self.itemNotes = itemNotes
        self.itemCompleted = itemCompleted
			self.completedAt = completedAt
			self.orderIndex = orderIndex
			self.image1 = image1
			self.image1Description = image1Description
			self.itemID = itemID
			self.parentItemUUID = parentItemUUID
			self.hasSubItems = hasSubItems
			self.subItemsSectionName = subItemsSectionName
    }
}

/// Text drawn between a checklist challenge and its response. Nothing when there is no
/// response; a ":" hugs the challenge ("Park Brake: SET"), any other separator is spaced
/// ("Park Brake - SET"), and no separator is just a space.
func checklistSeparatorText(_ separator: String, response: String) -> String {
	guard !response.isEmpty else { return "" }
	if separator.isEmpty { return " " }
	return separator == ":" ? ": " : " \(separator) "
}

/// Choices offered in the separator picker (empty string = none).
let checklistSeparatorChoices: [(value: String, label: String)] = [
	("", "None"), (":", "Colon ( : )"), ("-", "Hyphen ( - )"), ("–", "En Dash ( – )"), ("...", "Dots ( ... )"), ("→", "Arrow ( → )")
]

extension CheckListItem {
	/// Challenge, separator and response as one plain string.
	var challengeResponseText: String {
		itemName + checklistSeparatorText(itemSeparator, response: itemResponse) + itemResponse
	}
}

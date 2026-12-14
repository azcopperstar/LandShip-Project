//
//  TravelDayBundle.swift
//  TravelDay
//
//  The travel-day Live Activity exists on iPhone only. The project's Mac app embeds this same
//  extension, so on macOS the bundle is left empty rather than failing to build.
//

import WidgetKit
import SwiftUI

@main
struct TravelDayBundle: WidgetBundle {
    var body: some Widget {
        #if os(iOS)
        TravelDayLiveActivity()
        #endif
    }
}

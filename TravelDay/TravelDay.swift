//
//  TravelDay.swift
//  TravelDay
//
//  Live Activity for a travel log that has been started but not ended: a running timer, the log
//  name and a few running figures on the Lock Screen and in the Dynamic Island.
//

#if os(iOS)
import ActivityKit
import WidgetKit
import SwiftUI

/// Amber with near-black text — the same colors as the in-app bar, in light and dark mode.
private let travelAmber = Color(red: 1.0, green: 0.72, blue: 0.0)
private let travelText = Color(red: 0.08, green: 0.08, blue: 0.08)

struct TravelDayLiveActivity: Widget {
	var body: some WidgetConfiguration {
		ActivityConfiguration(for: TravelActivityAttributes.self) { context in
			// Lock Screen / banner
			TravelLockScreenView(attributes: context.attributes, state: context.state)
				.activityBackgroundTint(travelAmber)
				.activitySystemActionForegroundColor(travelText)
		} dynamicIsland: { context in
			DynamicIsland {
				DynamicIslandExpandedRegion(.leading) {
					Image(systemName: context.attributes.symbolName)
						.foregroundStyle(travelAmber)
						.font(.title3)
				}
				DynamicIslandExpandedRegion(.center) {
					VStack(spacing: 2) {
						Text(context.attributes.logName.isEmpty ? "Travel in progress" : context.attributes.logName)
							.font(.headline)
							.lineLimit(1)
						if !context.attributes.vehicleName.isEmpty {
							Text(context.attributes.vehicleName)
								.font(.caption)
								.foregroundStyle(.secondary)
								.lineLimit(1)
						}
					}
				}
				DynamicIslandExpandedRegion(.trailing) {
					Text(context.attributes.startDate, style: .timer)
						.font(.headline.monospacedDigit())
						.multilineTextAlignment(.trailing)
						.frame(maxWidth: 80)
				}
				DynamicIslandExpandedRegion(.bottom) {
					TravelStatsLine(state: context.state)
				}
			} compactLeading: {
				Image(systemName: context.attributes.symbolName)
					.foregroundStyle(travelAmber)
			} compactTrailing: {
				HStack(spacing: 4) {
					Text(context.attributes.appName)
						.font(.caption2.weight(.semibold))
						.lineLimit(1)
						.minimumScaleFactor(0.7)
					Text(context.attributes.startDate, style: .timer)
						.font(.caption.monospacedDigit())
						.frame(maxWidth: 52, alignment: .trailing)
				}
			} minimal: {
				Image(systemName: context.attributes.symbolName)
					.foregroundStyle(travelAmber)
			}
			.keylineTint(travelAmber)
		}
	}
}

private struct TravelLockScreenView: View {
	let attributes: TravelActivityAttributes
	let state: TravelActivityAttributes.ContentState

	var body: some View {
		VStack(alignment: .leading, spacing: 6) {
			HStack(alignment: .firstTextBaseline) {
				Image(systemName: attributes.symbolName)
				VStack(alignment: .leading, spacing: 1) {
					Text(attributes.logName.isEmpty ? "Travel in progress" : attributes.logName)
						.font(.headline)
						.lineLimit(1)
					if !attributes.vehicleName.isEmpty {
						Text(attributes.vehicleName)
							.font(.caption)
							.lineLimit(1)
					}
				}
				Spacer()
				Text(attributes.startDate, style: .timer)
					.font(.title3.weight(.semibold).monospacedDigit())
					.multilineTextAlignment(.trailing)
					.frame(maxWidth: 100, alignment: .trailing)
			}
			TravelStatsLine(state: state)
		}
		.foregroundStyle(travelText)
		.padding()
	}
}

private struct TravelStatsLine: View {
	let state: TravelActivityAttributes.ContentState

	var body: some View {
		HStack(spacing: 12) {
			if !state.distanceText.isEmpty {
				Label(state.distanceText, systemImage: "road.lanes")
			}
			if !state.fuelText.isEmpty {
				Label(state.fuelText, systemImage: "fuelpump.fill")
			}
			if state.stops > 0 {
				Label("\(state.stops) stop\(state.stops == 1 ? "" : "s")", systemImage: "mappin.and.ellipse")
			}
			Spacer(minLength: 0)
		}
		.font(.caption)
		.lineLimit(1)
		.minimumScaleFactor(0.8)
	}
}
#endif

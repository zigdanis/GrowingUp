//
//  AgeCalculator.swift
//  Core
//
//  Created by zigdanis on 15/12/2018.
//  Copyright © 2018-2026 Danis Ziganshin.
//

import Foundation

public enum AgeCalculator {

	/// Age, broken into time components, from `birthday` up to `date` in `calendar`.
	///
	/// Both dates are truncated to whole seconds, and larger components are counted before smaller ones,
	/// so the result reads like "5 years 3 months 12 days". `AgeSummary` is derived from the same components.
	///
	/// The dates are truncated as instants, never rebuilt from their components: a year of a calendar such as the
	/// Japanese one names a single year only with its era, so June 15, 1990, Heisei 2, rebuilt without it would read
	/// as Reiwa 2, 2020.
	public static func ageComponents(from birthday: Date, to date: Date, calendar: Calendar = .current) -> DateComponents {
		let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
		let then = Date(timeIntervalSinceReferenceDate: floor(birthday.timeIntervalSinceReferenceDate))
		let now = Date(timeIntervalSinceReferenceDate: floor(date.timeIntervalSinceReferenceDate))
		return calendar.dateComponents(fields, from: then, to: now)
	}

	public static func ageString(for comps: DateComponents) -> String {

		let years = comps.year ?? 0
		let months = comps.month ?? 0
		let days = comps.day ?? 0
		let hours = comps.hour ?? 0
		let minutes = comps.minute ?? 0
		let seconds = comps.second ?? 0

		guard let bundle = Bundle(identifier: Constants.bundleIdentifier) else { return "" }
		var result = ""
		if years > 0 {
			result += " " + String(format: NSLocalizedString("%li years", bundle: bundle, comment: "Years"), years)
		}
		if months > 0 {
			result += " " + String(format: NSLocalizedString("%li months", bundle: bundle, comment: "Months"), months)
		}
		if days > 0 {
			result += " " + String(format: NSLocalizedString("%li days", bundle: bundle, comment: "Days"), days)
		}
		if hours > 0 {
			result += " " + String(format: NSLocalizedString("%li hours", bundle: bundle, comment: "Hour"), hours)
		}
		if minutes > 0 {
			result += " " + String(format: NSLocalizedString("%li minutes", bundle: bundle, comment: "Minutes"), minutes)
		}
		if seconds > 0 {
			result += " " + String(format: NSLocalizedString("%li seconds", bundle: bundle, comment: "Seconds"), seconds)
		}

		return result.trimmingCharacters(in: .whitespaces)
	}

}

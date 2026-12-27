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
	public static func ageComponents(from birthday: Date, to date: Date, calendar: Calendar = .current) -> DateComponents {
		let fields: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
		let then = calendar.dateComponents(fields, from: birthday)
		let now = calendar.dateComponents(fields, from: date)
		return calendar.dateComponents(fields, from: then, to: now)
	}
}

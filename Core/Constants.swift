//
//  Constants.swift
//  GrowingUp
//
//  Created by zigdanis on 22/04/2019.
//  Copyright © 2019-2026 Danis Ziganshin.
//

import Foundation

public enum Constants {
	public static let bundleIdentifier = "pro.ziganshin.Core"
	public static let appGroupId = "group.pro.ziganshin.aging"
	public static let widgetBundle = "pro.ziganshin.GrowingUp.Widget"
	/// The kind of the Home Screen widget, which the app looks for to tell whether one is installed.
	public static let homeScreenWidgetKind = "pro.ziganshin.GrowingUp.Widget"
	/// The most people the app keeps; the mosaic offers no "Add" beyond it.
	public static let peopleLimit = 20
	public static let widgetPeopleLimit = 6
	/// The most photos one person's timeline keeps.
	public static let photosPerPersonLimit = 24
	public static let widgetPersonIDKey = "personID"
	public static let widgetPersonIndexKey = "personIndex"
	/// The host of the `growingup-app://add-person` link that widgets open when nobody is pinned.
	public static let widgetAddPersonHost = "add-person"
	public static let openPersonNotification = Notification.Name(rawValue: "pro.ziganshin.GrowingUp.openPersonWithIndex")
}

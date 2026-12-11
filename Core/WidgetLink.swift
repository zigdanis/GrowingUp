//
//  WidgetLink.swift
//  GrowingUp
//
//  Copyright © 2026 Danis Ziganshin.
//

import Foundation

/// A `growingup-app://` link that a widget opens in the app. Widgets build links with `url`, and the app reads them
/// back with `init?(url:)`, so the link format lives only here.
public enum WidgetLink: Equatable, Sendable {
	/// Opens the person with this ID.
	case person(UUID)
	/// Opens the pinned person at this place on the widget. Older widgets linked by place rather than by ID.
	case personIndex(Int)
	/// Opens the app to add someone, from a widget with nobody pinned.
	case addPerson

	private static let scheme = "growingup-app"
	private static let personIDKey = "personID"
	private static let personIndexKey = "personIndex"
	private static let addPersonHost = "add-person"

	public var url: URL {
		switch self {
		case let .person(id): URL(string: "\(Self.scheme)://?\(Self.personIDKey)=\(id.uuidString)")!
		case let .personIndex(index): URL(string: "\(Self.scheme)://?\(Self.personIndexKey)=\(index)")!
		case .addPerson: URL(string: "\(Self.scheme)://\(Self.addPersonHost)")!
		}
	}

	/// Reads a link the app was opened with; `nil` when it is not one of these. The scheme is not checked. A person ID
	/// takes precedence over a place, and an invalid ID makes the whole link invalid instead of falling back to the place.
	public init?(url: URL) {
		guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return nil }
		if components.host == Self.addPersonHost {
			self = .addPerson
		} else if let item = components.queryItems?.first(where: { $0.name == Self.personIDKey }) {
			guard let value = item.value, let id = UUID(uuidString: value) else { return nil }
			self = .person(id)
		} else {
			guard let value = components.queryItems?.first(where: { $0.name == Self.personIndexKey })?.value,
				let index = Int(value), index >= 0
			else { return nil }
			self = .personIndex(index)
		}
	}
}

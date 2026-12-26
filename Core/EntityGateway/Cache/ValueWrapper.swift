import Foundation

final class ValueWrapper<ValueType> {
	let expiration: Date?
	let value: ValueType

	init(value: ValueType, expiration: Date? = nil) {
		self.expiration = expiration
		self.value = value
	}
}

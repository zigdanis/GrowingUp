import Core
import CoreData
import Foundation

/// A handled problem worth a crash-reporting ticket: what the app was doing and what went wrong.
struct AnalyticsFailure {
	/// snake_case name of the operation, for example `save_person`.
	let operation: String
	let error: Error

	/// The error as it may leave the device. A Core Data or Foundation error can carry the failing record in its
	/// `userInfo`, and a `CoreError` message can quote one, with a person's name; only the domain, code and Swift type
	/// travel, which are what group and explain the failure. A `CoreError` gives the domain and code of the error it
	/// wraps, so different causes stay apart.
	var sanitizedError: NSError {
		let nsError = error as NSError
		let coreError = error as? CoreError
		let domain = coreError?.underlyingDomain ?? nsError.domain
		let code = coreError?.underlyingCode ?? nsError.code
		return NSError(domain: domain, code: code, userInfo: [NSLocalizedDescriptionKey: "\(domain) \(code) (\(type(of: error)))"])
	}

	/// The errors underneath, nearest first, each as `domain code`. Why a Core Data load or migration failed is usually only
	/// in its underlying SQLite, file or validation error, so a cause also names the model entity and property it happened
	/// at and the type of the exception underneath, when it has them: `NSCocoaErrorDomain 134110 CoreDataPerson.createdDate`.
	/// The failure itself leads when it has such details of its own. Like `sanitizedError`, no `reason`, description or record
	/// value travels.
	var causes: [String] {
		let failure = error as NSError
		let ownDescription = Self.description(of: failure)
		var causes = ownDescription == "\(failure.domain) \(failure.code)" ? [] : [ownDescription]
		var pending = Self.causes(of: failure)
		while !pending.isEmpty, causes.count < Self.maximumCauses {
			let next = pending.removeFirst()
			causes.append(Self.description(of: next))
			pending += Self.causes(of: next)
		}
		return causes
	}

	private static let maximumCauses = 6
	/// Where Core Data keeps the exception it turned into an error.
	private static let underlyingExceptionKey = "NSUnderlyingException"

	private static func description(of error: NSError) -> String {
		var parts = [error.domain, "\(error.code)"]
		if let location = modelLocation(of: error) {
			parts.append(location)
		}
		if let exception = underlyingException(of: error) {
			parts.append(knownExceptionNames.contains(exception.name) ? exception.name.rawValue : "OtherException")
		}
		return parts.joined(separator: " ")
	}

	/// `Entity.property` from a migration error's `entity` and `attribute` or `relationship`, or a validation error's object
	/// and key. Only names of the app's own models pass, so a value stored under one of those keys never does.
	private static func modelLocation(of error: NSError) -> String? {
		let info = error.userInfo
		let entity =
			info["entity"] as? String ?? (info["entity"] as? NSEntityDescription)?.name
			?? (info[NSValidationObjectErrorKey] as? NSManagedObject)?.entity.name
		let property = info["attribute"] as? String ?? info["relationship"] as? String ?? info[NSValidationKeyErrorKey] as? String
		let names = [entity, property].compactMap { $0 }.filter(StoreSchemaNames.all.contains)
		return names.isEmpty ? nil : names.joined(separator: ".")
	}

	private static func underlyingException(of error: NSError) -> NSException? {
		error.userInfo[underlyingExceptionKey] as? NSException
	}

	/// The exceptions Foundation and Core Data raise. Whoever raises an exception chooses its name, so any other name could
	/// hold text and travels only as `OtherException`.
	private static let knownExceptionNames: Set<NSExceptionName> = [
		.internalInconsistencyException, .invalidArgumentException, .rangeException, .genericException, .mallocException,
		.objectInaccessibleException, .objectNotAvailableException, .destinationInvalidException, .undefinedKeyException,
		.characterConversionException, .fileHandleOperationException, .invalidArchiveOperationException,
		.invalidUnarchiveOperationException, .parseErrorException, .portTimeoutException,
		NSExceptionName(NSSQLiteErrorDomain)
	]

	/// What `error` names as its causes: its underlying errors, the several errors a validation failure groups, the SQLite
	/// result code Core Data attaches, and the same in the exception underneath it.
	private static func causes(of error: NSError) -> [NSError] {
		var causes = error.underlyingErrors.map { $0 as NSError } + (error.userInfo[NSDetailedErrorsKey] as? [NSError] ?? [])
		var codeSources: [[AnyHashable: Any]] = [error.userInfo]
		if let exceptionInfo = underlyingException(of: error)?.userInfo {
			causes += [exceptionInfo[NSUnderlyingErrorKey] as? NSError].compactMap { $0 }
			codeSources.append(exceptionInfo)
		}
		for info in codeSources {
			if let sqliteCode = info[NSSQLiteErrorDomain] as? Int {
				causes.append(NSError(domain: NSSQLiteErrorDomain, code: sqliteCode))
			}
		}
		return causes
	}
}

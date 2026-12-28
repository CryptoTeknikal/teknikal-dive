import Foundation

public struct DiveError: LocalizedError, Equatable {
    public let errorDescription: String?

    public init(_ text: String) { errorDescription = text }
}

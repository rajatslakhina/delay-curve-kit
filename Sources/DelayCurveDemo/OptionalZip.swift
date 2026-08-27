import Foundation

/// Pair two optionals, so a table cell that needs both values can be written without a force
/// unwrap and without a nested `if let` inside a row builder.
func zip<A, B>(_ first: A?, _ second: B?) -> (A, B)? {
    guard let first, let second else {
        return nil
    }
    return (first, second)
}

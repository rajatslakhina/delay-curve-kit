import Foundation

/// Rendering helpers, kept out of `Scenarios` so that neither file grows past the type-body limit
/// and so every number the demo prints goes through one formatter.
enum Render {
    static func number(_ value: Double, _ places: Int = 4) -> String {
        String(format: "%.\(places)f", value)
    }

    static func signed(_ value: Double, _ places: Int = 4) -> String {
        let rendered = number(abs(value), places)
        return value < 0 ? "-\(rendered)" : "+\(rendered)"
    }

    static func heading(_ title: String) -> [String] {
        ["", title, String(repeating: "-", count: title.count)]
    }

    static func pad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : text + String(repeating: " ", count: width - text.count)
    }

    static func leftPad(_ text: String, _ width: Int) -> String {
        text.count >= width ? text : String(repeating: " ", count: width - text.count) + text
    }

    static func row(_ cells: [String], widths: [Int]) -> String {
        zip(cells, widths).map { leftPad($0.0, $0.1) }.joined(separator: "  ")
    }

    static func header(_ cells: [String], widths: [Int]) -> [String] {
        let line = row(cells, widths: widths)
        return [line, String(repeating: "-", count: line.count)]
    }

    /// A curve value, or the word the package uses when it has none.
    static func optional(_ value: Double?) -> String {
        value.map { number($0) } ?? "undefined"
    }
}

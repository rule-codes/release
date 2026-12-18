extension Release {
    package static func trimmed(_ text: Swift.String) -> Swift.String {
        Swift.String(text.drop { $0.isWhitespace }.reversed().drop { $0.isWhitespace }.reversed())
    }
}

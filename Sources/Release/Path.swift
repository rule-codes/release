package import Path

extension Path::Path {
    package init?(checking text: Swift.String) {
        do {
            self = try Self(validating: text)
        } catch {
            return nil
        }
    }
}

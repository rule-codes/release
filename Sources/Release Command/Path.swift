#if Command
    import Kernel_File
    package import Path

    extension Path::Path {
        package func appended(_ text: Swift.String) -> Self? {
            do {
                return try appending(text)
            } catch {
                return nil
            }
        }
    }
#endif

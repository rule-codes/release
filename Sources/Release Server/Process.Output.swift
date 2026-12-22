#if Server
    extension Process.Output {
        package var cause: Release.Server.Cause { .init(said.isEmpty ? exit : "\(said)\n\(exit)") }
    }
#endif

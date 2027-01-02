#if Server
    public import Release_Server

    extension Release.Server.Publisher {
        public enum Laws {}
    }

    extension Release.Server.Publisher.Laws {
        public static func repetition(
            _ publisher: Release.Server.Publisher,
            _ texts: [Git.Path: Swift.String],
            subject: Swift.String,
            to publication: Release.Server.Publication
        ) throws(Release.Server.Cause) -> Swift.Bool {
            let first = try publisher.publish(texts, subject: subject, to: publication)
            let second = try publisher.publish(texts, subject: subject, to: publication)
            return switch first {
            case .tokenless: second == .tokenless
            case .committed, .unchanged: second == .unchanged
            }
        }
    }
#endif

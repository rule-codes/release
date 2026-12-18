#if App
    extension Release.App.Cask {
        public struct Entry: Sendable, Equatable {
            public let build: Release.App.Build

            public let direct: Release.App.Direct

            public let sha256: NIST.FIPS.`180`.`4`.Digest

            public let requirements: Release.App.Requirements

            public init(build: Release.App.Build, direct: Release.App.Direct, sha256: NIST.FIPS.`180`.`4`.Digest, requirements: Release.App.Requirements) {
                self.build = build
                self.direct = direct
                self.sha256 = sha256
                self.requirements = requirements
            }
        }
    }
#endif

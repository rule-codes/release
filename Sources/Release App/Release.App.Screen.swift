#if App
    public import Interface

    extension Release.App {
        @Interface(inputConformances: ["Swift.Sendable"])
        public struct Screen: Screen.Interface, Sendable {
            public protocol Interface {
                func locked() -> Swift.Bool
            }
        }
    }

    extension Release.App.Screen {
        public static var unlocked: Self { Self(locked: { _ in false }) }
    }
#endif

#if App
    import Release_App
    import Testing

    @Suite
    struct `Release.App.Screen Tests` {
        @Test
        func `a machine without a screen of its own counts as unlocked`() {
            #expect(!Release.App.Screen.unlocked.locked())
        }
    }
#endif

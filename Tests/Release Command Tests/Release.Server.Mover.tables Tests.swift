#if Command
    import Testing
    @testable import Release_Command
    @testable import Release_Server

    @Suite
    struct `Release.Server.Mover.tables Tests` {
        @Test
        func `a name with a quote stays one literal`() {
            #expect(Release.Server.Mover.literal("it's") == "'it''s'")
            #expect(Release.Server.Mover.literal("") == "''")
        }

        @Test
        func `a schema move is ordered by an add-on and a schema on each side`() {
            let old = Release.Server.Database.Schema(addon: "a", name: .init("my app"))
            let new = Release.Server.Database.Schema(addon: "b", name: .init("app"))
            #expect(Release.Server.Command.order(["freeze", "a", "my app"]) == .freeze(old))
            #expect(Release.Server.Command.order(["thaw", "a", "my app"]) == .thaw(old))
            #expect(Release.Server.Command.order(["move", "a", "my app", "to", "b", "app"]) == .move(old, to: new))
            #expect(Release.Server.Command.order(["compare", "a", "my app", "with", "b", "app"]) == .compare(old, with: new))
            #expect(Release.Server.Command.order(["copy", "a", "my app", "to", "b", "app"]) == .copy(old, to: new))
            #expect(Release.Server.Command.order(["rename", "a", "my app", "to", "a", "app"]) == .rename(old, to: .init(addon: "a", name: .init("app"))))
            let unread = [
                ["rename", "a", "b", "to", "c", "d"], ["copy", "a", "b", "with", "c", "d"],
                ["freeze", "a"], ["thaw"], ["freeze", "-a", "b"], ["freeze", "a", ""], ["move", "a", "b", "c", "d"], ["move", "a", "b", "with", "c", "d"],
                ["compare", "a", "b", "with", "c"],
            ]
            for refused in unread {
                #expect(Release.Server.Command.order(refused) == nil)
            }
            #expect(Release.Server.Command.order(["freeze", "a", "b", "migrating", "c"]) == nil)
            #expect(!Release.Server.Command.Order.move(old, to: new).renews)
        }
    }
#endif

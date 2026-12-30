#if Server
    import Testing
    @testable import Release_Server

    @Suite
    struct `Release.Server.Contents.Comparison Tests` {
        @Test
        func `a comparison prints tables one by one, counts the rest, and names what differs`() {
            let source = Release.Server.Contents([
                .init(kind: .table, name: "people", value: "2 rows"), .init(kind: .index, name: "a", value: "x"), .init(kind: .index, name: "b", value: "y"),
            ])
            let target = Release.Server.Contents([.init(kind: .table, name: "people", value: "2 rows"), .init(kind: .index, name: "a", value: "z")])
            let comparison = Release.Server.Contents.Comparison(source: source, target: target)
            #expect(comparison.differences == 2)
            #expect(
                comparison.lines == [
                    "              source  target",
                    "table people  2 rows  2 rows  same",
                    "columns       0       0       same",
                    "indexes       2       1       2 DIFFER",
                    "constraints   0       0       same",
                    "migrations    0       0       same",
                    "differs: index a\n  source: x\n  target: z",
                    "differs: index b\n  source: y\n  target: none",
                ]
            )
            #expect(Release.Server.Contents.Comparison(source: source, target: source).differences == 0)
        }

        @Test
        func `two entries under one name are compared together, neither lost`() {
            let source = Release.Server.Contents([.init(kind: .index, name: "a", value: "x"), .init(kind: .index, name: "a", value: "y")])
            let target = Release.Server.Contents([.init(kind: .index, name: "a", value: "y")])
            let comparison = Release.Server.Contents.Comparison(source: source, target: target)
            #expect(comparison.differences == 1)
            #expect(comparison.lines.last == "differs: index a\n  source: x\ny\n  target: y")
        }
    }
#endif

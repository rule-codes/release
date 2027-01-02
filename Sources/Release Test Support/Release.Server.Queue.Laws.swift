#if Server
    public import Release_Server

    extension Release.Server.Queue {
        public enum Laws {}
    }

    extension Release.Server.Queue.Laws {
        public static func order(_ queue: Release.Server.Queue) -> Swift.Bool {
            guard let first = queue.take(), let second = queue.take() else { return false }
            defer { for ticket in [first, second] { queue.give(back: ticket) } }
            let older = queue.others(than: second)
            return first < second && !older.contains { $0.number == second } && older.contains { $0.number == first && $0.phase == .building }
                && queue.others(than: first).contains { $0.number == second }
        }

        public static func phases(_ queue: Release.Server.Queue) -> Swift.Bool {
            guard let first = queue.take(), let second = queue.take() else { return false }
            defer { for ticket in [first, second] { queue.give(back: ticket) } }
            let moved = queue.move(first, from: .building, to: .handing)
            let late = queue.move(first, from: .building, to: .stopped)
            return moved && !late && !queue.stopped(first)
                && queue.others(than: second).contains { $0.number == first && $0.phase == .handing }
        }

        public static func stopping(_ queue: Release.Server.Queue) -> Swift.Bool {
            guard let first = queue.take(), let second = queue.take() else { return false }
            defer { for ticket in [first, second] { queue.give(back: ticket) } }
            let before = queue.stopped(first)
            let moved = queue.move(first, from: .building, to: .stopped)
            return !before && moved && queue.stopped(first) && !queue.stopped(second)
        }

        public static func giving(_ queue: Release.Server.Queue) -> Swift.Bool {
            guard let first = queue.take(), let second = queue.take() else { return false }
            defer { queue.give(back: second) }
            queue.give(back: first)
            return !queue.others(than: second).contains { $0.number == first } && queue.others(than: first).contains { $0.number == second }
        }
    }
#endif

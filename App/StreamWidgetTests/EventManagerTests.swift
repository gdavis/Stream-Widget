import StreamEvents
import Testing

@MainActor
struct EventManagerTests {
    private let manager = EventManager()

    @Test func nothingIsPublishedWithoutASession() {
        #expect(throws: EventError.noSession) { try manager.add("Early", source: .agent) }
        manager.startSession()
        manager.endSession()
        #expect(throws: EventError.noSession) { try manager.add("Late", source: .agent) }
        #expect(manager.events.isEmpty)
    }

    @Test func eventsFromEverySourceShareOneFeedInOrder() throws {
        manager.startSession()
        let first = try manager.add("Started", source: .agent, author: "claude")
        let second = try manager.add("Back in five", source: .manual)
        let third = try manager.add("pixelpilot followed", source: .twitch, author: "pixelpilot", kind: .follow)
        #expect(manager.feed == [first, second, third])
        #expect(Set(manager.feed.map(\.sessionID)) == [manager.session?.id])
    }

    @Test func updatingKeepsIdentityPositionAndUnchangedFields() throws {
        manager.startSession()
        let task = try manager.add("Building", source: .build, kind: .task, status: .active)
        try manager.add("Something else", source: .manual)

        try manager.update(task.id, message: "Still building")
        let updated = try #require(manager.feed.first)
        #expect(updated.id == task.id)
        #expect(updated.message == "Still building")
        #expect(updated.status == .active)
        #expect(updated.finishedAt == nil)
        #expect(manager.feed.count == 2)
    }

    @Test func editedTextOutlastsUpdatesFromItsSource() throws {
        manager.startSession()
        let task = try manager.publish("Fixing a private name", work: .bug, isTask: true, from: "claude")
        let commits = try manager.add("Committed to main", source: .git)
        manager.edit(task.id, message: "Fixing a button", work: .design)
        manager.edit(commits.id, message: "Committed to main", work: .setup)
        #expect(manager.feed.map(\.id) == [task.id, commits.id])

        let finished = try manager.updateTask(task.id, message: "Fixed a private name", status: .completed, from: "claude")
        #expect(finished.message == "Fixing a button")
        #expect(finished.work == .design)
        #expect(finished.status == .completed)
        #expect(try manager.update(commits.id, message: "2 commits to main").message == "2 commits to main")
    }

    @Test func onlyVisibleProjectMessagesInASessionCanBeEdited() throws {
        manager.startSession()
        let chat = try manager.add("Hello", source: .twitch, author: "viewer", kind: .chat)
        let removed = try manager.add("Removed", source: .manual)
        let mine = try manager.add("Mine", source: .manual)
        manager.hide([removed.id])
        for event in [chat, removed] { manager.edit(event.id, message: "Changed", work: nil) }
        #expect(manager.events.map(\.message) == ["Hello", "Removed", "Mine"])
        #expect(manager.canEdit(mine.id))
        manager.endSession()
        manager.edit(mine.id, message: "Changed", work: nil)
        #expect(manager.events.last?.message == "Mine")
    }

    @Test(arguments: [StreamEvent.Status.completed, .failed])
    func aFinishedTaskBecomesTheNewest(status: StreamEvent.Status) throws {
        manager.startSession()
        let task = try manager.publish("Building", isTask: true, from: "claude")
        let other = try manager.add("Something else", source: .manual)

        let finished = try manager.updateTask(task.id, status: status, from: "claude")
        #expect(manager.feed.map(\.id) == [other.id, task.id])
        #expect(finished.status == status)
        #expect(finished.message == "Building")
        #expect(finished.finishedAt != nil)

        let latest = try manager.add("Later", source: .manual)
        try manager.updateTask(task.id, message: "Built", status: status, from: "claude")
        #expect(manager.feed.map(\.id) == [other.id, task.id, latest.id])
        #expect(manager.feed[1].finishedAt == finished.finishedAt)
    }

    @Test func agentsCanOnlyChangeTheirOwnTasks() throws {
        manager.startSession()
        let task = try manager.publish("Building", isTask: true, from: "claude")
        let milestone = try manager.publish("Built", from: "claude")
        let chat = try manager.add("Hi", source: .twitch, author: "claude", kind: .chat)
        #expect(throws: EventError.unknownEvent) { try manager.updateTask(task.id, status: .completed, from: "codex") }
        for event in [milestone, chat] {
            #expect(throws: EventError.unknownEvent) { try manager.updateTask(event.id, message: "Changed", from: "claude") }
        }
        #expect(manager.events == [task, milestone, chat])
    }

    @Test func abandonedTasksStopUntilTheirAgentReportsAgain() throws {
        manager.startSession()
        let task = try manager.publish("Building", isTask: true, from: "claude")
        let other = try manager.publish("Testing", isTask: true, from: "codex")
        manager.abandon([task.id])
        #expect(manager.feed.map(\.status) == [nil, .active])
        #expect(try manager.updateTask(task.id, message: "Still building", from: "claude").status == .active)

        _ = try manager.updateTask(task.id, status: .completed, from: "claude")
        manager.abandon([task.id])
        #expect(manager.feed.map(\.id) == [other.id, task.id])
        #expect(manager.feed.last?.status == .completed)
    }

    @Test func endingTheSessionStopsItsTasks() throws {
        manager.startSession()
        _ = try manager.publish("Building", isTask: true, from: "claude")
        manager.endSession()
        #expect(manager.feed.map(\.status) == [nil])
    }

    @Test func updatingAnHiddenEventDoesNotRevealIt() throws {
        manager.startSession()
        let task = try manager.add("Building", source: .build, kind: .task, status: .active)
        manager.hide([task.id])
        try manager.update(task.id, message: "Built", status: .completed)
        #expect(manager.feed.isEmpty)

        #expect(manager.events.map(\.message) == ["Built"])
        #expect(manager.events.map(\.isHidden) == [true])
    }

    @Test func eventsFromAnEarlierSessionCannotBeUpdated() throws {
        manager.startSession()
        let old = try manager.add("Old", source: .agent)
        manager.endSession()
        #expect(throws: EventError.noSession) { try manager.update(old.id, message: "Changed") }
        manager.startSession()
        #expect(throws: EventError.unknownEvent) { try manager.update(old.id, message: "Changed") }
    }

    @Test func hidingSeveralEventsLeavesTheOthersInOrder() throws {
        manager.startSession()
        let added = try (1...5).map { try manager.add("\($0)", source: .agent) }
        manager.hide([added[1].id, added[3].id])
        #expect(manager.feed.map(\.message) == ["1", "3", "5"])
        #expect(manager.events.count == 5)
    }

    @Test func clearingHidesTheFeedButKeepsTheSessionsEvents() throws {
        manager.startSession()
        try manager.add("First", source: .agent)
        manager.clearFeed()
        try manager.add("Second", source: .agent)
        #expect(manager.feed.map(\.message) == ["Second"])
        #expect(manager.events.count == 2)
    }

    @Test func clearingOneCategoryLeavesTheOtherVisible() throws {
        manager.startSession()
        let project = try manager.add("Building", source: .agent)
        let community = try manager.add("pixelpilot followed", source: .twitch, author: "pixelpilot", kind: .follow)
        manager.clearFeed(.community)
        #expect(manager.feed == [project])
        manager.clearFeed(.project)
        #expect(manager.feed.isEmpty)
        #expect(manager.events.map(\.id) == [project.id, community.id])
    }

    @Test func feedStaysVisibleAfterASessionEndsUntilTheNextOneStarts() throws {
        manager.startSession()
        try manager.add("Done", source: .agent)
        manager.endSession()
        #expect(manager.feed.count == 1)
        manager.startSession()
        #expect(manager.feed.isEmpty)
    }

    @Test func startingTwiceKeepsTheRunningSession() throws {
        manager.startSession()
        let id = manager.session?.id
        try manager.add("Kept", source: .agent)
        manager.startSession()
        #expect(manager.session?.id == id)
        #expect(manager.feed.count == 1)
    }

    @Test func feedShowsOnlyTheNewestEvents() throws {
        manager.startSession()
        for index in 1...205 { try manager.add("\(index)", source: .agent) }
        #expect(manager.feed.count == 200)
        #expect(manager.feed.first?.message == "6")
        #expect(manager.events.count == 205)
    }

    @Test func agentsCannotPublishIntoATest() throws {
        manager.startSession(isSimulated: true)
        #expect(throws: EventError.noSession) { try manager.publish("Real", from: "claude") }
        manager.startSession()
        #expect(try manager.publish("Real", from: "claude").author == "claude")
    }

    @Test func aRealSessionReplacesATestButNotTheReverse() throws {
        manager.startSession(isSimulated: true)
        try manager.add("Sample", source: .agent)
        manager.startSession()
        #expect(manager.isLive)
        #expect(manager.events.isEmpty)

        try manager.add("Real", source: .manual)
        manager.startSession(isSimulated: true)
        #expect(manager.isLive)
        #expect(manager.feed.map(\.message) == ["Real"])
    }

    @Test func endingATestRemovesItsSamples() throws {
        manager.startSession(isSimulated: true)
        try manager.add("Sample", source: .agent)
        manager.endSession()
        #expect(manager.session == nil)
        #expect(manager.events.isEmpty)
    }

    @Test func busyChatDoesNotPushOutProjectWork() throws {
        manager.startSession()
        let work = try manager.add("Fixing the restore button", source: .manual, work: .bug)
        for index in 1...250 { try manager.add("\(index)", source: .twitch, author: "viewer", kind: .chat) }
        #expect(manager.feed.first == work)
        #expect(manager.feed.filter { $0.category == .community }.map(\.message) == (51...250).map(String.init))
    }

    @Test func onlyTwitchEventsAreCommunity() throws {
        manager.startSession()
        for source in [StreamEvent.Source.agent, .manual, .build, .git] {
            #expect(try manager.add("Work", source: source).category == .project)
        }
        #expect(try manager.add("Hi", source: .twitch, kind: .chat).category == .community)
    }

    @Test func eachAddedEventIsAnnouncedOnceAndLaterChangesAreNot() throws {
        var announced: [StreamEvent.ID] = []
        manager.onAdd = { announced.append($0.id) }
        #expect(throws: EventError.noSession) { try manager.add("Early", source: .manual) }
        manager.startSession()
        let sub = try manager.add("nightowl subscribed", source: .twitch, author: "nightowl", kind: .subscription)
        let task = try manager.add("Building", source: .build, kind: .task, status: .active)
        try manager.update(task.id, message: "Built", status: .completed)
        manager.edit(task.id, message: "Edited", work: nil)
        manager.hide([sub.id])
        #expect(announced == [sub.id, task.id])
    }

    @Test func hidingEventsIsAnnounced() throws {
        var hidden: [Set<StreamEvent.ID>] = []
        manager.onHide = { hidden.append($0) }
        manager.startSession()
        let first = try manager.add("hello", source: .twitch, author: "nightowl", kind: .chat)
        let second = try manager.add("hi", source: .twitch, author: "devclub", kind: .chat)
        manager.hide([first.id])
        manager.clearFeed(.community)
        #expect(hidden == [[first.id], [second.id]])
    }
}

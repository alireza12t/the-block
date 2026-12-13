import Testing
@testable import TheBlock

@MainActor
struct DetailSessionsTests {
    @Test func theSameLotInTwoListsHasTwoSessions() {
        let sessions = DetailSessions()
        let inInventory = sessions.session(for: DetailKey(stack: .inventory, lotID: "A"))
        let inMyBids = sessions.session(for: DetailKey(stack: .myBids, lotID: "A"))
        inInventory.presentedSheet = .bid
        #expect(inMyBids.presentedSheet == nil)
        #expect(inInventory !== inMyBids)
        #expect(sessions.session(for: DetailKey(stack: .inventory, lotID: "A")) === inInventory)
    }

    @Test func pruneKeepsOnlyOpenScreens() {
        let sessions = DetailSessions()
        let a = DetailKey(stack: .inventory, lotID: "A")
        let b = DetailKey(stack: .inventory, lotID: "B")
        _ = sessions.session(for: a)
        _ = sessions.session(for: b)
        sessions.prune(keeping: [b])
        #expect(sessions.openKeys == [b])
    }

    @Test func turningToSplitViewKeepsTheOpenLotAndEmptiesThePaths() {
        var selection = ShellSelection(section: .myBids, inventoryPath: ["X"], myBidsPath: ["A"])
        selection.carry(toTabs: false)
        #expect(selection.selectedID == "A")
        #expect(selection.inventoryPath.isEmpty)
        #expect(selection.myBidsPath.isEmpty)
        #expect(selection.openKeys == [DetailKey(stack: .myBids, lotID: "A")])
    }

    @Test func turningToTabsPutsTheSelectedLotOnTheCurrentList() {
        var selection = ShellSelection(section: .inventory, selectedID: "A")
        selection.carry(toTabs: true)
        #expect(selection.inventoryPath == ["A"])
        #expect(selection.selectedID == nil)
    }

    @Test func reselectingALotInSplitViewDoesNotBringBackItsOldSession() {
        // Phone-turned-iPad: A was open in tabs, then the window went to split view.
        let sessions = DetailSessions()
        var selection = ShellSelection(section: .inventory, inventoryPath: ["A"])
        let first = sessions.session(for: DetailKey(stack: .inventory, lotID: "A"))
        first.presentedSheet = .bid
        selection.carry(toTabs: false)
        sessions.prune(keeping: selection.openKeys)
        #expect(sessions.session(for: DetailKey(stack: .inventory, lotID: "A")) === first)

        // Select B, then A again.
        selection.selectedID = "B"
        sessions.prune(keeping: selection.openKeys)
        selection.selectedID = "A"
        sessions.prune(keeping: selection.openKeys)
        let again = sessions.session(for: DetailKey(stack: .inventory, lotID: "A"))
        #expect(again !== first)
        #expect(again.presentedSheet == nil)
    }
}

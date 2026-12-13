import XCTest

extension XCUIApplication {
    /// True on an iPad, where the lots open in the split view's detail column and not on top of the list.
    static var runsOnIPad: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad
        #else
        false
        #endif
    }

    /// The first lot row in the list. A tap on iPhone is a button; on iPad the rows are cells of the
    /// list column (the label sits on a child), and a tap selects them.
    var firstLotRow: XCUIElement {
        let predicate = NSPredicate(format: "label CONTAINS ', Lot '")
        #if os(iOS)
        if Self.runsOnIPad { return cells.containing(predicate).element(boundBy: 0) }
        #endif
        return buttons.matching(predicate).element(boundBy: 0)
    }
}

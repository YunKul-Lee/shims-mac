import Foundation
import Testing
@testable import Shims

struct ShimStateSignalTests {
    @Test func encodesAndDecodesEnabledIDs() {
        #expect(ShimStateSignal.encode(["zip", "nfc"]) == "nfc,zip")
        #expect(ShimStateSignal.decode("nfc,zip") == ["nfc", "zip"])
        #expect(ShimStateSignal.decode("") == [])
        #expect(ShimStateSignal.decode(nil) == nil)
        #expect(ShimStateSignal.decode(42) == nil)
    }

    @Test func menuShowsOnlyEnabledShims() {
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: ["nfc", "zip"], mayNeedNFC: true) == [.convertToNFC, .compressForWindows])
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: ["nfc"], mayNeedNFC: true) == [.convertToNFC])
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: ["zip"], mayNeedNFC: true) == [.compressForWindows])
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: [], mayNeedNFC: true) == [])
    }

    @Test func menuHidesNFCWhenNothingToConvert() {
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: ["nfc", "zip"], mayNeedNFC: false) == [.compressForWindows])
    }

    @Test func menuShowsEverythingBeforeStateArrives() {
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: nil, mayNeedNFC: true) == [.convertToNFC, .compressForWindows, .copyPath])
    }

    let all: Set<String> = ["nfc", "zip", "finder", "finder.newFile", "finder.terminal", "finder.copyPath"]

    @Test func containerShowsFinderItemsOnly() {
        #expect(FinderMenuItem.items(target: .container, enabledIDs: all, mayNeedNFC: true) == [.newFile, .openTerminal, .copyPath])
    }

    @Test func singleFolderSelection() {
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: true), enabledIDs: all, mayNeedNFC: false)
            == [.compressForWindows, .newFile, .openTerminal, .copyPath])
    }

    @Test func fileSelectionShowsCopyPathOnly() {
        #expect(FinderMenuItem.items(target: .selection(singlePlainFolder: false), enabledIDs: all, mayNeedNFC: true)
            == [.convertToNFC, .compressForWindows, .copyPath])
    }

    @Test func perItemToggle() {
        #expect(FinderMenuItem.items(target: .container, enabledIDs: ["finder", "finder.copyPath"], mayNeedNFC: true) == [.copyPath])
    }

    @Test func legacyStateHidesFinderItems() {
        #expect(FinderMenuItem.items(target: .container, enabledIDs: ["nfc", "zip"], mayNeedNFC: true) == [])
        #expect(FinderMenuItem.items(target: .container, enabledIDs: ["finder"], mayNeedNFC: true) == [])
        #expect(FinderMenuItem.items(target: .container, enabledIDs: ["finder.copyPath"], mayNeedNFC: true) == [])
    }

    @Test func everythingBeforeStateArrives() {
        #expect(FinderMenuItem.items(target: .container, enabledIDs: nil, mayNeedNFC: true) == [.newFile, .openTerminal, .copyPath])
    }

    @Test func stateIDs() {
        #expect([FinderMenuItem.convertToNFC, .compressForWindows, .newFile, .openTerminal, .copyPath].map(\.stateID)
            == ["nfc", "zip", "finder.newFile", "finder.terminal", "finder.copyPath"])
    }
}

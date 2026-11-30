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
        #expect(FinderMenuItem.items(enabledShimIDs: ["nfc", "zip"], mayNeedNFC: true) == [.convertToNFC, .compressForWindows])
        #expect(FinderMenuItem.items(enabledShimIDs: ["nfc"], mayNeedNFC: true) == [.convertToNFC])
        #expect(FinderMenuItem.items(enabledShimIDs: ["zip"], mayNeedNFC: true) == [.compressForWindows])
        #expect(FinderMenuItem.items(enabledShimIDs: [], mayNeedNFC: true) == [])
    }

    @Test func menuHidesNFCWhenNothingToConvert() {
        #expect(FinderMenuItem.items(enabledShimIDs: ["nfc", "zip"], mayNeedNFC: false) == [.compressForWindows])
    }

    @Test func menuShowsEverythingBeforeStateArrives() {
        #expect(FinderMenuItem.items(enabledShimIDs: nil, mayNeedNFC: true) == [.convertToNFC, .compressForWindows])
    }
}

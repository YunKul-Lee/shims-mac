import Foundation
import Testing
@testable import Shims

struct KeyBindingEditTests {
    let original = "/* mine */\n{\n    \"^w\" = \"deleteWordBackward:\";\n}\n"

    @Test func insertsAfterLeadingComment() throws {
        let result = try KeyBindingEdit.inserting(into: original)
        #expect(result == "/* mine */\n{\n" + KeyBindingEdit.markedLine + "\n    \"^w\" = \"deleteWordBackward:\";\n}\n")
    }

    @Test func insertsAfterLineCommentWithBrace() throws {
        let text = "// { not this one\n{\n}\n"
        #expect(try KeyBindingEdit.inserting(into: text) == "// { not this one\n{\n" + KeyBindingEdit.markedLine + "\n}\n")
    }

    @Test func roundTripIsByteExact() throws {
        #expect(KeyBindingEdit.removing(from: try KeyBindingEdit.inserting(into: original)) == original)
    }

    @Test func roundTripCRLF() throws {
        let crlf = "{\r\n  \"^w\" = \"deleteWordBackward:\";\r\n}\r\n"
        #expect(KeyBindingEdit.removing(from: try KeyBindingEdit.inserting(into: crlf)) == crlf)
    }

    @Test func roundTripSingleLine() throws {
        let oneLine = "{ \"^w\" = \"deleteWordBackward:\"; }"
        #expect(KeyBindingEdit.removing(from: try KeyBindingEdit.inserting(into: oneLine)) == oneLine)
    }

    @Test func insertIsIdempotent() throws {
        let once = try KeyBindingEdit.inserting(into: original)
        #expect(try KeyBindingEdit.inserting(into: once) == once)
        #expect(KeyBindingEdit.containsMarkedLine(once))
        #expect(!KeyBindingEdit.containsMarkedLine(original))
    }

    @Test func removeWithoutMarkedLineIsNoop() {
        #expect(KeyBindingEdit.removing(from: original) == original)
    }

    @Test func removesAllMarkedLines() {
        let twice = "{\n" + KeyBindingEdit.markedLine + "\n" + KeyBindingEdit.markedLine + "\n}\n"
        #expect(KeyBindingEdit.removing(from: twice) == "{\n}\n")
    }

    @Test func removesMovedMarkedLine() {
        let moved = "{\n  \"^w\" = \"deleteWordBackward:\";\n" + KeyBindingEdit.markedLine + "\n}\n"
        #expect(KeyBindingEdit.removing(from: moved) == "{\n  \"^w\" = \"deleteWordBackward:\";\n}\n")
    }

    @Test func rejectsExistingWonBinding() {
        #expect(throws: BacktickError.conflict) {
            try KeyBindingEdit.inserting(into: "{ \"₩\" = (\"insertText:\", \"₩\"); }")
        }
        #expect(throws: BacktickError.conflict) {
            try KeyBindingEdit.inserting(into: "{ \"\\U20A9\" = \"noop:\"; }")
        }
    }

    @Test func commentedOutWonIsNotAConflict() throws {
        _ = try KeyBindingEdit.inserting(into: "{\n  /* \"₩\" = \"noop:\"; */\n}\n")
    }

    @Test func rejectsUnknownFormats() {
        let texts = [
            "",
            "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<plist version=\"1.0\"><dict/></plist>",
            "{ \"a\" = ",
            "( \"a\" )",
        ]
        for text in texts {
            #expect(throws: BacktickError.unknownFormat) { try KeyBindingEdit.inserting(into: text) }
        }
    }

    @Test func resultParsesWithBinding() throws {
        let result = try KeyBindingEdit.inserting(into: original)
        let dict = try #require(
            try PropertyListSerialization.propertyList(from: Data(result.utf8), format: nil) as? [String: Any]
        )
        #expect(dict["₩"] as? [String] == ["insertText:", "`"])
        #expect(dict["^w"] as? String == "deleteWordBackward:")
    }

    @Test func newFileContents() {
        #expect(KeyBindingEdit.newFileContents == "{\n\t/* Shims: backtick */ \"₩\" = (\"insertText:\", \"`\");\n}\n")
        #expect(KeyBindingEdit.hasNoBindings(KeyBindingEdit.removing(from: KeyBindingEdit.newFileContents)))
        #expect(!KeyBindingEdit.hasNoBindings(original))
    }

    @Test func errorMessages() {
        #expect(BacktickError.unknownFormat.message == "파일 형식을 알 수 없음")
        #expect(BacktickError.conflict.message == "₩에 이미 다른 바인딩이 있음")
        #expect(BacktickError.brokenLink.message == "파일 링크가 깨져 있음")
        #expect(BacktickError.notUTF8.message == "파일이 UTF-8이 아님")
        #expect(BacktickError.permissionDenied.message == "파일에 쓸 권한이 없음")
        #expect(BacktickError.writeFailed.message == "파일을 쓰지 못함")
    }
}

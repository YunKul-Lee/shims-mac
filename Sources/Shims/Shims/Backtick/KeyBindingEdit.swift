import Foundation

/// 백틱 고정을 켜거나 끄지 못한 이유.
enum BacktickError: Error, Equatable, Sendable {
    case unknownFormat
    case conflict
    case brokenLink
    case notUTF8
    case permissionDenied
    case writeFailed

    var message: String {
        switch self {
        case .unknownFormat: "파일 형식을 알 수 없음"
        case .conflict: "₩에 이미 다른 바인딩이 있음"
        case .brokenLink: "파일 링크가 깨져 있음"
        case .notUTF8: "파일이 UTF-8이 아님"
        case .permissionDenied: "파일에 쓸 권한이 없음"
        case .writeFailed: "파일을 쓰지 못함"
        }
    }
}

/// `DefaultKeyBinding.dict` 텍스트에 표시된 한 줄을 넣고 뺀다. 파일 입출력은 하지 않는다.
///
/// 사용자 주석과 서식을 지키려고 파일을 plist로 다시 쓰지 않는다. 넣을 때는 맨 바깥 `{` 바로 뒤에
/// 줄바꿈과 표시된 줄을 끼우고, 뺄 때는 그 줄바꿈과 줄을 함께 지우므로 원래 바이트로 돌아온다.
/// docs/specs/backtick.md "파일 병합 규칙"
enum KeyBindingEdit {
    static let marker = "/* Shims: backtick */"
    static let statement = marker + " \"₩\" = (\"insertText:\", \"`\");"
    static let markedLine = "\t" + statement
    static let newFileContents = "{\n" + markedLine + "\n}\n"

    /// 앞의 줄바꿈(있으면)과 들여쓰기를 포함한 표시된 줄
    private static let markedLinePattern = try! NSRegularExpression(
        pattern: "(\\r?\\n)?[ \\t]*" + NSRegularExpression.escapedPattern(for: statement)
    )

    static func containsMarkedLine(_ text: String) -> Bool {
        markedLinePattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    static func inserting(into text: String) throws(BacktickError) -> String {
        if containsMarkedLine(text) { return text }
        guard let dict = parse(text) else { throw .unknownFormat }
        guard dict["₩"] == nil else { throw .conflict }
        guard let brace = outerBrace(in: text) else { throw .unknownFormat }
        let newline = text.contains("\r\n") ? "\r\n" : "\n"
        var result = text
        result.insert(contentsOf: newline + markedLine, at: text.index(after: brace))
        guard let check = parse(result), check["₩"] as? [String] == ["insertText:", "`"] else {
            throw .unknownFormat
        }
        return result
    }

    static func removing(from text: String) -> String {
        markedLinePattern.stringByReplacingMatches(
            in: text, range: NSRange(text.startIndex..., in: text), withTemplate: ""
        )
    }

    /// 바인딩이 하나도 없는 사전이면 true. 읽을 수 없으면 false.
    static func hasNoBindings(_ text: String) -> Bool {
        parse(text)?.isEmpty ?? false
    }

    private static func parse(_ text: String) -> [String: Any]? {
        guard !text.isEmpty else { return nil }
        return (try? PropertyListSerialization.propertyList(from: Data(text.utf8), format: nil)) as? [String: Any]
    }

    /// 공백과 주석을 건너뛴 첫 글자가 `{`이면 그 위치.
    private static func outerBrace(in text: String) -> String.Index? {
        var i = text.startIndex
        while i < text.endIndex {
            let rest = text[i...]
            if rest.hasPrefix("/*") {
                guard let end = rest.range(of: "*/") else { return nil }
                i = end.upperBound
            } else if rest.hasPrefix("//") {
                guard let end = rest.firstIndex(where: \.isNewline) else { return nil }
                i = end
            } else if text[i].isWhitespace {
                i = text.index(after: i)
            } else {
                return text[i] == "{" ? i : nil
            }
        }
        return nil
    }
}

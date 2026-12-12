//
//  DiffModel.swift
//  Git Hub Desktop
//

import Foundation

enum DiffLineType: Equatable {
    case added
    case removed
    case context
    case hunkHeader
    case fileHeader
}

struct DiffLine: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let type: DiffLineType
    let oldLineNumber: Int?
    let newLineNumber: Int?
}

struct FileDiff: Equatable {
    let lines: [DiffLine]
    let isNewFile: Bool
    let isDeletedFile: Bool
    let isBinary: Bool
}

extension FileDiff {
    init(pullRequestPatch: String, status: String) {
        let header = /@@ -(\d+)(?:,\d+)? \+(\d+)(?:,\d+)? @@/
        var lines: [DiffLine] = []
        var oldLine: Int?
        var newLine: Int?

        for text in pullRequestPatch.components(separatedBy: "\n") {
            if let range = text.firstMatch(of: header), range.range.lowerBound == text.startIndex {
                oldLine = Int(range.1)
                newLine = Int(range.2)
                lines.append(DiffLine(text: text, type: .hunkHeader, oldLineNumber: nil, newLineNumber: nil))
                continue
            }
            guard let old = oldLine, let new = newLine else { continue }

            switch text.first {
            case "+":
                lines.append(DiffLine(text: text, type: .added, oldLineNumber: nil, newLineNumber: new))
                newLine = new + 1
            case "-":
                lines.append(DiffLine(text: text, type: .removed, oldLineNumber: old, newLineNumber: nil))
                oldLine = old + 1
            case " ":
                lines.append(DiffLine(text: text, type: .context, oldLineNumber: old, newLineNumber: new))
                oldLine = old + 1
                newLine = new + 1
            case "\\":
                lines.append(DiffLine(text: text, type: .context, oldLineNumber: nil, newLineNumber: nil))
            default: break
            }
        }

        self.init(lines: lines, isNewFile: status == "added", isDeletedFile: status == "removed", isBinary: false)
    }
}

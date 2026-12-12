//
//  DiffRendererView.swift
//  Git Hub Desktop
//

import SwiftUI
import Highlighter
import QuickLookUI

struct DiffRendererView: View {
    enum Presentation {
        case card
        case workspace
    }

    let diff: FileDiff
    let file: ChangedFile
    var previewURL: URL? = nil
    var presentation: Presentation = .card
    var prefersTextPatch = false
    var lineAction: ((DiffLine) -> (() -> Void)?)?

    private var shouldShowQuickLook: Bool {
        if prefersTextPatch && !diff.lines.isEmpty { return false }
        return Self.shouldUseQuickLook(diff: diff, file: file)
    }

    private static let previewableExtensions: Set<String> = [
        "png", "jpg", "jpeg", "gif", "heic", "heif", "tif", "tiff", "bmp", "ico", "webp", "svg", "icns",
        "mov", "mp4", "m4v", "avi", "mkv", "webm", "mpg", "mpeg", "3gp",
        "mp3", "m4a", "wav", "aiff", "aif", "flac", "ogg",
        "pdf", "rtf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "pages", "numbers", "key"
    ]

    static func shouldUseQuickLook(diff: FileDiff, file: ChangedFile) -> Bool {
        let ext = ((file.path as NSString).pathExtension).lowercased()
        return diff.isBinary || diff.lines.isEmpty || previewableExtensions.contains(ext)
    }
    
    var language: String {
        let path = file.path as NSString
        let ext = path.pathExtension.lowercased()
        return ext.isEmpty ? "plaintext" : ext
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if presentation == .card {
                HStack {
                    HStack(spacing: 8) {
                        RepositoryFileIcon(path: file.path)
                        Text(file.path)
                            .appFont(.headline)
                    }
                    .padding()
                    Spacer()
                    if diff.isNewFile {
                        Text("New File")
                            .appFont(.caption)
                            .padding(4)
                            .background(Color.green.opacity(0.2))
                            .cornerRadius(4)
                            .padding(.trailing)
                    }
                    if diff.isDeletedFile {
                        Text("Deleted File")
                            .appFont(.caption)
                            .padding(4)
                            .background(Color.red.opacity(0.2))
                            .cornerRadius(4)
                            .padding(.trailing)
                    }
                }
                .background(Color(NSColor.windowBackgroundColor))

                Divider()
            }
            
            if shouldShowQuickLook, let previewURL, FileManager.default.fileExists(atPath: previewURL.path) {
                QuickLookFilePreview(url: previewURL)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if shouldShowQuickLook {
                ContentUnavailableView(
                    "Preview Unavailable",
                    systemImage: "doc.questionmark",
                    description: Text("This file is binary or uses a format that cannot be shown as a text diff.")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { geometry in
                    ScrollView(showsIndicators: true) {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            let lines = diff.lines.filter { $0.type != .fileHeader }
                            ForEach(lines) { line in
                                HStack(spacing: 0) {
                                    DiffLineView(
                                        line: line,
                                        language: language,
                                        showsChangeMarker: presentation == .workspace
                                    )
                                    if let action = lineAction?(line) {
                                        let location = line.newLineNumber.map { "new line \($0)" }
                                            ?? line.oldLineNumber.map { "original line \($0)" } ?? "line"
                                        Button("Comment on \(location)", systemImage: "text.bubble", action: action)
                                            .labelStyle(.iconOnly)
                                            .buttonStyle(.bordered)
                                            .frame(minWidth: 28, minHeight: 24)
                                            .help("Comment on \(location)")
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 8)
                        .frame(minWidth: geometry.size.width, minHeight: geometry.size.height, alignment: .topLeading)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(NSColor.textBackgroundColor))
        .clipShape(.rect(cornerRadius: presentation == .card ? 8 : 0))
        .overlay {
            if presentation == .card {
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
            }
        }
    }
}

private struct QuickLookFilePreview: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal)!
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ view: QLPreviewView, context: Context) {
        view.previewItem = url as NSURL
    }
}

class SyntaxHighlighter {
    static let shared = SyntaxHighlighter()
    let highlighter: Highlighter?
    
    private init() {
        self.highlighter = Highlighter()
    }
}

struct DiffLineView: View {
    let line: DiffLine
    let language: String
    var showsChangeMarker = false
    
    @Environment(\.colorScheme) var colorScheme
    @AppStorage("appFontFamily") var appFontFamily = "System"
    
    // Asynchronous highlighting state
    @State private var highlightedString: AttributedString?
    
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            // Line numbers
            HStack(spacing: 0) {
                Text(line.oldLineNumber.map { String($0) } ?? "")
                    .frame(width: 40, alignment: .trailing)
                    .padding(.trailing, 8)
                    .foregroundColor(.secondary)
                
                Text(line.newLineNumber.map { String($0) } ?? "")
                    .frame(width: 40, alignment: .trailing)
                    .padding(.trailing, 8)
                    .foregroundColor(.secondary)

                if showsChangeMarker {
                    changeMarker
                        .fontWeight(.semibold)
                        .frame(width: 16)
                }
            }
            .appFont(.caption, design: .monospaced)
            .background(Color(NSColor.windowBackgroundColor).opacity(0.5))
            
            // Code
            Group {
                if let attrStr = highlightedString {
                    Text(attrStr)
                } else {
                    Text(line.text)
                        .foregroundColor(textColor(for: line.type))
                }
            }
            .appFont(.subheadline, design: .monospaced)
            .textSelection(.enabled)
            .padding(.leading, 8)
            .padding(.vertical, 1)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(backgroundColor(for: line.type))
        }
        .task(id: line.id) {
            await highlightText()
        }
    }

    @ViewBuilder
    private var changeMarker: some View {
        switch line.type {
        case .added:
            Text("+").accessibilityLabel("Added line")
        case .removed:
            Text("−").accessibilityLabel("Removed line")
        default:
            Text(" ").accessibilityHidden(true)
        }
    }
    
    private func highlightText() async {
        guard line.type == .added || line.type == .removed || line.type == .context else {
            return
        }
        
        let rawText = line.text
        if rawText.isEmpty { return }
        
        // Strip the first character (+, -, or space) for highlighting
        let firstChar = rawText.first!
        let codeToHighlight = String(rawText.dropFirst())
        
        // Pick a theme based on color scheme
        let theme = colorScheme == .dark ? "atom-one-dark" : "xcode"
        
        if let highlighter = SyntaxHighlighter.shared.highlighter {
            _ = highlighter.setTheme(theme)
            if let result = highlighter.highlight(codeToHighlight, as: language) {
                var finalString = AttributedString(String(firstChar))
                
                var highlighted = AttributedString(result)
                // Adjust font size since highlighter might set its own
                if appFontFamily == "System" || appFontFamily.isEmpty {
                    highlighted.font = .system(size: 13, design: .monospaced)
                } else {
                    highlighted.font = .custom(appFontFamily, size: 13)
                }
                
                // Append the highlighted code to the prefix
                finalString.append(highlighted)
                
                self.highlightedString = finalString
                return
            }
        }
        
        // Fallback
        var fallbackStr = AttributedString(rawText)
        if appFontFamily == "System" || appFontFamily.isEmpty {
            fallbackStr.font = .system(size: 13, design: .monospaced)
        } else {
            fallbackStr.font = .custom(appFontFamily, size: 13)
        }
        self.highlightedString = fallbackStr
    }
    
    private func backgroundColor(for type: DiffLineType) -> Color {
        switch type {
        case .added: return Color.green.opacity(0.15)
        case .removed: return Color.red.opacity(0.15)
        case .hunkHeader: return Color.blue.opacity(0.1)
        case .fileHeader: return Color.gray.opacity(0.1)
        case .context: return Color.clear
        }
    }
    
    private func textColor(for type: DiffLineType) -> Color {
        switch type {
        case .hunkHeader: return .blue
        case .fileHeader: return .secondary
        default: return .primary
        }
    }
}

#Preview {
    VStack(spacing: 0) {
        DiffLineView(line: DiffLine(text: "@@ -1,3 +1,4 @@", type: .hunkHeader, oldLineNumber: nil, newLineNumber: nil), language: "swift")
        DiffLineView(line: DiffLine(text: " struct DiffLineView: View {", type: .context, oldLineNumber: 1, newLineNumber: 1), language: "swift")
        DiffLineView(line: DiffLine(text: "     let line: DiffLine", type: .context, oldLineNumber: 2, newLineNumber: 2), language: "swift")
        DiffLineView(line: DiffLine(text: "-    var body: some View {", type: .removed, oldLineNumber: 3, newLineNumber: nil), language: "swift")
        DiffLineView(line: DiffLine(text: "+    var body: some View {", type: .added, oldLineNumber: nil, newLineNumber: 3), language: "swift")
        DiffLineView(line: DiffLine(text: "+        // Added line here", type: .added, oldLineNumber: nil, newLineNumber: 4), language: "swift")
        DiffLineView(line: DiffLine(text: "         HStack(alignment: .top, spacing: 0) {", type: .context, oldLineNumber: 4, newLineNumber: 5), language: "swift")
    }
    .padding()
}

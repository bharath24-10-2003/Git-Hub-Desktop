import SwiftUI
import Highlighter

struct RepositorySourcePreview: View {
    private static let lineLimit = 5_000
    private let filename: String?
    private let text: String
    private let lineNumbers: String
    private let truncated: Bool

    @Environment(\.colorScheme) private var colorScheme
    @State private var highlighted: (scheme: ColorScheme, text: AttributedString)?

    init(source: String, filename: String?) {
        let lines = source.split(maxSplits: Self.lineLimit, omittingEmptySubsequences: false, whereSeparator: \.isNewline)
        let visible = lines.prefix(Self.lineLimit)
        self.filename = filename
        text = visible.joined(separator: "\n")
        lineNumbers = (1...visible.count).map(String.init).joined(separator: "\n")
        truncated = lines.count > Self.lineLimit
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if truncated {
                Text("Showing the first \(Self.lineLimit.formatted()) lines. Open the file on GitHub to see the rest.")
                    .appFont(.callout)
                    .foregroundStyle(.secondary)
                    .padding(10)
                Divider()
            }
            ScrollView([.vertical, .horizontal]) {
                HStack(alignment: .top, spacing: 0) {
                    Text(verbatim: lineNumbers)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .accessibilityHidden(true)
                    Divider()
                    Group {
                        if let highlighted, highlighted.scheme == colorScheme {
                            Text(highlighted.text)
                        } else {
                            Text(verbatim: text)
                        }
                    }
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
                }
                .font(.system(size: 13, design: .monospaced))
                .lineSpacing(4)
                .fixedSize(horizontal: true, vertical: true)
                .padding(.vertical, 10)
            }
            .background(Color(nsColor: .textBackgroundColor))
        }
        .task(id: colorScheme) {
            guard let filename else { return }
            let scheme = colorScheme
            let theme = scheme == .dark ? "github-dark" : "xcode"
            let result = await RepositorySourceHighlighter.shared.highlight(text, filename: filename, theme: theme)
            guard !Task.isCancelled else { return }
            highlighted = result.map { (scheme, $0) }
        }
    }
}

// Keep the package's synchronous tokenizer and mutable theme off the UI actor.
private actor RepositorySourceHighlighter {
    static let shared = RepositorySourceHighlighter()

    private lazy var highlighter = Highlighter()
    private lazy var supportedLanguages = Set(highlighter?.supportedLanguages() ?? [])

    private static let filenames = [
        "cmakelists.txt": "cmake", "containerfile": "dockerfile", "dockerfile": "dockerfile",
        "gemfile": "ruby", "gnumakefile": "makefile", "makefile": "makefile", "package.resolved": "json",
        "podfile": "ruby", "rakefile": "ruby"
    ]

    private static let extensions = [
        "cc": "cpp", "cxx": "cpp", "hpp": "cpp", "h": "c", "cs": "csharp", "html": "xml", "htm": "xml",
        "js": "javascript", "jsx": "javascript", "mjs": "javascript", "cjs": "javascript", "jsonc": "json",
        "kt": "kotlin", "kts": "kotlin", "m": "objectivec", "mm": "objectivec", "md": "markdown",
        "php": "php", "ps1": "powershell", "py": "python", "rb": "ruby", "rs": "rust", "sh": "bash",
        "storyboard": "xml", "svg": "xml", "ts": "typescript", "tsx": "typescript", "xib": "xml",
        "xcscheme": "xml", "xcworkspacedata": "xml", "yml": "yaml", "zsh": "bash"
    ]

    func highlight(_ source: String, filename: String, theme: String) -> AttributedString? {
        guard !Task.isCancelled else { return nil }
        let filename = filename.lowercased()
        let fileExtension = (filename as NSString).pathExtension
        let language = Self.filenames[filename] ?? Self.extensions[fileExtension] ?? fileExtension
        guard !language.isEmpty, supportedLanguages.contains(language), let highlighter else { return nil }
        if highlighter.theme.name != theme, !highlighter.setTheme(theme) { return nil }

        highlighter.ignoreIllegals = true
        // Highlight the whole visible excerpt so that multiline syntax carries across lines.
        guard let rendered = highlighter.highlight(source, as: language), rendered.string == source else { return nil }
        let colors = NSMutableAttributedString(attributedString: rendered)
        let range = NSRange(location: 0, length: colors.length)
        colors.removeAttribute(.font, range: range)
        colors.removeAttribute(.backgroundColor, range: range)
        colors.removeAttribute(.paragraphStyle, range: range)
        return AttributedString(colors)
    }
}

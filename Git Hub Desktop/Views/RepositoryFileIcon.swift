import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct RepositoryFileIcon: View {
    private enum Kind {
        case file, folder, symlink, submodule
    }

    private let path: String
    private let kind: Kind
    private let isSelected: Bool

    private enum Icon {
        case symbol(String, Color)
        case fileType(UTType)
    }

    private static let systemIcons = NSCache<NSString, NSImage>()

    init(path: String, isSelected: Bool = false) {
        self.path = path
        self.isSelected = isSelected
        kind = .file
    }

    init(entry: GitHubRepositoryService.Directory.Entry, isSelected: Bool) {
        path = entry.path
        self.isSelected = isSelected
        if entry.isSymlink {
            kind = .symlink
        } else if entry.isSubmodule {
            kind = .submodule
        } else {
            kind = entry.isFolder ? .folder : .file
        }
    }

    var body: some View {
        Group {
            switch icon {
            case .symbol(let name, let color):
                Image(systemName: name)
                    .foregroundStyle(isSelected ? Color.secondary : color)
            case .fileType(let type):
                Image(nsImage: Self.systemIcon(for: type))
                    .resizable()
                    .scaledToFit()
            }
        }
        .frame(width: 17, height: 17)
        .accessibilityHidden(true)
    }

    private var icon: Icon {
        let name = (path as NSString).lastPathComponent.lowercased()
        let fileExtension = (name as NSString).pathExtension

        switch kind {
        case .symlink: return .symbol("link", .secondary)
        case .submodule: return .symbol("arrow.triangle.branch", .secondary)
        case .folder:
            switch fileExtension {
            case "xcodeproj": return .symbol("hammer", .accentColor)
            case "xcworkspace": return .symbol("square.stack", .accentColor)
            case "xcassets": return .symbol("photo.on.rectangle", .purple)
            case "docc": return .symbol("book.closed", .accentColor)
            default: return .symbol("folder", .accentColor)
            }
        case .file: break
        }

        if name.hasPrefix(".env.") { return .symbol("gearshape", .teal) }
        if name.hasPrefix("dockerfile.") || name.hasPrefix("containerfile.") { return .symbol("shippingbox", .teal) }

        switch name {
        case "dockerfile", "containerfile", ".dockerignore": return .symbol("shippingbox", .teal)
        case "makefile", "gnumakefile", "cmakelists.txt", "justfile": return .symbol("hammer", .orange)
        case "readme", "changelog", "contributing": return .symbol("doc.richtext", .accentColor)
        case "license", "license.txt", "license.md", "copying": return .symbol("doc.text", .secondary)
        case ".gitignore", ".gitattributes", ".gitmodules", ".gitconfig", "codeowners":
            return .symbol("arrow.triangle.branch", .orange)
        case ".editorconfig", ".env": return .symbol("gearshape", .teal)
        case "package.resolved", "package-lock.json", "npm-shrinkwrap.json": return .symbol("lock", .secondary)
        default: break
        }

        // Use legible symbols for common repository formats and resolve other types through macOS.
        switch fileExtension {
        case "swift": return .symbol("swift", .orange)
        case "md", "markdown", "mdown": return .symbol("doc.richtext", .accentColor)
        case "json", "jsonc", "json5": return .symbol("curlybraces", .purple)
        case "yaml", "yml", "toml", "ini", "cfg", "conf", "xcconfig": return .symbol("gearshape", .teal)
        case "cmake": return .symbol("hammer", .orange)
        case "lock": return .symbol("lock", .secondary)
        case "ts", "tsx", "mts", "cts": return .symbol("chevron.left.forwardslash.chevron.right", .blue)
        case "js", "jsx", "mjs", "cjs": return .symbol("chevron.left.forwardslash.chevron.right", .yellow)
        case "sh", "bash", "zsh", "fish", "ps1": return .symbol("terminal", .green)
        case "html", "htm": return .symbol("globe", .orange)
        case "css", "scss", "sass", "less": return .symbol("paintbrush", .pink)
        default: break
        }

        if !fileExtension.isEmpty, let type = UTType(filenameExtension: fileExtension), !type.isDynamic {
            return .fileType(type)
        }

        switch fileExtension {
        case "go", "rs", "kt", "kts", "cs", "dart", "lua", "vue", "svelte", "zig":
            return .symbol("chevron.left.forwardslash.chevron.right", .teal)
        case "woff", "woff2": return .symbol("textformat", .secondary)
        default: return .symbol("doc", .secondary)
        }
    }

    private static func systemIcon(for type: UTType) -> NSImage {
        let key = type.identifier as NSString
        if let cached = systemIcons.object(forKey: key) { return cached }

        let icon = NSWorkspace.shared.icon(for: type)
        systemIcons.setObject(icon, forKey: key)
        return icon
    }
}

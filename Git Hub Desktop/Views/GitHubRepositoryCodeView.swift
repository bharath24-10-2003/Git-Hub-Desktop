import SwiftUI

struct GitHubRepositoryCodeView: View {
    let repository: GitHubRepositorySummary
    let defaultBranch: String?
    let isActive: Bool

    private typealias Branch = GitHubRepositoryService.Branch
    private typealias Directory = GitHubRepositoryService.Directory
    private typealias Entry = Directory.Entry
    private typealias Preview = GitHubRepositoryService.FilePreview

    @State private var branch: Branch?
    @State private var branchOptions: Result<[Branch], Error>?
    @State private var defaultBranchAttempt = UUID()
    @State private var defaultBranchError: String?
    @State private var checkedDefaultBranch = false
    @State private var showsBranches = false

    @State private var directory: Result<Directory, Error>?
    @State private var directoryAttempt = UUID()
    @State private var expandedFolders: Set<String> = []
    @State private var folderContents: [String: Result<Directory, Error>] = [:]
    @State private var selection: TreeItem?
    @State private var scrollTarget: String?
    @State private var preview: (request: PreviewRequest, result: Result<Preview, Error>)?
    @State private var previewAttempt = UUID()
    @State private var showsCompactPreview = false
    @FocusState private var fileListFocused: Bool

    private let service = GitHubRepositoryService()

    private struct PreviewRequest: Equatable {
        let file: Entry
        let attempt: UUID
    }

    private struct TreeItem: Hashable, Identifiable {
        let entry: Entry
        let ancestors: [String]

        var components: [String] { ancestors + [entry.path] }
        var id: String { components.joined(separator: "/") }
        var parentID: String { ancestors.joined(separator: "/") }
    }

    private var visibleItems: [TreeItem] {
        var items: [TreeItem] = []
        func append(_ entries: [Entry], under ancestors: [String]) {
            for entry in entries {
                let item = TreeItem(entry: entry, ancestors: ancestors)
                items.append(item)
                if expandedFolders.contains(item.id), case .success(let folder) = folderContents[entry.sha] {
                    append(folder.entries, under: item.components)
                }
            }
        }
        if case .success(let root) = directory { append(root.entries, under: []) }
        return items
    }

    private var previewRequest: PreviewRequest? {
        guard let file = selection?.entry, !file.isFolder else { return nil }
        return PreviewRequest(file: file, attempt: previewAttempt)
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            if branch != nil {
                directoryBrowser
            } else if let defaultBranchError {
                unavailable("Couldn’t Load the Default Branch", icon: "exclamationmark.triangle", message: defaultBranchError) {
                    defaultBranchAttempt = UUID()
                }
            } else if checkedDefaultBranch {
                ContentUnavailableView("No Files on the Default Branch", systemImage: "folder", description: Text("Choose another branch to browse its files."))
            } else {
                progress("Loading default branch…")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: defaultBranchAttempt) { await loadDefaultBranch() }
        .task(id: directoryAttempt) { await loadDirectory() }
        .task(id: previewRequest) { [request = previewRequest] in
            guard let request, preview?.request != request else { return }
            // Arrow-key repeats should fetch the file the user stops on.
            try? await Task.sleep(for: .milliseconds(120))
            guard !Task.isCancelled else { return }
            await loadPreview(request)
        }
    }

    private var toolbar: some View {
        HStack(spacing: 12) {
            Button {
                showsBranches.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.triangle.branch")
                    Text(branch?.name ?? defaultBranch ?? "Choose Branch")
                        .appFont(.callout, design: .monospaced)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 215)
                    Image(systemName: "chevron.down").imageScale(.small)
                }
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("Branch")
            .accessibilityValue(branch?.name ?? defaultBranch ?? "None")
            .help("Switch branch")
            .popover(isPresented: $showsBranches, arrowEdge: .bottom) {
                RepositoryBranchPicker(
                    repository: repository, defaultBranch: defaultBranch,
                    currentBranch: branch?.name ?? defaultBranch, options: $branchOptions
                ) { chosen in
                    showsBranches = false
                    selectBranch(chosen)
                }
            }

            breadcrumbs

            if let url = githubURL() {
                Link(destination: url) { Image(systemName: "arrow.up.right") }
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Open Folder on GitHub")
                    .help("Open folder on GitHub")
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .background(Color.primary.opacity(0.035))
    }

    private var breadcrumbs: some View {
        let path = selection?.components ?? []
        return ScrollView(.horizontal) {
            HStack(spacing: 8) {
                if path.isEmpty {
                    Text(repository.name).appFont(.callout, weight: .semibold)
                } else {
                    Button(repository.name, systemImage: "house") { selectBreadcrumb(depth: 0) }
                        .buttonStyle(.plain)
                    ForEach(path.indices, id: \.self) { index in
                        Image(systemName: "chevron.right").imageScale(.small).foregroundStyle(.tertiary)
                            .accessibilityHidden(true)
                        if index == path.count - 1 {
                            Text(path[index]).fontWeight(.semibold)
                        } else {
                            Button(path[index]) { selectBreadcrumb(depth: index + 1) }.buttonStyle(.plain)
                        }
                    }
                }
            }
            .appFont(.callout)
            .fixedSize(horizontal: true, vertical: false)
        }
        .defaultScrollAnchor(.trailing, for: .sizeChanges)
        .scrollIndicators(.never)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityLabel("Folder Path")
    }

    @ViewBuilder
    private var directoryBrowser: some View {
        switch directory {
        case nil:
            progress("Loading files…")
        case .failure(let error):
            unavailable("Couldn’t Load Files", icon: "exclamationmark.triangle", message: error.localizedDescription) {
                reloadDirectory()
            }
        case .success(let directory):
            VStack(spacing: 0) {
                if directory.truncated {
                    Label("GitHub returned part of this folder. Open it on GitHub to see all files.", systemImage: "info.circle")
                        .appFont(.callout)
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .frame(maxWidth: .infinity)
                }
                GeometryReader { geometry in
                    if directory.entries.isEmpty {
                        ContentUnavailableView("No Files", systemImage: "folder")
                    } else if geometry.size.width >= 670 {
                        HSplitView {
                            fileList(compact: false)
                                .frame(minWidth: 190, idealWidth: 260, maxWidth: 400, maxHeight: .infinity)
                            fileDetail(compact: false)
                                .frame(minWidth: 290, maxWidth: .infinity, maxHeight: .infinity)
                        }
                        .frame(width: geometry.size.width, height: geometry.size.height)
                    } else if showsCompactPreview, selection?.entry.isFolder == false {
                        fileDetail(compact: true)
                    } else {
                        fileList(compact: true)
                    }
                }
            }
        }
    }

    private func fileList(compact: Bool) -> some View {
        let items = visibleItems
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("Files").appFont(.headline).accessibilityAddTraits(.isHeader)
                Spacer()
                if compact, let selection {
                    Button(activationTitle(for: selection)) { activate(selection) }
                        .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            Divider()

            ScrollViewReader { proxy in
                List(selection: $selection) {
                    ForEach(items) { item in
                        fileRow(item)
                            .tag(item)
                            .id(item.id)
                            .listRowSeparator(.hidden)
                        if expandedFolders.contains(item.id) {
                            folderStatus(for: item)
                        }
                    }
                }
                .listStyle(.inset)
                .accessibilityLabel("Repository Files")
                .focused($fileListFocused)
                .task(id: isActive) { if isActive, !showsBranches { fileListFocused = true } }
                .onChange(of: scrollTarget, initial: true) {
                    guard let scrollTarget else { return }
                    proxy.scrollTo(scrollTarget)
                    self.scrollTarget = nil
                }
                .onKeyPress(keys: [.return, .rightArrow, .leftArrow]) { event in
                    handleTreeKey(event.key, items: items)
                }
                .contextMenu(forSelectionType: TreeItem.self) { selection in
                    if let item = selection.first, selection.count == 1 {
                        if item.entry.isFolder || compact {
                            Button(activationTitle(for: item)) { activate(item) }
                        }
                        if let url = githubURL(for: item) { Link("Open on GitHub", destination: url) }
                    }
                } primaryAction: { selection in
                    if let item = selection.first, selection.count == 1 { activate(item) }
                }
            }
        }
    }

    private func fileRow(_ item: TreeItem) -> some View {
        let entry = item.entry
        let expanded = expandedFolders.contains(item.id)
        return HStack(spacing: 6) {
            if entry.isFolder {
                Button { toggleFolder(item) } label: {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 18, height: 20)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(expanded ? "Collapse \(entry.path)" : "Expand \(entry.path)")
            } else {
                Color.clear.frame(width: 18, height: 1).accessibilityHidden(true)
            }
            Image(systemName: icon(for: entry))
                .foregroundStyle(rowIconColor(for: item))
                .frame(width: 17)
                .accessibilityHidden(true)
            Text(entry.path).appFont(.callout, weight: entry.isFolder ? .semibold : nil)
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityLabel(entry.isFolder ? "\(entry.path), folder" : entry.path)
            Spacer(minLength: 0)
        }
        .padding(.leading, indentation(at: item.ancestors.count))
        .padding(.vertical, 1)
        .contentShape(Rectangle())
        .help(item.id)
    }

    @ViewBuilder
    private func folderStatus(for item: TreeItem) -> some View {
        switch folderContents[item.entry.sha] {
        case nil:
            statusRow(for: item) {
                ProgressView("Loading…").controlSize(.small)
                    .task { await loadFolder(item) }
            }
        case .failure(let error):
            statusRow(for: item) {
                Button("Retry loading folder", systemImage: "arrow.clockwise") {
                    folderContents[item.entry.sha] = nil
                }
                .buttonStyle(.borderless)
                .help(error.localizedDescription)
                .accessibilityHint(error.localizedDescription)
            }
        case .success(let folder) where folder.truncated:
            statusRow(for: item) {
                if let url = githubURL(for: item) { Link("Open full folder on GitHub", destination: url) }
            }
        case .success(let folder) where folder.entries.isEmpty:
            statusRow(for: item) { Text("Empty folder").foregroundStyle(.secondary) }
        case .success:
            EmptyView()
        }
    }

    private func statusRow<Content: View>(for item: TreeItem, @ViewBuilder content: () -> Content) -> some View {
        content()
            .appFont(.caption)
            .padding(.leading, indentation(at: item.ancestors.count + 1) + 24)
            .listRowSeparator(.hidden)
            .selectionDisabled()
    }

    private func indentation(at depth: Int) -> CGFloat { CGFloat(min(depth, 8)) * 13 }

    @ViewBuilder
    private func fileDetail(compact: Bool) -> some View {
        if let selection, selection.entry.isFolder {
            ContentUnavailableView {
                Label(selection.entry.path, systemImage: "folder")
            } actions: {
                Button(activationTitle(for: selection)) { activate(selection) }
                    .buttonStyle(.bordered)
            }
        } else if let selection {
            let file = selection.entry
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    if compact {
                        Button("Back to Files", systemImage: "chevron.left") { showsCompactPreview = false }
                            .labelStyle(.iconOnly)
                            .buttonStyle(.bordered)
                            .help("Back to files")
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(file.path)
                            .appFont(.headline)
                            .lineLimit(2)
                            .truncationMode(.middle)
                            .textSelection(.enabled)
                            .accessibilityAddTraits(.isHeader)
                            .id(selection.id)
                        if file.isSymlink {
                            Text("Symbolic link target").appFont(.caption).foregroundStyle(.secondary)
                        } else if let size = file.size {
                            Text(size.formatted(.byteCount(style: .file))).appFont(.caption).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 6)
                    if let url = githubURL(for: selection) {
                        Link("Open on GitHub", destination: url).buttonStyle(.bordered).fixedSize()
                    }
                }
                .padding(12)
                Divider()
                filePreview.id(selection.id)
            }
        } else {
            ContentUnavailableView("Select a File", systemImage: "doc.text")
        }
    }

    @ViewBuilder
    private var filePreview: some View {
        if let preview, preview.request == previewRequest {
            switch preview.result {
            case .success(.text(let source)) where source.isEmpty:
                ContentUnavailableView("Empty File", systemImage: "doc")
            case .success(.text(let source)):
                let file = preview.request.file
                RepositorySourcePreview(source: source, filename: file.isSymlink ? nil : file.path)
            case .success(.unavailable(let reason)):
                ContentUnavailableView("Preview Unavailable", systemImage: "doc", description: Text(reason))
            case .failure(let error):
                unavailable("Couldn’t Load Preview", icon: "exclamationmark.triangle", message: error.localizedDescription) {
                    previewAttempt = UUID()
                }
            }
        } else {
            progress("Loading preview…")
        }
    }

    private func progress(_ title: String) -> some View {
        ProgressView(title).controlSize(.small).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func unavailable(_ title: String, icon: String, message: String, retry: @escaping () -> Void) -> some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(message)
        } actions: {
            Button("Try Again", action: retry).buttonStyle(.bordered)
        }
    }

    private func icon(for entry: Entry) -> String {
        if entry.isFolder { return "folder" }
        if entry.isSymlink { return "link" }
        if entry.isSubmodule { return "arrow.triangle.branch" }
        if isSwiftFile(entry) { return "swift" }
        return "doc"
    }

    private func rowIconColor(for item: TreeItem) -> Color {
        if selection == item { return .secondary }
        if item.entry.isFolder { return .accentColor }
        if isSwiftFile(item.entry) { return .orange }
        return .secondary
    }

    private func isSwiftFile(_ entry: Entry) -> Bool {
        (entry.path as NSString).pathExtension.lowercased() == "swift"
    }

    private func githubURL(for item: TreeItem? = nil) -> URL? {
        guard let branch else { return nil }
        let kind = item?.entry.isFolder == false && item?.entry.isSubmodule == false ? "blob" : "tree"
        let currentFolder = selection?.entry.isFolder == true ? selection?.components : selection?.ancestors
        let path = [kind, branch.commit.sha] + (item?.components ?? currentFolder ?? [])
        return path.reduce(repository.webURL) { $0.appending(component: $1) }
    }

    private func activationTitle(for item: TreeItem) -> String {
        if !item.entry.isFolder { return "Preview File" }
        return expandedFolders.contains(item.id) ? "Collapse Folder" : "Expand Folder"
    }

    private func activate(_ item: TreeItem) {
        if item.entry.isFolder {
            toggleFolder(item)
        } else {
            selection = item
            showsCompactPreview = true
        }
    }

    private func toggleFolder(_ item: TreeItem) {
        if expandedFolders.remove(item.id) == nil {
            expandedFolders.insert(item.id)
        } else if selection?.ancestors.starts(with: item.components) == true {
            selectInTree(item)
        }
    }

    private func selectInTree(_ item: TreeItem?, scrollToRoot firstItem: TreeItem? = nil) {
        selection = item
        showsCompactPreview = false
        scrollTarget = item?.id ?? firstItem?.id
    }

    private func selectBreadcrumb(depth: Int) {
        let items = visibleItems
        if depth == 0 {
            selectInTree(nil, scrollToRoot: items.first)
        } else if let selection {
            let id = selection.components.prefix(depth).joined(separator: "/")
            if let folder = items.first(where: { $0.id == id }) { selectInTree(folder) }
        }
        fileListFocused = true
    }

    private func handleTreeKey(_ key: KeyEquivalent, items: [TreeItem]) -> KeyPress.Result {
        guard let selection else { return .ignored }
        switch key {
        case .leftArrow:
            if expandedFolders.contains(selection.id) {
                toggleFolder(selection)
            } else if let parent = items.first(where: { $0.id == selection.parentID }) {
                selectInTree(parent)
            } else {
                return .ignored
            }
        case .rightArrow:
            if expandedFolders.contains(selection.id) {
                if let child = items.first(where: { $0.parentID == selection.id }) { selectInTree(child) }
            } else {
                activate(selection)
            }
        default:
            activate(selection)
        }
        return .handled
    }

    private func selectBranch(_ chosen: Branch) {
        guard chosen != branch else { return }
        branch = chosen
        expandedFolders = []
        folderContents = [:]
        reloadDirectory()
    }

    private func reloadDirectory() {
        directory = nil
        selection = nil
        scrollTarget = nil
        preview = nil
        showsCompactPreview = false
        directoryAttempt = UUID()
    }

    private func loadDefaultBranch() async {
        guard branch == nil else { return }
        defaultBranchError = nil
        defer { if !Task.isCancelled { checkedDefaultBranch = true } }
        guard let defaultBranch, !defaultBranch.isEmpty else { return }
        do {
            let resolved = try await service.branch(named: defaultBranch, in: repository)
            guard !Task.isCancelled, branch == nil, let resolved else { return }
            selectBranch(resolved)
        } catch {
            if !Task.isCancelled { defaultBranchError = error.localizedDescription }
        }
    }

    private func loadDirectory() async {
        guard let sha = branch?.commit.sha else { return }
        let attempt = directoryAttempt
        do {
            let loaded = try await service.directory(at: sha, in: repository)
            if !Task.isCancelled, attempt == directoryAttempt { directory = .success(loaded) }
        } catch {
            if !Task.isCancelled, attempt == directoryAttempt { directory = .failure(error) }
        }
    }

    private func loadFolder(_ item: TreeItem) async {
        let sha = item.entry.sha
        guard folderContents[sha] == nil else { return }
        let attempt = directoryAttempt
        do {
            let loaded = try await service.directory(at: sha, in: repository)
            if !Task.isCancelled, attempt == directoryAttempt { folderContents[sha] = .success(loaded) }
        } catch {
            if !Task.isCancelled, attempt == directoryAttempt, folderContents[sha] == nil {
                folderContents[sha] = .failure(error)
            }
        }
    }

    private func loadPreview(_ request: PreviewRequest) async {
        do {
            let loaded = try await service.preview(request.file, in: repository)
            if !Task.isCancelled, request == previewRequest { preview = (request, .success(loaded)) }
        } catch {
            if !Task.isCancelled, request == previewRequest { preview = (request, .failure(error)) }
        }
    }
}

private struct RepositoryBranchPicker: View {
    typealias Branch = GitHubRepositoryService.Branch

    let repository: GitHubRepositorySummary
    let defaultBranch: String?
    let currentBranch: String?
    @Binding var options: Result<[Branch], Error>?
    let choose: (Branch) -> Void

    @State private var search = ""
    @State private var attempt = UUID()

    private var matches: [Branch] {
        let branches = (try? options?.get()) ?? []
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty ? branches : branches.filter { $0.name.localizedStandardContains(query) }
    }

    var body: some View {
        VStack(spacing: 0) {
            CustomTextField(url: $search, imageName: "magnifyingglass", placeholder: "Search branches", autofocus: true)
                .padding(10)
                .onSubmit { if let first = matches.first { choose(first) } }
            switch options {
            case nil:
                ProgressView("Loading branches…").controlSize(.small).frame(maxHeight: .infinity)
            case .failure(let error):
                ContentUnavailableView {
                    Label("Couldn’t Load Branches", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(error.localizedDescription)
                } actions: {
                    Button("Try Again") {
                        options = nil
                        attempt = UUID()
                    }
                }
            case .success(let branches) where branches.isEmpty:
                ContentUnavailableView("No Branches", systemImage: "arrow.triangle.branch")
            case .success where matches.isEmpty:
                ContentUnavailableView("No Matching Branches", systemImage: "magnifyingglass")
            case .success:
                List(matches) { branch in
                    Button { choose(branch) } label: {
                        HStack {
                            Text(branch.name).appFont(.callout, design: .monospaced).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 4)
                            if branch.name == defaultBranch { Text("Default").appFont(.caption).foregroundStyle(.secondary) }
                            if branch.name == currentBranch { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(branch.name)
                }
                .listStyle(.inset)
                .accessibilityLabel("Branches")
            }
        }
        .frame(width: 365, height: 300)
        .task(id: attempt) {
            guard options == nil else { return }
            do {
                let branches = try await GitHubRepositoryService().branches(for: repository)
                if !Task.isCancelled { options = .success(branches) }
            } catch {
                if !Task.isCancelled { options = .failure(error) }
            }
        }
    }
}

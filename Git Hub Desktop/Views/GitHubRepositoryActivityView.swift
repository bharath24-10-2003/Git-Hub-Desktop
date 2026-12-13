import Charts
import SwiftUI

struct GitHubRepositoryActivityView: View {
    private enum Section: String, CaseIterable {
        case feed = "Feed"
        case contributors = "Contributors"
        case traffic = "Traffic"
    }

    let repository: GitHubRepositorySummary
    let service: GitHubRepositoryService

    @State private var section = Section.feed
    @State private var period = GitHubRepositoryActivity.Period.month
    @State private var refresh = UUID()

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    sectionPicker.fixedSize()
                    Spacer(minLength: 8)
                    controls.fixedSize()
                }
                VStack(alignment: .leading, spacing: 8) {
                    sectionPicker
                    controls
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            Divider()

            Group {
                switch section {
                case .feed: feed.id(period)
                case .contributors: contributors
                case .traffic: GitHubRepositoryTrafficView(repository: repository, service: service)
                }
            }
            .id(refresh)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .reloadCommand(action: reload)
    }

    private func reload() { refresh = UUID() }

    private var sectionPicker: some View {
        Picker("Repository Activity", selection: $section) {
            ForEach(Section.allCases, id: \.self) { Text($0.rawValue).tag($0) }
        }
        .workspaceTabPickerStyle()
        .labelsHidden()
    }

    private var controls: some View {
        HStack(spacing: 8) {
            if section == .feed {
                Picker("Activity Period", selection: $period) {
                    ForEach(GitHubRepositoryActivity.Period.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .labelsHidden()
                .pickerStyle(.menu)
            }
            Button("Refresh", systemImage: "arrow.clockwise", action: reload)
                .labelStyle(.iconOnly)
                .buttonStyle(.bordered)
                .help("Refresh \(section.rawValue)")
            let path = switch section {
            case .feed: "activity"
            case .contributors: "graphs/contributors"
            case .traffic: "graphs/traffic"
            }
            Link(destination: repository.webURL.appending(path: path)) {
                Label("Open on GitHub", systemImage: "arrow.up.right")
            }
            .buttonStyle(.bordered)
        }
    }

    private var feed: some View {
        GitHubRepositoryPagedRows(title: "repository activity", emptyTitle: "No Activity in This Period", emptyIcon: "clock") { cursor in
            try await service.activity(for: repository, period: period, cursor: cursor)
        } row: { event in
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "arrow.triangle.branch").foregroundStyle(Color.accentColor).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(event.title).appFont(.headline, weight: .semibold)
                    Text([event.login.map { "@\($0)" }, event.refName].compactMap { $0 }.joined(separator: " · "))
                        .appFont(.callout)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 4) {
                    if let date = event.date {
                        Text(date.formatted(date: .abbreviated, time: .shortened))
                            .appFont(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let link = event.changeURL(in: repository) { Link("View Changes", destination: link).appFont(.callout) }
                }
            }
        }
    }

    private var contributors: some View {
        GitHubRepositoryResourceView(title: "contributors", allowsPullToReload: true) {
            let result = try await service.contributors(for: repository)
            if case .preparing = result {
                try await Task.sleep(for: .seconds(2))
                return try await service.contributors(for: repository)
            }
            return result
        } content: { result in
            switch result {
            case .preparing:
                ContentUnavailableView {
                    Label("GitHub Is Preparing Statistics", systemImage: "clock")
                } description: {
                    Text("Refresh to check whether contributor statistics are ready.")
                } actions: {
                    Button("Refresh") { refresh = UUID() }
                }
            case .ready(let members) where members.isEmpty:
                ContentUnavailableView("No Contributor Statistics", systemImage: "person.2",
                                       description: Text("GitHub has no contributor statistics for this repository yet."))
            case .ready(let members):
                List(members.indices, id: \.self) { index in
                    let member = members[index]
                    HStack(spacing: 10) {
                        Image(systemName: "person.crop.circle").foregroundStyle(.secondary).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(member.author.map { "@\($0.login)" } ?? "Unknown contributor").appFont(.headline, weight: .semibold)
                            if let weeks = member.weeks, !weeks.isEmpty {
                                Text("\(weeks.count { $0.commits > 0 }) active weeks").appFont(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Spacer()
                        Text("\(member.total.formatted()) commits").appFont(.callout).monospacedDigit()
                    }
                    .padding(.vertical, 5)
                }
                .listStyle(.inset)
                .accessibilityLabel("Repository Contributors")
            }
        }
    }
}

private struct GitHubRepositoryTrafficView: View {
    let repository: GitHubRepositorySummary
    let service: GitHubRepositoryService

    @State private var views: Result<GitHubRepositoryTraffic, Error>?
    @State private var clones: Result<GitHubRepositoryTraffic, Error>?
    @State private var referrers: Result<[GitHubRepositoryReferral], Error>?
    @State private var popularPaths: Result<[GitHubRepositoryPopularPath], Error>?
    @State private var loading = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Last 14 Days").appFont(.title3, weight: .semibold).accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 310), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
                    metric(views, title: "Views", uniqueLabel: "Unique visitors", tint: .blue)
                    metric(clones, title: "Clones", uniqueLabel: "Unique cloners", tint: .teal)
                    GroupBox("Top Referrers") {
                        trafficResult(referrers, title: "Referrers") { rows in
                            ranking(rows.map { ($0.referrer, $0.count, $0.uniques) }, empty: "No referrers recorded.")
                        }
                    }
                    GroupBox("Popular Pages") {
                        trafficResult(popularPaths, title: "Popular Pages") { rows in
                            ranking(rows.map { ($0.path, $0.count, $0.uniques) }, empty: "No popular pages recorded.")
                        }
                    }
                }
            }
            .padding(16)
        }
        .pullToReload(enabled: !loading, action: loadTraffic)
        .task { await loadTraffic() }
    }

    private func loadTraffic() async {
        guard !loading else { return }
        loading = true
        defer { loading = false }
        async let viewLoad: Void = load($views) { try await service.traffic(.views, for: repository) }
        async let cloneLoad: Void = load($clones) { try await service.traffic(.clones, for: repository) }
        async let referrerLoad: Void = load($referrers) { try await service.trafficReferrers(for: repository) }
        async let pathLoad: Void = load($popularPaths) { try await service.trafficPaths(for: repository) }
        _ = await (viewLoad, cloneLoad, referrerLoad, pathLoad)
    }

    private func load<Value>(_ result: Binding<Result<Value, Error>?>, fetch: () async throws -> Value) async {
        do {
            let value = try await fetch()
            if !Task.isCancelled { result.wrappedValue = .success(value) }
        } catch {
            if !Task.isCancelled { result.wrappedValue = .failure(error) }
        }
    }

    @ViewBuilder
    private func trafficResult<Value, Content: View>(
        _ result: Result<Value, Error>?, title: String, @ViewBuilder content: (Value) -> Content
    ) -> some View {
        switch result {
        case nil: ProgressView("Loading \(title.lowercased())…").controlSize(.small).padding(16)
        case .success(let value): content(value)
        case .failure(let error):
            GitHubRepositoryLoadError(title: "Couldn’t Load \(title)", error: error) { Task { await loadTraffic() } }
        }
    }

    private func metric(_ result: Result<GitHubRepositoryTraffic, Error>?, title: String, uniqueLabel: String, tint: Color) -> some View {
        GroupBox(title) {
            trafficResult(result, title: title) { values in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(values.count.formatted()).appFont(.title2, weight: .semibold).monospacedDigit()
                        Text("\(values.uniques.formatted()) \(uniqueLabel.lowercased())").appFont(.callout).foregroundStyle(.secondary)
                    }
                    if values.days.isEmpty || values.count == 0 {
                        Text("No \(title.lowercased()) recorded.").appFont(.callout).foregroundStyle(.secondary)
                    } else {
                        Chart(values.days.sorted { $0.timestamp < $1.timestamp }) { day in
                            BarMark(x: .value("Day (UTC)", day.timestamp, unit: .day), y: .value(title, day.count))
                                .foregroundStyle(tint)
                        }
                        .environment(\.timeZone, .gmt)
                        .frame(height: 125)
                        .accessibilityLabel("Daily \(title.lowercased())")
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(6)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func ranking(_ rows: [(String, Int, Int)], empty: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if rows.isEmpty { Text(empty).appFont(.callout).foregroundStyle(.secondary) }
            ForEach(rows.indices, id: \.self) { index in
                let (name, count, uniques) = rows[index]
                if index > 0 { Divider() }
                VStack(alignment: .leading, spacing: 3) {
                    Text(name).appFont(.callout, weight: .semibold).textSelection(.enabled)
                    Text("\(count.formatted()) views · \(uniques.formatted()) unique visitors")
                        .appFont(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(6)
    }
}

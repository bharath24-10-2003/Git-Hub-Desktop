import SwiftUI

extension FocusedValues {
    @Entry var repositorySyncCoordinator: AppCoordinator?
    @Entry fileprivate var reloadPage: PageReloadCommand?
}

private struct PageReloadCommand {
    let perform: () -> Void
}

struct RepositoryWindowCommands: Commands {
    @FocusedValue(\.repositorySyncCoordinator) private var coordinator
    @FocusedValue(\.reloadPage) private var reloadPage

    var body: some Commands {
        CommandGroup(replacing: .printItem) {}

        CommandMenu("Repository") {
            Button("Pull") { coordinator?.sync(.pull) }
                .keyboardShortcut("p", modifiers: .command)
                .disabled(coordinator?.canSync(.pull) != true)
            Button("Push") { coordinator?.sync(.push) }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                .disabled(coordinator?.canSync(.push) != true)
            Button("Fetch") { coordinator?.sync(.fetch) }
                .keyboardShortcut("f", modifiers: [.command, .shift])
                .disabled(coordinator?.canSync(.fetch) != true)

            Divider()

            Button("Reload") { reloadPage?.perform() }
                .keyboardShortcut("r", modifiers: .command)
                .disabled(reloadPage == nil || coordinator?.activeSheet != nil || coordinator?.viewModel.isLoading == true)
        }
    }
}

extension View {
    func reloadCommand(enabled: Bool = true, action: @escaping () -> Void) -> some View {
        focusedSceneValue(\.reloadPage, enabled ? PageReloadCommand(perform: action) : nil)
    }
}

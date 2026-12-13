//
//  SettingsView.swift
//  Git Hub Desktop
//

import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            AppearanceSettingsView()
                .tabItem {
                    Label("Appearance", systemImage: "paintpalette")
                }
                
            GitConfigSettingsView()
                .tabItem {
                    Label("Git Config", systemImage: "terminal")
                }
            
            AuthSettingsView()
                .tabItem {
                    Label("Git Credentials", systemImage: "key")
                }

            GitHubCLIAuthSettingsView()
                .tabItem {
                    Label("GitHub CLI", systemImage: "terminal")
                }
        }
        .frame(width: 580, height: 360)
    }
}


struct AppearanceSettingsView: View {
    @AppStorage("appTheme") private var appTheme = AppTheme.system
    @AppStorage("appFontFamily") private var appFontFamily = "System"
    
    var body: some View {
        Form {
            Picker("Appearance", selection: $appTheme) {
                ForEach(AppTheme.allCases) { theme in
                    Text(theme.rawValue).tag(theme)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            
            Picker("Font Family", selection: $appFontFamily) {
                ForEach(AppFontManager.shared.availableFonts, id: \.self) { font in
                    Text(font).tag(font)
                }
            }
            .pickerStyle(MenuPickerStyle())
        }
        .padding(30)
    }
}

struct GitConfigSettingsView: View {
    @State private var username: String = ""
    @State private var email: String = ""
    @State private var isSaving = false
    @State private var showSavedMessage = false
    @State private var failure: GitFailure?
    let gitService = GitService()
    
    var body: some View {
        Form {
            if let failure {
                ErrorBannerView(failure: failure) { self.failure = nil }
            }
            TextField("Global Username", text: $username)
            TextField("Global Email", text: $email)
            
            HStack {
                if showSavedMessage {
                    Text("Saved")
                        .foregroundColor(.green)
                        .transition(.opacity)
                }
                Spacer()
                Button("Save") {
                    saveConfig()
                }
                .disabled(isSaving)
            }
            .padding(.top)
        }
        .padding(30)
        .task {
            do {
                username = try await gitService.getGlobalConfig(key: "user.name") ?? ""
                email = try await gitService.getGlobalConfig(key: "user.email") ?? ""
            } catch {
                failure = GitFailure(error)
            }
        }
    }
    
    func saveConfig() {
        isSaving = true
        showSavedMessage = false
        failure = nil
        Task {
            defer { isSaving = false }
            do {
                try await gitService.setGlobalConfig(key: "user.name", value: username)
                try await gitService.setGlobalConfig(key: "user.email", value: email)
                withAnimation { showSavedMessage = true }
            } catch {
                failure = GitFailure(error)
            }
        }
    }
}

struct AuthSettingsView: View {
    @State private var githubUsername: String = ""
    @State private var token: String = ""
    @State private var isSaving = false
    @State private var message: String? = nil
    
    let gitService = GitService()
    
    var body: some View {
        Form {
            TextField("GitHub Username", text: $githubUsername)
            SecureField("Personal Access Token", text: $token)
            
            Text("Your token will be securely saved in the macOS Keychain and automatically used by Git for HTTPS operations.")
                .appFont(.caption)
                .foregroundColor(.secondary)
                .padding(.top, 4)
            
            HStack {
                if let message {
                    Text(message)
                        .foregroundColor(message.contains("Failed") ? .red : .green)
                        .appFont(.caption)
                }
                Spacer()
                Button("Register Token") {
                    register()
                }
                .disabled(isSaving || token.isEmpty || githubUsername.isEmpty)
            }
            .padding(.top)
        }
        .padding(30)
    }
    
    func register() {
        isSaving = true
        Task {
            do {
                try await gitService.registerPAT(username: githubUsername, token: token)
                message = "Token saved to macOS Keychain."
                token = ""
            } catch {
                message = "Failed to save: \(error.localizedDescription)"
            }
            isSaving = false
        }
    }
}

#Preview {
    SettingsView()
}

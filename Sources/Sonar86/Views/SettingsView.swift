import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            ExtensionsSettings()
                .tabItem { Label("Extensions", systemImage: "puzzlepiece.extension") }
        }
        .frame(width: 520)
        .tint(Theme.accent)
        .preferredColorScheme(.dark)
    }
}

private struct ExtensionsSettings: View {
    @Environment(DiscordPresenceExtension.self) private var discord

    var body: some View {
        @Bindable var discord = discord
        Form {
            Section {
                Toggle(isOn: $discord.isEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Discord Rich Presence")
                        Text("Shows the song you're playing on your Discord profile, as “Listening to Sonar86”.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        TextField("Application ID", text: $discord.applicationID)
                            .onSubmit { discord.restart() }
                        Button("Apply") { discord.restart() }
                            .disabled(!discord.isEnabled)
                    }
                    Text("Already set to Sonar86's Discord app. Only change it to use your own app from the [Discord Developer Portal](https://discord.com/developers/applications).")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LabeledContent("Status") { status }
            } header: {
                Text("Discord")
            } footer: {
                Text("Extensions are optional and run separately from the player. They only run while they're turned on.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var status: some View {
        switch discord.status {
        case .off:
            Text("Off").foregroundStyle(.secondary)
        case .starting:
            Text("Starting…").foregroundStyle(.secondary)
        case .connected:
            Label("Connected to Discord", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
        case .waitingForDiscord:
            Label("Waiting for Discord to open", systemImage: "clock").foregroundStyle(.orange)
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

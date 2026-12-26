import JoyConKit
import SwiftUI
import UniformTypeIdentifiers

/// The apps of the profile in use, and its file.
struct ProfileSettings: View {
    @ObservedObject var bridge: Bridge
    @State private var problem: String?
    @State private var toReset: String?

    private var profile: Profile { bridge.profiles.active }

    var body: some View {
        Heading(title: "Profile “\(shortProfileName(profile.name))”")
        Text(profile.apps.isEmpty
            ? "Add the apps or games this profile is for. JoyBridge then switches to it whenever one of them comes to the front."
            : "It comes on whenever one of these apps comes to the front. Other apps leave the profile as it is.")
            .font(.system(size: 13))
            .foregroundStyle(Theme.muted)
            .fixedSize(horizontal: false, vertical: true)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(profile.apps.map(AppInfo.init)) { app in
                    AppChip(app: app) { bridge.change("Remove \(app.name)") { $0.remove(app: app.id) } }
                }
                CapMenu(title: "Add App") {
                    ForEach(AppInfo.running.filter { !profile.apps.contains($0.id) }) { app in
                        Button(app.name) { add(app, to: profile.name) }
                    }
                    Divider()
                    Button("Choose…", action: chooseApp)
                }
            }
        }
        HStack(spacing: 10) {
            Button(action: export) { Text("Export…").capLabel() }.buttonStyle(KeyCap())
            Button(action: chooseFile) { Text("Import…").capLabel() }.buttonStyle(KeyCap())
            Button { toReset = profile.name } label: { Text("Restore Defaults…").capLabel() }.buttonStyle(KeyCap())
                .confirmationDialog(
                    "Restore the defaults of “\(toReset ?? "")”?",
                    isPresented: Binding(get: { toReset != nil }, set: { if !$0 { toReset = nil } }), presenting: toReset
                ) { profile in
                    Button("Restore Defaults", role: .destructive) { bridge.restoreDefaults(of: profile) }
                } message: { _ in
                    Text("Its buttons, speeds and gyro settings go back to how they started. Its apps and other profiles stay.")
                }
        }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK") {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func add(_ app: AppInfo, to profile: String) {
        bridge.change("Add \(app.name)", in: profile) { $0.add(app: app.id) }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(filePath: "/Applications")
        panel.prompt = "Add"
        let profile = profile.name
        panel.begin { answer in
            guard answer == .OK, let url = panel.url else { return }
            guard let app = Bundle(url: url)?.bundleIdentifier else {
                problem = "\(url.lastPathComponent) has no identifier. Open it, then pick it from Add App."
                return
            }
            add(AppInfo(app), to: profile)
        }
    }

    // MARK: The file

    private func export() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = profile.name.replacing("/", with: "-")
        let profile = profile
        panel.begin { answer in
            guard answer == .OK, let url = panel.url else { return }
            do {
                try profile.json().write(to: url, options: .atomic)
            } catch {
                problem = error.localizedDescription
            }
        }
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        panel.prompt = "Import"
        panel.begin { answer in
            guard answer == .OK, let url = panel.url else { return }
            do {
                let profile = try Profile.load(from: Data(contentsOf: url))
                bridge.change("Import profile") { $0.add(profile) }
            } catch {
                problem = "\(url.lastPathComponent) isn't a JoyBridge profile. \(error.localizedDescription)"
            }
        }
    }
}

private struct AppChip: View {
    let app: AppInfo
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(nsImage: app.icon).resizable().frame(width: 18, height: 18)
            Text(app.name).font(.system(size: 13)).lineLimit(1)
            Button(action: remove) {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).frame(width: 16, height: 20)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Theme.muted)
            .accessibilityLabel("Remove \(app.name)")
        }
        .padding(.leading, 7)
        .padding(.trailing, 5)
        .frame(height: 28)
        .background(Theme.cap, in: .rect(cornerRadius: 6))
    }
}

func shortProfileName(_ name: String) -> String {
    name.count > 22 ? name.prefix(21) + "…" : name
}

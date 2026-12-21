import SwiftUI
import SelectorCore

struct ProfilesPage: View {
    let model: AppModel

    private var engines: [Chromium] { model.browsers.compactMap(\.chromium) }

    var body: some View {
        HStack {
            PageTitle(page: .profiles)
            Spacer()
            SymbolButton("arrow.clockwise", label: tr("Refresh Profiles")) { model.refresh() }
        }
        if engines.isEmpty {
            ContentUnavailableView(tr("Chrome and Brave not found"), systemImage: "person.crop.circle")
        } else {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach(engines) { engine in section(for: engine) }
                }
            }
        }
    }

    private func section(for browser: Chromium) -> some View {
        let manual = model.configuration.manualProfiles.filter { $0.browserID == browser.id }
        var profiles = model.profiles(browser.id)
        profiles.append(contentsOf: manual.filter { !profiles.contains($0) })
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                if let installed = model.browser(browser.id) {
                    Image(nsImage: installed.icon).resizable().frame(width: 28, height: 28)
                }
                Text(browser.name).font(.headline)
                Spacer()
                if model.profileLists[browser]?.warning != nil {
                    Button(tr("Import Profiles…")) { importProfiles(browser) }
                        .help(tr("Select Local State to import profile names and directories"))
                }
                Button(tr("Add Manually…")) { model.addingProfile = browser }
            }
            if let warning = model.profileLists[browser]?.warning {
                Text(tr(warning)).font(.callout).foregroundStyle(.secondary)
            } else if profiles.isEmpty {
                Text(tr("No profiles found.")).font(.callout).foregroundStyle(.secondary)
            }
            ForEach(profiles) { profile in
                Divider()
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle").foregroundStyle(.secondary)
                    Text(verbatim: profile.name).lineLimit(1)
                    Text(verbatim: profile.directory).font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    if !model.profiles(browser.id).contains(profile) {
                        Text(tr("Unavailable")).font(.caption).foregroundStyle(.orange)
                    }
                    if manual.contains(profile) {
                        SymbolButton("minus.circle", label: tr("Remove Profile Link")) {
                            model.edit { $0.manualProfiles.removeAll { $0.id == profile.id } }
                            model.refreshProfiles()
                        }
                    }
                }.frame(height: 24)
            }
        }.padding(14).settingsCard()
    }

    // A one-time, user-selected import never retains access to the browser's data directory.
    private func importProfiles(_ browser: Chromium) {
        let panel = NSOpenPanel()
        let root = browser.dataDirectory
        panel.directoryURL = root
        panel.allowsMultipleSelection = false
        panel.prompt = tr("Import")
        panel.message = tr("Select the Local State file for %@.", browser.name)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.resolvingSymlinksInPath().path == root.appending(path: "Local State").resolvingSymlinksInPath().path
        else {
            model.message = tr("Select Local State in %@.", root.path)
            return
        }
        do {
            let profiles = try browser.profiles(from: Data(contentsOf: url)).filter { $0.isInstalled(in: root) }
            let existing = Set(model.configuration.manualProfiles.map(\.id))
            let added = profiles.filter { !existing.contains($0.id) }
            if !added.isEmpty {
                try model.update { $0.manualProfiles.append(contentsOf: added) }
                model.refreshProfiles()
            }
            model.message = added.isEmpty ? tr("No new profiles found.") : tr("Linked %lld profiles.", added.count)
        } catch {
            model.message = tr("Import failed. Use Add Manually to link an existing profile.")
        }
    }
}

struct ProfileEditor: View {
    let model: AppModel
    let browser: Chromium
    @ViewState private var directory = ""
    @ViewState private var name = ""
    @ViewState private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(tr("Link %@ Profile", browser.name)).font(.title2.bold())
            let address = browser == .chrome ? "chrome://version" : "brave://version"
            Text(tr("Open %@ and choose the last folder in Profile Path.", address))
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            HStack {
                TextField(tr("Default or Profile 1"), text: $directory)
                Button(tr("Choose Folder…")) { chooseFolder() }
            }
            TextField(tr("Display name (optional)"), text: $name)
            if let error { Text(error).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true) }
            HStack {
                Spacer()
                Button(tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save")) { save() }.keyboardShortcut(.defaultAction).disabled(directory.isEmpty)
            }
        }
        .textFieldStyle(.roundedBorder).padding(24).frame(width: 420)
    }

    private func chooseFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.directoryURL = browser.dataDirectory
        panel.prompt = tr("Choose")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard url.deletingLastPathComponent().resolvingSymlinksInPath().path == browser.dataDirectory.resolvingSymlinksInPath().path,
              Profile.validDirectory(url.lastPathComponent) else {
            error = tr("Choose Default or a numbered Profile folder in the browser data folder.")
            return
        }
        error = nil
        directory = url.lastPathComponent
    }

    private func save() {
        let profile = Profile(browser: browser, directory: directory.trimmingCharacters(in: .whitespaces), name: name)
        guard profile.isInstalled(in: browser.dataDirectory) else {
            error = tr("Could not verify this profile. Select its folder.")
            return
        }
        do {
            try model.update {
                $0.manualProfiles.removeAll { $0.id == profile.id }
                $0.manualProfiles.append(profile)
            }
            model.refreshProfiles()
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

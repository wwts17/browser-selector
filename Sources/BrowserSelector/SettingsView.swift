import SwiftUI
import SelectorCore

enum SettingsPage: Int, CaseIterable {
    case bookmarks, rules, profiles, general

    @MainActor var title: String {
        switch self {
        case .bookmarks: tr("Bookmarks")
        case .rules: tr("Website Rules")
        case .profiles: tr("Profiles")
        case .general: tr("General")
        }
    }

    var symbol: String {
        switch self {
        case .bookmarks: "bookmark"
        case .rules: "arrow.triangle.branch"
        case .profiles: "person.crop.circle"
        case .general: "slider.horizontal.3"
        }
    }
}

struct SettingsView: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            VStack(alignment: .leading, spacing: 18) {
                if model.loadFailed {
                    Label(tr("Settings could not be read. The original file will be backed up before editing."),
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
                switch model.page {
                case .bookmarks: BookmarksPage(model: model, store: model.bookmarks)
                case .general: GeneralPage(model: model)
                case .rules: RulesPage(model: model)
                case .profiles: ProfilesPage(model: model)
                }
            }
            .padding(.horizontal, 26).padding(.top, 38).padding(.bottom, 24)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(nsColor: .windowBackgroundColor))
        }
        .frame(minWidth: 770, minHeight: 470)
        .tint(.blue)
        .environment(\.locale, Locale(identifier: AppLanguage.shared.code))
        .sheet(item: $model.editingRule) { draft in RuleEditor(model: model, rule: draft) }
        .sheet(item: $model.addingProfile) { browser in ProfileEditor(model: model, browser: browser) }
        .alert("Browser Selector", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
            Button(tr("OK"), role: .cancel) {}
        } message: { Text(model.message ?? "") }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32)
                Text("Browser Selector").font(.system(size: 14, weight: .semibold, design: .rounded))
            }.padding(.leading, 6).padding(.bottom, 19)
            ForEach(SettingsPage.allCases, id: \.self) { page in
                let active = model.page == page
                let focused = model.sidebarFocus == page
                Button { model.navigate(page) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: page.symbol).frame(width: 18)
                            .foregroundStyle(active ? Color.white : Color.accentColor)
                        Text(page.title).fontWeight(active ? .medium : .regular)
                        Spacer()
                    }
                    .padding(.horizontal, 11).frame(height: 36)
                    .foregroundStyle(active ? Color.white : Color.primary)
                    .background(active ? Color.accentColor : Color.clear, in: RoundedRectangle(cornerRadius: 9))
                    .overlay(RoundedRectangle(cornerRadius: 9)
                        .stroke(focused ? Color.accentColor : .clear, lineWidth: 2).padding(-2))
                    .contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            Spacer()
            if model.page != .general && !model.handlesWebLinks {
                Button {
                    Task { await model.changeDefaults(Handler.web, restore: false) }
                } label: {
                    Label(tr("Set as Default Browser"), systemImage: "globe")
                        .font(.callout).frame(maxWidth: .infinity)
                }
                .controlSize(.large)
                .disabled(model.changingDefaults)
            }
        }
        .padding(.horizontal, 12).padding(.top, 40).padding(.bottom, 20)
        .frame(width: 198)
        .background(.ultraThinMaterial)
    }
}

extension View {
    func settingsCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        return background(Color(nsColor: .controlBackgroundColor).opacity(0.65), in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(0.09)))
    }
}

struct PageTitle: View {
    let page: SettingsPage
    var body: some View {
        Text(page.title).font(.system(size: 22, weight: .bold)).frame(height: 30)
    }
}

private struct GeneralPage: View {
    @Bindable var model: AppModel

    var body: some View {
        HStack {
            PageTitle(page: .general)
            Spacer()
            if model.changingDefaults { ProgressView().controlSize(.small) }
            Button(tr("Test Link")) { testLink() }
                .help(tr("Open https://example.com/ with the current rules"))
            SymbolButton("arrow.clockwise", label: tr("Refresh")) { model.refresh() }
        }
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(spacing: 0) {
                    preferenceRow("circle.lefthalf.filled", tr("Appearance")) {
                        Picker(tr("Appearance"), selection: $model.appearance) {
                            Text(tr("System")).tag(AppAppearance.system)
                            Text(tr("Light")).tag(AppAppearance.light)
                            Text(tr("Dark")).tag(AppAppearance.dark)
                        }.pickerStyle(.segmented).labelsHidden().frame(width: 238)
                    }
                    Divider().padding(.leading, 56)
                    preferenceRow("globe.asia.australia", tr("Language")) {
                        Picker(tr("Language"), selection: $model.language) {
                            Text(tr("Simplified Chinese")).tag("zh-Hans")
                            Text(verbatim: "English").tag("en")
                        }.labelsHidden().frame(width: 164)
                    }
                }.settingsCard()
                VStack(spacing: 0) {
                    handlerRow(tr("Web Links"), symbol: "globe", types: Handler.web)
                    Divider().padding(.leading, 56)
                    handlerRow(tr("HTML Files"), symbol: "doc.text", types: [.html])
                }.settingsCard()
                Text(tr("Browsers")).font(.headline).padding(.top, 6)
                if model.browsers.isEmpty {
                    Text(tr("No browsers found.")).foregroundStyle(.secondary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(model.browsers) { browser in
                            if browser.id != model.browsers.first?.id { Divider().padding(.leading, 55) }
                            HStack(spacing: 10) {
                                Image(nsImage: browser.icon).resizable().frame(width: 28, height: 28)
                                Text(verbatim: browser.name)
                                Spacer()
                                if browser.chromium != nil {
                                    Text(tr("Profiles · Private Browsing")).font(.callout).foregroundStyle(.secondary)
                                }
                            }.padding(.horizontal, 14).frame(height: 48)
                        }
                    }.settingsCard()
                }
            }.padding(.trailing, 2)
        }
    }

    private func preferenceRow<Control: View>(_ symbol: String, _ title: String,
                                               @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            icon(symbol)
            Text(title).fontWeight(.medium)
            Spacer()
            control()
        }.padding(.horizontal, 14).frame(height: 52)
    }

    private func icon(_ symbol: String) -> some View {
        Image(systemName: symbol).font(.system(size: 16, weight: .medium))
            .frame(width: 30, height: 30).foregroundStyle(.blue)
            .background(.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
    }

    private func testLink() {
        Task {
            do {
                let sample = URL(string: "https://example.com/")!
                _ = try await NSWorkspace.shared.open([sample], withApplicationAt: Bundle.main.bundleURL,
                                                     configuration: .init())
            } catch {
                model.message = tr("Could not open the test link. %@", explanation(error))
            }
        }
    }

    private func handlerRow(_ title: String, symbol: String, types: [Handler]) -> some View {
        let active = types.filter { model.isSelector($0) }
        let installed = active.count == types.count
        let current = types.map { type in
            if model.isSelector(type) { return "BrowserSelector" }
            return model.handlers[type].map { Browser.name(for: $0) } ?? tr("Unknown")
        }
        let names = Set(current).count == 1 ? current[0] : current.joined(separator: " / ")
        let previous = active.compactMap { model.configuration.previousHandlers[$0.rawValue] }
            .compactMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            .map { Browser.name(for: $0) }
        return HStack(spacing: 12) {
            icon(symbol)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).fontWeight(.medium)
                if installed {
                    Label { Text(verbatim: names) } icon: { Image(systemName: "checkmark.circle.fill") }
                        .font(.callout).foregroundStyle(.green).lineLimit(1)
                } else {
                    Text(verbatim: names).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer()
            if !active.isEmpty && previous.count == active.count {
                Button(Set(previous).count == 1 ? tr("Restore %@", previous[0]) : tr("Restore Defaults")) {
                    Task { await model.changeDefaults(types, restore: true) }
                }
            }
            if !installed {
                Button(tr("Set as Default")) { Task { await model.changeDefaults(types, restore: false) } }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 14).frame(height: 64)
        .disabled(model.changingDefaults)
    }
}

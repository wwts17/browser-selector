import SwiftUI
import SelectorCore

struct RulesPage: View {
    let model: AppModel
    @ViewState private var removing: Rule?

    var body: some View {
        HStack {
            PageTitle(page: .rules)
            Spacer()
            Button {
                if let first = model.browsers.first {
                    model.editingRule = Rule(pattern: "", target: Target(browserID: first.id))
                }
            } label: { Label(tr("Add Rule"), systemImage: "plus") }
                .buttonStyle(.borderedProminent).disabled(model.browsers.isEmpty)
        }
            .alert(tr("Delete this rule?"), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                   presenting: removing) { item in
                Button(tr("Cancel"), role: .cancel) {}
                Button(tr("Delete"), role: .destructive) {
                    model.edit { $0.rules.removeAll { $0.id == item.id } }
                }
            } message: { item in Text(verbatim: item.pattern) }
        if model.configuration.rules.isEmpty {
            ContentUnavailableView {
                Label(tr("No Website Rules"), systemImage: "arrow.triangle.branch")
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .settingsCard()
        } else {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(model.configuration.rules) { rule in
                        if rule.id != model.configuration.rules.first?.id { Divider().padding(.leading, 56) }
                        row(rule)
                    }
                }.settingsCard()
            }
        }
    }

    private func row(_ rule: Rule) -> some View {
        let browser = model.browser(rule.target.browserID)
        let summary = [browser?.name ?? tr("Browser unavailable"), model.profileLabel(rule.target),
                       rule.target.isPrivate ? tr("Private") : nil].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: 10) {
            if let browser {
                Image(nsImage: browser.icon).resizable().frame(width: 32, height: 32)
            } else {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange).frame(width: 32)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: rule.pattern).fontWeight(.medium)
                Text(verbatim: summary).font(.callout).foregroundStyle(.secondary)
            }.lineLimit(1).truncationMode(.middle).opacity(rule.isEnabled ? 1 : 0.55)
            Spacer()
            Toggle(tr("Enable Rule"), isOn: Binding(get: { rule.isEnabled }, set: { value in
                model.edit { config in
                    if let i = config.rules.firstIndex(where: { $0.id == rule.id }) {
                        config.rules[i].isEnabled = value
                    }
                }
            })).labelsHidden().toggleStyle(.switch).controlSize(.small)
            SymbolButton("pencil", label: tr("Edit Rule")) { model.editingRule = rule }
            SymbolButton("trash", label: tr("Delete Rule")) { removing = rule }
        }
        .padding(.horizontal, 13).frame(height: 62)
    }
}

struct RuleEditor: View {
    let model: AppModel
    @ViewState var rule: Rule
    @ViewState private var error: String?
    @Environment(\.dismiss) private var dismiss

    private var normalized: String? { HostPattern.normalize(rule.pattern) }
    private var options: [Profile] { model.profiles(rule.target.browserID) }
    private var problem: String? {
        guard let normalized else { return tr("Enter a host or wildcard without a scheme, port or path.") }
        if model.configuration.rules.contains(where: { $0.pattern == normalized && $0.id != rule.id }) {
            return tr("A rule for this host already exists.")
        }
        guard model.browser(rule.target.browserID) != nil else { return tr("Choose an installed browser.") }
        if let dir = rule.target.profile, !options.contains(where: { $0.directory == dir }) {
            return tr("The selected profile is unavailable. Choose another profile.")
        }
        return nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(model.configuration.rules.contains(where: { $0.id == rule.id }) ? tr("Edit Rule") : tr("Add Rule"))
                .font(.title2.bold())
            Grid(alignment: .leading, horizontalSpacing: 15, verticalSpacing: 14) {
                GridRow {
                    Text(tr("Host")).foregroundStyle(.secondary)
                    TextField(tr("example.com or *.example.com"), text: $rule.pattern)
                        .textFieldStyle(.roundedBorder).autocorrectionDisabled()
                }
                BrowserOptions(model: model, selection: Binding(get: { rule.target }, set: {
                    if let target = $0 { rule.target = target }
                }), allowAsking: false)
            }
            if let message = error ?? (rule.pattern.isEmpty ? nil : problem) {
                Text(message).font(.callout).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
            }
            HStack {
                Spacer()
                Button(tr("Cancel")) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(tr("Save")) { save() }.keyboardShortcut(.defaultAction).disabled(problem != nil)
            }
        }.padding(24).frame(width: 464)
    }

    private func save() {
        guard let normalized, problem == nil else { return }
        rule.pattern = normalized
        do {
            try model.update { config in
                if let i = config.rules.firstIndex(where: { $0.id == rule.id }) { config.rules[i] = rule }
                else { config.rules.append(rule) }
            }
            dismiss()
        } catch { self.error = error.localizedDescription }
    }
}

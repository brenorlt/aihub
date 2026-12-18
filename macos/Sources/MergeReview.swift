import AppKit
import CryptoKit
import SwiftUI

extension Library {
  func integrate(_ plan: MergePlan, activity id: UUID, choices: [String: MergeChoice], commit: Bool)
    async throws -> MergeReceipt
  {
    let tree = plan.tree
    guard let item = activities.first(where: { $0.id == id }),
      item.worktrees?.contains(tree) == true,
      !executing(id), !folderInUse(tree.folder), !folderInUse(tree.repository),
      !mergingRepositories.contains(tree.repository), treeMaintenance.insert(id).inserted
    else {
      throw TreeError(
        "A pasta está em uso ou a atividade mudou. Aguarde a conclusão e atualize a revisão.")
    }
    mergingRepositories.insert(tree.repository)
    defer {
      treeMaintenance.remove(id)
      mergingRepositories.remove(tree.repository)
    }
    let receipt = try await git.applyMerge(plan, choices: choices, commit: commit)
    if let index = activities.firstIndex(where: { $0.id == id }) {
      activities[index].events.append(
        HubEvent(
          text: tree.provider.name + " · " + receipt.message + "\n"
            + receipt.paths.joined(separator: "\n"), integratedFiles: receipt.paths.count))
      saveActivities()
    }
    return receipt
  }
}

struct MergeReview: View {
  @ObservedObject var library: Library
  let id: UUID
  let tree: OrbitTree
  let back: () -> Void
  @ViewState private var plan: MergePlan?
  @ViewState private var focus: String?
  @ViewState private var choices = [String: MergeChoice]()
  @ViewState private var kept = Set<String>()
  @ViewState private var drafts = [String: String]()
  @ViewState private var revision = UUID()
  @ViewState private var commit = false
  @ViewState private var applying = false
  @ViewState private var error: String?
  @ViewState private var confirmation = false
  @ViewState private var receipt: MergeReceipt?
  @ViewState private var discard = false
  @ViewState private var leaving = false
  private var busy: Bool {
    library.executing(id) || library.folderInUse(tree.repository)
      || library.folderInUse(tree.folder)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Button {
          navigate(leave: true)
        } label: {
          Label("Worktrees", systemImage: "chevron.left")
        }
        .keyboardShortcut(.cancelAction)
        Text("Revisar merge").font(TypeKit.text(20, .semibold))
        Spacer()
        AgentIcon(provider: tree.provider, size: 18)
        Text(tree.provider.name + " · " + tree.id.uuidString.prefix(6))
        Button {
          navigate(leave: false)
        } label: {
          Image(systemName: "arrow.clockwise")
        }
        .help("Atualizar revisão").accessibilityLabel("Atualizar revisão")
      }
      if let receipt {
        Spacer()
        VStack(spacing: 12) {
          Image(systemName: "checkmark.circle").font(.system(size: 36)).foregroundStyle(.green)
          Text(receipt.message).font(.headline).textSelection(.enabled)
          Text("O worktree foi preservado. Nenhuma alteração foi publicada.").foregroundStyle(
            .secondary)
          HStack {
            Button("Abrir projeto") {
              NSWorkspace.shared.open(URL(fileURLWithPath: tree.repository))
            }
            Button("Revisar outro agente", action: back).buttonStyle(.borderedProminent)
          }
        }.frame(maxWidth: .infinity)
        Spacer()
      } else if let plan {
        HStack {
          Label(URL(fileURLWithPath: tree.repository).lastPathComponent, systemImage: "folder")
            .help(tree.repository).lineLimit(1)
          Image(systemName: "chevron.right").foregroundStyle(.tertiary)
          Label(plan.branch, systemImage: "arrow.triangle.branch").lineLimit(1).truncationMode(
            .middle)
          Text(String(plan.head.prefix(8))).font(.body.monospaced()).foregroundStyle(.secondary)
          Spacer()
          let conflicts = plan.entries.filter {
            $0.conflict && choices[$0.path] == nil && !kept.contains($0.path)
          }.count
          if conflicts > 0 {
            Label(
              conflicts == 1 ? "1 conflito" : "\(conflicts) conflitos",
              systemImage: "exclamationmark.triangle")
          }
        }
        Divider()
        if plan.entries.isEmpty {
          ContentUnavailableView(
            "Sem mudanças", systemImage: "checkmark.circle",
            description: Text("O worktree coincide com o commit de base."))
        } else {
          HStack(alignment: .top, spacing: 14) {
            files(plan).frame(width: 220)
            Divider()
            if let entry = plan.entries.first(where: { $0.path == focus }) ?? plan.entries.first {
              MergeDetail(
                entry: entry, provider: tree.provider, choice: $choices[entry.path],
                draft: $drafts[entry.path], kept: $kept
              )
              .id(entry.path).frame(
                maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
          }
        }
        Divider()
        HStack {
          Toggle("Criar commit local", isOn: $commit).toggleStyle(.checkbox)
            .help(
              "Um commit com os arquivos aprovados. Exige que esses arquivos estejam limpos no destino."
            )
          Spacer()
          Text(choices.count == 1 ? "1 aprovado" : "\(choices.count) aprovados").foregroundStyle(
            .secondary)
          Button("Integrar seleção…") { confirmation = true }.buttonStyle(.borderedProminent)
            .disabled(choices.isEmpty || busy)
        }
        if !applying && busy {
          Text("Aguarde a execução em andamento no projeto.").foregroundStyle(.secondary)
        }
      } else if error == nil {
        Spacer()
        ProgressView("Comparando projeto e agente…").frame(maxWidth: .infinity)
        Spacer()
      } else {
        Spacer()
      }
      if let error {
        Label(error, systemImage: "exclamationmark.triangle").textSelection(.enabled)
        if plan == nil { Spacer() }
      }
    }
    .padding(20).frame(width: 840, height: 560)
    .disabled(applying)
    .overlay {
      if applying {
        ProgressView("Integrando…").padding(24).background(
          .regularMaterial, in: RoundedRectangle(cornerRadius: 12))
      }
    }
    .interactiveDismissDisabled(applying || !choices.isEmpty || !drafts.isEmpty)
    .task(id: revision) {
      do {
        let result = try await library.git.planMerge(tree)
        try Task.checkCancellation()
        plan = result
        focus = result.entries.first(where: \.selectable)?.path ?? result.entries.first?.path
      } catch { if !Task.isCancelled { self.error = error.localizedDescription } }
    }
    .alert("Descartar a revisão em andamento?", isPresented: $discard) {
      Button("Continuar revisando", role: .cancel) {}
      Button("Descartar revisão", role: .destructive) { reset() }
    } message: {
      Text(
        "A seleção e as edições feitas aqui serão perdidas. Os arquivos ainda não foram alterados.")
    }
    .alert("Integrar na branch " + (plan?.branch ?? "") + "?", isPresented: $confirmation) {
      Button("Cancelar", role: .cancel) {}
      Button(commit ? "Integrar e criar commit" : "Integrar arquivos") { apply() }
    } message: {
      Text(summary)
    }
  }

  private var summary: String {
    let list = (plan?.entries ?? []).compactMap { file -> String? in
      guard let choice = choices[file.path] else { return nil }
      let label =
        choice == .automatic
        ? file.status
        : choice == .agent ? (file.incoming == nil ? "Exclusão" : "Substituição") : "Edição"
      return label + " · " + file.path
    }.prefix(7).joined(separator: "\n")
    let suffix = choices.count > 7 ? "\n… e mais \(choices.count - 7)" : ""
    let action =
      commit
      ? "Será criado um commit local com a seleção."
      : "Os arquivos serão alterados sem commit. O índice Git será preservado."
    let replaced =
      choices.values.contains(.agent)
      ? " A escolha da versão do agente substitui o arquivo inteiro." : ""
    return tree.repository + "\n\n" + list + suffix + "\n\n" + action + replaced
      + " Os demais arquivos ficam intactos."
  }

  private func files(_ plan: MergePlan) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("Arquivos (\(plan.entries.count))").font(.headline)
        Spacer()
        Menu {
          Button("Aprovar modificações sem conflitos") {
            for file in plan.entries
            where file.selectable && file.base != nil && file.incoming != nil && !file.conflict
              && choices[file.path] == nil
              && drafts[file.path] == nil && !kept.contains(file.path)
            {
              choices[file.path] = .automatic
            }
          }
          Button("Limpar aprovações") { choices.removeAll() }
        } label: {
          Image(systemName: "ellipsis.circle")
        }.menuStyle(.borderlessButton).fixedSize()
          .accessibilityLabel("Ações de revisão")
      }
      ScrollView {
        LazyVStack(spacing: 3) {
          ForEach(plan.entries) { entry in
            let approved = choices[entry.path] != nil
            let skip = kept.contains(entry.path)
            Button {
              focus = entry.path
            } label: {
              HStack(spacing: 9) {
                Image(
                  systemName: approved
                    ? "checkmark.circle.fill"
                    : skip || entry.integrated
                      ? "checkmark.circle"
                      : entry.conflict || entry.blocked != nil
                        ? "exclamationmark.triangle" : "circle"
                )
                .foregroundStyle(approved ? Color.accentColor : .secondary)
                VStack(alignment: .leading, spacing: 3) {
                  Text(verbatim: entry.path).lineLimit(1).truncationMode(.middle).help(entry.path)
                  Text(approved ? "Aprovado" : skip ? "Manter projeto" : entry.status).font(
                    .caption
                  ).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
              }.padding(8).contentShape(Rectangle())
                .background(
                  focus == entry.path ? Color.accentColor.opacity(0.13) : .clear,
                  in: RoundedRectangle(cornerRadius: 7))
            }.buttonStyle(.plain).accessibilityAddTraits(focus == entry.path ? .isSelected : [])
          }
        }
      }
    }
  }

  private func navigate(leave: Bool) {
    leaving = leave
    if !choices.isEmpty || !drafts.isEmpty { discard = true } else { reset() }
  }
  private func reset() {
    if leaving {
      back()
      return
    }
    choices.removeAll()
    drafts.removeAll()
    kept.removeAll()
    error = nil
    receipt = nil
    plan = nil
    revision = UUID()
  }
  private func apply() {
    guard let plan, !applying, !busy else { return }
    applying = true
    error = nil
    Task {
      defer { applying = false }
      do {
        receipt = try await library.integrate(plan, activity: id, choices: choices, commit: commit)
        choices.removeAll()
        drafts.removeAll()
        self.plan = nil
      } catch { self.error = error.localizedDescription }
    }
  }
}

private struct MergeDetail: View {
  let entry: MergeEntry
  let provider: Provider
  @Binding var choice: MergeChoice?
  @Binding var draft: String?
  @Binding var kept: Set<String>
  @Environment(\.colorScheme) private var scheme
  @ViewState private var tab: Int?
  private var canEdit: Bool {
    entry.editable && choice != .agent && !(entry.incoming == nil && choice == .automatic)
  }
  private var page: Int { tab ?? (draft != nil ? 2 : entry.conflict ? 1 : 0) }
  private var buffer: String {
    draft ?? entry.proposal?.text ?? entry.incoming?.text ?? entry.local?.text ?? ""
  }
  private var editor: Binding<String> {
    Binding(
      get: { buffer },
      set: { value in
        draft = value
        choice = nil
        kept.remove(entry.path)
      })
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(verbatim: entry.path).font(.headline).lineLimit(1).truncationMode(.middle)
          .textSelection(.enabled)
        Spacer()
        Text(entry.status).foregroundStyle(.secondary)
      }
      if let blocked = entry.blocked {
        Text(blocked).foregroundStyle(.secondary)
        Spacer()
      } else {
        Picker("Comparação", selection: Binding(get: { page }, set: { tab = $0 })) {
          Text("Diff do agente").tag(0)
          Text("Lado a lado").tag(1)
          Text(canEdit ? "Editar resultado" : "Resultado").tag(2)
        }.labelsHidden().pickerStyle(.segmented)
        if page == 0 {
          ScrollView {
            Text(coloredDiff(String(entry.diff.prefix(100000)), scheme: scheme))
              .font(.system(.body, design: .monospaced)).textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading).padding(10)
            if entry.diff.utf8.count > 100000 {
              Text("Prévia parcial. Confira as versões lado a lado.")
            }
          }.background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        } else if page == 1 {
          let differences = lineDifferences()
          HStack(spacing: 10) {
            version("Projeto atual", entry.local, changed: differences.0, added: false)
            version(provider.name, entry.incoming, changed: differences.1, added: true)
          }
        } else if canEdit {
          if let block = MergeBlock(buffer) {
            HStack {
              Text("Resolver primeiro trecho").font(.callout)
              Spacer()
              Button("Projeto") { editor.wrappedValue = block.choosing(.project) }
              Button("Agente") { editor.wrappedValue = block.choosing(.agent) }
              Button("Ambos") { editor.wrappedValue = block.choosing(.both) }
            }
          }
          CodeEditor(text: editor).clipShape(RoundedRectangle(cornerRadius: 8))
          if MergeEntry.hasMarkers(buffer) {
            Text("Resolva os trechos marcados antes de aprovar a edição.").font(.callout)
              .foregroundStyle(.secondary)
          }
        } else {
          version(
            "Resultado",
            choice == .agent ? entry.incoming : entry.conflict ? entry.local : entry.proposal)
        }
        if entry.selectable {
          controls
        } else {
          Label("O projeto já inclui esta mudança.", systemImage: "checkmark.circle")
        }
      }
    }
  }
  @ViewBuilder private var controls: some View {
    if choice != nil {
      HStack {
        Label(
          choice == .agent
            ? "Versão do agente aprovada"
            : choice == .automatic ? "Mudança aprovada" : "Edição aprovada",
          systemImage: "checkmark.circle.fill")
        Spacer()
        Button("Desmarcar") { choice = nil }
      }
    } else {
      HStack {
        if entry.conflict {
          Button(kept.contains(entry.path) ? "Projeto mantido" : "Manter projeto") {
            kept.insert(entry.path)
          }.disabled(kept.contains(entry.path)).help("Excluir este arquivo do merge")
        }
        if draft != nil { Button("Restaurar prévia") { draft = nil } }
        Spacer(minLength: 0)
        if draft != nil && page != 2 {
          Button("Rever edição") { tab = 2 }
        } else if page == 2 && canEdit {
          Button("Aprovar edição") {
            draft = buffer
            approve(.edited(buffer))
          }
          .disabled(MergeEntry.hasMarkers(buffer) || Data(buffer.utf8) == entry.local?.bytes)
        } else if entry.conflict {
          Button(entry.incoming == nil ? "Aprovar exclusão" : "Usar arquivo do agente") {
            approve(.agent)
          }
          .help("Substituir o arquivo inteiro pela versão do agente")
        } else {
          Button(entry.incoming == nil ? "Aprovar exclusão" : "Aprovar arquivo") {
            approve(.automatic)
          }
        }
      }
    }
  }
  private func approve(_ value: MergeChoice) {
    choice = value
    kept.remove(entry.path)
  }
  private func lineDifferences() -> (Set<Int>, Set<Int>) {
    guard let a = entry.local?.text, let b = entry.incoming?.text,
      a.utf8.count + b.utf8.count < 120000
    else { return ([], []) }
    let left = a.components(separatedBy: "\n")
    let right = b.components(separatedBy: "\n")
    guard left.count + right.count < 1600 else { return ([], []) }
    var removed = Set<Int>()
    var inserted = Set<Int>()
    for change in right.difference(from: left) {
      switch change {
      case .remove(let index, _, _): removed.insert(index)
      case .insert(let index, _, _): inserted.insert(index)
      }
    }
    return (removed, inserted)
  }
  private func highlighted(_ value: MergeVersion?, _ changed: Set<Int>, _ added: Bool)
    -> AttributedString
  {
    let body = description(value)
    guard !changed.isEmpty else { return AttributedString(body) }
    let lines = body.components(separatedBy: "\n")
    var result = AttributedString()
    let tone: SessionOutcome.Tone = added ? .good : .bad
    for (i, line) in lines.enumerated() {
      var row = AttributedString(line + (i == lines.count - 1 ? "" : "\n"))
      if changed.contains(i) {
        row.foregroundColor = tone.ink(scheme)
        row.backgroundColor = tone.wash(scheme)
      }
      result.append(row)
    }
    return result
  }
  private func version(
    _ title: String, _ value: MergeVersion?, changed: Set<Int> = [], added: Bool = true
  ) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.headline)
      ScrollView {
        Text(highlighted(value, changed, added)).font(.system(.body, design: .monospaced))
          .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(10)
      }.background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
    }.frame(maxWidth: .infinity)
  }
  private func description(_ value: MergeVersion?) -> String {
    guard let value else { return "Arquivo ausente" }
    if let text = value.text {
      if text.isEmpty { return "Arquivo vazio" }
      return text.count > 100000 ? String(text.prefix(100000)) + "\n… prévia parcial" : text
    }
    let digest = SHA256.hash(data: value.bytes).map { String(format: "%02x", $0) }.joined()
    return "Arquivo binário · \(value.bytes.count) bytes\nSHA-256\n" + digest
  }
}

// A code buffer must not convert quotes, dashes or spelling while resolving a conflict.
private struct CodeEditor: NSViewRepresentable {
  @Binding var text: String
  final class Coordinator: NSObject, NSTextViewDelegate {
    var binding: Binding<String>
    init(_ binding: Binding<String>) { self.binding = binding }
    func textDidChange(_ notification: Notification) {
      if let editor = notification.object as? NSTextView { binding.wrappedValue = editor.string }
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator($text) }
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    guard let editor = scroll.documentView as? NSTextView else { return scroll }
    editor.isRichText = false
    editor.allowsUndo = true
    editor.font = .monospacedSystemFont(ofSize: 13, weight: .regular)
    editor.textContainerInset = NSSize(width: 8, height: 8)
    editor.isAutomaticQuoteSubstitutionEnabled = false
    editor.isAutomaticDashSubstitutionEnabled = false
    editor.isAutomaticTextReplacementEnabled = false
    editor.isAutomaticSpellingCorrectionEnabled = false
    editor.isContinuousSpellCheckingEnabled = false
    editor.setAccessibilityLabel("Resultado do merge")
    editor.string = text
    editor.delegate = context.coordinator
    return scroll
  }
  func updateNSView(_ view: NSScrollView, context: Context) {
    context.coordinator.binding = $text
    if let editor = view.documentView as? NSTextView, editor.string != text { editor.string = text }
  }
}

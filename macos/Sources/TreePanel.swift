import AppKit
import SwiftUI

struct TreePanel: View {
  @ObservedObject var library: Library
  let id: UUID
  @Environment(\.dismiss) private var dismiss
  @ViewState private var selection: UUID?
  @ViewState private var reviewing: OrbitTree?
  private var activity: HubActivity? { library.activities.first { $0.id == id } }

  var body: some View {
    if let reviewing {
      MergeReview(library: library, id: id, tree: reviewing) { self.reviewing = nil }
    } else {
      panel
    }
  }
  private var panel: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Label("Worktrees", systemImage: "arrow.triangle.branch").font(TypeKit.text(21, .medium))
        Spacer()
        Button("Fechar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if let item = activity, let trees = item.worktrees, let first = trees.first {
        let tree =
          trees.first { $0.id == selection } ?? trees.last { !$0.removed && $0.id != id } ?? first
        Picker("Agente", selection: Binding(get: { tree.id }, set: { selection = $0 })) {
          ForEach(trees) { copy in
            Text(title(copy, item: item)).tag(copy.id)
          }
        }.disabled(library.treeMaintenance.contains(id))
        TreeDetail(library: library, id: id, tree: tree) { reviewing = tree }.id(tree.id)
      } else {
        Text("Atividade indisponível.")
      }
    }.padding(24).frame(width: 720, height: 540, alignment: .topLeading)
  }

  private func title(_ tree: OrbitTree, item: HubActivity) -> String {
    let task = item.turns.flatMap(\.subagents).first { $0.id == tree.id }?.task ?? ""
    let role = tree.id == id ? "Principal" : String(HubPlan.displayFocus(task).prefix(46))
    return tree.provider.name + " · " + role + " · " + tree.id.uuidString.prefix(6)
      + (tree.removed ? " (removido)" : "")
  }
}

private struct TreeDetail: View {
  @ObservedObject var library: Library
  let id: UUID
  let tree: OrbitTree
  let review: () -> Void
  @Environment(\.colorScheme) private var scheme
  @ViewState private var result: TreeReport?
  @ViewState private var notice: String?
  @ViewState private var includeNew = false
  @ViewState private var refresh = UUID()
  @ViewState private var confirm = false
  @ViewState private var exporting = false
  private var running: Bool {
    library.executing(id) || library.folderInUse(tree.folder, excluding: id)
  }
  private var locked: Bool { running || exporting || library.treeMaintenance.contains(id) }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(tree.branch).font(.callout.monospaced()).textSelection(.enabled)
        Spacer()
        Button {
          copyText(tree.branch)
        } label: {
          Image(systemName: "doc.on.doc")
        }.help("Copiar branch")
      }
      if tree.removed {
        Text("Cópia removida. A branch foi mantida no repositório.").foregroundStyle(.secondary)
      } else {
        HStack {
          Text(tree.folder).lineLimit(1).truncationMode(.middle).help(tree.folder).textSelection(
            .enabled)
          Spacer()
          Button("Finder") { NSWorkspace.shared.open(URL(fileURLWithPath: tree.folder)) }
          Button {
            refresh = UUID()
          } label: {
            Image(systemName: "arrow.clockwise")
          }.help("Atualizar comparação")
        }.foregroundStyle(.secondary)
        Divider()
        if let result {
          HStack {
            Text(
              "Base " + tree.base.prefix(8)
                + (result.head == tree.base ? "" : " → " + result.head.prefix(8))
            ).font(.headline)
            Spacer()
            Text(running ? "Em execução" : result.clean ? "Cópia limpa" : "Há arquivos locais")
              .foregroundStyle(.secondary)
          }
          ScrollView {
            VStack(alignment: .leading, spacing: 12) {
              if !result.files.isEmpty { Text(verbatim: result.files) }
              if !result.newFiles.isEmpty {
                Text(
                  verbatim: "Novos arquivos sem rastreamento\n"
                    + result.newFiles.joined(separator: "\n"))
              }
              if result.diff.isEmpty && result.newFiles.isEmpty {
                Text("Nenhuma diferença visível em relação à base.")
              } else {
                Text(coloredDiff(result.diff, scheme: scheme))
              }
            }.font(.system(.callout, design: .monospaced)).textSelection(.enabled)
              .frame(maxWidth: .infinity, alignment: .leading).padding(12)
          }.background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
          if !result.newFiles.isEmpty {
            Toggle(
              "Incluir os arquivos novos no patch (\(result.newFiles.count))", isOn: $includeNew
            )
            .toggleStyle(.checkbox).disabled(locked)
          }
          HStack {
            Button("Remover cópia…", role: .destructive) { confirm = true }
              .disabled(locked || !result.clean)
              .help(
                "Somente cópias limpas, sem arquivos locais ou ignorados. A branch é preservada.")
            Spacer()
            Button("Exportar patch…") { export(result) }
              .disabled(locked || (result.files.isEmpty && !includeNew))
            Button("Revisar e integrar…", action: review).buttonStyle(.borderedProminent)
              .disabled(locked || (result.files.isEmpty && result.newFiles.isEmpty))
          }
          Text("Revise os arquivos deste agente e escolha o que integrar na pasta de origem.")
            .font(.caption).foregroundStyle(.secondary)
        } else if notice == nil {
          ProgressView("Comparando com o commit inicial…")
        }
        if let notice {
          Text(notice).font(.callout).textSelection(.enabled)
          if result == nil { Button("Revisar e integrar…", action: review).disabled(locked) }
        }
      }
    }
    .task(id: refresh) {
      result = nil
      notice = nil
      includeNew = false
      guard !tree.removed else { return }
      do {
        let report = try await library.git.report(tree)
        if !Task.isCancelled { result = report }
      } catch { if !Task.isCancelled { notice = error.localizedDescription } }
    }
    .onChange(of: running) { _, _ in refresh = UUID() }
    .alert("Remover a cópia local?", isPresented: $confirm) {
      Button("Cancelar", role: .cancel) {}
      Button("Remover", role: .destructive) { remove() }
    } message: {
      Text(
        tree.id == id
          ? "A branch será mantida. Esta atividade ficará apenas para consulta."
          : "A branch e os commits serão mantidos.")
    }
  }

  private func export(_ report: TreeReport) {
    let panel = NSSavePanel()
    panel.nameFieldStringValue = tree.branch.replacingOccurrences(of: "/", with: "-") + ".patch"
    guard panel.runModal() == .OK, let url = panel.url, !locked else { return }
    exporting = true
    let paths = includeNew ? report.newFiles : []
    Task {
      defer { exporting = false }
      do {
        let data = try await library.git.export(tree, including: paths)
        try data.write(to: url, options: .atomic)
        notice = "Patch salvo em " + url.path
      } catch { notice = error.localizedDescription }
    }
  }

  private func remove() {
    guard !locked, library.treeMaintenance.insert(id).inserted else { return }
    Task {
      defer { library.treeMaintenance.remove(id) }
      do {
        try await library.git.removeClean(tree)
        if let i = library.activities.firstIndex(where: { $0.id == id }),
          let j = library.activities[i].worktrees?.firstIndex(where: { $0.id == tree.id })
        {
          library.activities[i].worktrees?[j].removed = true
          library.saveActivities()
        }
      } catch { notice = error.localizedDescription }
    }
  }
}

func coloredDiff(_ diff: String, scheme: ColorScheme) -> AttributedString {
  let lines = diff.split(separator: "\n", omittingEmptySubsequences: false)
  guard lines.count < 1200 else { return AttributedString(diff) }
  var preview = AttributedString()
  for line in lines {
    var text = AttributedString(String(line) + "\n")
    if line.hasPrefix("+") {
      text.foregroundColor = SessionOutcome.Tone.good.ink(scheme)
    } else if line.hasPrefix("-") {
      text.foregroundColor = SessionOutcome.Tone.bad.ink(scheme)
    } else if line.hasPrefix("@@") {
      text.foregroundColor = scheme == .dark ? Color.lilac : Color.violet
    }
    preview.append(text)
  }
  return preview
}

import AppKit
import SwiftUI

struct AgentChange: Codable, Identifiable, Equatable {
  enum Kind: String, Codable {
    case create, edit, write, delete
    var title: String {
      switch self {
      case .create: "Criado"
      case .edit: "Editado"
      case .write: "Gravado"
      case .delete: "Excluído"
      }
    }
  }
  var id = UUID()
  var at = Date()
  let provider: Provider
  let sub: UUID?
  var kind: Kind
  let path: String
  var added: Int?
  var removed: Int?
  // Only metadata survives the session. A patch can contain private source or credentials.
  var patch: String?
  var treeID: UUID?
  var reviewKey: String { (treeID?.uuidString ?? "direct") + ":" + path }
  enum CodingKeys: String, CodingKey {
    case id, at, provider, sub, kind, path, added, removed, treeID
  }
  mutating func preview(_ diff: String) {
    guard !diff.isEmpty else { return }
    let head = String(diff.prefix(6000))
    patch = head + (head.endIndex < diff.endIndex ? "\n… prévia parcial" : "")
  }

  static func relative(_ path: String, in folder: String) -> String? {
    guard folder.hasPrefix("/"), !path.isEmpty,
      !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains)
    else { return nil }
    let root = URL(fileURLWithPath: folder, isDirectory: true).standardizedFileURL
    let file = URL(fileURLWithPath: path, relativeTo: root).standardizedFileURL
    let prefix = root.path == "/" ? "/" : root.path + "/"
    guard file.path.hasPrefix(prefix), file.path.count > prefix.count else { return nil }
    return String(file.path.dropFirst(prefix.count))
  }
}

// A stream belongs to one CLI process. Never infer authorship from a shared working tree.
struct ChangeTracker {
  let provider: Provider
  let folder: String
  let sub: UUID?
  private var pending = [String: AgentChange]()
  private var completed = Set<String>()

  init(provider: Provider, folder: String, sub: UUID?) {
    self.provider = provider
    self.folder = folder
    self.sub = sub
  }
  private typealias Object = [String: Any]
  mutating func consume(_ line: String) -> [AgentChange] {
    guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object else {
      return []
    }
    if provider == .codex { return codex(event) }
    return claude(event)
  }
  private mutating func codex(_ event: Object) -> [AgentChange] {
    guard event["type"] as? String == "item.completed", let item = event["item"] as? Object,
      item["type"] as? String == "file_change",
      ["completed", "success"].contains(item["status"] as? String ?? "completed"),
      let changes = item["changes"] as? [Object]
    else { return [] }
    if let id = item["id"] as? String, !completed.insert(id).inserted { return [] }
    return changes.compactMap { entry in
      guard let raw = entry["path"] as? String, let path = AgentChange.relative(raw, in: folder)
      else { return nil }
      let kind: AgentChange.Kind
      switch entry["kind"] as? String {
      case "add", "create": kind = .create
      case "delete", "remove": kind = .delete
      case "update", "modify": kind = .edit
      default: return nil
      }
      var change = AgentChange(provider: provider, sub: sub, kind: kind, path: path)
      if let diff = entry["diff"] as? String {
        change.preview(diff)
        let lines = diff.split(separator: "\n")
        change.added = lines.filter { $0.hasPrefix("+") && !$0.hasPrefix("+++ ") }.count
        change.removed = lines.filter { $0.hasPrefix("-") && !$0.hasPrefix("--- ") }.count
      }
      return change
    }
  }
  private mutating func claude(_ event: Object) -> [AgentChange] {
    guard let message = event["message"] as? Object, let blocks = message["content"] as? [Object]
    else { return [] }
    var results = [AgentChange]()
    for block in blocks {
      if event["type"] as? String == "assistant", block["type"] as? String == "tool_use",
        let tool = block["name"] as? String,
        ["Write", "Edit", "MultiEdit", "NotebookEdit"].contains(tool),
        let input = block["input"] as? Object,
        let raw = (input["file_path"] ?? input["notebook_path"]) as? String,
        let path = AgentChange.relative(raw, in: folder),
        let id = block["id"] as? String, !completed.contains(id)
      {
        pending[id] = AgentChange(
          provider: provider, sub: sub, kind: tool == "Write" ? .write : .edit, path: path)
      } else if event["type"] as? String == "user", block["type"] as? String == "tool_result",
        let id = block["tool_use_id"] as? String, var change = pending.removeValue(forKey: id),
        completed.insert(id).inserted, block["is_error"] as? Bool != true
      {
        change.at = Date()
        if blocks.count == 1, let result = event["tool_use_result"] as? Object {
          if result["type"] as? String == "create" { change.kind = .create }
          if result["type"] as? String == "update" { change.kind = .edit }
          if let patch = result["structuredPatch"] as? [Object], !patch.isEmpty {
            let lines = patch.flatMap { $0["lines"] as? [String] ?? [] }
            change.preview(lines.joined(separator: "\n"))
            change.added = lines.filter { $0.hasPrefix("+") }.count
            change.removed = lines.filter { $0.hasPrefix("-") }.count
          }
        }
        results.append(change)
      }
    }
    return results
  }
}

struct FileReview: Identifiable {
  let path: String
  let changes: [AgentChange]
  let reviewed: Bool
  var id: String { changes[0].reviewKey }
  var treeID: UUID? { changes.first?.treeID }
}

extension HubActivity {
  func fileReviews(provider: Provider? = nil) -> [FileReview] {
    let scoped = (changes ?? []).reversed().filter { provider == nil || provider == $0.provider }
    let groups = Dictionary(grouping: scoped, by: \.reviewKey)
    let seen = reviewedOperations ?? []
    var paths = Set<String>()
    return scoped.compactMap { change in
      guard paths.insert(change.reviewKey).inserted, let operations = groups[change.reviewKey]
      else {
        return nil
      }
      return FileReview(
        path: change.path, changes: operations,
        reviewed: operations.allSatisfy { seen.contains($0.id) })
    }
  }
}

struct ChangeLog: View {
  @ObservedObject var library: Library
  let id: UUID
  @Environment(\.dismiss) private var dismiss
  @ViewState private var filter: Provider?
  @ViewState private var remaining = false
  @ViewState private var query = ""
  @ViewState private var added = false
  private var activity: HubActivity? { library.visibleActivities.first { $0.id == id } }
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      HStack {
        Text("Revisar alterações").font(TypeKit.text(22, .semibold))
        Spacer()
        if library.executing(id) {
          Button(
            library.cancelling.contains(id) ? "Cancelando…" : "Cancelar execução",
            role: .destructive
          ) {
            library.cancelActivity(id)
          }.disabled(library.cancelling.contains(id)).help("Parar sem desfazer alterações")
        }
        Button(added ? "Ver rascunho" : "Fechar") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if let activity {
        let files = activity.fileReviews(provider: filter)
        let done = files.filter(\.reviewed).count
        let visible = files.filter {
          (!remaining || !$0.reviewed)
            && (query.isEmpty || $0.path.localizedStandardContains(query))
        }
        HStack {
          Text(shortPath(activity.folder)).lineLimit(1).truncationMode(.middle).help(
            activity.folder)
          Spacer()
          Text("\(done) de \(files.count) arquivos revisados").monospacedDigit()
        }.foregroundStyle(.secondary)
        ProgressView(value: Double(done), total: Double(max(files.count, 1)))
          .accessibilityLabel("Progresso da revisão")
        HStack(spacing: 14) {
          Picker("Agente", selection: $filter) {
            Text("Todos").tag(nil as Provider?)
            ForEach(Provider.allCases, id: \.self) { p in
              Text(p.name).tag(Optional(p))
            }
          }.labelsHidden().pickerStyle(.segmented).fixedSize()
          Spacer()
          TextField("Buscar arquivo", text: $query).textFieldStyle(.roundedBorder).frame(
            maxWidth: 180)
          Toggle("Só pendentes", isOn: $remaining)
        }
        if visible.isEmpty {
          ContentUnavailableView(
            files.isEmpty ? "Nenhuma edição registrada" : "Nenhum arquivo nesta seleção",
            systemImage: files.isEmpty ? "doc.text.magnifyingglass" : "checkmark.circle",
            description: Text(
              files.isEmpty
                ? "As edições informadas pelos agentes aparecerão aqui."
                : "Confira os filtros ou a busca por arquivo."))
        } else {
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 13) {
              ForEach(visible) { file in
                ReviewRow(
                  file: file, activity: activity,
                  mark: { checked in
                    library.setReviewed(id, operations: file.changes.map(\.id), reviewed: checked)
                  },
                  feedback: { text in
                    let tree = activity.worktrees?.first { $0.id == file.treeID }
                    let context = tree.map { "Referência do pedido: " + $0.branch + ".\n" } ?? ""
                    library.prepareFeedback(id, path: file.path, comment: context + text)
                    added = true
                  })
                Divider()
              }
            }.padding(.top, 5)
          }
        }
        if added {
          Label(
            "Comentário incluído no rascunho desta atividade. Confira antes de enviar.",
            systemImage: "pencil"
          )
          .foregroundStyle(Color.accentColor).font(.callout)
        } else {
          Text(
            "A revisão vale para as edições do agente filtrado. Comandos de Terminal podem não aparecer. Trechos de código ficam disponíveis só nesta sessão."
          )
          .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
    }.padding(22).frame(width: 680, height: 502)
  }
}

private struct ReviewRow: View {
  let file: FileReview
  let activity: HubActivity
  let mark: (Bool) -> Void
  let feedback: (String) -> Void
  @ViewState private var comment = ""
  @ViewState private var editing = false

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      if let tree = activity.worktrees?.first(where: { $0.id == file.treeID }) {
        Text(tree.branch).font(.caption.monospaced()).foregroundStyle(.secondary).textSelection(
          .enabled)
      }
      HStack(spacing: 10) {
        Toggle("Revisado", isOn: Binding(get: { file.reviewed }, set: mark))
          .toggleStyle(.checkbox).labelsHidden().help("Marcar as edições exibidas como revisadas")
        Text(file.path).font(TypeKit.text(14, .medium)).lineLimit(1).truncationMode(.middle)
          .foregroundStyle(file.reviewed ? .secondary : .primary).help(file.path)
        Spacer(minLength: 4)
        Button {
          editing = true
        } label: {
          Label("Pedir ajuste", systemImage: "bubble.left")
        }
        .popover(isPresented: $editing) {
          VStack(alignment: .leading, spacing: 10) {
            Text(file.path).font(.headline).lineLimit(1).truncationMode(.middle)
            TextField("O que deve mudar neste arquivo?", text: $comment, axis: .vertical)
              .lineLimit(3...7).textFieldStyle(.roundedBorder)
            Text("O pedido ficará no rascunho para \(activity.agent.name).").font(.callout)
              .foregroundStyle(.secondary)
            HStack {
              Button("Cancelar") { editing = false }.keyboardShortcut(.cancelAction)
              Spacer()
              Button("Adicionar ao rascunho") {
                feedback(comment)
                comment = ""
                editing = false
              }.disabled(comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .keyboardShortcut(.return, modifiers: .command)
            }
          }.padding(18).frame(width: 360)
        }
        Button {
          copyText(file.path)
        } label: {
          Image(systemName: "doc.on.doc")
        }
        .help("Copiar caminho relativo").accessibilityLabel("Copiar caminho relativo")
        Button(action: reveal) { Image(systemName: "folder") }
          .help("Mostrar no Finder").accessibilityLabel("Mostrar no Finder")
      }
      ForEach(file.changes) { change in
        operation(change)
      }
    }
  }
  private func operation(_ change: AgentChange) -> some View {
    let worker = activity.turns.lazy.flatMap(\.subagents).first { $0.id == change.sub }
    return VStack(alignment: .leading, spacing: 6) {
      HStack(spacing: 7) {
        AgentIcon(provider: change.provider, size: 16)
        Text(
          change.provider.name + " · " + (worker.map { HubPlan.seatTitle($0.role) } ?? "Principal")
        )
        .help(worker?.assignment ?? activity.title)
        Text(change.kind.title).foregroundStyle(.secondary)
        if let added = change.added, let removed = change.removed {
          Text("+\(added)").foregroundStyle(.green)
          Text("−\(removed)").foregroundStyle(.red)
        }
        Spacer()
        Text(change.at, format: .dateTime.day().month().hour().minute().second()).foregroundStyle(
          .secondary)
      }.font(TypeKit.text(12))
      if let patch = change.patch {
        DisclosureGroup("Ver trecho desta sessão") {
          ScrollView([.vertical, .horizontal]) {
            Text(verbatim: patch).font(.system(size: 12, design: .monospaced))
              .textSelection(.enabled).fixedSize().padding(10)
          }.frame(height: 118).background(
            Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
        }.font(.callout)
      }
    }.padding(.leading, 24)
  }
  private func reveal() {
    let folder: String
    if let run = file.treeID {
      guard let tree = activity.worktrees?.first(where: { $0.id == run && !$0.removed }) else {
        return
      }
      folder = tree.folder
    } else {
      folder = activity.folder
    }
    let file = URL(fileURLWithPath: folder).appendingPathComponent(file.path)
    let root = URL(fileURLWithPath: folder).resolvingSymlinksInPath()
    guard AgentChange.relative(file.resolvingSymlinksInPath().path, in: root.path) != nil else {
      return
    }
    NSWorkspace.shared.activateFileViewerSelecting([
      FileManager.default.fileExists(atPath: file.path) ? file : file.deletingLastPathComponent()
    ])
  }
}

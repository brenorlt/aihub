import AppKit
import SwiftUI

enum HubPhase: String, Codable {
  case running, waiting, done, failed, cancelled
  var label: String {
    switch self {
    case .running: "Em andamento"
    case .waiting: "Aguardando você"
    case .done: "Concluída"
    case .cancelled: "Cancelada"
    case .failed: "Falhou"
    }
  }
  var symbol: String {
    switch self {
    case .running: "circle.dashed"
    case .waiting: "questionmark.circle"
    case .done: "checkmark.circle"
    case .cancelled: "stop.circle"
    case .failed: "xmark.circle"
    }
  }
  func ink(_ scheme: ColorScheme) -> Color {
    switch self {
    case .running: scheme == .dark ? .lilac : .violet
    case .waiting: Color(red: 0.86, green: 0.52, blue: 0.16)
    case .done: SessionOutcome.Tone.good.ink(scheme)
    case .cancelled: .secondary
    case .failed: SessionOutcome.Tone.bad.ink(scheme)
    }
  }
  func wash(_ scheme: ColorScheme) -> Color {
    switch self {
    case .running: (scheme == .dark ? Color.lilac : Color.violet).opacity(0.16)
    case .waiting: Color(red: 0.86, green: 0.52, blue: 0.16).opacity(0.16)
    case .done: SessionOutcome.Tone.good.wash(scheme)
    case .cancelled: .secondary.opacity(0.12)
    case .failed: SessionOutcome.Tone.bad.wash(scheme)
    }
  }
}

struct HubEvent: Codable, Identifiable, Equatable {
  var id = UUID()
  var at = Date()
  var text: String
  var phase: HubPhase?
  var integratedFiles: Int?
}

struct HubSubagent: Codable, Identifiable, Equatable {
  var id = UUID()
  var task: String
  var focus = ""
  var role = "executar"
  var agent: AgentMark
  var phase: HubPhase = .running
  var text = ""
  // Contract shown in the plan: where the agent may work and what proves it finished.
  var scope: String?
  var done: String?
  // Live lane: what it is doing now, what it ran and when. Older saved items have none of these.
  var steps: [HubStep]?
  var commands: Int?
  var testsPassed: Int?
  var testsFailed: Int?
  var started: Date?
  var ended: Date?
  // Subagents that must finish first. Their results go into this one's brief.
  var after: [UUID]?
  var assignment: String { focus.isEmpty ? HubPlan.displayFocus(task) : focus }
}

struct HubTurn: Codable, Identifiable, Equatable {
  var id = UUID()
  var user: Bool
  var text: String
  var subagents: [HubSubagent] = []
}

struct HubTask: Equatable {
  var id = UUID()
  var agent: AgentMark
  var role = "executar"
  var focus = ""
  var task: String
  var scope = ""
  var done = ""
  var after: [UUID] = []
}

// One subagent in a plan that waits for the person's approval before anything runs.
struct PlanCard: Codable, Identifiable, Equatable {
  var id = UUID()
  var agent: AgentMark
  var role = "implementar"
  var task: String
  var scope = ""
  var done = ""
  var after: [UUID]?
  init(
    agent: AgentMark, role: String = "implementar", task: String, scope: String = "",
    done: String = "", after: [UUID] = []
  ) {
    self.after = after.isEmpty ? nil : after
    self.agent = agent
    self.role = role
    self.task = task
    self.scope = scope
    self.done = done
  }
  init(_ task: HubTask) {
    self.init(
      agent: task.agent, role: task.role == "executar" ? "implementar" : task.role, task: task.task,
      scope: task.scope, done: task.done, after: task.after)
    id = task.id
  }
  var cleaned: PlanCard {
    var card = self
    card.task = task.trimmingCharacters(in: .whitespacesAndNewlines)
    card.scope = scope.trimmingCharacters(in: .whitespacesAndNewlines)
    card.done = done.trimmingCharacters(in: .whitespacesAndNewlines)
    return card
  }
  var hubTask: HubTask {
    HubTask(
      id: id, agent: agent, role: role, task: task, scope: scope, done: done, after: after ?? [])
  }
}

// Decode only complete lines. Pipe reads may split a multi-byte UTF-8 character.
struct AgentLines {
  private var pending = Data()
  mutating func consume(_ bytes: Data) -> [String] {
    var lines = [String]()
    var start = bytes.startIndex
    for end in bytes.indices where bytes[end] == 10 {
      pending.append(bytes[start..<end])
      if !pending.isEmpty { lines.append(String(decoding: pending, as: UTF8.self)) }
      pending.removeAll(keepingCapacity: true)
      start = bytes.index(after: end)
    }
    pending.append(bytes[start...])
    return lines
  }
}

enum HubPlan {
  // Cards in one plan. How many run at once is Library.parallel.
  static let limit = 8
  static let roles = ["implementar", "revisar", "testar"]
  static func number(_ index: Int) -> String { String(format: "%02d", index + 1) }
  static let guide = """

    Se der para responder direto, responda em texto e não use o bloco abaixo.
    Se o pedido tiver partes que outros agentes podem fazer em paralelo, não execute essas partes e não altere arquivos: proponha um plano. A pessoa revisa e aprova o plano antes de os agentes começarem. Termine com este bloco e nada depois:

    ```orbit-subagents
    [{"agent":"codex","role":"implementar","task":"um objetivo autocontido","scope":"src/checkout","done":"os testes de checkout passam"},{"agent":"claude","role":"revisar","task":"revisar o que o primeiro fez","scope":"","done":"lista de riscos com arquivo e linha","after":[1]}]
    ```

    No máximo 8. agent só pode ser claude ou codex. role: implementar, revisar ou testar. Cada task se sustenta sozinha. scope diz onde o agente pode mexer (vazio se for livre). done diz como saber que a parte terminou. after lista os números das partes anteriores que precisam terminar antes desta começar; omita quando ela pode começar já.
    """
  static func tasks(in text: String) -> [HubTask] {
    guard let start = text.range(of: "```orbit-subagents") else { return [] }
    let rest = text[start.upperBound...]
    guard let end = rest.range(of: "```") else { return [] }
    let body = rest[..<end.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
    guard let data = body.data(using: .utf8),
      let rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
    else { return [] }
    var made = [HubTask]()
    var number = [Int: UUID]()
    for (index, row) in rows.prefix(limit).enumerated() {
      guard var task = parse(row) else { continue }
      // Only earlier parts can come first, so a plan can never wait on itself.
      task.after = (row["after"] as? [Any] ?? []).compactMap { ($0 as? Int).flatMap { number[$0] } }
      number[index + 1] = task.id
      made.append(task)
    }
    return made
  }
  private static func parse(_ row: [String: Any]) -> HubTask? {
    guard let task = (row["task"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
      !task.isEmpty
    else { return nil }
    guard let name = (row["agent"] as? String)?.lowercased(), ["claude", "codex"].contains(name)
    else { return nil }
    let agent: AgentMark = name == "codex" ? .codex : .claude
    func field(_ key: String) -> String {
      (row[key] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    }
    let role = field("role")
    return HubTask(
      agent: agent, role: role.isEmpty ? "executar" : role, task: task, scope: field("scope"),
      done: field("done"))
  }

  static func visible(_ text: String) -> String {
    guard let start = text.range(of: "```orbit-subagents") else {
      return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    let head = String(text[..<start.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
    return head.isEmpty ? "Separando o trabalho…" : head
  }
  static func close(user: String, results: [HubSubagent]) -> String {
    var lines = [
      "As partes terminaram. Responda à pessoa em texto. Não use o bloco orbit-subagents.",
      "Pedido:\n" + user,
    ]
    for sub in results {
      lines.append(
        sub.agent.name + " · " + sub.task + "\n" + (sub.text.isEmpty ? sub.phase.label : sub.text))
    }
    return lines.joined(separator: "\n\n")
  }
  // What an earlier subagent left for this one: who it was, what it said and where its copy is.
  struct Handoff: Equatable {
    var title: String
    var text: String
    var checkout: String?
  }
  static func brief(_ sub: HubSubagent, before: [Handoff] = []) -> String {
    var lines = ["Responda só esta tarefa. Não abra outro agente.", "", "Objetivo: " + sub.task]
    if let scope = sub.scope, !scope.isEmpty {
      lines.append("Onde mexer: " + scope + ". Não altere arquivos fora disso.")
    }
    if let done = sub.done, !done.isEmpty { lines.append("Pronto quando: " + done) }
    if !before.isEmpty {
      lines += ["", "Antes de você:"]
      for handoff in before {
        let said = handoff.text.trimmingCharacters(in: .whitespacesAndNewlines)
        lines.append(
          "- " + handoff.title + " terminou. "
            + (said.isEmpty ? "Sem resumo." : "Resumo: " + String(said.prefix(1200))))
        if let checkout = handoff.checkout {
          lines.append(
            "  As mudanças dele estão em " + checkout + ". Leia de lá o que precisar, sem alterar.")
        }
      }
    }
    lines += ["", "No fim, diga em poucas linhas o que fez e como verificou que terminou."]
    return lines.joined(separator: "\n")
  }
  static func displayFocus(_ task: String) -> String {
    let lines = task.split(whereSeparator: \.isNewline).map {
      $0.trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }
    let picked = lines.count > 1 ? lines[lines.count - 1] : (lines.first ?? task)
    return String(picked.prefix(180))
  }
  static func lead(_ prompt: String) -> String {
    let line = prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? prompt
    let clean = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return String(clean.prefix(180))
  }
  static func seatTitle(_ role: String) -> String {
    switch role {
    case "implementar", "executar", "desenvolvedor": return "Desenvolvedor"
    case "revisar", "testar", "teste": return "Testar"
    case "orquestrar", "orquestrador": return "Orquestrador"
    default:
      guard let first = role.first else { return "Desenvolvedor" }
      return first.uppercased() + role.dropFirst()
    }
  }
  static func boardLine(_ tasks: [HubTask]) -> String {
    tasks.count == 1 ? "Um agente na lateral." : "\(tasks.count) agentes na lateral."
  }
  static func prose(_ text: String) -> String {
    text.split(separator: "\n", omittingEmptySubsequences: false).map { raw in
      var line = String(raw).trimmingCharacters(in: .whitespaces)
      while line.hasPrefix("#") { line.removeFirst() }
      line = line.trimmingCharacters(in: .whitespaces)
      return line.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
    }.joined(separator: "\n")
  }
  static func lateralNote(_ text: String) -> Bool {
    text == "Um agente na lateral." || text.hasSuffix("agentes na lateral.")
  }
  static func requested(in prompt: String) -> [HubTask] {
    var tasks: [HubTask] = []
    for raw in prompt.split(whereSeparator: \.isNewline) {
      var line = raw.trimmingCharacters(in: .whitespaces)
      if line.hasPrefix("-") || line.hasPrefix("*") || line.hasPrefix("•") {
        line = line.dropFirst().trimmingCharacters(in: .whitespaces)
      }
      if let dot = line.firstIndex(of: "."), line[..<dot].allSatisfy(\.isNumber) {
        line = line[line.index(after: dot)...].trimmingCharacters(in: .whitespaces)
      }
      let lower = line.lowercased()
      let agent: AgentMark
      let mark: String
      if lower.hasPrefix("claude") {
        agent = .claude
        mark = "claude"
      } else if lower.hasPrefix("codex") {
        agent = .codex
        mark = "codex"
      } else {
        continue
      }
      var rest = line.dropFirst(mark.count).trimmingCharacters(in: .whitespaces)
      guard rest.hasPrefix(":") || rest.hasPrefix("-") || rest.hasPrefix("—") else { continue }
      rest = rest.dropFirst().trimmingCharacters(in: .whitespaces)
      guard !rest.isEmpty else { continue }
      tasks.append(HubTask(agent: agent, role: "executar", task: String(rest)))
      if tasks.count == limit { break }
    }
    return tasks
  }
}

struct HubActivity: Codable, Identifiable, Equatable {
  var id = UUID()
  var title: String
  var prompt: String
  var folder: String
  var created = Date()
  var agent: AgentMark
  var reason: String
  var phase: HubPhase
  var launched = false
  var sessionKey: String?
  var sessionUpdated: Date?
  // nil preserves direct execution for existing activities. An empty array still requires isolation.
  var worktrees: [OrbitTree]?
  var leadTree: OrbitTree? { worktrees?.first { $0.id == id } }
  func workingFolder(run: UUID) -> String? {
    guard let worktrees else { return folder }
    return worktrees.first { $0.id == run && !$0.removed }?.folder
  }
  var changes: [AgentChange]?
  var needsReview: Bool?
  var pinned: Bool?
  var reviewedOperations: Set<UUID>?
  // A plan waiting for approval. Nothing runs while it is set.
  var plan: [PlanCard]?
  var events: [HubEvent] = []
  var turns: [HubTurn] = []
  var crew: String {
    let subs = turns.flatMap(\.subagents)
    if subs.isEmpty { return agent.name + " · " + phase.label }
    return phase.label + " · " + agent.name
  }
  func recovered() -> Self {
    guard phase == .running else { return self }
    var item = self
    item.needsReview = true
    item.phase = .failed
    item.events.append(HubEvent(at: lastActivity, text: "Execução interrompida.", phase: .failed))
    for turn in item.turns.indices {
      for index in item.turns[turn].subagents.indices
      where item.turns[turn].subagents[index].phase == .running {
        item.turns[turn].subagents[index].phase = .failed
      }
    }
    item.turns.append(
      HubTurn(
        user: false,
        text: "A execução foi interrompida. Confira a sessão antes de enviar novamente."))
    return item
  }
  static func title(from prompt: String) -> String {
    let line = prompt.split(whereSeparator: \.isNewline).first.map(String.init) ?? prompt
    let clean = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    if clean.isEmpty { return "Atividade sem título" }
    return String(clean.prefix(80))
  }
  static var url: URL {
    BoardFile.url.deletingLastPathComponent().appendingPathComponent("activities-v1.json")
  }
  static func load(from url: URL = url) -> [HubActivity] {
    guard let data = try? Data(contentsOf: url) else { return [] }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    if let items = try? decoder.decode([HubActivity].self, from: data) { return items }
    guard var rows = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
      return []
    }
    for index in rows.indices {
      if rows[index]["turns"] == nil { rows[index]["turns"] = [] }
      if var turns = rows[index]["turns"] as? [[String: Any]] {
        for turn in turns.indices {
          if turns[turn]["subagents"] == nil { turns[turn]["subagents"] = [] }
          if var subs = turns[turn]["subagents"] as? [[String: Any]] {
            for sub in subs.indices {
              if subs[sub]["role"] == nil { subs[sub]["role"] = "executar" }
              if subs[sub]["focus"] == nil { subs[sub]["focus"] = "" }
            }
            turns[turn]["subagents"] = subs
          }
        }
        rows[index]["turns"] = turns
      }
    }
    guard let fixed = try? JSONSerialization.data(withJSONObject: rows) else { return [] }
    return (try? decoder.decode([HubActivity].self, from: fixed)) ?? []
  }
  static func save(_ items: [HubActivity], to url: URL = url) -> Bool {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .secondsSince1970
    guard let data = try? encoder.encode(items) else { return false }
    return LocalStorage.write(data, to: url)
  }
}

struct ActivityChoice: Equatable {
  var provider: Provider
  var reason: String
}

enum ActivityRoute {
  static func choose(
    enabled: Set<Provider>, usage: [Provider: ProviderUsage], folder: String,
    rows: [Conversation], preferred: Provider? = nil
  ) -> ActivityChoice? {
    if let preferred {
      guard enabled.contains(preferred) else { return nil }
      return ActivityChoice(provider: preferred, reason: "Agente escolhido por você.")
    }
    let options = Provider.allCases.filter { enabled.contains($0) }
    guard let first = options.first else { return nil }
    if options.count == 1 {
      return ActivityChoice(provider: first, reason: "Única fonte conectada.")
    }
    let ranked = options.compactMap { provider -> (Provider, Double)? in
      guard let left = usage[provider]?.session?.remaining else { return nil }
      return (provider, left)
    }.sorted { $0.1 > $1.1 }
    if let best = ranked.first, ranked.count == options.count, best.1 != ranked.last?.1 {
      let parts = ranked.map { "\($0.0.name) \(Int($0.1.rounded()))%" }.joined(separator: " · ")
      return ActivityChoice(
        provider: best.0, reason: "Mais capacidade na janela de 5 horas. " + parts + ".")
    }
    if let recent = rows.filter({ $0.folder == folder && enabled.contains($0.source) })
      .max(by: { $0.updated < $1.updated })
    {
      return ActivityChoice(
        provider: recent.source, reason: "Última sessão desta pasta foi neste agente.")
    }
    return ActivityChoice(provider: .claude, reason: "Claude Code fica com o empate.")
  }
}

enum HubLaunch {
  static func executable(_ provider: Provider) -> String? {
    provider.executable
  }
  static func codexArguments(folder: String, resume: String?) -> [String] {
    var args = ["exec", "--json", "--skip-git-repo-check", "-C", folder]
    if let resume { args += ["resume", resume] }
    return args + ["-"]
  }
  static func ready(_ provider: Provider) -> Bool {
    guard let exe = executable(provider) else { return false }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: exe)
    process.arguments = provider == .claude ? ["auth", "status"] : ["login", "status"]
    let pipe = Pipe()
    process.standardOutput = pipe
    process.standardError = pipe
    do {
      try process.run()
    } catch {
      return false
    }
    let text = String(data: pipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
    process.waitUntilExit()
    return process.terminationStatus == 0 && isReady(provider, text)
  }
  static func isReady(_ provider: Provider, _ text: String) -> Bool {
    if provider == .claude {
      return text.contains("\"loggedIn\": true") || text.contains("\"loggedIn\":true")
    }
    let lower = text.lowercased()
    if lower.contains("not logged") { return false }
    return lower.contains("logged in")
  }
  static func notice(in text: String) -> String? {
    guard let data = text.data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    if let message = object["message"] as? String, !message.isEmpty,
      (object["type"] as? String) == "error"
    {
      return message
    }
    if let error = object["error"] as? [String: Any],
      let message = error["message"] as? String, !message.isEmpty
    {
      return message
    }
    if let error = object["error"] as? String, !error.isEmpty { return error }
    return nil
  }
  static func plainNotice(_ message: String) -> String {
    let lower = message.lowercased()
    guard lower.contains("usage limit") else { return message }
    guard let range = lower.range(of: "try again at ") else { return "Limite do Codex esgotado." }
    let when = message[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
      .trimmingCharacters(in: CharacterSet(charactersIn: "."))
    return "Limite do Codex esgotado. Tenta de novo em \(when)."
  }
  static func sessionID(in text: String) -> String? {
    guard let data = text.data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return nil }
    for key in ["thread_id", "session_id", "sessionId"] {
      if let value = object[key] as? String, UUID(uuidString: value) != nil {
        return value.lowercased()
      }
    }
    return nil
  }
  static func assistantTexts(in text: String) -> [String] {
    guard let data = text.data(using: .utf8),
      let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    else { return [] }
    let type = object["type"] as? String ?? ""
    if type == "agent_message", let reply = object["text"] as? String, !reply.isEmpty {
      return [reply]
    }
    if type == "item.completed" || type == "item.updated",
      let item = object["item"] as? [String: Any]
    {
      return assistantTexts(in: json(item))
    }
    if type == "assistant", let message = object["message"] as? [String: Any] {
      return contentTexts(message["content"])
    }
    return []
  }
  private static func contentTexts(_ value: Any?) -> [String] {
    guard let blocks = value as? [[String: Any]] else { return [] }
    return blocks.compactMap { block in
      guard (block["type"] as? String) == "text", let text = block["text"] as? String, !text.isEmpty
      else { return nil }
      return text
    }
  }
  private static func json(_ object: [String: Any]) -> String {
    (try? JSONSerialization.data(withJSONObject: object)).flatMap {
      String(data: $0, encoding: .utf8)
    } ?? ""
  }
}

extension Library {
  var available: Set<Provider> { runnable.intersection(enabled).subtracting(quotaBlocked) }
  // Direct runs share files. Reserve their checkout until the process and its pipes finish.
  func folderInUse(_ folder: String, excluding id: UUID? = nil) -> Bool {
    guard !folder.isEmpty, !runs.isEmpty || !mergingRepositories.isEmpty else { return false }
    func root(_ path: String) -> String {
      let selected = URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath()
      var url = selected
      while url.path != "/" && !url.path.isEmpty {
        if FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path) {
          return url.path
        }
        url.deleteLastPathComponent()
      }
      return selected.path
    }
    let requested = root(folder)
    if mergingRepositories.contains(requested) { return true }
    return runs.contains { run, process in
      guard (runOwner[run] ?? run) != id, let path = process.currentDirectoryURL?.path else {
        return false
      }
      let active = root(path)
      return active == requested || active.hasPrefix(requested + "/")
        || requested.hasPrefix(active + "/")
    }
  }
  func startActivity(
    prompt: String, folder: String, team: Bool, preferred: Provider? = nil, isolated: Bool = false
  )
    -> UUID?
  {
    let body = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    let runnable = available
    guard !body.isEmpty, !folder.isEmpty, !hidden.contains(folder),
      team || isolated || !folderInUse(folder),
      let choice = ActivityRoute.choose(
        enabled: runnable, usage: usage, folder: folder, rows: snapshot.rows, preferred: preferred)
    else { return nil }
    var item = HubActivity(
      title: HubActivity.title(from: body), prompt: body, folder: folder,
      agent: AgentMark(choice.provider),
      reason: choice.reason, phase: .running)
    if team || isolated { item.worktrees = [] }
    item.turns = [HubTurn(user: true, text: body)]
    item.events.append(HubEvent(text: "Atividade criada.", phase: .running))
    item.events.append(HubEvent(text: choice.provider.name + ". " + choice.reason))
    activityFilter = ActivityFilter()
    activities.insert(item, at: 0)
    activity = item.id
    page = 5
    selected = nil
    self.folder = nil
    source = nil
    search = ""
    dispatch(
      id: item.id, prompt: body,
      tasks: team ? HubPlan.requested(in: body) : [],
      provider: choice.provider,
      resume: nil, guide: team)
    return item.id
  }
  private func dispatch(
    id: UUID, prompt: String, tasks: [HubTask], provider: Provider, resume: String?, guide: Bool
  ) {
    guard let item = activities.first(where: { $0.id == id }) else { return }
    guard available.contains(provider), !hidden.contains(item.folder) else {
      fail(id, "Confira a pasta, a conexão e o limite do agente antes de reenviar.")
      return
    }
    if tasks.isEmpty {
      if guide { delegationAllowed.insert(id) }
      withTrees(item) { current in
        self.launch(
          current, provider: provider, prompt: prompt, resume: resume, run: id, lead: true,
          guide: guide)
      }
    } else {
      proposePlan(id, tasks, fromLead: false)
    }
    saveActivities()
  }
  func beginLogin(_ provider: Provider) {
    guard enabled.contains(provider), !connecting.contains(provider) else { return }
    guard let exe = executable(provider) else {
      loginFailed.insert(provider)
      return
    }
    let args = provider == .claude ? "auth login --claudeai" : "login"
    let command = "'" + exe.replacingOccurrences(of: "'", with: "'\\''") + "' " + args
    let source = "on run argv\ntell application \"Terminal\" to do script (item 1 of argv)\nend run"
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    process.arguments = ["-e", source, command]
    let library = self
    process.terminationHandler = { proc in
      guard proc.terminationStatus != 0 else { return }
      Task { @MainActor in
        library.settleLogin(provider, ready: false)
      }
    }
    connecting.insert(provider)
    loginFailed.remove(provider)
    do {
      try process.run()
      watchLogin(provider)
    } catch {
      connecting.remove(provider)
      loginFailed.insert(provider)
    }
  }
  private func watchLogin(_ provider: Provider) {
    let library = self
    Task.detached {
      for _ in 0..<150 {
        if HubLaunch.ready(provider) {
          await MainActor.run { library.settleLogin(provider, ready: true) }
          return
        }
        try? await Task.sleep(nanoseconds: 2_000_000_000)
        let stopped = await MainActor.run { !library.connecting.contains(provider) }
        if stopped { return }
      }
      await MainActor.run { library.settleLogin(provider, ready: false) }
    }
  }
  private func settleLogin(_ provider: Provider, ready: Bool) {
    guard connecting.contains(provider) else { return }
    connecting.remove(provider)
    if ready {
      runnable.insert(provider)
      loginFailed.remove(provider)

    } else {
      loginFailed.insert(provider)

    }
  }
  func reply(_ id: UUID, _ prompt: String, team: Bool) -> Bool {
    let body = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty, !cancelling.contains(id),
      let index = activities.firstIndex(where: { $0.id == id }),
      activities[index].phase != .running, activities[index].plan == nil, !executing(id),
      !treeMaintenance.contains(id),
      team || activities[index].worktrees != nil || !folderInUse(activities[index].folder),
      activities[index].leadTree?.removed != true
    else { return false }
    let provider: Provider? =
      activities[index].agent == .codex
      ? .codex : activities[index].agent == .claude ? .claude : nil
    guard let provider, available.contains(provider), !hidden.contains(activities[index].folder)
    else { return false }
    if team && activities[index].worktrees == nil {
      // A session started in the original project must never resume in a new checkout.
      activities[index].worktrees = []
      activities[index].sessionKey = nil
      activities[index].sessionUpdated = nil
      activities[index].events.append(
        HubEvent(text: "Nova sessão em worktree. A sessão original foi preservada."))
    }
    activities[index].turns.append(HubTurn(user: true, text: body))
    activities[index].phase = .running
    activities[index].needsReview = false
    if activity == id {
      activityFilter = ActivityFilter()
      search = ""
    }
    activities[index].events.append(HubEvent(text: "Nova mensagem enviada.", phase: .running))
    let item = activities[index]
    dispatch(
      id: item.id, prompt: body,
      tasks: team ? HubPlan.requested(in: body) : [],
      provider: provider,
      resume: item.sessionKey, guide: team)
    return true
  }
  func finishActivity(_ id: UUID) {
    guard let index = activities.firstIndex(where: { $0.id == id }),
      activities[index].phase != .done
    else { return }
    activities[index].phase = .done
    activities[index].events.append(
      HubEvent(text: "Marcada como concluída no AIHub.", phase: .done))
    saveActivities()
  }
  func attach(_ id: UUID, session raw: String) {
    guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
    let key = raw.lowercased()
    guard UUID(uuidString: key) != nil, activities[index].sessionKey == nil else { return }
    activities[index].sessionKey = key
    let known = snapshot.rows.contains { $0.key.lowercased() == key }
    activities[index].events.append(
      HubEvent(text: known ? "Sessão ligada." : "Sessão reservada."))
    saveActivities()
    syncActivities()
  }
  func syncActivities() {
    guard !activities.isEmpty else { return }
    var changed = false
    for index in activities.indices {
      var item = activities[index]
      // A folder can contain multiple unrelated chats. Only bind verified CLI session IDs.
      guard item.plan == nil, let key = item.sessionKey,
        let chat = snapshot.rows.first(where: {
          $0.key.lowercased() == key && AgentMark($0.source) == item.agent
            && $0.folder == item.workingFolder(run: item.id)
        })
      else { continue }
      let waiting = activeRequests.contains { $0.chat.id == chat.id }
      if item.sessionUpdated != chat.updated {
        item.sessionUpdated = chat.updated
        if waiting && item.phase == .running {
          item.phase = .waiting
          item.events.append(HubEvent(text: "Pediu uma decisão.", phase: .waiting))
        } else if !waiting && item.phase == .waiting {
          item.phase = executing(item.id) ? .running : .done
          if item.phase == .done { item.needsReview = true }
          item.events.append(HubEvent(text: "A decisão saiu da fila.", phase: item.phase))
        }
        changed = true
      }
      let outcome = SessionOutcome.read(chat)
      if outcome.tone != .unknown, item.phase == .running || item.phase == .waiting,
        !item.events.contains(where: { $0.text == outcome.label })
      {
        item.events.append(HubEvent(text: outcome.label))
        changed = true
      }
      activities[index] = item
    }
    if changed { saveActivities() }
  }
  private func absorb(_ id: UUID, lines: [String]) {
    let activity = runOwner[id] ?? id
    let sub = runOwner[id] == nil ? nil : id
    for line in lines where !line.trimmingCharacters(in: .whitespaces).isEmpty {
      if var updates = trackers[id]?.consume(line), !updates.isEmpty,
        let index = activities.firstIndex(where: { $0.id == activity })
      {
        if activities[index].worktrees != nil {
          for n in updates.indices { updates[n].treeID = id }
        }
        if activities[index].changes == nil { activities[index].changes = [] }
        activities[index].changes?.append(contentsOf: updates)
        saveActivities()
      }
      if cancelling.contains(activity) { continue }
      if let sub, let updates = stepTrackers[id]?.consume(line), !updates.isEmpty {
        noteSteps(activity, sub, updates)
      }
      if sub == nil, let found = HubLaunch.sessionID(in: line) { attach(activity, session: found) }
      if let note = HubLaunch.notice(in: line) { runNotice[id] = HubLaunch.plainNotice(note) }
      for text in HubLaunch.assistantTexts(in: line) {
        if let sub { rememberSub(activity, sub, text) } else { rememberAssistant(activity, text) }
      }
    }
  }
  private func rememberAssistant(_ id: UUID, _ text: String) {
    guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
    leadDraft[id] = text
    let shown = delegationAllowed.contains(id) ? HubPlan.visible(text) : text
    var item = activities[index]
    if let last = item.turns.last, !last.user, last.subagents.isEmpty {
      if shown == last.text || last.text.hasPrefix(shown) { return }
      if shown.hasPrefix(last.text) || last.text == "Separando o trabalho…" {
        item.turns[item.turns.count - 1].text = shown
        activities[index] = item
        return
      }
    }
    item.turns.append(HubTurn(user: false, text: shown))
    activities[index] = item
    saveActivities()
  }
  private func noteSteps(_ activity: UUID, _ sub: UUID, _ updates: [StepUpdate]) {
    guard let index = activities.firstIndex(where: { $0.id == activity }),
      let turn = activities[index].turns.indices.last(where: {
        activities[index].turns[$0].subagents.contains { $0.id == sub }
      }),
      let slot = activities[index].turns[turn].subagents.firstIndex(where: { $0.id == sub })
    else { return }
    for update in updates { activities[index].turns[turn].subagents[slot].apply(update) }
  }
  private func rememberSub(_ activity: UUID, _ sub: UUID, _ text: String) {
    guard let index = activities.firstIndex(where: { $0.id == activity }) else { return }
    var item = activities[index]
    guard
      let turn = item.turns.indices.last(where: {
        item.turns[$0].subagents.contains { $0.id == sub }
      }),
      let slot = item.turns[turn].subagents.firstIndex(where: { $0.id == sub })
    else { return }
    let current = item.turns[turn].subagents[slot].text
    if text == current || current.hasPrefix(text) { return }
    if text.hasPrefix(current) || current.isEmpty {
      item.turns[turn].subagents[slot].text = text
    } else {
      item.turns[turn].subagents[slot].text += "\n" + text
    }
    activities[index] = item
  }
  private func withTrees(
    _ item: HubActivity, workers: [HubSubagent] = [],
    start: @escaping @MainActor (HubActivity) -> Void
  ) {
    let id = item.id
    guard let trees = item.worktrees else {
      guard workers.isEmpty else {
        fail(id, "Subagentes exigem worktrees.")
        return
      }
      start(item)
      return
    }
    preparations[id] = Task { @MainActor in
      do {
        var lead = item.leadTree
        let specs: [(UUID, Provider)] =
          [(id, item.agent == .claude ? .claude : .codex)]
          + workers.map { ($0.id, $0.agent == .claude ? .claude : .codex) }
        var ready = [OrbitTree]()
        for (run, provider) in specs {
          try Task.checkCancellation()
          if let existing = trees.first(where: { $0.id == run }) {
            ready.append(existing)
          } else {
            let tree = try await git.create(
              project: item.folder, id: run, provider: provider, basedOn: lead)
            if run == id { lead = tree }
            // Keep every successful checkout discoverable even if the batch stops midway.
            if let index = activities.firstIndex(where: { $0.id == id }) {
              activities[index].worktrees?.append(tree)
              saveActivities()
            }
            ready.append(tree)
          }
        }
        for tree in ready {
          try Task.checkCancellation()
          try await git.validate(tree)
        }
        try Task.checkCancellation()
        guard !ready.contains(where: { folderInUse($0.folder, excluding: id) }) else {
          throw TreeError(
            "Outro agente está usando este worktree. Aguarde a conclusão para retomar.")
        }
        preparations[id] = nil
        if let current = activities.first(where: { $0.id == id }) { start(current) }
      } catch {
        preparations[id] = nil
        if cancelling.contains(id) {
          completeCancellation(id, run: id)
          return
        }
        if let index = activities.firstIndex(where: { $0.id == id }),
          let turn = activities[index].turns.indices.last
        {
          var subs = activities[index].turns[turn].subagents
          for i in subs.indices where subs[i].phase == .running {
            subs[i].phase = .failed
            subs[i].text = "Preparação interrompida antes da execução."
          }
          activities[index].turns[turn].subagents = subs
        }
        fail(id, error.localizedDescription)
      }
    }
  }
  private func launch(
    _ item: HubActivity, provider: Provider, prompt: String, resume: String?, run: UUID, lead: Bool,
    guide: Bool, reads: [String] = []
  ) {
    guard available.contains(provider), !hidden.contains(item.folder) else {
      if lead {
        fail(item.id, provider.name + " indisponível. Confira a fonte e o limite de uso.")
      } else {
        finishSub(item.id, run, code: 1)
      }
      return
    }
    guard let working = item.workingFolder(run: run),
      FileManager.default.fileExists(atPath: working)
    else {
      if lead {
        fail(item.id, "A pasta da atividade não está disponível.")
      } else {
        finishSub(item.id, run, code: 1)
      }
      return
    }
    guard let exe = executable(provider) else {
      if lead {
        fail(item.id, provider.name + " não está instalado neste Mac.")
      } else {
        finishSub(item.id, run, code: 1)
      }
      return
    }
    let process = Process()
    process.executableURL = URL(fileURLWithPath: exe)
    process.currentDirectoryURL = URL(fileURLWithPath: working)
    if item.worktrees != nil {
      var env = OrbitGit.environment
      env["PWD"] = working
      process.environment = env
    }
    let session = UUID().uuidString.lowercased()
    if provider == .claude {
      var args = ["-p", "--verbose", "--output-format", "stream-json"]
      if let resume {
        args += ["--resume", resume]
      } else {
        args += ["--session-id", session]
      }
      // Lets a dependent subagent read the copies of the ones that ran before it.
      for folder in reads { args += ["--add-dir", folder] }
      process.arguments = args
    } else {
      process.arguments = HubLaunch.codexArguments(folder: working, resume: resume)
    }
    let input = Pipe()
    let output = Pipe()
    process.standardInput = input
    process.standardOutput = output
    process.standardError = output
    do {
      try process.run()
      runs[run] = process
      if getpgid(process.processIdentifier) == process.processIdentifier {
        isolatedRuns.insert(run)
      }
      trackers[run] = ChangeTracker(provider: provider, folder: working, sub: lead ? nil : run)
      if !lead { stepTrackers[run] = StepTracker(provider: provider, folder: working) }

      if lead && provider == .claude && resume == nil { attach(item.id, session: session) }
      var request = guide ? prompt + "\n" + HubPlan.guide : prompt
      if item.worktrees != nil {
        request +=
          "\n\nAIHub: trabalhe somente no worktree atual. Não troque de branch, não faça merge e não altere a pasta de origem ou outras cópias."
        if closing.contains(item.id) {
          request +=
            " Faça apenas uma síntese em texto. As alterações de cada agente estão em cópias separadas."
        }
      }
      let body = Data(request.utf8)
      Task.detached {
        defer { try? input.fileHandleForWriting.close() }
        try? input.fileHandleForWriting.write(contentsOf: body)
      }
      Task.detached {
        var decoder = AgentLines()
        while true {
          let chunk = output.fileHandleForReading.availableData
          if chunk.isEmpty { break }
          let lines = decoder.consume(chunk)
          if !lines.isEmpty { await self.absorb(run, lines: lines) }
        }
        await self.absorb(run, lines: decoder.consume(Data([10])))
        process.waitUntilExit()
        let code = process.terminationStatus
        if lead {
          await self.noteExit(item.id, provider: provider, code: code)
        } else {
          await self.finishSub(item.id, run, code: code)
        }
      }
      if lead {
        leadDraft[item.id] = ""
        guard let index = activities.firstIndex(where: { $0.id == item.id }) else { return }
        activities[index].launched = true
        activities[index].phase = .running
        if guide {
          activities[index].events.append(
            HubEvent(text: "Conversa aberta com " + provider.name + "."))
        }
        saveActivities()
      }
    } catch {
      if lead {
        closing.remove(item.id)
        fail(item.id, "Não foi possível iniciar " + provider.name + ".")
      } else {
        finishSub(item.id, run, code: 1)
      }
    }
  }
  private func noteExit(_ id: UUID, provider: Provider, code: Int32) {
    runs[id] = nil
    isolatedRuns.remove(id)
    trackers[id] = nil
    if cancelling.contains(id) {
      completeCancellation(id, run: id)
      return
    }
    let team = delegationAllowed.remove(id) != nil
    let notice = runNotice.removeValue(forKey: id)
    guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
    let planned = HubPlan.tasks(in: leadDraft.removeValue(forKey: id) ?? "")
    let settling = closing.contains(id)
    closing.remove(id)
    let open = activities[index].turns.last(where: { !$0.user })?.subagents.isEmpty != false
    if code == 0, team, !settling, open, !planned.isEmpty {
      proposePlan(id, planned, fromLead: true)
      return
    }
    let partialFailure =
      settling
      && activities[index].turns.last(where: { !$0.subagents.isEmpty })?.subagents.contains(where: {
        $0.phase == .failed
      }) == true
    activities[index].phase = code == 0 && !partialFailure ? .done : .failed
    activities[index].needsReview = true
    if code != 0 {
      if notice?.hasPrefix("Limite do ") == true {
        blockQuota(provider, until: Date().addingTimeInterval(5400))
      }
      activities[index].turns.append(
        HubTurn(
          user: false,
          text: notice ?? provider.name + " encerrou com erro. Confira a sessão no Terminal."))
    }
    activities[index].events.append(
      HubEvent(
        text: code != 0
          ? "A execução encerrou com erro."
          : partialFailure ? "Uma subtarefa falhou." : "Resposta concluída.",
        phase: code == 0 && !partialFailure ? .done : .failed))
    saveActivities()
  }
  private func proposePlan(_ id: UUID, _ tasks: [HubTask], fromLead: Bool) {
    guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
    let cards = tasks.prefix(HubPlan.limit).map(PlanCard.init)
    activities[index].plan = Array(cards)
    activities[index].phase = .waiting
    activities[index].needsReview = false
    let count = cards.count == 1 ? "1 subagente" : "\(cards.count) subagentes"
    activities[index].events.append(
      HubEvent(
        text: (fromLead
          ? activities[index].agent.name + " propôs um plano com " + count
          : "Plano montado a partir do seu pedido, com " + count)
          + ". Aguardando aprovação.",
        phase: .waiting))
    saveActivities()
  }
  // Runs the plan as approved, with any edits. Returns false when nothing could start.
  @discardableResult func approvePlan(_ id: UUID, _ edited: [PlanCard]? = nil) -> Bool {
    guard let index = activities.firstIndex(where: { $0.id == id }),
      let pending = activities[index].plan, !executing(id), !cancelling.contains(id),
      !hidden.contains(activities[index].folder)
    else { return false }
    let cards = (edited ?? pending).map(\.cleaned).filter { !$0.task.isEmpty }
    guard !cards.isEmpty, cards.count <= HubPlan.limit else { return false }
    activities[index].plan = nil
    activities[index].events.append(
      HubEvent(
        text: cards.count == 1 ? "Plano aprovado com 1 subagente." : "Plano aprovado com \(cards.count) subagentes.",
        phase: .running))
    let afterUser = activities[index].turns.last?.user != false
    openSubs(id, cards.map(\.hubTask), intro: afterUser ? HubPlan.boardLine(cards.map(\.hubTask)) : nil)
    return true
  }
  // Edits stay on the activity, so leaving the screen keeps them. Saved with the next change.
  func editPlan(_ id: UUID, _ cards: [PlanCard]) {
    guard let index = activities.firstIndex(where: { $0.id == id }), activities[index].plan != nil,
      !executing(id)
    else { return }
    var kept = [PlanCard]()
    for var card in cards.prefix(HubPlan.limit) {
      // A card may only wait for cards above it, so the plan can always finish.
      let earlier = Set(kept.map(\.id))
      let after = (card.after ?? []).filter { earlier.contains($0) }
      card.after = after.isEmpty ? nil : after
      kept.append(card)
    }
    activities[index].plan = kept
  }
  func discardPlan(_ id: UUID) {
    guard let index = activities.firstIndex(where: { $0.id == id }), activities[index].plan != nil,
      !executing(id)
    else { return }
    activities[index].plan = nil
    activities[index].phase = .cancelled
    activities[index].needsReview = false
    activities[index].events.append(HubEvent(text: "Plano descartado.", phase: .cancelled))
    activities[index].turns.append(
      HubTurn(user: false, text: "Plano descartado. Nenhum subagente foi aberto."))
    saveActivities()
  }
  private func openSubs(_ id: UUID, _ tasks: [HubTask], intro: String?) {
    guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
    var item = activities[index]
    let ready = available
    let subs: [HubSubagent] = tasks.map { task in
      let chosen: Provider = task.agent == .codex ? .codex : .claude
      guard ready.contains(chosen) else {
        var blocked = HubSubagent(
          id: task.id, task: task.task, focus: task.focus, role: task.role, agent: task.agent,
          phase: .failed, scope: task.scope.isEmpty ? nil : task.scope,
          done: task.done.isEmpty ? nil : task.done)
        blocked.text = chosen.name + " indisponível. Confira a conexão e o limite de uso."
        return blocked
      }
      let known = Set(tasks.map(\.id))
      let after = task.after.filter { known.contains($0) && $0 != task.id }
      return HubSubagent(
        id: task.id, task: task.task, focus: task.focus, role: task.role,
        agent: chosen == .codex ? .codex : .claude,
        scope: task.scope.isEmpty ? nil : task.scope, done: task.done.isEmpty ? nil : task.done,
        after: after.isEmpty ? nil : after)
    }
    if let intro {
      item.turns.append(HubTurn(user: false, text: intro, subagents: subs))
    } else if let last = item.turns.indices.last, !item.turns[last].user {
      item.turns[last].subagents = subs
      item.turns[last].text = HubPlan.visible(leadDraft[id] ?? item.turns[last].text)
    } else {
      item.turns.append(HubTurn(user: false, text: HubPlan.boardLine(tasks), subagents: subs))
    }
    let starting = subs.filter { $0.phase == .running }
    item.events.append(
      HubEvent(
        text: starting.isEmpty
          ? "Nenhum subagente pôde começar."
          : (starting.count == 1
            ? "AIHub abriu 1 subagente." : "AIHub abriu \(starting.count) subagentes."),
        phase: starting.isEmpty ? .failed : .running))
    guard !starting.isEmpty else {
      item.needsReview = true
      item.phase = .failed
      item.turns.append(
        HubTurn(
          user: false,
          text: "Nenhum agente solicitado está disponível. Confira a conexão e os limites."))
      activities[index] = item
      saveActivities()
      return
    }
    item.phase = .running
    activities[index] = item
    saveActivities()
    // Every copy is prepared up front from the same base. The queue decides who runs when.
    withTrees(item, workers: starting) { _ in self.pump() }
  }
  // Starts queued subagents whose dependencies are done, up to the parallel limit.
  // Fails the ones whose dependencies did not finish. Safe to call at any time.
  func pump() {
    if pumping {
      pumpAgain = true
      return
    }
    pumping = true
    defer {
      pumping = false
      if pumpAgain {
        pumpAgain = false
        pump()
      }
    }
    var free = max(0, parallel - runOwner.count)
    // Oldest activity first: new ones are inserted at the top.
    for index in activities.indices.reversed() {
      let id = activities[index].id
      guard preparations[id] == nil, !cancelling.contains(id), !closing.contains(id),
        let turn = activities[index].turns.indices.last(where: {
          !activities[index].turns[$0].subagents.isEmpty
        })
      else { continue }
      var subs = activities[index].turns[turn].subagents
      guard subs.contains(where: \.queued) else { continue }
      var changed = false
      var cascading = true
      while cascading {
        cascading = false
        for s in subs.indices where subs[s].queued {
          let blocker = (subs[s].after ?? []).compactMap { dep in
            subs.firstIndex { $0.id == dep }
          }.first { subs[$0].phase == .failed || subs[$0].phase == .cancelled }
          guard let blocker else { continue }
          subs[s].phase = .failed
          subs[s].ended = Date()
          subs[s].text = "Não começou porque " + HubPlan.number(blocker) + " não terminou."
          cascading = true
          changed = true
        }
      }
      var starting = [HubSubagent]()
      for s in subs.indices where subs[s].queued && free > 0 {
        let ready = (subs[s].after ?? []).allSatisfy { dep in
          subs.first { $0.id == dep }?.phase == .done
        }
        guard ready, activities[index].worktrees?.contains(where: { $0.id == subs[s].id }) == true
        else { continue }
        subs[s].started = Date()
        starting.append(subs[s])
        free -= 1
        changed = true
      }
      guard changed else { continue }
      activities[index].turns[turn].subagents = subs
      saveActivities()
      let item = activities[index]
      for sub in starting {
        let before = (sub.after ?? []).compactMap { dep -> HubPlan.Handoff? in
          guard let n = subs.firstIndex(where: { $0.id == dep }) else { return nil }
          let earlier = subs[n]
          return HubPlan.Handoff(
            title: HubPlan.number(n) + " · " + earlier.agent.name + " (" + earlier.role + ")",
            text: earlier.text,
            checkout: item.worktrees?.first { $0.id == dep && !$0.removed }?.checkout)
        }
        runOwner[sub.id] = id
        launch(
          item, provider: sub.agent == .codex ? .codex : .claude,
          prompt: HubPlan.brief(sub, before: before), resume: nil, run: sub.id, lead: false,
          guide: false, reads: before.compactMap(\.checkout))
      }
      settle(id)
    }
  }
  func setParallel(_ value: Int) {
    parallel = min(max(value, 1), HubPlan.limit)
    prefs.set(parallel, forKey: "orbit.parallel")
    pump()
  }
  private func finishSub(_ activity: UUID, _ sub: UUID, code: Int32) {
    runs[sub] = nil
    runOwner[sub] = nil
    isolatedRuns.remove(sub)
    trackers[sub] = nil
    stepTrackers[sub] = nil
    if cancelling.contains(activity) {
      completeCancellation(activity, run: sub)
      pump()
      return
    }
    guard let index = activities.firstIndex(where: { $0.id == activity }) else { return }
    var item = activities[index]
    guard
      let turn = item.turns.indices.last(where: {
        item.turns[$0].subagents.contains { $0.id == sub }
      }),
      let slot = item.turns[turn].subagents.firstIndex(where: { $0.id == sub })
    else { return }
    item.turns[turn].subagents[slot].phase = code == 0 ? .done : .failed
    item.turns[turn].subagents[slot].ended = Date()
    if item.turns[turn].subagents[slot].started == nil {
      item.turns[turn].subagents[slot].started = item.turns[turn].subagents[slot].ended
    }
    if item.turns[turn].subagents[slot].text.isEmpty {
      item.turns[turn].subagents[slot].text =
        runNotice[sub] ?? (code == 0 ? "" : "Encerrou antes de responder.")
    }
    runNotice[sub] = nil
    if item.turns[turn].subagents[slot].text.hasPrefix("Limite do ") {
      let until = Calendar.current.date(byAdding: .minute, value: 90, to: Date()) ?? Date()
      blockQuota(item.turns[turn].subagents[slot].agent == .codex ? .codex : .claude, until: until)
    }
    activities[index] = item
    saveActivities()
    pump()
    settle(activity)
  }
  // Once every subagent of the latest batch has finished, the lead writes the closing answer.
  private func settle(_ activity: UUID) {
    guard let index = activities.firstIndex(where: { $0.id == activity }),
      !cancelling.contains(activity),
      let turn = activities[index].turns.last(where: { !$0.subagents.isEmpty })
    else { return }
    let subs = turn.subagents
    guard subs.allSatisfy({ $0.phase == .done || $0.phase == .failed }),
      !runOwner.values.contains(activity), closing.insert(activity).inserted
    else { return }
    let item = activities[index]
    let user = item.turns.last(where: \.user)?.text ?? item.prompt
    let provider: Provider = item.agent == .codex ? .codex : .claude
    saveActivities()
    withTrees(item) { current in
      self.launch(
        current, provider: provider, prompt: HubPlan.close(user: user, results: subs),
        resume: current.sessionKey, run: activity, lead: true, guide: false)
    }
  }
  private func fail(_ id: UUID, _ text: String) {
    delegationAllowed.remove(id)
    closing.remove(id)
    guard let index = activities.firstIndex(where: { $0.id == id }) else { return }
    activities[index].needsReview = true
    activities[index].phase = .failed
    activities[index].events.append(HubEvent(text: text, phase: .failed))
    if activities[index].turns.last?.text != text {
      activities[index].turns.append(HubTurn(user: false, text: text))
    }
    saveActivities()
  }

}

struct ActivityChat: View {
  @ObservedObject var library: Library
  let id: UUID?
  @Environment(\.colorScheme) private var scheme
  private var draft: Binding<String> {
    let key = id ?? library.newTaskKey
    return Binding(
      get: { library.drafts[key] ?? "" },
      set: { text in
        library.drafts[key] = text.isEmpty ? nil : text
      })
  }
  @ViewState private var folder = ""
  // Subagents are the default way to work. Off only when the person turns them off.
  @ViewState private var team = true
  @ViewState private var repoReady: Bool?
  @ViewState private var isolated = false
  @ViewState private var preferred: Provider?
  private var item: HubActivity? {
    guard let id else { return nil }
    return library.visibleActivities.first { $0.id == id }
  }
  private var recentFolders: [String] {
    var seen = Set<String>()
    let origins = library.worktreeOrigins
    return library.snapshot.rows.map { origins[$0.folder] ?? $0.folder }
      .filter { !$0.isEmpty && !library.hidden.contains($0) && seen.insert($0).inserted }
      .prefix(12).map { $0 }
  }
  private var workingFolder: String { item?.folder ?? folder }
  private var launchEnabled: Set<Provider> {
    library.available
  }
  private var choice: ActivityChoice? {
    guard library.runnableChecked else { return nil }
    if let item {
      let owner: Provider = item.agent == .codex ? .codex : .claude
      guard launchEnabled.contains(owner) else { return nil }
      return ActivityChoice(provider: owner, reason: "Agente desta conversa")
    }
    return ActivityRoute.choose(
      enabled: launchEnabled, usage: library.usage, folder: workingFolder,
      rows: library.snapshot.rows, preferred: preferred)
  }
  private var sample: String? {
    guard library.runnableChecked, choice != nil else { return nil }
    return
      "Leia esta pasta e diga o que ela faz hoje. Separe a leitura do que já existe da revisão do que ainda falta."
  }
  private var sampleNote: String {
    if !library.runnableChecked { return "Verificando quem pode responder no terminal." }
    if !library.connecting.isEmpty {
      let names = Provider.allCases.filter { library.connecting.contains($0) }.map(\.name).joined(
        separator: " e ")
      return "Conectando \(names). Termine no navegador. A sessão fica neste Mac."
    }
    if launchEnabled.isEmpty {
      if library.enabled.isEmpty {
        return "Ative uma fonte em Fontes locais para iniciar uma atividade."
      }
      if !library.quotaBlocked.intersection(library.enabled).isEmpty {
        return "Limite de uso atingido. Aguarde a renovação ou conecte outro agente."
      }
      return library.loginFailed.isEmpty
        ? "Instale o Claude Code ou o Codex CLI para enviar tarefas."
        : "Conecte um agente pelo Terminal para enviar tarefas."

    }
    let names = Provider.allCases.filter { launchEnabled.contains($0) }.map(\.name).joined(
      separator: " e ")
    return
      "Escolha uma pasta para começar. Agentes disponíveis: \(names). Ao enviar, o agente pode ler e alterar arquivos do projeto."
  }
  // Worktrees need a Git repository with a commit. Elsewhere the task runs with one agent.
  private var subagents: Bool { team && repoReady != false }
  private var occupied: Bool {
    !subagents && !isolated && item?.worktrees == nil
      && library.folderInUse(workingFolder, excluding: id)
  }
  private var canSend: Bool {
    !draft.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && !workingFolder.isEmpty && !occupied
      && item?.leadTree?.removed != true
      && !(id.map { library.treeMaintenance.contains($0) } ?? false)
      && item?.phase != .running && item?.plan == nil && choice != nil
      && !library.hidden.contains(workingFolder)
      && !(id.map(library.executing) ?? false) && (id == nil || item != nil)
  }
  private var runningNote: String {
    if let id, library.preparations[id] != nil { return "Preparando worktrees…" }
    let subs = item?.turns.flatMap(\.subagents).filter { $0.phase == .running } ?? []
    if subs.isEmpty { return item?.agent.name ?? "" }
    let working = subs.filter { !$0.queued }.count
    let waiting = subs.count - working
    var parts = [String]()
    if working > 0 {
      parts.append(working == 1 ? "1 subagente trabalhando" : "\(working) subagentes trabalhando")
    }
    if waiting > 0 { parts.append(waiting == 1 ? "1 esperando a vez" : "\(waiting) esperando a vez") }
    return parts.joined(separator: " · ")
  }
  private var railSeats: [RailSeat] {
    guard let item, let turn = item.turns.last(where: { !$0.subagents.isEmpty }) else { return [] }
    let workersBusy = turn.subagents.contains { $0.phase == .running }
    var seats = [
      RailSeat(
        id: "lead-" + item.id.uuidString, mark: item.agent, title: "Orquestrador",
        running: item.phase == .running && !workersBusy)
    ]
    seats += turn.subagents.map { sub in
      RailSeat(
        id: sub.id.uuidString, mark: sub.agent, title: HubPlan.seatTitle(sub.role),
        running: sub.phase == .running && !sub.queued)
    }
    return seats
  }
  var body: some View {
    VStack(spacing: 0) {
      if let item { ActivityControls(library: library, item: item).id(item.id) }
      HStack(alignment: .top, spacing: 0) {
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(alignment: .leading, spacing: 18) {
              if let item {
                ForEach(item.turns) { turn in
                  turnRow(turn, agent: item.agent).id(turn.id.uuidString)
                }
                if item.plan?.isEmpty == false {
                  PlanReview(library: library, item: item).id("plan")
                }
                if item.phase == .running {
                  Text(runningNote).font(TypeKit.text(13)).foregroundStyle(.secondary).id("typing")
                }
              } else {
                VStack(alignment: .leading, spacing: 12) {
                  Text(sampleNote).font(TypeKit.text(15)).foregroundStyle(.secondary).fixedSize(
                    horizontal: false, vertical: true)
                  if let sample {
                    Button("Usar um exemplo") { draft.wrappedValue = sample }
                      .buttonStyle(.plain)
                      .font(TypeKit.text(14, .medium))
                      .foregroundStyle(Color.violet)
                  }
                  if library.loginFailed.contains(.claude) {
                    Button("Conectar Claude") { library.retryLogin(.claude) }
                      .buttonStyle(.plain)
                      .font(TypeKit.text(14, .medium))
                      .foregroundStyle(Color.violet)
                  }
                  if library.loginFailed.contains(.codex) {
                    Button("Conectar Codex") { library.retryLogin(.codex) }
                      .buttonStyle(.plain)
                      .font(TypeKit.text(14, .medium))
                      .foregroundStyle(Color.violet)
                  }
                }
                .frame(maxWidth: 640, alignment: .leading)
              }
            }
            .padding(.horizontal, 28).padding(.vertical, 28)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity)
          }
          .onChange(of: threadStamp, initial: true) { _, _ in
            let target =
              item?.plan != nil
              ? "plan"
              : item?.phase == .running ? "typing" : (item?.turns.last?.id.uuidString ?? "typing")
            proxy.scrollTo(target, anchor: target == "plan" ? .top : .bottom)
          }
        }
        if !railSeats.isEmpty {
          AgentRail(seats: railSeats)
            .frame(width: 72)
            .transition(.opacity)
        }
      }
      .animation(
        .spring(response: 0.48, dampingFraction: 0.86), value: railSeats.map(\.id).joined())
      if let item, item.plan != nil {
        PlanActions(library: library, item: item)
      } else {
        composer
      }
    }
    .background(Color(nsColor: .textBackgroundColor))
    .onAppear {
      library.refreshRunnable()
      team = item.map { $0.worktrees != nil } ?? true
    }
    .onChange(of: id) { _, _ in
      // New tasks start with subagents. A direct activity keeps its single session.
      team = item.map { $0.worktrees != nil } ?? true
      isolated = false
      preferred = nil
      folder = ""
    }
    .task(id: workingFolder) {
      repoReady = nil
      let path = workingFolder
      guard !path.isEmpty else { return }
      #if FIXTURE_VIEW
        let ready = true
      #else
        let ready = await Task.detached { OrbitGit.hasCommit(path) }.value
      #endif
      if path == workingFolder { repoReady = ready }
    }
  }
  private var threadStamp: String {
    guard let item else { return sampleNote }
    return item.id.uuidString + item.phase.rawValue + (item.plan == nil ? "" : "plan")
      + item.turns.map { turn in
        turn.text + turn.subagents.map { $0.phase.rawValue + $0.text }.joined()
      }.joined(separator: "\n")
  }
  private func chooseFolder() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.allowsMultipleSelection = false
    panel.prompt = "Usar pasta"
    guard panel.runModal() == .OK, let path = panel.url?.path else { return }
    folder = path
  }
  private var composer: some View {
    VStack(alignment: .leading, spacing: 10) {
      if let item, library.runnableChecked && choice == nil {
        HStack {
          Text(item.agent.name + " indisponível. Confira a conexão e o limite.").foregroundStyle(
            .secondary)
          Button("Verificar") { library.refreshRunnable() }
          ForEach(
            Provider.allCases.filter {
              library.loginFailed.contains($0) && AgentMark($0) == item.agent
            }, id: \.self
          ) { provider in
            Button("Conectar") { library.retryLogin(provider) }
          }
        }
      }
      if occupied {
        Text(
          item == nil
            ? "Outro agente está usando esta pasta. Ative Worktree para trabalhar em paralelo."
            : "Outro agente está usando esta pasta. Aguarde ou abra uma atividade com Worktree."
        )
        .font(.caption).foregroundStyle(.secondary).lineLimit(3)
      } else if item?.leadTree?.removed == true {
        Text("Worktree principal removido. Inicie outra atividade para continuar.").foregroundStyle(
          .secondary)
      } else if team && repoReady == false {
        Text(
          "Subagentes precisam de um repositório Git com pelo menos um commit. Nesta pasta, um agente trabalha sozinho."
        )
        .font(.caption).foregroundStyle(.secondary).lineLimit(3)
      } else if subagents || (item == nil && isolated) {
        let note =
          subagents
          ? "O agente principal propõe um plano e você aprova antes de disparar. Cada subagente usa uma cópia Git."
          : "O agente trabalha em uma cópia Git."
        let base =
          item?.leadTree != nil
          ? "Novas subtarefas partem do commit inicial." : "Apenas o último commit entra na cópia."
        Text(
          note + " " + base
            + (item != nil && item?.worktrees == nil ? " Isso inicia uma nova sessão." : "")
        )
        .font(.caption).foregroundStyle(.secondary).lineLimit(3)
      }
      TextField(
        "Tarefa", text: draft,
        prompt: Text(item == nil ? "O que os agentes devem fazer?" : "Responder"), axis: .vertical
      ).id(id)
        .textFieldStyle(.plain)
        .font(TypeKit.text(16))
        .lineLimit(1...8)
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 10) {
          projectControls
          Spacer(minLength: 0)
          executionControls
        }
        VStack(alignment: .leading, spacing: 8) {
          HStack { projectControls }
          HStack {
            Spacer(minLength: 0)
            executionControls
          }
        }
      }
    }
    .padding(14)
    .background(
      Color.primary.opacity(scheme == .dark ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 20)
    )
    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.primary.opacity(0.08)))
    .padding(.horizontal, 22).padding(.bottom, 16)
  }
  @ViewBuilder private var projectControls: some View {
    if item == nil {
      Menu {
        ForEach(recentFolders, id: \.self) { path in
          Button(library.projectName(path)) {
            folder = path
          }
        }
        Button("Escolher pasta…", action: chooseFolder)
      } label: {
        Label(
          folder.isEmpty ? "Escolher pasta" : library.projectName(folder), systemImage: "folder"
        ).lineLimit(1).truncationMode(.middle)
      }
      .menuStyle(.borderlessButton).frame(maxWidth: 180).help(folder)
    } else if let item {
      Label(library.projectName(item.folder), systemImage: "folder").foregroundStyle(.secondary)
        .font(TypeKit.text(12)).lineLimit(1)
    }
    if !library.connecting.isEmpty {
      Text("Conectando").font(TypeKit.text(12)).foregroundStyle(.secondary)
    } else if item == nil && library.runnableChecked
      && (!launchEnabled.isEmpty || preferred != nil)
    {
      Menu {
        Picker("Agente principal", selection: $preferred) {
          Text("Automático").tag(nil as Provider?)
          ForEach(Provider.allCases, id: \.self) { p in
            Text(p.name).tag(Optional(p)).disabled(!launchEnabled.contains(p))
          }
        }
      } label: {
        Text(preferred?.name ?? (choice.map { "Auto · " + $0.provider.name } ?? "Automático"))
          .lineLimit(1)
      }.menuStyle(.borderlessButton).fixedSize()
        .help(choice?.reason ?? "Agente indisponível. Selecione outro agente.")
    } else if let choice {
      Text(choice.provider.name).font(TypeKit.text(12)).foregroundStyle(.secondary)
    } else if !library.runnableChecked {
      Text("Verificando").font(TypeKit.text(12)).foregroundStyle(.secondary)
    }
  }
  @ViewBuilder private var executionControls: some View {
    if item == nil && !subagents {
      Toggle("Worktree", isOn: $isolated).toggleStyle(.checkbox).controlSize(.small).fixedSize()
        .help("Usar uma branch e uma pasta separadas para esta atividade")
    }
    Toggle("Subagentes", isOn: $team).toggleStyle(.switch).controlSize(.small).fixedSize()
      .disabled(repoReady == false)
      .help(
        repoReady == false
          ? "Disponível em repositórios Git com pelo menos um commit"
          : "O agente principal propõe subagentes e você aprova o plano antes de disparar. Desligue para trabalhar com um agente só."
      )
    Button(action: send) {
      Image(systemName: "arrow.up").font(.system(size: 13, weight: .bold))
        .frame(width: 28, height: 28)
        .background(canSend ? Color.violet : Color.primary.opacity(0.12), in: Circle())
        .foregroundStyle(canSend ? Color.white : Color.secondary)
    }
    .buttonStyle(.plain).disabled(!canSend).keyboardShortcut(.return, modifiers: .command)
    .help("Enviar (⌘Return)")
  }
  private func send() {
    let field = draft
    let text = field.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
    guard canSend else { return }
    if let item {
      guard library.reply(item.id, text, team: subagents) else { return }
    } else {
      guard
        library.startActivity(
          prompt: text, folder: workingFolder, team: subagents, preferred: preferred,
          isolated: isolated)
          != nil
      else {
        return
      }
    }
    field.wrappedValue = ""
  }
  @ViewBuilder private func turnRow(_ turn: HubTurn, agent: AgentMark) -> some View {
    if !turn.subagents.isEmpty {
      LaneBoard(turn: turn, changes: item?.changes ?? [])
    } else if turn.user || !HubPlan.lateralNote(turn.text) {
      HStack(alignment: .top, spacing: 10) {
        if turn.user { Spacer(minLength: 80) }
        if !turn.user, turn.subagents.isEmpty {
          FramedAgent(mark: agent, size: 16).padding(.top, 3)
        }
        VStack(alignment: .leading, spacing: 14) {
          Text(turn.user ? turn.text : HubPlan.prose(turn.text))
            .font(TypeKit.text(15))
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, turn.user ? 14 : 0)
        .padding(.vertical, turn.user ? 10 : 0)
        .background(
          turn.user ? Color.primary.opacity(scheme == .dark ? 0.14 : 0.06) : Color.clear,
          in: RoundedRectangle(cornerRadius: 18)
        )
        .frame(maxWidth: 640, alignment: .leading)
        if !turn.user { Spacer(minLength: 24) }
      }
      .frame(maxWidth: .infinity, alignment: turn.user ? .trailing : .leading)
    }
  }
}

private struct RailSeat: Identifiable, Equatable {
  var id: String
  var mark: AgentMark
  var title: String
  var running: Bool
}

private struct AgentRail: View {
  let seats: [RailSeat]
  @Environment(\.colorScheme) private var scheme
  @ViewState private var arrived = 0
  @ViewState private var generation = 0
  var body: some View {
    VStack(spacing: 16) {
      ForEach(Array(seats.enumerated()), id: \.element.id) { index, seat in
        let ready = index < arrived
        VStack(spacing: 5) {
          ZStack {
            if !ready {
              Circle()
                .stroke(Color.primary.opacity(0.16), lineWidth: 1)
                .frame(width: 8, height: 8)
            } else {
              if seat.running { spinner }
              FramedAgent(mark: seat.mark, size: 18)
            }
          }
          .frame(width: 26, height: 26)
          if ready {
            Text(seat.title)
              .font(TypeKit.text(10))
              .foregroundStyle(.secondary)
              .multilineTextAlignment(.center)
              .lineLimit(1).minimumScaleFactor(0.75)
              .frame(width: 64)
              .transition(.opacity)
          }
        }
        .opacity(ready ? 1 : 0.45)
        .animation(.easeInOut(duration: 0.55), value: ready)
      }
      Spacer(minLength: 0)
    }
    .padding(.top, 20)
    .frame(maxHeight: .infinity, alignment: .top)
    .onAppear { play() }
    .onChange(of: seats.map(\.id).joined()) { _, _ in play() }
  }
  private var spinner: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 20.0)) { timeline in
      let turn =
        timeline.date.timeIntervalSinceReferenceDate
        .truncatingRemainder(dividingBy: 1.4) / 1.4
      Circle()
        .trim(from: 0, to: 0.28)
        .stroke(
          scheme == .dark ? Color.lilac : Color.violet,
          style: StrokeStyle(lineWidth: 1.25, lineCap: .round)
        )
        .frame(width: 24, height: 24)
        .rotationEffect(.degrees(turn * 360 - 90))
    }
  }
  private func play() {
    generation += 1
    let token = generation
    let total = seats.count
    arrived = 0
    guard total > 0 else { return }
    Task { @MainActor in
      for step in 1...total {
        try? await Task.sleep(nanoseconds: 460_000_000)
        guard token == generation else { return }
        withAnimation(.easeInOut(duration: 0.55)) { arrived = step }
      }
    }
  }
}

func checkActivities() {
  let usage: [Provider: ProviderUsage] = [
    .claude: ProviderUsage(session: UsageWindow(remaining: 20, resetsAt: nil)),
    .codex: ProviderUsage(session: UsageWindow(remaining: 80, resetsAt: nil)),
  ]
  let pick = ActivityRoute.choose(
    enabled: [.claude, .codex], usage: usage, folder: "/tmp", rows: [])
  precondition(pick?.provider == .codex)
  precondition(pick?.reason.contains("80%") == true)
  let only = ActivityRoute.choose(enabled: [.claude], usage: [:], folder: "/tmp", rows: [])
  precondition(only?.provider == .claude && only?.reason == "Única fonte conectada.")
  precondition(HubActivity.title(from: "  revisar o checkout\nmais") == "revisar o checkout")
  let raw = #"{"thread_id":"aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee","text":"ignore"}"#
  precondition(HubLaunch.sessionID(in: raw) == "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")
  precondition(HubLaunch.sessionID(in: "sem id aqui") == nil)
  let claude = #"{"type":"assistant","message":{"content":[{"type":"text","text":"Olá"}]}}"#
  precondition(HubLaunch.assistantTexts(in: claude) == ["Olá"])
  let codex = #"{"type":"item.completed","item":{"type":"agent_message","text":"Pronto"}}"#
  precondition(HubLaunch.assistantTexts(in: codex) == ["Pronto"])
  let plan = """
    Vou separar.

    ```orbit-subagents
    [{"agent":"codex","task":"escrever o teste"},{"agent":"claude","task":"revisar o diff"}]
    ```
    """
  let tasks = HubPlan.tasks(in: plan)
  precondition(tasks.count == 2 && tasks[0].agent == .codex && tasks[1].task == "revisar o diff")
  precondition(HubPlan.visible(plan) == "Vou separar.")
  precondition(HubPlan.tasks(in: "só texto").isEmpty)
  var decoder = AgentLines()
  let expected = #"{"type":"agent_message","text":"Ação 🚀"}"#
  let lines = (expected + "\n" + expected + "\n").utf8.flatMap { decoder.consume(Data([$0])) }
  precondition(lines == [expected, expected])
  precondition(HubLaunch.assistantTexts(in: lines[0]) == ["Ação 🚀"])
  let args = HubLaunch.codexArguments(folder: "/tmp/A B", resume: "abc")
  precondition(args.suffix(3) == ["resume", "abc", "-"])
  precondition(args.contains("/tmp/A B"))
  precondition(HubPlan.tasks(in: plan.replacingOccurrences(of: "codex", with: "other")).count == 1)
  let asked = HubPlan.requested(
    in: "Quero as duas.\n- claude: resume em uma frase\n- codex: diga pronto")
  precondition(asked.count == 2 && asked[0].agent == .claude && asked[1].task == "diga pronto")
  precondition(HubPlan.requested(in: "só uma pergunta").isEmpty)
  let contract = """
    Plano.

    ```orbit-subagents
    [{"agent":"codex","role":"implementar","task":"corrigir o frete","scope":"src/checkout","done":"testes de frete passam"},{"agent":"claude","role":"revisar","task":"revisar o diff"}]
    ```
    """
  let chain = HubPlan.tasks(
    in: """
      ```orbit-subagents
      [{"agent":"codex","task":"a"},{"agent":"claude","task":"b","after":[1,2,9]},{"agent":"codex","task":"c","after":[2,1]}]
      ```
      """)
  precondition(chain.count == 3 && chain[0].after.isEmpty)
  precondition(chain[1].after == [chain[0].id] && chain[2].after == [chain[1].id, chain[0].id])
  let chained = chain.map(PlanCard.init)
  precondition(chained[1].after == [chain[0].id] && chained[0].after == nil)
  precondition(chained[2].hubTask.after == chain[2].after && chained[2].id == chain[2].id)
  let handed = HubPlan.brief(
    HubSubagent(task: "revisar", agent: .claude),
    before: [HubPlan.Handoff(title: "01 · Codex (implementar)", text: "Feito.", checkout: "/tmp/c")])
  precondition(handed.contains("Antes de você:") && handed.contains("01 · Codex (implementar) terminou. Resumo: Feito."))
  precondition(handed.contains("/tmp/c") && handed.hasPrefix("Responda só esta tarefa"))
  let proposed = HubPlan.tasks(in: contract)
  precondition(proposed.count == 2 && proposed[0].scope == "src/checkout")
  precondition(proposed[0].done == "testes de frete passam" && proposed[1].scope.isEmpty)
  let cards = proposed.map(PlanCard.init)
  precondition(cards[0].role == "implementar" && cards[1].role == "revisar")
  precondition(PlanCard(asked[0]).role == "implementar" && PlanCard(asked[0]).task == "resume em uma frase")
  var spaced = cards[0]
  spaced.task = "  corrigir  \n"
  precondition(spaced.cleaned.task == "corrigir")
  let briefed = HubPlan.brief(
    HubSubagent(task: "corrigir o frete", agent: .codex, scope: "src/checkout", done: "testes passam"))
  precondition(briefed.hasPrefix("Responda só esta tarefa"))
  precondition(briefed.contains("Objetivo: corrigir o frete") && briefed.contains("Onde mexer: src/checkout"))
  precondition(briefed.contains("Pronto quando: testes passam"))
  let bare = HubPlan.brief(HubSubagent(task: "ler", agent: .claude))
  precondition(!bare.contains("Onde mexer") && !bare.contains("Pronto quando"))
  precondition(HubPlan.seatTitle("revisar") == "Testar")
  precondition(HubPlan.seatTitle("implementar") == "Desenvolvedor")
  precondition(HubPlan.boardLine(proposed) == "2 agentes na lateral.")
  precondition(HubPlan.prose("## Título\n**Código** `src`") == "Título\nCódigo src")
  precondition(HubPlan.lateralNote("2 agentes na lateral."))
  precondition(
    HubPlan.displayFocus("Execute a tarefa na pasta e entregue o resultado:\n\nLer o README")
      == "Ler o README")
  precondition(HubLaunch.isReady(.codex, "Logged in using ChatGPT"))
  precondition(!HubLaunch.isReady(.codex, "Not logged in"))
  precondition(HubLaunch.isReady(.claude, #"{"loggedIn": true}"#))
  precondition(!HubLaunch.isReady(.claude, #"{"loggedIn": false}"#))
  let limit =
    #"{"type":"turn.failed","error":{"message":"You've hit your usage limit. Try again at Dec 18th, 2026 12:34 AM."}}"#
  precondition(
    HubLaunch.plainNotice(HubLaunch.notice(in: limit) ?? "")
      == "Limite do Codex esgotado. Tenta de novo em Dec 18th, 2026 12:34 AM.")
}

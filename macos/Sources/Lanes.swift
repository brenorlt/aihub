import SwiftUI

// One thing a subagent did: a command, a test run, a read, an edit or another tool.
struct HubStep: Codable, Equatable, Identifiable {
  enum Kind: String, Codable { case command, test, read, edit, tool }
  var id: String
  var at = Date()
  var kind: Kind
  var label: String
  var ok: Bool?

  var symbol: String {
    switch kind {
    case .command: "terminal"
    case .test: ok == false ? "xmark.seal" : "checkmark.seal"
    case .read: "doc.text.magnifyingglass"
    case .edit: "pencil"
    case .tool: "wrench.and.screwdriver"
    }
  }
}

enum StepUpdate: Equatable {
  case start(HubStep)
  case finish(String, ok: Bool)
}

enum StepText {
  private static let testMarkers = [
    "pytest", "jest", "vitest", "mocha", "rspec", "phpunit", "unittest", "go test", "cargo test",
    "swift test", "npm test", "npm run test", "yarn test", "pnpm test", "bun test",
    "xcodebuild test", "make test", "gradle test", "gradlew test", "mvn test", "test.sh",
    "dotnet test", "mix test", "deno test", "playwright test", "ctest",
  ]
  static func isTest(_ command: String) -> Bool {
    let text = command.lowercased()
    return testMarkers.contains { text.contains($0) }
  }
  // Drops shell wrappers such as `bash -lc '…'` so the line shows what really ran.
  static func command(_ raw: Any?) -> String {
    var text: String
    if let parts = raw as? [String] {
      text = parts.joined(separator: " ")
      if parts.count >= 3, ["bash", "zsh", "sh", "/bin/bash", "/bin/zsh", "/bin/sh"].contains(parts[0]),
        parts[1].hasPrefix("-"), parts[1].contains("c")
      {
        text = parts[2...].joined(separator: " ")
      }
    } else {
      text = raw as? String ?? ""
    }
    for shell in ["/bin/zsh", "/bin/bash", "/bin/sh", "bash", "zsh", "sh"] {
      for flag in [" -lc ", " -c "] where text.hasPrefix(shell + flag) {
        text = String(text.dropFirst(shell.count + flag.count))
        if let first = text.first, first == "'" || first == "\"", text.last == first, text.count > 1 {
          text = String(text.dropFirst().dropLast())
        }
      }
    }
    return short(text)
  }
  static func short(_ text: String, limit: Int = 90) -> String {
    let flat = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return flat.count > limit ? String(flat.prefix(limit - 1)) + "…" : flat
  }
  static func path(_ raw: Any?, in folder: String) -> String {
    guard let path = raw as? String, !path.isEmpty else { return "arquivo" }
    if let relative = AgentChange.relative(path, in: folder) { return short(relative) }
    return short((path as NSString).lastPathComponent)
  }
}

// Reads the CLI's JSON lines and reports steps as they start and finish.
struct StepTracker {
  let provider: Provider
  let folder: String
  private var seen = Set<String>()
  private var finished = Set<String>()
  private typealias Object = [String: Any]

  init(provider: Provider, folder: String) {
    self.provider = provider
    self.folder = folder
  }

  mutating func consume(_ line: String) -> [StepUpdate] {
    guard let event = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? Object else {
      return []
    }
    return provider == .codex ? codex(event) : claude(event)
  }

  private mutating func begin(_ step: HubStep) -> [StepUpdate] {
    seen.insert(step.id).inserted ? [.start(step)] : []
  }
  private mutating func end(_ id: String, ok: Bool) -> [StepUpdate] {
    seen.contains(id) && finished.insert(id).inserted ? [.finish(id, ok: ok)] : []
  }

  private mutating func codex(_ event: Object) -> [StepUpdate] {
    guard let type = event["type"] as? String, type.hasPrefix("item."),
      let item = event["item"] as? Object, let id = item["id"] as? String
    else { return [] }
    let completed = type == "item.completed"
    var step: HubStep?
    var ok = true
    switch item["type"] as? String {
    case "command_execution":
      let command = StepText.command(item["command"])
      step = HubStep(
        id: id, kind: StepText.isTest(command) ? .test : .command, label: command)
      if let code = item["exit_code"] as? Int { ok = code == 0 }
      if let status = item["status"] as? String, status == "failed" || status == "declined" {
        ok = false
      }
    case "file_change":
      let paths = (item["changes"] as? [Object] ?? []).map { StepText.path($0["path"], in: folder) }
      let label =
        paths.isEmpty
        ? "Alterou arquivos"
        : paths[0] + (paths.count > 1 ? " e mais \(paths.count - 1)" : "")
      step = HubStep(id: id, kind: .edit, label: label)
      ok = (item["status"] as? String ?? "completed") != "failed"
    case "mcp_tool_call":
      let name = [item["server"] as? String, item["tool"] as? String].compactMap { $0 }
        .joined(separator: ".")
      step = HubStep(id: id, kind: .tool, label: name.isEmpty ? "Ferramenta" : name)
      ok = (item["status"] as? String ?? "completed") != "failed"
    case "web_search":
      step = HubStep(
        id: id, kind: .tool, label: "Busca: " + StepText.short(item["query"] as? String ?? ""))
    default:
      return []
    }
    guard let step else { return [] }
    var updates = begin(step)
    if completed { updates += end(id, ok: ok) }
    return updates
  }

  private mutating func claude(_ event: Object) -> [StepUpdate] {
    guard let message = event["message"] as? Object, let blocks = message["content"] as? [Object]
    else { return [] }
    var updates = [StepUpdate]()
    for block in blocks {
      if event["type"] as? String == "assistant", block["type"] as? String == "tool_use",
        let id = block["id"] as? String, let name = block["name"] as? String
      {
        let input = block["input"] as? Object ?? [:]
        let step: HubStep?
        switch name {
        case "Bash":
          let command = StepText.command(input["command"])
          step = HubStep(id: id, kind: StepText.isTest(command) ? .test : .command, label: command)
        case "Read":
          step = HubStep(id: id, kind: .read, label: StepText.path(input["file_path"], in: folder))
        case "Grep", "Glob":
          step = HubStep(
            id: id, kind: .read, label: "Busca: " + StepText.short(input["pattern"] as? String ?? ""))
        case "Edit", "Write", "MultiEdit", "NotebookEdit":
          step = HubStep(
            id: id, kind: .edit,
            label: StepText.path(input["file_path"] ?? input["notebook_path"], in: folder))
        case "TodoWrite":
          step = nil
        case "WebSearch":
          step = HubStep(
            id: id, kind: .tool, label: "Busca: " + StepText.short(input["query"] as? String ?? ""))
        case "WebFetch":
          step = HubStep(id: id, kind: .tool, label: StepText.short(input["url"] as? String ?? "Web"))
        default:
          step = HubStep(id: id, kind: .tool, label: name)
        }
        if let step { updates += begin(step) }
      } else if event["type"] as? String == "user", block["type"] as? String == "tool_result",
        let id = block["tool_use_id"] as? String
      {
        updates += end(id, ok: block["is_error"] as? Bool != true)
      }
    }
    return updates
  }
}

extension HubSubagent {
  var queued: Bool { phase == .running && started == nil }
  var testsRun: Int { (testsPassed ?? 0) + (testsFailed ?? 0) }

  mutating func apply(_ update: StepUpdate) {
    switch update {
    case .start(let step):
      var list = steps ?? []
      list.append(step)
      if list.count > 12 { list.removeFirst(list.count - 12) }
      steps = list
      if step.kind == .command || step.kind == .test { commands = (commands ?? 0) + 1 }
    case .finish(let id, let ok):
      guard let index = steps?.firstIndex(where: { $0.id == id }) else { return }
      steps?[index].ok = ok
      if steps?[index].kind == .test {
        if ok { testsPassed = (testsPassed ?? 0) + 1 } else { testsFailed = (testsFailed ?? 0) + 1 }
      }
    }
  }
}

func checkLanes() {
  var codex = StepTracker(provider: .codex, folder: "/repo")
  let started = codex.consume(
    #"{"type":"item.started","item":{"id":"c1","type":"command_execution","command":"bash -lc 'swift test --filter Refund'","status":"in_progress"}}"#
  )
  precondition(started == [.start(HubStep(id: "c1", at: startedAt(started), kind: .test, label: "swift test --filter Refund"))])
  let done = codex.consume(
    #"{"type":"item.completed","item":{"id":"c1","type":"command_execution","command":"bash -lc 'swift test --filter Refund'","exit_code":1,"status":"failed"}}"#
  )
  precondition(done == [.finish("c1", ok: false)])
  precondition(codex.consume(#"{"type":"item.completed","item":{"id":"c1","type":"command_execution","exit_code":0}}"#).isEmpty)
  let edit = codex.consume(
    #"{"type":"item.completed","item":{"id":"f1","type":"file_change","status":"completed","changes":[{"path":"/repo/src/a.swift","kind":"update"},{"path":"/repo/b.swift","kind":"add"}]}}"#
  )
  precondition(edit.count == 2)
  if case .start(let step) = edit[0] { precondition(step.kind == .edit && step.label == "src/a.swift e mais 1") } else { fatalError() }
  precondition(codex.consume(#"{"type":"item.completed","item":{"id":"m","type":"agent_message","text":"oi"}}"#).isEmpty)
  precondition(StepText.command(["bash", "-lc", "npm test"]) == "npm test")
  precondition(StepText.command("/bin/zsh -lc \"ls  -la\"") == "ls -la")
  precondition(StepText.isTest("npm run test -- --watch=false") && !StepText.isTest("git status"))

  var claude = StepTracker(provider: .claude, folder: "/repo")
  let calls = claude.consume(
    #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"b","name":"Bash","input":{"command":"npm test"}},{"type":"tool_use","id":"r","name":"Read","input":{"file_path":"/repo/src/x.ts"}},{"type":"tool_use","id":"t","name":"TodoWrite","input":{}}]}}"#
  )
  precondition(calls.count == 2)
  if case .start(let step) = calls[1] { precondition(step.kind == .read && step.label == "src/x.ts") } else { fatalError() }
  precondition(
    claude.consume(#"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"b","is_error":true},{"type":"tool_result","tool_use_id":"t"}]}}"#)
      == [.finish("b", ok: false)])

  var sub = HubSubagent(task: "t", agent: .claude)
  precondition(sub.queued)
  sub.started = Date()
  for update in calls { sub.apply(update) }
  sub.apply(.finish("b", ok: false))
  precondition(sub.commands == 1 && sub.testsFailed == 1 && sub.testsRun == 1 && !sub.queued)
  for n in 0..<20 { sub.apply(.start(HubStep(id: "x\(n)", kind: .read, label: "f"))) }
  precondition(sub.steps?.count == 12 && sub.steps?.last?.id == "x19")
}

private func startedAt(_ updates: [StepUpdate]) -> Date {
  if case .start(let step) = updates.first { return step.at }
  return Date()
}

// Live view of a batch of subagents: who is running, waiting or done, and what each one is doing.
struct LaneBoard: View {
  let turn: HubTurn
  let changes: [AgentChange]

  private var tally: String {
    let subs = turn.subagents
    let parts: [(Int, String)] = [
      (subs.filter { $0.phase == .running && !$0.queued }.count, "rodando"),
      (subs.filter(\.queued).count, "esperando"),
      (subs.filter { $0.phase == .done }.count, subs.filter { $0.phase == .done }.count == 1 ? "concluído" : "concluídos"),
      (subs.filter { $0.phase == .failed }.count, "com falha"),
      (subs.filter { $0.phase == .cancelled }.count, subs.filter { $0.phase == .cancelled }.count == 1 ? "cancelado" : "cancelados"),
    ]
    return parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: " · ")
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if !HubPlan.lateralNote(turn.text) && !turn.text.isEmpty {
        Text(HubPlan.prose(turn.text)).textSelection(.enabled)
      }
      HStack(alignment: .firstTextBaseline, spacing: 8) {
        Label("Pistas", systemImage: "point.3.connected.trianglepath.dotted")
          .font(TypeKit.text(13, .semibold))
        Text(tally).font(TypeKit.text(12)).foregroundStyle(.secondary)
        Spacer(minLength: 0)
      }
      VStack(spacing: 0) {
        ForEach(Array(turn.subagents.enumerated()), id: \.element.id) { index, sub in
          LaneRow(
            sub: sub, number: index, waitingOn: waitingOn(sub),
            files: Set(changes.filter { $0.sub == sub.id }.map(\.path)).count)
          if index < turn.subagents.count - 1 { Divider().padding(.leading, 46) }
        }
      }
      .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 12))
      .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }
    .font(TypeKit.text(13))
    .padding(12)
    .background(Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14))
  }

  private func waitingOn(_ sub: HubSubagent) -> [String] {
    guard sub.queued else { return [] }
    return (sub.after ?? []).compactMap { dep in
      guard let n = turn.subagents.firstIndex(where: { $0.id == dep }),
        turn.subagents[n].phase != .done
      else { return nil }
      return HubPlan.number(n)
    }
  }
}

private struct LaneRow: View {
  let sub: HubSubagent
  let number: Int
  let waitingOn: [String]
  let files: Int
  @ViewState private var open = false
  @Environment(\.colorScheme) private var scheme

  private var live: Bool { sub.phase == .running && !sub.queued }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Button {
        withAnimation(.easeInOut(duration: 0.18)) { open.toggle() }
      } label: {
        header.contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .help(open ? "Recolher" : "Ver passos e resposta")
      if let step = sub.steps?.last, !open {
        stepLine(step, current: live).padding(.leading, 36)
      }
      if !counters.isEmpty {
        Text(counters).font(TypeKit.text(11)).foregroundStyle(.secondary).padding(.leading, 36)
      }
      if open { details.padding(.leading, 36).transition(.opacity) }
    }
    .padding(.horizontal, 12).padding(.vertical, 10)
  }

  private var header: some View {
    HStack(spacing: 10) {
      Text(HubPlan.number(number))
        .font(TypeKit.text(11, .semibold)).monospacedDigit()
        .frame(width: 24, height: 24)
        .background(Color.violet.opacity(0.14), in: Circle())
        .foregroundStyle(scheme == .dark ? Color.lilac : Color.violet)
      AgentIcon(mark: sub.agent, size: 16)
      VStack(alignment: .leading, spacing: 1) {
        HStack(spacing: 6) {
          Text(sub.agent.name).fontWeight(.medium)
          Text(HubPlan.seatTitle(sub.role)).foregroundStyle(.secondary)
        }
        Text(sub.assignment).font(TypeKit.text(12)).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer(minLength: 8)
      status
      Image(systemName: "chevron.right").font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.tertiary).rotationEffect(.degrees(open ? 90 : 0))
    }
  }

  @ViewBuilder private var status: some View {
    if sub.queued {
      Label(
        waitingOn.isEmpty ? "Na fila" : "Espera " + waitingOn.joined(separator: ", "),
        systemImage: waitingOn.isEmpty ? "clock" : "hourglass"
      )
      .font(TypeKit.text(12)).foregroundStyle(.secondary)
    } else if live, let started = sub.started {
      TimelineView(.periodic(from: .now, by: 1)) { context in
        Label("Rodando " + Self.clock(context.date.timeIntervalSince(started)), systemImage: "circle.dotted")
          .font(TypeKit.text(12)).monospacedDigit()
          .foregroundStyle(HubPhase.running.ink(scheme))
      }
    } else {
      let took =
        sub.started.flatMap { start in
          sub.ended.map { " · " + Self.clock($0.timeIntervalSince(start)) }
        } ?? ""
      Label(
        (sub.phase == .done ? "Concluído" : sub.phase == .cancelled ? "Cancelado" : "Falhou") + took,
        systemImage: sub.phase.symbol
      )
      .font(TypeKit.text(12)).monospacedDigit().foregroundStyle(sub.phase.ink(scheme))
    }
  }

  private var counters: String {
    var parts = [String]()
    if let n = sub.commands, n > 0 { parts.append(n == 1 ? "1 comando" : "\(n) comandos") }
    if sub.testsRun > 0 {
      var tests = [String]()
      if let ok = sub.testsPassed, ok > 0 { tests.append("\(ok) ok") }
      if let bad = sub.testsFailed, bad > 0 { tests.append(bad == 1 ? "1 falhou" : "\(bad) falharam") }
      parts.append("testes: " + tests.joined(separator: ", "))
    }
    if files > 0 { parts.append(files == 1 ? "1 arquivo" : "\(files) arquivos") }
    return parts.joined(separator: " · ")
  }

  private func stepLine(_ step: HubStep, current: Bool) -> some View {
    HStack(spacing: 6) {
      Image(systemName: step.symbol).font(.system(size: 11)).foregroundStyle(.secondary)
        .frame(width: 14)
      Text(step.label).font(.custom(TypeKit.mono, size: 12)).lineLimit(1).truncationMode(.middle)
      if step.ok == false {
        Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.red)
      } else if step.ok == true {
        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.green)
      } else if current {
        Text("…").foregroundStyle(.secondary)
      }
    }
  }

  @ViewBuilder private var details: some View {
    VStack(alignment: .leading, spacing: 6) {
      if let scope = sub.scope, !scope.isEmpty {
        Text("Onde mexer: " + scope).font(TypeKit.text(12)).foregroundStyle(.secondary)
      }
      if let done = sub.done, !done.isEmpty {
        Text("Pronto quando: " + done).font(TypeKit.text(12)).foregroundStyle(.secondary)
      }
      if let steps = sub.steps, !steps.isEmpty {
        VStack(alignment: .leading, spacing: 3) {
          ForEach(steps) { step in
            stepLine(step, current: live && step.id == steps.last?.id)
          }
        }
        .padding(.vertical, 2)
      }
      if !sub.text.isEmpty {
        Text(HubPlan.prose(sub.text)).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
      } else if !sub.queued && sub.phase != .running {
        Text("Sem resposta registrada.").foregroundStyle(.secondary)
      }
    }
  }

  static func clock(_ seconds: TimeInterval) -> String {
    let total = max(0, Int(seconds))
    let h = total / 3600
    let m = (total % 3600) / 60
    let s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
  }
}

import Foundation

struct SummaryScope: Equatable {
  var days = 1
  var endDay: Date?
  var folder: String?
  var phase: HubPhase?

  func interval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval {
    let last = calendar.startOfDay(for: min(endDay ?? now, now))
    return DateInterval(
      start: calendar.date(byAdding: .day, value: 1 - days, to: last)!,
      end: calendar.date(byAdding: .day, value: 1, to: last)!)
  }
}

extension DateInterval {
  // Calendar periods here are half open. Midnight belongs to the following day.
  func covers(_ date: Date) -> Bool { date >= start && date < end }
  var reportLabel: String {
    let last = end.addingTimeInterval(-1)
    let format = Date.FormatStyle().day().month(.abbreviated).year().locale(
      Locale(identifier: "pt_BR"))
    if Calendar.current.isDate(start, inSameDayAs: last) { return start.formatted(format) }
    return start.formatted(format) + " – " + last.formatted(format)
  }
}

struct SummaryItem: Identifiable {
  let id: UUID
  let title: String
  let folder: String
  let agent: AgentMark
  let phase: HubPhase
  let stamp: Date
  let files: Set<String>
  let review: Bool
  let detail: String
}

extension HubEvent {
  // Read events saved before 0.9 without changing the original activity log.
  var recordedPhase: HubPhase? {
    if let phase { return phase }
    switch text {
    case "Atividade criada.", "Nova mensagem enviada.": return .running
    case "Pediu uma decisão.": return .waiting
    case "Resposta concluída.", "Marcada como concluída no Orbit.", "Marcada como concluída no AIHub.": return .done
    case "Cancelada pelo usuário.": return .cancelled
    case "A execução encerrou com erro.", "Uma subtarefa falhou.", "Nenhum subagente pôde começar.":
      return .failed
    default: return nil
    }
  }
}

extension HubActivity {
  func summary(in period: DateInterval) -> SummaryItem? {
    guard created < period.end, lastActivity >= period.start else { return nil }
    let latest = events.last { $0.recordedPhase != nil }
    let state = events.last { $0.at < period.end && $0.recordedPhase != nil }
    let edits = (changes ?? []).filter { period.covers($0.at) }
    var stamp = max(created, state?.at ?? created, edits.last?.at ?? created)
    // Legacy failures could be free-form messages with no explicit state.
    let lastRun = events.last { $0.integratedFiles == nil }
    let fallback = latest?.recordedPhase != phase && (lastRun?.at ?? created) < period.end
    if fallback { stamp = max(stamp, lastRun?.at ?? created) }
    guard period.covers(stamp) else { return nil }
    let isLatest = latest?.id == state?.id && (lastRun?.at ?? created) < period.end
    let result = isLatest || fallback ? phase : (state?.recordedPhase ?? .running)
    var detail = ""
    if isLatest && (result == .waiting || result == .failed) {
      let reason = turns.last(where: { !$0.user })?.subagents.first(where: { $0.phase == .failed })?
        .text
      let answer = turns.last(where: { !$0.user })?.text
      let message = [reason, answer, state?.text].compactMap { $0 }.first { !$0.isEmpty }
      detail = String((message ?? "").prefix(200))
    }
    return SummaryItem(
      id: id, title: title, folder: folder, agent: agent, phase: result, stamp: stamp,
      files: Set(edits.map(\.reviewKey)), review: isLatest && pendingReview, detail: detail)
  }
}

struct ActivityTotals {
  static let phases: [HubPhase] = [.done, .running, .waiting, .failed, .cancelled]
  static func label(_ phase: HubPhase?) -> String {
    switch phase {
    case .done: "Concluídas"
    case .running: "Em andamento"
    case .waiting: "Aguardando"
    case .failed: "Com falha"
    case .cancelled: "Canceladas"
    case nil: "Realizadas"
    }
  }
  let counts: [HubPhase: Int]
  init(_ phases: [HubPhase]) {
    counts = phases.reduce(into: [:]) { $0[$1, default: 0] += 1 }
  }
  var total: Int { counts.values.reduce(0, +) }
  var done: Int { counts[.done, default: 0] }
  func count(_ phase: HubPhase?) -> Int { phase.map { counts[$0, default: 0] } ?? total }
  var markdown: String {
    ([nil] + Self.phases.map(Optional.some)).map { "\(count($0)) " + Self.label($0).lowercased() }
      .joined(separator: " · ")
  }
}

struct WorkReport {
  let period: DateInterval
  let scope: SummaryScope
  let query: String
  let items: [SummaryItem]
  let totals: ActivityTotals
  let files: Int
  let integrations: Int
  let integratedFiles: Int
  let questions: [Pending]
  let answers: [Conversation]
  let origins: [String: String]
  let folders: [String]
  private let repeatedNames: Set<String>
  let partial: Bool
  var visible: [SummaryItem] { items.filter { scope.phase == nil || $0.phase == scope.phase } }
  var projects: [(folder: String, count: Int)] {
    Dictionary(grouping: answers, by: { origins[$0.folder] ?? $0.folder }).map {
      (folder: $0.key, count: $0.value.count)
    }
    .sorted { $0.count == $1.count ? $0.folder < $1.folder : $0.count > $1.count }
  }
  var empty: Bool { items.isEmpty && questions.isEmpty && answers.isEmpty && integrations == 0 }

  static func name(_ path: String) -> String {
    path.isEmpty ? "Sem pasta" : (path as NSString).lastPathComponent
  }
  func folderLabel(_ path: String) -> String {
    let name = Self.name(path)
    guard repeatedNames.contains(name) else { return name }
    return shortPath(path)
  }

  @MainActor init(library: Library, now: Date = Date()) {
    let scope = library.summaryScope
    let period = scope.interval(now: now)
    let query = library.search.trimmingCharacters(in: .whitespacesAndNewlines)
    let origins = library.worktreeOrigins
    func match(_ path: String, _ title: String, _ agent: String) -> Bool {
      (scope.folder == nil || scope.folder == path)
        && (query.isEmpty
          || [Self.name(path), title, agent].contains { $0.localizedStandardContains(query) })
    }
    let available = library.visibleActivities
    let work = available.filter { match($0.folder, $0.title, $0.agent.name) }
    let rows = work.compactMap { $0.summary(in: period) }.sorted { $0.stamp > $1.stamp }
    let merged = work.flatMap { $0.events }.filter { period.covers($0.at) }.compactMap(
      \.integratedFiles)
    let chats = library.snapshot.rows.filter {
      library.enabled.contains($0.source) && !library.hidden.contains($0.folder)
        && !library.hidden.contains(origins[$0.folder] ?? $0.folder)
    }
    let recent = chats.filter {
      period.covers($0.updated) && match(origins[$0.folder] ?? $0.folder, $0.title, $0.source.name)
    }
    let ids = Set(recent.map(\.id))
    self.questions = library.activeRequests.filter { ids.contains($0.chat.id) }
    self.answers = library.progressed(recent).sorted { $0.updated > $1.updated }
    self.folders = Set(available.map(\.folder) + chats.map { origins[$0.folder] ?? $0.folder })
      .sorted {
        Self.name($0).localizedStandardCompare(Self.name($1)) == .orderedAscending
      }
    repeatedNames = Set(
      Dictionary(grouping: folders, by: Self.name).compactMap { $0.value.count > 1 ? $0.key : nil })
    self.scope = scope
    self.period = period
    self.query = query
    self.origins = origins
    self.items = rows
    self.totals = ActivityTotals(rows.map(\.phase))
    self.files = Set(rows.flatMap { row in row.files.map { row.folder + "\0" + $0 } }).count
    self.integrations = merged.count
    self.integratedFiles = merged.reduce(0, +)
    self.partial = !library.snapshot.warnings.isEmpty || library.snapshot.indexedOnly > 0
  }

  var markdown: String {
    var lines = ["# AIHub · " + period.reportLabel]
    if let folder = scope.folder { lines.append("Projeto · " + Self.name(folder)) }
    if !query.isEmpty { lines.append("Busca · " + query) }
    if partial { lines.append("Cobertura parcial das conversas.") }
    lines += [
      "", "## Atividades", totals.markdown, "Arquivos alterados · \(files)  ",
      "Merges · \(integrations)",
    ]
    if let selected = scope.phase {
      lines.append("Lista filtrada · " + ActivityTotals.label(selected))
    }
    for phase in ActivityTotals.phases {
      let group = visible.filter { $0.phase == phase }
      if group.isEmpty { continue }
      lines += ["", "### " + ActivityTotals.label(phase)]
      for item in group {
        lines.append("- " + Self.name(item.folder) + " · " + item.agent.name + " · " + item.title)
      }
    }
    if !questions.isEmpty {
      lines += ["", "## Decisões em aberto"]
      for p in questions {
        lines.append(
          "- " + Self.name(origins[p.chat.folder] ?? p.chat.folder) + " · " + p.requests[0].title)
      }
    }
    if !answers.isEmpty {
      lines += ["", "## Sessões com resposta por projeto"]
      for p in projects { lines.append("- " + Self.name(p.folder) + " · " + String(p.count)) }
    }
    return lines.joined(separator: "\n")
  }
}

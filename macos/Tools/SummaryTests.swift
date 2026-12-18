import Foundation

@MainActor enum SummaryTests {
  static func run(prefs: UserDefaults) throws {
    let library = Library(prefs: prefs)
    library.enabled = [.codex, .claude]
    let calendar = Calendar.current
    let today = calendar.startOfDay(for: Date())
    let now = today.addingTimeInterval(15 * 3600)
    let yesterday = calendar.date(byAdding: .day, value: -1, to: now)!
    let folder = "/private/Exemplo"
    func task(_ title: String, _ phase: HubPhase, _ project: String = "/private/Exemplo")
      -> HubActivity
    {
      var row = HubActivity(
        title: title, prompt: "conteúdo privado", folder: project, created: today, agent: .codex,
        reason: "", phase: phase)
      row.events = [HubEvent(at: now, text: "status", phase: phase)]
      return row
    }
    var taskA = task("Reembolso", .failed)
    taskA.created = yesterday
    taskA.events = [
      HubEvent(at: yesterday, text: "Resposta concluída."),
      HubEvent(at: today, text: "Nova mensagem enviada.", phase: .running),
      HubEvent(at: now, text: "falhou", phase: .failed),
    ]
    let workID = UUID()
    taskA.changes = [nil, nil, workID].map { id in
      AgentChange(at: now, provider: .codex, sub: nil, kind: .edit, path: "file.swift", treeID: id)
    }
    taskA.turns = [
      HubTurn(
        user: false, text: "Falha privada",
        subagents: [HubSubagent(task: "A", role: "teste", agent: .claude, phase: .done)])
    ]
    var previous = task("Já entregue", .done)
    previous.created = yesterday
    previous.events = [
      HubEvent(at: yesterday, text: "Resposta concluída."),
      HubEvent(at: now, text: "merge", integratedFiles: 4),
    ]
    var hidden = task("Oculta", .done, "/private/Oculto")
    hidden.agent = .claude
    library.hidden = [hidden.folder]
    library.activities = [
      taskA, previous, hidden, task("Teste", .done), task("Cancelar", .cancelled),
      task("Pedido", .waiting), task("Processo", .running, "/private/Teste"),
    ]
    let answer = Conversation(
      source: .claude, key: "done", folder: folder, title: "Reembolso",
      messages: [ChatLine(id: 0, user: false, text: "texto privado", stamp: now, question: false)],
      updated: now, children: 0, partial: false)
    let pending = Conversation(
      source: .claude, key: "q", folder: folder, title: "Pergunta",
      messages: [ChatLine(id: 0, user: false, text: "Revisar?", stamp: now, question: true)],
      updated: now, children: 0, partial: false)
    library.snapshot.rows = [answer, pending]
    library.updateRequests()
    let report = WorkReport(library: library, now: now)
    precondition(report.totals.total == 5 && report.totals.done == 1)
    precondition(ActivityTotals.phases.allSatisfy { report.totals.count($0) == 1 })
    precondition(report.files == 2 && report.integrations == 1 && report.integratedFiles == 4)
    precondition(report.answers.count == 1 && report.questions.count == 1)
    precondition(
      !report.markdown.contains("privad") && !report.markdown.contains("Oculta")
        && !report.markdown.contains("/private/"))
    library.summaryScope = SummaryScope(endDay: yesterday)
    let historic = WorkReport(library: library, now: now)
    precondition(historic.totals.total == 2 && historic.totals.done == 2 && historic.files == 0)
    precondition(!historic.period.covers(today))
    library.summaryScope = SummaryScope(days: 7, folder: folder, phase: .failed)
    let week = WorkReport(library: library, now: now)
    precondition(
      week.totals.total == 5 && week.totals.done == 2 && week.visible.map(\.id) == [taskA.id])
    precondition(!week.markdown.contains("Já entregue") && week.markdown.contains("Reembolso"))
    library.search = "Reembolso"
    precondition(WorkReport(library: library, now: now).totals.total == 1)
    library.enabled = []
    precondition(WorkReport(library: library, now: now).empty)
    let legacy = try JSONDecoder().decode(
      HubEvent.self,
      from: Data(
        #"{"id":"00000000-0000-0000-0000-000000000000","at":0,"text":"Resposta concluída."}"#.utf8))
    precondition(legacy.recordedPhase == .done && legacy.integratedFiles == nil)
    for name in ["Orbit", "AIHub"] {
      precondition(HubEvent(text: "Marcada como concluída no " + name + ".").recordedPhase == .done)
    }
    precondition(report.markdown.hasPrefix("# AIHub"))
    print("Resumo OK · datas, reabertura, estados, merges, filtros, privacidade e compatibilidade")
  }
}

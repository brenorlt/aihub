import Foundation
import SwiftUI

struct Record: Codable, Identifiable {
  let i, p, a: Int
  let id, t, title, goal, task, quote, file, next, log, date: String
  let age: Int?
  let detail, status, kind, child: String?
  var project: String { ["Payflow", "Atlas", "Storefront"][p] }
  // Only the bundled demo maps these scripted outcomes to a task state.
  var demoPhase: HubPhase { kind == nil ? .waiting : (kind == "bad" ? .failed : .done) }
  var agent: String { a == 0 ? "Claude Code" : "Codex" }
  var question: String {
    switch i {
    case 0: "O reembolso parcial inclui o frete?"
    case 1: "Quem pode exportar relatórios?"
    case 2: "Qual texto usar no botão de compra?"
    case 3: "Qual valor usar no teste de reembolso?"
    default: title
    }
  }
  var symbol: String { ["creditcard", "shippingbox", "bag"][p] }
  var color: Color { [.blue, .teal, .orange][p] }
  var statusSymbol: String {
    switch kind {
    case "good": "checkmark.circle"
    case "bad": "xmark.circle"
    default: "questionmark.circle"
    }
  }
}
struct Changes: Codable {
  var done = Set<Int>()
  var later = [Int: Date]()
  var urgent = Set<Int>()
  var goals = [Int: String]()
  var split = false
  var offline = Set<Int>()
}
@MainActor final class Store: ObservableObject {
  static let projects = ["Payflow", "Atlas", "Storefront"]
  static let pages = ["Hoje", "Decisões", "Projetos", "Resumo"]
  let records: [Record]
  let demoKey = "orbit.demo.v1"
  @Published var state = Changes() {
    didSet {
      if !preview { UserDefaults.standard.set(try? JSONEncoder().encode(state), forKey: demoKey) }
    }
  }
  let preview: Bool
  @Published var now = Date()
  @Published var page: Int? = 0
  @Published var query = ""
  @Published var tab = 0
  @Published var item: Record?
  @Published var showReport = false
  @Published var previous: Changes?
  @Published var reportProject = -1
  @Published var yesterday = false
  @Published var reportPhase: HubPhase?
  var reportTotals: ActivityTotals { ActivityTotals(reportRows.map(\.demoPhase)) }
  var visibleReportRows: [Record] {
    reportRows.filter { reportPhase == nil || $0.demoPhase == reportPhase }
  }
  init(preview: Bool = false) {
    self.preview = preview
    do {
      let url = Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/demo.json")
      records = try JSONDecoder().decode([Record].self, from: Data(contentsOf: url))
    } catch { fatalError("Amostra ausente ou inválida: \(error)") }
    if !preview, let data = UserDefaults.standard.data(forKey: demoKey),
      let saved = try? JSONDecoder().decode(Changes.self, from: data)
    {
      state = saved
    }
  }
  func change(_ update: (inout Changes) -> Void) {
    previous = state
    var copy = state
    update(&copy)
    state = copy
  }
  func undo() {
    if let previous {
      state = previous
      self.previous = nil
    }
  }
  func goal(_ r: Record) -> String { state.goals[r.i] ?? r.goal }
  func bucket(_ r: Record) -> Int {
    if state.done.contains(r.i) { return 2 }
    return (state.later[r.i] ?? .distantPast) > now ? 1 : 0
  }
  var grouped: Bool {
    !state.split && state.offline.isEmpty && bucket(records[0]) == bucket(records[3])
      && (bucket(records[0]) != 1 || state.later[0] == state.later[3])
  }
  func sources(_ r: Record) -> [Record] {
    grouped && [0, 3].contains(r.i) ? [records[0], records[3]] : [r]
  }
  var decisions: [Record] {
    records.filter { $0.age != nil && !state.offline.contains($0.a) && !(grouped && $0.i == 3) }
      .sorted { a, b in
        let x = state.urgent.contains(a.i)
        let y = state.urgent.contains(b.i)
        if x != y { return x }
        if sources(a).count != sources(b).count { return sources(a).count > sources(b).count }
        return (a.age ?? 0) > (b.age ?? 0)
      }
  }
  var pending: [Record] { decisions.filter { bucket($0) == 0 } }
  var today: [Record] { records.filter { $0.date == "2026-12-17" }.sorted { $0.t > $1.t } }
  var deliveries: [Record] { today.filter { $0.kind != nil } }
  var matches: [Record] {
    records.filter { r in
      [r.task, r.agent, r.project, r.quote, r.title, r.id, r.file, goal(r), r.detail ?? ""].joined(
        separator: " "
      ).localizedStandardContains(query)
    }
  }
  var reportRows: [Record] {
    (yesterday
      ? records.filter { $0.date == "2026-12-16" }
      : deliveries + decisions.filter { bucket($0) != 2 })
      .filter { !state.offline.contains($0.a) && (reportProject == -1 || $0.p == reportProject) }
  }
  var coverage: String {
    var ids = state.offline
    if yesterday { ids.insert(1) }
    return ids.isEmpty
      ? "Duas fontes simuladas atualizadas"
      : "Dados parciais de "
        + ids.sorted().map { $0 == 0 ? "Claude Code" : "Codex" }.joined(separator: " e ")
  }
  var markdown: String {
    var out = [
      "# AIHub · Demonstração · " + (yesterday ? "16/12/2026" : "17/12/2026"), coverage,
      reportTotals.markdown,
    ]
    if let reportPhase { out.append("Lista filtrada · " + ActivityTotals.label(reportPhase)) }
    for r in visibleReportRows {
      out.append("## \(r.project) · \(r.title)")
      out.append(r.status ?? (bucket(r) == 1 ? "Decisão adiada" : "Decisão pendente"))
      out.append("Próximo passo — " + r.next)
    }
    return out.joined(separator: "\n\n")
  }
  func handle(_ r: Record, until: Date? = nil, done: Bool = false) {
    let all = sources(r)
    change { s in
      for row in all {
        s.later[row.i] = until
        if done { s.done.insert(row.i) } else { s.done.remove(row.i) }
      }
    }
    item = nil
  }
  func go(_ n: Int) {
    query = ""
    page = n
    tab = 0
  }
}
typealias ViewState<Value> = SwiftUI.State<Value>

#if FIXTURE_VIEW
  extension Store {
    // A plan proposed by the lead agent, waiting for approval.
    var samplePlan: HubActivity {
      let prompt =
        "Implemente o reembolso parcial no checkout, com o frete opcional, e garanta que os testes cubram os dois casos."
      var item = HubActivity(
        title: "Reembolso parcial no checkout", prompt: prompt, folder: "/Projetos/Payflow",
        created: Date().addingTimeInterval(-240), agent: .claude, reason: "", phase: .waiting)
      item.worktrees = []
      item.turns = [
        HubTurn(user: true, text: prompt),
        HubTurn(
          user: false,
          text:
            "Separei em três partes independentes. A regra fica com o Codex, os testes com o Claude Code e a revisão final com o Codex."
        ),
      ]
      item.plan = [
        PlanCard(
          agent: .codex, role: "implementar",
          task: "Calcular o reembolso parcial com a opção de incluir o frete",
          scope: "Sources/Checkout/Refund.swift", done: "swift test --filter RefundTests passa"),
        PlanCard(
          agent: .claude, role: "testar",
          task: "Escrever testes para reembolso com e sem frete, inclusive valores com centavos",
          scope: "Tests/CheckoutTests", done: "Novos testes cobrem frete incluído e excluído"),
        PlanCard(
          agent: .codex, role: "revisar",
          task: "Revisar o diff e apontar riscos de arredondamento",
          done: "Lista de riscos com arquivo e linha"),
      ]
      if let first = item.plan?.first?.id { item.plan?[2].after = [first] }
      item.events = [
        HubEvent(text: "Claude Code propôs um plano com 3 subagentes. Aguardando aprovação.", phase: .waiting)
      ]
      return item
    }
    // A batch in progress: one done, one running, one waiting on another, one in the queue.
    var sampleLanes: HubActivity {
      let now = Date()
      var item = HubActivity(
        title: "Reembolso parcial no checkout", prompt: "Implemente o reembolso parcial no checkout.",
        folder: "/Projetos/Payflow", created: now.addingTimeInterval(-900), agent: .claude,
        reason: "", phase: .running)
      item.worktrees = []
      func steps(_ rows: [(HubStep.Kind, String, Bool?)]) -> [HubStep] {
        rows.enumerated().map { n, row in
          HubStep(id: "s\(n)", at: now.addingTimeInterval(Double(n * 20 - 400)), kind: row.0, label: row.1, ok: row.2)
        }
      }
      var rule = HubSubagent(
        task: "Calcular o reembolso parcial com a opção de incluir o frete", role: "implementar",
        agent: .codex, phase: .done, scope: "Sources/Checkout/Refund.swift",
        done: "swift test --filter RefundTests passa")
      rule.text = "Implementei Refund.partial(includeShipping:). swift test --filter RefundTests passou com 14 testes."
      rule.started = now.addingTimeInterval(-610)
      rule.ended = now.addingTimeInterval(-190)
      rule.steps = steps([
        (.read, "Sources/Checkout/Refund.swift", true), (.edit, "Sources/Checkout/Refund.swift", true),
        (.test, "swift test --filter RefundTests", false), (.edit, "Sources/Checkout/Refund.swift", true),
        (.test, "swift test --filter RefundTests", true),
      ])
      rule.commands = 2
      rule.testsPassed = 1
      rule.testsFailed = 1
      var tests = HubSubagent(
        task: "Escrever testes para reembolso com e sem frete, inclusive valores com centavos",
        role: "testar", agent: .claude, phase: .running, scope: "Tests/CheckoutTests")
      tests.started = now.addingTimeInterval(-185)
      tests.after = [rule.id]
      tests.steps = steps([
        (.read, "Tests/CheckoutTests/RefundTests.swift", true),
        (.edit, "Tests/CheckoutTests/RefundTests.swift", true),
        (.test, "swift test --filter CheckoutTests", nil),
      ])
      tests.commands = 1
      var review = HubSubagent(
        task: "Revisar o diff e apontar riscos de arredondamento", role: "revisar", agent: .codex,
        phase: .running)
      review.after = [tests.id]
      let docs = HubSubagent(
        task: "Atualizar o CHANGELOG com a regra nova", role: "implementar", agent: .claude,
        phase: .running)
      item.turns = [
        HubTurn(user: true, text: item.prompt),
        HubTurn(user: false, text: "4 agentes na lateral.", subagents: [rule, tests, review, docs]),
      ]
      item.changes = [
        AgentChange(at: now, provider: .codex, sub: rule.id, kind: .edit, path: "Sources/Checkout/Refund.swift"),
        AgentChange(at: now, provider: .claude, sub: tests.id, kind: .create, path: "Tests/CheckoutTests/RefundTests.swift"),
      ]
      return item
    }
    var sampleWork: [HubActivity] {
      let samples: [(String, String, AgentMark, HubPhase, Int)] = [
        ("Validar convites por e-mail", "Atlas", .codex, .done, 3),
        ("Definir regra de reembolso parcial", "Payflow", .claude, .waiting, 2),
        ("Atualizar filtros do catálogo", "Storefront", .codex, .running, 4),
        ("Corrigir arredondamento do pagamento", "Payflow", .claude, .failed, 2),
        ("Revisar permissões de acesso", "Atlas", .codex, .done, 1),
        ("Aplicar máscara no cartão", "Payflow", .claude, .done, 2),
        ("Adicionar busca de produtos", "Storefront", .codex, .done, 5),
      ]
      return samples.enumerated().map { i, r in
        let stamp = Calendar.current.startOfDay(for: Date()).addingTimeInterval(
          Double(15 * 3600 - i * 1380))
        var item = HubActivity(
          title: r.0, prompt: r.0, folder: "/Projetos/" + r.1,
          created: stamp.addingTimeInterval(-1200), agent: r.2, reason: "", phase: r.3)
        item.needsReview = i == 0 || i == 3
        item.turns = [
          HubTurn(
            user: false,
            text: i == 1
              ? "O reembolso parcial inclui o frete?"
              : i == 3 ? "O teste da última parcela falhou. A diferença foi de R$ 0,01." : "")
        ]
        item.events = [HubEvent(at: stamp, text: r.3.label, phase: r.3)]
        if i == 4 || i == 5 {
          item.events.append(HubEvent(at: stamp, text: "Merge", integratedFiles: r.4))
        }
        item.changes = (0..<r.4).map { n in
          AgentChange(
            at: stamp, provider: r.2 == .claude ? .claude : .codex, sub: nil, kind: .edit,
            path: "Sources/Arquivo-\(i)-\(n).swift")
        }
        return item
      }
    }
  }
#endif

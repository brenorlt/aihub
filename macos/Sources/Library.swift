import AppKit
import SwiftUI

enum AgentMark: Hashable, Codable {
  case claude, codex, orbit
  init(_ provider: Provider) { self = provider == .claude ? .claude : .codex }
  var name: String {
    switch self {
    case .claude: "Claude Code"
    case .codex: "Codex"
    case .orbit: "AIHub"
    }
  }
}

struct AgentIcon: View {
  let mark: AgentMark
  var size: CGFloat = 21
  init(provider: Provider, size: CGFloat = 21) {
    mark = AgentMark(provider)
    self.size = size
  }
  init(mark: AgentMark, size: CGFloat = 21) {
    self.mark = mark
    self.size = size
  }
  private static let logos: [NSImage] = Provider.allCases.map { p in
    let paths =
      p == .claude
      ? ["/Applications/Claude.app/Contents/Resources/electron.icns"]
      : [
        "/Applications/ChatGPT.app/Contents/Resources/icon-codex-light.png",
        "/Applications/Codex.app/Contents/Resources/electron.icns",
      ]
    for path in paths { if let img = NSImage(contentsOfFile: path) { return img } }
    return NSImage(
      contentsOf: Bundle.main.url(
        forResource: p == .claude ? "claude" : "codex", withExtension: "png")!)!
  }
  private static let orbitLogo: NSImage = {
    if let url = Bundle.main.url(forResource: "AIHub", withExtension: "icns"),
      let image = NSImage(contentsOf: url)
    {
      return image
    }
    return NSApp.applicationIconImage
  }()
  private var image: NSImage {
    switch mark {
    case .claude: Self.logos[Provider.claude.rawValue]
    case .codex: Self.logos[Provider.codex.rawValue]
    case .orbit: Self.orbitLogo
    }
  }
  var body: some View {
    Image(nsImage: image).resizable().interpolation(.high)
      .frame(width: size, height: size).accessibilityLabel(mark.name)
  }
}

struct FramedAgent: View {
  let mark: AgentMark
  var size: CGFloat = 16
  init(_ provider: Provider, size: CGFloat = 16) {
    mark = AgentMark(provider)
    self.size = size
  }
  init(mark: AgentMark, size: CGFloat = 16) {
    self.mark = mark
    self.size = size
  }
  var body: some View {
    AgentIcon(mark: mark, size: size)
      .padding(3)
      .background(Color(nsColor: .textBackgroundColor), in: Circle())
      .overlay(Circle().stroke(Color.primary.opacity(0.12)))
      .accessibilityLabel(mark.name)
  }
}

@MainActor final class Library: ObservableObject {
  private var reader = HistoryReader()
  let prefs: UserDefaults
  let git: OrbitGit
  @Published var preparations: [UUID: Task<Void, Never>] = [:]
  @Published var treeMaintenance = Set<UUID>()
  @Published var mergingRepositories = Set<String>()
  var busy: Bool { !runs.isEmpty || !preparations.isEmpty || !treeMaintenance.isEmpty }
  let executable: (Provider) -> String?
  let storage: URL?
  @Published var activityRetention: KeepHistory = .forever
  @Published var previewRetention: KeepHistory = .forever
  @Published var storageIssue = false
  @Published var showHistory = false
  var nextPreviewExpiration: Date?
  init(
    prefs: UserDefaults = .standard, storage: URL? = nil, git: OrbitGit = OrbitGit(),
    executable: @escaping (Provider) -> String? = HubLaunch.executable
  ) {
    self.git = git
    self.executable = executable
    #if FIXTURE_VIEW
      self.storage = nil
    #else
      self.storage =
        storage
        ?? (prefs === UserDefaults.standard ? BoardFile.url.deletingLastPathComponent() : nil)
    #endif
    self.prefs = prefs
    activityRetention =
      KeepHistory(rawValue: prefs.integer(forKey: "orbit.activityRetention")) ?? .forever
    previewRetention =
      KeepHistory(rawValue: prefs.integer(forKey: "orbit.previewRetention")) ?? .forever
    pauses = (prefs.dictionary(forKey: "orbit.pauses") as? [String: Date] ?? [:]).filter {
      $0.value > Date()
    }
    dismissed = Set(prefs.stringArray(forKey: "orbit.reviewed") ?? [])
    review = Set(prefs.stringArray(forKey: "orbit.review") ?? [])
    enabled = Set(
      (prefs.array(forKey: "orbit.enabled") as? [Int] ?? [0, 1]).compactMap(
        Provider.init(rawValue:)))
    hidden = Set(prefs.stringArray(forKey: "orbit.hidden") ?? [])
    usageEnabled = prefs.bool(forKey: "orbit.usageEnabled")
    let savedParallel = prefs.integer(forKey: "orbit.parallel")
    parallel = savedParallel == 0 ? 4 : min(max(savedParallel, 1), HubPlan.limit)
    #if FIXTURE_VIEW
      if prefs === UserDefaults.standard {
        if ProcessInfo.processInfo.environment["ORBIT_CAPTURE_PAGE"] == "summary" { page = 3 }
        if ["plan", "lanes"].contains(ProcessInfo.processInfo.environment["ORBIT_CAPTURE_PAGE"]) {
          runnable = Set(Provider.allCases)
          runnableChecked = true
        }
        enabled = Set(Provider.allCases)
        hidden = []
        pauses = [:]
        dismissed = []
        usageEnabled = false
      }
    #else
      if prefs.bool(forKey: "orbit.live"), !CommandLine.arguments.contains("--self-test"),
        !CommandLine.arguments.contains("--capture")
      {
        restoreActivities()
        restoreBoard()
      }
    #endif
  }
  private func restoreActivities() {
    guard let storage else { return }
    if activityRetention == .memory {
      saveActivities()
      return
    }
    activities = HubActivity.load(from: storage.appendingPathComponent("activities-v1.json")).map {
      $0.recovered()
    }
    enforceRetention()
    syncActivities()
  }
  func refreshRunnable() {
    #if !FIXTURE_VIEW
      statusWork?.cancel()
      let sources = enabled
      statusWork = Task.detached { [weak self] in
        let installed = Set(sources.filter { HubLaunch.executable($0) != nil })
        let found = Set(installed.filter { !Task.isCancelled && HubLaunch.ready($0) })
        guard !Task.isCancelled else { return }
        await self?.applyStatus(installed, found)
      }
    #endif
  }
  private func applyStatus(_ installed: Set<Provider>, _ ready: Set<Provider>) {
    guard !Task.isCancelled else { return }
    runnable = ready
    runnableChecked = true
    loginFailed = installed.subtracting(ready).subtracting(connecting)
  }
  func retryLogin(_ provider: Provider) {
    guard enabled.contains(provider) else { return }
    loginFailed.remove(provider)
    beginLogin(provider)
  }
  func restoreBoard() {
    guard let storage else { return }
    let url = storage.appendingPathComponent("board-v1.json")
    if previewRetention == .memory {
      updatePreview(force: true)
      return
    }
    guard let file = BoardFile.load(url) else { return }
    let excluded = excludedFolders
    snapshot.rows = file.rows.filter {
      enabled.contains($0.source) && !excluded.contains($0.folder)
    }
    snapshot.warnings = Dictionary(
      uniqueKeysWithValues: file.warnings.compactMap { key, value in
        Provider(rawValue: key).map { ($0, value) }
      })
    snapshot.indexedOnly = file.indexedOnly
    snapshot.compressed = file.compressed
    if previewRetention != .forever {
      let now = Date()
      snapshot.rows.removeAll { !previewRetention.allows($0.updated, now: now) }
      snapshot.indexedOnly = snapshot.rows.filter { $0.messages.isEmpty }.count
      updatePreview(now: now, force: true)
    }
    guard !snapshot.rows.isEmpty else { return }
    updateRequests()
    last = file.savedAt
  }
  func hydrate(_ row: Conversation) {
    guard !row.complete, !row.file.isEmpty, enabled.contains(row.source),
      !hidden.contains(row.folder), hydrating.insert(row.id).inserted
    else { return }
    let reader = self.reader
    Task {
      let full = try? await reader.one(row)
      hydrating.remove(row.id)
      guard self.reader === reader, let full, enabled.contains(full.source),
        !hidden.contains(full.folder),
        let index = snapshot.rows.firstIndex(where: { $0.id == full.id }),
        !snapshot.rows[index].complete
      else { return }
      snapshot.rows[index] = full
      updateRequests()
    }
  }
  private var work: Task<Void, Never>?
  private var usageWork: Task<Void, Never>?
  private var hydrating = Set<String>()
  @Published var snapshot = Scan()
  @Published var usage: [Provider: ProviderUsage] = [:]
  @Published var usageUpdated: Date?
  @Published var requests: [Pending] = []
  @Published var pauses: [String: Date] = [:]
  @Published var undoRequest: Pending?
  var activeRequests: [Pending] {
    requests.filter { !$0.inferred && !isHidden($0) && !isPaused($0) }
  }
  func progressed(_ rows: [Conversation]) -> [Conversation] {
    let questions = Set(requests.map(\.chat.id))
    return rows.filter {
      $0.messages.last?.user == false && !$0.prompt && !questions.contains($0.id)
    }
  }
  func isHidden(_ p: Pending) -> Bool {
    dismissed.contains(p.id) || dismissed.contains(marker(p.chat))
  }
  func isPaused(_ p: Pending) -> Bool { (pauses[p.id] ?? .distantPast) > Date() }
  func deferRequest(_ p: Pending, until date: Date?) {
    pauses[p.id] = date
    prefs.set(pauses, forKey: "orbit.pauses")
  }
  func hide(_ p: Pending) {
    dismissed.insert(p.id)
    undoRequest = p
    prefs.set(Array(dismissed), forKey: "orbit.reviewed")
  }
  func restore() {
    if let p = undoRequest {
      dismissed.remove(p.id)
      undoRequest = nil
    }
    prefs.set(Array(dismissed), forKey: "orbit.reviewed")
  }
  func updateRequests() {
    let now = Date()
    requests = snapshot.rows.compactMap { Pending($0, now: now) }
    syncActivities()
  }
  @Published var loading = false
  @Published var selected: String?
  @Published var folder: String?
  @Published var source: Provider?
  @Published var page = 5
  @Published var search = ""
  @Published var last: Date?
  @Published var settings = false
  @Published var summaryScope = SummaryScope()
  @Published var activities: [HubActivity] = []
  @Published var runnable: Set<Provider> = []
  @Published var runnableChecked = false
  @Published var connecting: Set<Provider> = []
  @Published var loginFailed: Set<Provider> = []
  @Published var usageEnabled = false
  private var statusWork: Task<Void, Never>?
  var quotaBlocked: Set<Provider> {
    let now = Date().timeIntervalSince1970
    return Set(
      Provider.allCases.filter { prefs.double(forKey: "orbit.quota.\($0.rawValue)") > now })
  }
  func blockQuota(_ provider: Provider, until: Date) {
    prefs.set(until.timeIntervalSince1970, forKey: "orbit.quota.\(provider.rawValue)")
  }
  @Published var activity: UUID?
  @Published var activityFilter = ActivityFilter()
  let newTaskKey = UUID()
  @Published var drafts = [UUID: String]()
  @Published var runs: [UUID: Process] = [:]
  @Published var cancelling = Set<UUID>()
  var isolatedRuns = Set<UUID>()
  var trackers = [UUID: ChangeTracker]()
  var stepTrackers = [UUID: StepTracker]()
  var pumping = false
  var pumpAgain = false
  // How many subagents may run at once across every activity. Each one uses the account's quota.
  @Published var parallel = 4
  var delegationAllowed = Set<UUID>()
  var runOwner: [UUID: UUID] = [:]
  var leadDraft: [UUID: String] = [:]
  var runNotice: [UUID: String] = [:]
  var closing: Set<UUID> = []
  @Published var review = Set<String>()
  @Published var dismissed = Set<String>()
  @Published var enabled = Set<Provider>()
  @Published var hidden = Set<String>()
  var visibleActivities: [HubActivity] {
    activities.filter {
      !hidden.contains($0.folder) && enabled.contains($0.agent == .codex ? .codex : .claude)
    }
  }
  var worktreeOrigins: [String: String] {
    var origins = [String: String]()
    for item in activities {
      for tree in item.worktrees ?? [] { origins[tree.folder] = item.folder }
    }
    return origins
  }
  private var excludedFolders: Set<String> {
    hidden.union(worktreeOrigins.compactMap { hidden.contains($0.value) ? $0.key : nil })
  }
  var observedFolders: Set<String> {
    let origins = worktreeOrigins
    return Set(snapshot.rows.map { origins[$0.folder] ?? $0.folder }).union(hidden)
  }
  var folders: [String] {
    Array(Set(snapshot.rows.map(\.folder))).sorted {
      $0.localizedStandardCompare($1) == .orderedAscending
    }
  }
  var focused: Conversation? { snapshot.rows.first { $0.id == selected } }
  func marker(_ row: Conversation) -> String { row.id + ":" + String(row.messages.count) }
  func needsReview(_ row: Conversation) -> Bool {
    review.contains(row.id)
  }
  func toggle(_ row: Conversation) {
    if needsReview(row) {
      review.remove(row.id)

    } else {
      review.insert(row.id)

    }
    prefs.set(Array(review), forKey: "orbit.review")
    prefs.set(Array(dismissed), forKey: "orbit.reviewed")
    if page == 1 && !needsReview(row) { selected = nil }
  }
  func refreshUsage() {
    #if FIXTURE_VIEW
      return
    #else
      usageWork?.cancel()
      let sources = enabled
      guard usageEnabled, !sources.isEmpty else {
        usage = [:]
        usageUpdated = nil
        return
      }
      usageWork = Task {
        let next = await UsageService.load(sources)
        guard !Task.isCancelled else { return }
        usage = next
        usageUpdated = Date()
      }
    #endif
  }
  func refresh() {
    #if FIXTURE_VIEW
      let fixture = Store(preview: true)
      if page == 3 {
        activities = fixture.sampleWork
      }
      if page == 5, ProcessInfo.processInfo.environment["ORBIT_CAPTURE_PAGE"] == "plan" {
        activities = [fixture.samplePlan]
        activity = activities.first?.id
      }
      if page == 5, ProcessInfo.processInfo.environment["ORBIT_CAPTURE_PAGE"] == "lanes" {
        activities = [fixture.sampleLanes]
        activity = activities.first?.id
      }
      snapshot.rows = fixture.records.filter { $0.i != 3 }.map { r in
        let minutes = r.age ?? (r.i * 28)
        let stamp = Date().addingTimeInterval(-Double(minutes * 60))
        return Conversation(
          source: r.a == 0 ? .claude : .codex,
          key: String(format: "00000000-0000-0000-0000-%012d", r.i),
          folder: "/Projetos/" + r.project,
          title: r.task,
          messages: [
            ChatLine(
              id: 0, user: true,
              text: r.i == 0
                ? "Implemente o cálculo para devoluções parciais e atualize os testes do checkout."
                : r.task, stamp: stamp.addingTimeInterval(-480), question: false),
            ChatLine(
              id: 1, user: false, text: r.quote, stamp: stamp, question: r.age != nil,
              requests: r.i == 0
                ? [
                  Request(
                    "O reembolso parcial inclui o frete?",
                    options: ["Incluir o frete", "Devolver apenas o valor do produto"])
                ]
                : r.i == 1
                  ? [Request("Apenas administradores podem exportar relatórios?")]
                  : r.i == 2 ? [Request("Qual texto deve aparecer no botão de compra?")] : []),
          ], updated: stamp, children: 0,
          partial: false)
      }
      updateRequests()
      last = Date()
      return
    #else
      guard !loading else { return }
      let sources = enabled
      let excluded = excludedFolders
      let reader = self.reader
      loading = true
      work = Task {
        let next = try? await reader.scan(sources, excluded: excluded)
        guard !Task.isCancelled else { return }
        loading = false
        if let next {
          if snapshot.rows.count != next.rows.count
            || !zip(snapshot.rows, next.rows).allSatisfy({ a, b in
              a.id == b.id && a.updated == b.updated && a.messages.count == b.messages.count
                && a.title == b.title && a.folder == b.folder
                && a.messages.last?.text == b.messages.last?.text
                && a.messages.last?.requests == b.messages.last?.requests
                && a.children == b.children
                && a.partial == b.partial
                && a.complete == b.complete
            }) || snapshot.warnings != next.warnings || snapshot.indexedOnly != next.indexedOnly
            || snapshot.compressed != next.compressed
          {
            snapshot = next
            updatePreview()
          }
          updateRequests()
          if focused == nil && selected != nil { selected = nil }
          if last == nil && CommandLine.arguments.contains("--connect-local") {
            print(
              "AIHub local · sessões: \(next.rows.count) · com mensagens: \(next.rows.filter{!$0.messages.isEmpty}.count) · fontes: \(Set(next.rows.map(\.source)).count)"
            )
            fflush(stdout)
          }
          last = Date()
        }
      }
    #endif
  }
  func stop() {
    statusWork?.cancel()
    usageWork?.cancel()
    usage = [:]
    usageUpdated = nil
    connecting.removeAll()
    loginFailed.removeAll()
    runnable.removeAll()
    runnableChecked = false
    activities = []
    drafts.removeAll()
    activityFilter = ActivityFilter()
    summaryScope = SummaryScope()
    activity = nil
    if let storage, !BoardFile.clearCache(at: storage.appendingPathComponent("board-v1.json")) {
      storageIssue = true
    }
    nextPreviewExpiration = nil
    work?.cancel()
    work = nil
    reader = HistoryReader()
    loading = false
    snapshot = Scan()
    requests = []
    undoRequest = nil
    selected = nil
    last = nil
    search = ""
    folder = nil
    source = nil
    page = 5
  }
  func configure(_ providers: Set<Provider>, _ excluded: Set<String>) {
    guard !busy else { return }
    let transient = activityRetention == .memory ? activities : []
    let unsent = drafts
    stop()
    activities = transient
    drafts = unsent
    enabled = providers
    hidden = excluded
    prefs.set(providers.map(\.rawValue), forKey: "orbit.enabled")
    prefs.set(Array(excluded), forKey: "orbit.hidden")
    prefs.set(usageEnabled, forKey: "orbit.usageEnabled")
    #if !FIXTURE_VIEW
      restoreActivities()
    #endif
    refresh()
    refreshUsage()
  }
  func navigate(_ index: Int, folder path: String? = nil, source p: Provider? = nil) {
    page = index
    if index == 5 { activityFilter = ActivityFilter() }
    folder = path
    source = p
    search = ""
    selected = nil
    activity = nil
  }
  var heading: String {
    if let folder { return projectName(folder) }
    if let source { return source.name }
    let titles = ["Conversas", "Salvos", "Projetos", "Resumo", "Início", "Disparos"]
    guard page >= 0, page < titles.count else { return "AIHub" }
    return titles[page]
  }
  func projectName(_ path: String) -> String {
    guard !path.isEmpty else { return "Sem pasta" }
    if path == FileManager.default.homeDirectoryForCurrentUser.path { return "Pasta pessoal" }
    let name = (path as NSString).lastPathComponent
    if let tree = activities.lazy.compactMap({ $0.worktrees?.first { $0.folder == path } }).first {
      return name + " · " + tree.provider.name + " " + tree.id.uuidString.prefix(5)
    }
    return name
  }
  var scoped: [Conversation] {
    snapshot.rows.filter { row in
      (folder == nil || row.folder == folder) && (source == nil || row.source == source)
        && (page != 1 || needsReview(row))
    }
  }
}

struct ConnectionSettings: View {
  @ObservedObject var library: Library
  @Environment(\.dismiss) var dismiss
  @AppStorage("orbit.live") var live = false
  @ViewState private var history = false
  @ViewState var limits: Bool
  @ViewState var enabled: Set<Provider>
  @ViewState var hidden: Set<String>
  init(library: Library) {
    self.library = library
    _limits = ViewState(initialValue: library.usageEnabled)
    _enabled = ViewState(initialValue: library.enabled)
    _hidden = ViewState(initialValue: library.hidden)
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Fontes locais").font(TypeKit.text(22, .semibold))
        Spacer()
        Button("Histórico e privacidade…") { history = true }
      }.sheet(isPresented: $history) { HistoryControls(library: library) }
      Text(
        "O histórico é lido neste Mac. Gerencie as prévias em Histórico e privacidade. Ocultar uma pasta remove suas conversas da lista e da busca."
      ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      ForEach(Provider.allCases, id: \.self) { p in
        HStack {
          AgentIcon(provider: p, size: 34)
          VStack(alignment: .leading) {
            Text(p.name).bold()
            Text(p == .claude ? "~/.claude/projects" : "~/.codex · sessões e índice de conversas")
              .font(.caption).foregroundStyle(.secondary)
            if let warning = library.snapshot.warnings[p] {
              Text(warning).font(.caption).foregroundStyle(.orange)
            }
          }
          Spacer()
          Toggle(
            p.name,
            isOn: Binding(
              get: { enabled.contains(p) },
              set: { if $0 { enabled.insert(p) } else { enabled.remove(p) } })
          ).labelsHidden().toggleStyle(.switch)
        }
      }
      Divider()
      Toggle("Consultar limites de uso", isOn: $limits)
      Text(
        "A cada 3 minutos, o AIHub pode usar a sessão das fontes ativas para consultar os provedores pela internet, sem enviar conversas."
      )
      .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      HStack {
        Text("Pastas visíveis").font(.headline)
        Spacer()
        Button("Todas") { hidden.removeAll() }
        Button("Nenhuma") { hidden = library.observedFolders }
      }
      List(library.observedFolders.sorted(), id: \.self) { path in
        Toggle(
          shortPath(path),
          isOn: Binding(
            get: { !hidden.contains(path) },
            set: { if $0 { hidden.remove(path) } else { hidden.insert(path) } })
        ).help(path)
      }
      if library.busy {
        Text("Aguarde o fim da execução para trocar de modo ou aplicar alterações.")
          .foregroundStyle(.secondary)
      }
      HStack {
        Button("Usar demonstração") {
          dismiss()
          library.stop()
          live = false
        }.disabled(library.busy)
        Spacer()
        Button("Cancelar") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Aplicar") {
          library.usageEnabled = limits
          library.configure(enabled, hidden)
          dismiss()
        }.disabled(library.busy).keyboardShortcut(.defaultAction)
      }
    }.padding(22).frame(width: 555, height: 565)
  }
}
func shortPath(_ path: String) -> String {
  path.isEmpty ? "Sem pasta" : (path as NSString).abbreviatingWithTildeInPath
}

@MainActor func checkRequestQueue() {
  let name = "local.orbit.test." + UUID().uuidString
  let prefs = UserDefaults(suiteName: name)!
  defer { prefs.removePersistentDomain(forName: name) }
  prefs.set([1], forKey: "orbit.enabled")
  let queue = Library(prefs: prefs)
  precondition(!queue.usageEnabled && queue.enabled == [.codex])
  queue.runnable = [.claude, .codex]
  precondition(queue.available == [.codex])
  queue.blockQuota(.codex, until: Date().addingTimeInterval(60))
  precondition(queue.available.isEmpty)
  queue.blockQuota(.codex, until: Date().addingTimeInterval(-1))
  precondition(queue.available == [.codex])
  let now = Date()
  let question = ChatLine(
    id: 1, user: false, text: "Escolha uma cor", stamp: now, question: true,
    requests: [Request("Qual cor?", options: ["Azul", "Verde"])])
  let reply = ChatLine(id: 2, user: true, text: "Azul", stamp: now, question: false)
  func setLines(_ lines: [ChatLine]) {
    queue.snapshot.rows = [
      Conversation(
        source: .codex, key: "test", folder: "/test", title: "sample", messages: lines,
        updated: now, children: 0, partial: false)
    ]
    queue.updateRequests()
  }
  setLines([question])
  precondition(queue.activeRequests.count == 1)
  let first = queue.activeRequests[0]
  queue.deferRequest(first, until: now.addingTimeInterval(60))
  precondition(queue.progressed(queue.snapshot.rows).isEmpty)
  precondition(queue.activeRequests.isEmpty && Library(prefs: prefs).isPaused(first))
  queue.deferRequest(first, until: now.addingTimeInterval(-1))
  precondition(queue.activeRequests.count == 1)
  queue.hide(first)
  precondition(queue.activeRequests.isEmpty)
  queue.restore()
  precondition(queue.activeRequests.count == 1)
  queue.hide(first)
  setLines([question, reply])
  precondition(queue.requests.isEmpty)
  setLines([
    question, reply,
    ChatLine(id: 3, user: false, text: "Qual tamanho?", stamp: now, question: true),
  ])
  precondition(queue.activeRequests.count == 1)
  setLines([ChatLine(id: 4, user: false, text: "Posso prosseguir?", stamp: now, question: false)])
  precondition(queue.activeRequests.isEmpty && queue.requests.first?.inferred == true)
  setLines([ChatLine(id: 5, user: false, text: "Testes concluídos", stamp: now, question: false)])
  precondition(queue.requests.isEmpty)
  precondition(queue.progressed(queue.snapshot.rows).count == 1)
  queue.activities = [
    HubActivity(
      title: "Teste", prompt: "Teste", folder: "/test", agent: .codex, reason: "", phase: .running)
  ]
  queue.syncActivities()
  precondition(queue.activities[0].sessionKey == nil)
  precondition(queue.activities[0].recovered().phase == .failed)
  queue.hidden = ["/test"]
  precondition(queue.visibleActivities.isEmpty)
}

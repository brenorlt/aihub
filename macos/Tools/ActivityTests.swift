import Foundation

// Run the actual Process / Pipe lifecycle without credentials, network or user projects.
@main struct ActivityTests {
  @MainActor static func main() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(
      "Orbit " + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    try await MergeTests.run(home: root)
    let name = "Orbit.fake." + UUID().uuidString
    let prefs = UserDefaults(suiteName: name)!
    defer { prefs.removePersistentDomain(forName: name) }
    try SummaryTests.run(prefs: prefs)
    let key = "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"
    let script = """
      #!/bin/sh
      set -eu
      prompt=$(cat)
      [ -n "$prompt" ]
      case "$prompt" in
        *"aguardar cancelamento"*)
          trap '' TERM
          echo '{"type":"agent_message","text":"Comecei"}'
          sleep 7
          touch nao-deveria-existir
          exit 0 ;;
        "Responda só esta tarefa"*falha-parcial*) exit 1 ;;
        "Responda só esta tarefa"*)
          [ "$(cat shared.txt)" = base ] || exit 8
          case "$prompt" in *"Antes de você:"*"Leia de lá"*) echo '{"type":"agent_message","text":"Vi o anterior"}' ;; esac
          if [ "$1" = exec ]; then
            echo '{"type":"item.started","item":{"id":"c1","type":"command_execution","command":"bash -lc '"'"'swift test'"'"'","status":"in_progress"}}'
            echo '{"type":"item.completed","item":{"id":"c1","type":"command_execution","command":"bash -lc '"'"'swift test'"'"'","exit_code":0,"status":"completed"}}'
          else
            echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"b1","name":"Bash","input":{"command":"npm test"}}]}}'
            echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"b1","is_error":true}]}}'
          fi
          if [ "$1" = exec ]; then echo Codex > shared.txt; else echo Claude > shared.txt; fi
          echo novo > "arquivo novo.txt"
          sleep 0.3 ;;
        *"erro de teste"*) printf '%s' '{"type":"turn.failed","error":{"message":"Falha simulada"}}'; exit 1 ;;
        *planejar-teste*orbit-subagents*)
          echo '{"type":"item.completed","item":{"id":"p1","type":"file_change","status":"completed","changes":[{"path":"src/Checkout.swift","kind":"update"}]}}'
          echo '{"type":"thread.started","thread_id":"\(key)"}'
          printf '%s' '{"type":"item.completed","item":{"type":"agent_message","text":"Proponho duas partes.\\n\\n```orbit-subagents\\n[{\\"agent\\":\\"codex\\",\\"role\\":\\"implementar\\",\\"task\\":\\"parte um\\",\\"scope\\":\\"src\\",\\"done\\":\\"arquivo criado\\"},{\\"agent\\":\\"claude\\",\\"role\\":\\"revisar\\",\\"task\\":\\"parte dois\\",\\"after\\":[1]}]\\n```"}}'
          exit 0 ;;
      esac
      case "$1" in
        exec)
          [ "$2" = --json ] && [ "$4" = -C ] && [ "$5" -ef "$PWD" ] || exit 2
          if [ "$6" = resume ]; then
            [ "$7" = "\(key)" ] && [ "$8" = - ] || exit 3
            echo '{"type":"agent_message","text":"Retomada"}'
          else
            [ "$6" = - ] || exit 4
            echo '{"type":"item.completed","item":{"id":"f1","type":"file_change","status":"completed","changes":[{"path":"src/Checkout.swift","kind":"update"},{"path":"../fora.txt","kind":"add"}]}}'
            echo '{"type":"thread.started","thread_id":"\(key)"}'
            printf '%s' '{"type":"item.completed","item":{"type":"agent_message","text":"Ação 🚀"}}'
          fi ;;
        -p)
          echo '{"type":"assistant","message":{"content":[{"type":"tool_use","id":"t","name":"Edit","input":{"file_path":"src/Test.swift","new_string":"sensitive"}}]}}'
          echo '{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t","is_error":false}]},"tool_use_result":{"structuredPatch":[{"lines":["-old","+new","+other"]}]}}'
          printf '%s' '{"type":"assistant","message":{"content":[{"type":"text","text":"Claude OK"}]}}' ;;
        *) exit 5 ;;
      esac
      """
    let cli = root.appendingPathComponent("simulator")
    try Data(script.utf8).write(to: cli)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
    let library = Library(
      prefs: prefs, storage: root, git: OrbitGit(home: root), executable: { _ in cli.path })
    library.runnable = [.codex, .claude]
    library.enabled = [.codex]
    @MainActor func waitForRuns() async throws {
      for _ in 0..<500 {
        if !library.busy { return }
        try await Task.sleep(nanoseconds: 20_000_000)
      }
      fatalError("Tempo esgotado")
    }
    let project = root.resolvingSymlinksInPath().appendingPathComponent("Projeto A")
    let folder = project.path
    let shared = project.appendingPathComponent("shared.txt")
    try FileManager.default.createDirectory(
      at: project.appendingPathComponent("src"), withIntermediateDirectories: true)
    func git(_ directory: String, _ args: String...) throws {
      let p = Process()
      p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
      p.environment = OrbitGit.environment
      p.arguments =
        [
          "-C", directory, "-c", "core.hooksPath=/dev/null", "-c", "user.name=Orbit", "-c",
          "user.email=orbit@example.invalid", "-c", "commit.gpgsign=false",
        ] + args
      try p.run()
      p.waitUntilExit()
      precondition(p.terminationStatus == 0)
    }
    precondition(!OrbitGit.hasCommit(folder))
    try git(folder, "init", "-q")
    precondition(!OrbitGit.hasCommit(folder))
    do {
      _ = try await library.git.create(project: folder, id: UUID(), provider: .codex, basedOn: nil)
      fatalError("Repositório sem commit aceito")
    } catch is TreeError {}
    try Data("base\n".utf8).write(to: shared)
    try Data("teste".utf8).write(to: project.appendingPathComponent("src/nome.txt"))
    try git(folder, "add", ".")
    try git(folder, "commit", "-qm", "Base")
    precondition(OrbitGit.hasCommit(folder) && OrbitGit.hasCommit(folder + "/src"))
    try Data("em edição\n".utf8).write(to: shared)
    func content(_ tree: OrbitTree) throws -> String {
      try String(contentsOfFile: tree.checkout + "/shared.txt", encoding: .utf8)
    }
    let prompt = "Uma tarefa longa que deve permanecer com um único agente sem modo equipe"
    precondition(library.startActivity(prompt: prompt, folder: "", team: false) == nil)
    precondition(
      library.startActivity(prompt: "outro", folder: folder, team: false, preferred: .claude) == nil
    )
    let id = library.startActivity(prompt: prompt, folder: folder, team: false)!
    try await waitForRuns()
    precondition(library.activities[0].sessionKey == key)
    precondition(library.activities[0].turns.last?.text == "Ação 🚀")
    precondition(library.activities[0].turns.count == 2)
    precondition(library.reviewQueue.map(\.id) == [id])
    library.setReview(id, pending: false)
    precondition(library.reviewQueue.isEmpty)
    library.enabled = [.claude]
    precondition(!library.reply(id, "fonte desligada", team: false))
    library.enabled.insert(.codex)
    precondition(library.reply(id, "continuar", team: false))
    try await waitForRuns()
    precondition(library.activities[0].turns.last?.text == "Retomada")
    precondition(library.reply(id, "erro de teste", team: false))
    try await waitForRuns()
    precondition(library.activities[0].phase == .failed)
    precondition(library.reviewQueue.map(\.id) == [id])
    precondition(library.activities[0].turns.last?.text == "Falha simulada")
    let planned = library.startActivity(
      prompt: "planejar-teste: divida o checkout entre os agentes", folder: folder, team: true,
      preferred: .codex)!
    try await waitForRuns()
    let proposal = library.activities[0].plan ?? []
    if proposal.count != 2 { fatalError("Plano ausente: " + String(describing: library.activities[0].turns)) }
    precondition(library.activities[0].phase == .waiting && library.runs.isEmpty)
    precondition(proposal[0].agent == .codex && proposal[0].scope == "src" && proposal[0].done == "arquivo criado")
    precondition(proposal[1].agent == .claude && proposal[1].role == "revisar")
    precondition(proposal[1].after == [proposal[0].id] && proposal[0].after == nil)
    precondition(library.activities[0].turns.allSatisfy { $0.subagents.isEmpty })
    precondition(library.activities[0].worktrees?.count == 1)
    precondition(library.attentionCount == 2 && library.reviewQueue.map(\.id) == [id])
    precondition(!library.reply(planned, "não enquanto há plano", team: true))
    var empty = proposal
    empty[0].task = "   "
    empty.removeLast()
    precondition(!library.approvePlan(planned, empty) && library.activities[0].plan != nil)
    library.editPlan(planned, Array(repeating: proposal, count: 5).flatMap { $0 })
    precondition(library.activities[0].plan?.count == HubPlan.limit)
    library.editPlan(planned, proposal)
    precondition(library.approvePlan(planned, proposal))
    precondition(!library.approvePlan(planned))
    try await waitForRuns()
    let trees = library.activities[0].worktrees ?? []
    if trees.count != 3 || library.activities[0].phase != .done {
      fatalError("Falha ao isolar: " + String(describing: library.activities[0].turns))
    }
    let crew = library.activities[0].turns.flatMap(\.subagents)
    precondition(crew.count == 2 && crew.allSatisfy { $0.phase == .done })
    precondition(crew[0].scope == "src" && crew[0].done == "arquivo criado" && crew[1].scope == nil)
    // The reviewer waited for the implementer and was told where its copy is.
    precondition(crew[1].after == [crew[0].id] && crew[0].id == proposal[0].id)
    precondition(crew[1].started! >= crew[0].ended! && crew[0].started! <= crew[0].ended!)
    precondition(crew[1].text.contains("Vi o anterior") && !crew[0].text.contains("Vi o anterior"))
    precondition(crew[0].commands == 1 && crew[0].testsPassed == 1 && crew[0].testsFailed == nil)
    precondition(crew[0].steps?.first?.label == "swift test" && crew[0].steps?.first?.ok == true)
    precondition(crew[1].commands == 1 && crew[1].testsFailed == 1 && crew[1].testsPassed == nil)
    precondition(library.stepTrackers.isEmpty)
    precondition(library.activities[0].plan == nil && library.attentionCount == library.reviewQueue.count)
    precondition(library.activities[0].phase == .done)
    precondition(library.runOwner.isEmpty && library.closing.isEmpty)
    precondition(Set(trees.map(\.branch)).count == 3 && Set(trees.map(\.checkout)).count == 3)
    precondition(Set(trees.map(\.base)).count == 1)
    let original = try String(contentsOf: shared, encoding: .utf8)
    let leadValue = try content(trees[0])
    precondition(original == "em edição\n" && leadValue == "base\n")
    for tree in trees.dropFirst() {
      let value = try content(tree)
      precondition(value == (tree.provider == .claude ? "Claude\n" : "Codex\n"))
      let report = try await library.git.report(tree)
      precondition(
        !report.clean && report.newFiles == ["arquivo novo.txt"]
          && report.diff.contains("shared.txt"))
      let tracked = try await library.git.export(tree, including: [])
      precondition(!String(decoding: tracked, as: UTF8.self).contains("arquivo novo"))
      let patch = try await library.git.export(tree, including: report.newFiles)
      let patchFile = root.appendingPathComponent("teste.patch")
      try patch.write(to: patchFile)
      precondition(String(decoding: patch, as: UTF8.self).contains("+novo"))
      try git(trees[0].checkout, "apply", "--check", patchFile.path)
      do {
        try await library.git.removeClean(tree)
        fatalError("Removeu cópia suja")
      } catch is TreeError {}
    }
    let log = library.activities[0].changes ?? []
    precondition(Set(log.compactMap(\.treeID)) == Set(trees.map(\.id)))
    precondition(log.count == 3)
    for worker in crew {
      let edits = log.filter { $0.sub == worker.id }
      precondition(edits.count == 1 && AgentMark(edits[0].provider) == worker.agent)
      if worker.agent == .claude {
        precondition(edits[0].patch == "-old\n+new\n+other")
        precondition(
          edits[0].added == 2 && edits[0].removed == 1 && edits[0].path == "src/Test.swift")
      } else {
        precondition(edits[0].path == "src/Checkout.swift")
      }
    }
    let store = root.appendingPathComponent("activities-v1.json")
    let saved = try String(contentsOf: store, encoding: .utf8)
    precondition(
      !saved.contains("+other") && !saved.contains("sensitive") && !saved.contains("fora.txt"))
    precondition(HubActivity.load(from: store)[0].changes?.count == 3)
    let teamID = library.activities[0].id
    library.openReview()
    precondition(library.activity == id && library.activityFilter.review)
    library.openReview(next: true)
    precondition(library.activity == teamID)
    library.togglePin(teamID)
    precondition(library.reviewQueue.first?.id == teamID)
    let byAgent = ActivityFilter(provider: .claude, folder: folder, phase: .done)
    precondition(byAgent.apply(library.activities, search: "checkout.swift").map(\.id) == [teamID])
    precondition(byAgent.apply(library.activities, search: "NÃO EXISTE").isEmpty)
    precondition(library.activities[0].fileReviews().count == 3)
    precondition(HubActivity.load(from: store)[0].worktrees == trees)
    let checkout = library.activities[0].fileReviews().first { $0.path == "src/Checkout.swift" }!
    precondition(checkout.changes.count == 1 && !checkout.reviewed)
    library.setReviewed(teamID, operations: checkout.changes.map(\.id), reviewed: true)
    let grouped = library.activities[0].fileReviews(provider: .codex)
    precondition(grouped.count == 2 && grouped.filter(\.reviewed).count == 1)
    library.setReviewed(teamID, operations: grouped.flatMap(\.changes).map(\.id), reviewed: true)
    var appended = library.activities[0]
    appended.changes?.append(
      AgentChange(provider: .claude, sub: nil, kind: .edit, path: checkout.path))
    precondition(
      !appended.fileReviews()[0].reviewed && appended.fileReviews(provider: .codex)[0].reviewed)
    library.drafts[teamID] = "Antes"
    library.prepareFeedback(teamID, path: checkout.path, comment: "comentario-nao-enviado")
    library.prepareFeedback(teamID, path: "fora", comment: "fora-da-lista")
    precondition(
      library.drafts[teamID]
        == "Antes\n\nEm src/Checkout.swift, ajuste o seguinte:\ncomentario-nao-enviado")
    library.setReview(teamID, pending: false)
    precondition(library.activity == id && library.reviewQueue.count == 1)
    let reopened = HubActivity.load(from: store)
    precondition(
      reopened[0].pinned == true && !reopened[0].pendingReview
        && reopened[0].reviewedOperations?.count == 2)
    let savedAfter = try String(contentsOf: store, encoding: .utf8)
    precondition(!savedAfter.contains("comentario-nao-enviado") && library.runs.isEmpty)
    library.hidden.insert(folder)
    precondition(library.reviewQueue.isEmpty)
    library.hidden.remove(folder)
    let partial = library.startActivity(
      prompt: "claude: falha-parcial\ncodex: responder", folder: folder, team: true,
      preferred: .codex)!
    precondition(library.activities[0].plan?.count == 2 && library.runs.isEmpty)
    precondition(library.approvePlan(partial))
    try await waitForRuns()
    precondition(library.activities[0].agent == .codex)
    precondition(library.activities[0].phase == .failed && library.activities[0].pendingReview)
    precondition(library.activities[0].turns.last?.text == "Ação 🚀")
    library.deleteActivities([partial])
    print("Revisão, filtros, rascunhos e falha parcial OK")
    var tracker = ChangeTracker(provider: .claude, folder: folder, sub: nil)
    let edit =
      #"{"type":"assistant","message":{"content":[{"type":"tool_use","id":"a","name":"Write","input":{"file_path":"file.txt"}}]}}"#
    precondition(tracker.consume(edit).isEmpty)
    precondition(
      tracker.consume(
        #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"a","is_error":true}]}}"#
      ).isEmpty)
    var cx = ChangeTracker(provider: .codex, folder: folder, sub: nil)
    let deletion =
      #"{"type":"item.completed","item":{"id":"one","type":"file_change","status":"completed","changes":[{"path":"file.txt","kind":"delete"}]}}"#
    precondition(
      cx.consume(
        deletion.replacingOccurrences(of: "completed\",\"changes", with: "failed\",\"changes")
      ).isEmpty)
    precondition(cx.consume(deletion).first?.kind == .delete)
    precondition(cx.consume(deletion).isEmpty)
    precondition(AgentChange.relative(folder + "/file.txt", in: folder) == "file.txt")
    precondition(AgentChange.relative(folder + "x/file.txt", in: folder) == nil)

    let single = library.startActivity(
      prompt: "aguardar cancelamento", folder: folder, team: false)!
    precondition(
      library.startActivity(
        prompt: "segunda edição", folder: folder + "/src", team: false, preferred: .claude) == nil)
    precondition(!library.reply(id, "outra edição", team: false))
    let batch = library.startActivity(
      prompt: "claude: aguardar cancelamento\ncodex: aguardar cancelamento", folder: folder,
      team: true)!
    precondition(library.approvePlan(batch))
    for _ in 0..<250 {
      if library.runs.count == 3 { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    try await Task.sleep(for: .milliseconds(150))
    precondition(library.runs.count == 3 && library.isolatedRuns.count == 3)
    library.deleteActivities([single, batch])
    precondition(library.activities.prefix(2).map(\.id) == [batch, single])
    library.cancelActivity(batch)
    library.cancelActivity(batch)
    precondition(library.executing(single) && !library.cancelling.contains(single))
    precondition(!library.reply(batch, "não reenviar", team: false))
    library.cancelActivity(single)
    try await waitForRuns()
    precondition(library.activities.prefix(2).allSatisfy { $0.phase == .cancelled })
    precondition(
      library.activities[0].turns.flatMap(\.subagents).allSatisfy { $0.phase == .cancelled })
    precondition(library.activities[0].sessionKey == nil)
    precondition(library.cancelling.isEmpty && library.trackers.isEmpty && library.runOwner.isEmpty)
    precondition(
      !FileManager.default.fileExists(
        atPath: project.appendingPathComponent("nao-deveria-existir").path))
    precondition(library.reply(single, "novamente", team: false))
    try await waitForRuns()
    precondition(library.activities[1].phase == .done)
    library.deleteActivities([batch])
    precondition(!HubActivity.load(from: store).contains { $0.id == batch })

    // One slot: the second subagent waits in the queue, and a plan with no slot waits entirely.
    library.setParallel(1)
    precondition(library.parallel == 1)
    let queue = library.startActivity(
      prompt: "claude: aguardar cancelamento\ncodex: aguardar cancelamento", folder: folder,
      team: true)!
    precondition(library.approvePlan(queue))
    for _ in 0..<250 {
      if library.runOwner.count == 1 && library.preparations[queue] == nil { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    try await Task.sleep(for: .milliseconds(150))
    let lanes = library.activities[0].turns.flatMap(\.subagents)
    precondition(library.runOwner.count == 1 && lanes.filter(\.queued).count == 1)
    precondition(lanes.filter { $0.started != nil }.count == 1 && library.waiting(queue))
    let held = library.startActivity(
      prompt: "claude: aguardar cancelamento", folder: folder, team: true)!
    precondition(library.approvePlan(held))
    for _ in 0..<250 {
      if library.preparations[held] == nil { break }
      try await Task.sleep(for: .milliseconds(20))
    }
    precondition(library.waiting(held) && library.executing(held) && library.runOwner.count == 1)
    library.cancelActivity(held)
    precondition(library.activities[0].phase == .cancelled && !library.executing(held))
    precondition(library.activities[0].turns.flatMap(\.subagents).allSatisfy { $0.phase == .cancelled })
    library.cancelActivity(queue)
    try await waitForRuns()
    precondition(library.activities[1].phase == .cancelled && !library.executing(queue))
    precondition(
      library.activities[1].turns.flatMap(\.subagents).allSatisfy {
        $0.phase == .cancelled && $0.ended != nil
      })
    library.deleteActivities([queue, held])
    library.setParallel(99)
    precondition(library.parallel == HubPlan.limit)
    library.setParallel(4)

    let discarded = library.startActivity(
      prompt: "claude: não rodar\ncodex: não rodar", folder: folder, team: true)!
    library.discardPlan(discarded)
    precondition(library.activities[0].phase == .cancelled && library.activities[0].plan == nil)
    precondition(library.activities[0].worktrees == [] && !library.busy)
    precondition(!library.approvePlan(discarded))
    library.deleteActivities([discarded])
    let pending = library.startActivity(
      prompt: "claude: ok\ncodex: ok", folder: folder, team: true)!
    precondition(library.approvePlan(pending))
    library.cancelActivity(pending)
    try await waitForRuns()
    precondition(library.activities[0].phase == .cancelled && library.activities[0].worktrees == [])
    precondition(
      library.activities[0].turns.flatMap(\.subagents).allSatisfy { $0.phase == .cancelled })
    _ = library.startActivity(prompt: "sem repositório", folder: root.path, team: true)
    try await waitForRuns()
    precondition(library.activities[0].phase == .failed && !library.activities[0].launched)
    let solo = library.startActivity(
      prompt: "isolado", folder: folder + "/src", team: false, preferred: .codex, isolated: true)!
    try await waitForRuns()
    let copy = library.activities[0].leadTree!
    precondition(copy.folder == copy.checkout + "/src")
    precondition(library.reply(solo, "continue", team: false))
    try await waitForRuns()
    precondition(
      library.activities[0].turns.last?.text == "Retomada"
        && library.activities[0].worktrees == [copy])
    let ignored = URL(fileURLWithPath: copy.checkout + "/local.tmp")
    try Data("local.tmp\n".utf8).write(to: project.appendingPathComponent(".git/info/exclude"))
    try Data("não apagar".utf8).write(to: ignored)
    do {
      try await library.git.removeClean(copy)
      fatalError("Removeu arquivo ignorado")
    } catch is TreeError {}
    try FileManager.default.removeItem(at: ignored)
    try Data("mudança salva\n".utf8).write(to: URL(fileURLWithPath: copy.checkout + "/shared.txt"))
    try git(copy.checkout, "commit", "-qam", "Salvo")
    let committed = try await library.git.report(copy)
    precondition(
      committed.clean && committed.head != copy.base && committed.diff.contains("mudança salva"))
    try await library.git.removeClean(copy)
    try git(folder, "show-ref", "--verify", "--quiet", "refs/heads/" + copy.branch)
    precondition(library.reply(solo, "sem pasta", team: false))
    try await waitForRuns()
    precondition(
      library.activities[0].phase == .failed
        && library.activities[0].turns.last!.text.contains("Worktree indisponível"))
    try Data("nova versão".utf8).write(to: project.appendingPathComponent("src/nome.txt"))
    try git(folder, "commit", "-qm", "Avançar origem", "--", "src/nome.txt")
    precondition(
      library.reply(teamID, "claude: tarefa posterior\ncodex: tarefa posterior", team: true))
    precondition(library.approvePlan(teamID))
    try await waitForRuns()
    let resumed = library.activities.first { $0.id == teamID }!
    precondition(resumed.phase == .done && resumed.worktrees?.count == 5)
    precondition(resumed.worktrees!.allSatisfy { $0.base == trees[0].base })
    precondition(library.reply(id, "tarefa curta", team: true))
    try await waitForRuns()
    let switched = library.activities.first { $0.id == id }!
    precondition(switched.turns.last?.text == "Ação 🚀" && switched.leadTree?.base != trees[0].base)
    let switchedTree = switched.leadTree!
    try git(switchedTree.checkout, "switch", "-qc", "outra-branch")
    precondition(library.reply(id, "recusar branch alterada", team: false))
    try await waitForRuns()
    precondition(library.activities.first { $0.id == id }?.phase == .failed)
    let approval = try await library.git.planMerge(trees[1])
    let integrated = try await library.integrate(
      approval, activity: teamID, choices: ["arquivo novo.txt": .automatic], commit: false)
    precondition(
      integrated.paths == ["arquivo novo.txt"] && !library.busy
        && library.mergingRepositories.isEmpty)
    precondition(
      HubActivity.load(from: store).first { $0.id == teamID }!.events.last!.text.contains(
        "arquivo novo.txt"))
    let after = try String(contentsOf: shared, encoding: .utf8)
    precondition(after == original)
    print("Worktrees OK · mesmo arquivo, branches, patches, subpastas, cancelamento e retomada")
    let now = Date()
    let old = now.addingTimeInterval(-10 * 86400)
    var expired = HubActivity(
      title: "old", prompt: "old", folder: folder, created: old, agent: .codex, reason: "",
      phase: .done)
    library.activities.append(expired)
    expired.id = UUID()
    expired.events.append(HubEvent(text: "atualizada recentemente"))
    library.activities.append(expired)
    let recent = Conversation(
      source: .codex, key: "new", folder: folder, title: "new", messages: [], updated: now,
      children: 0, partial: false)
    let stale = Conversation(
      source: .codex, key: "old", folder: folder, title: "old", messages: [], updated: old,
      children: 0, partial: false)
    library.snapshot.rows = [stale, recent]
    let board = root.appendingPathComponent("board-v1.json")
    library.updatePreview()
    library.applyRetention(activities: .week, previews: .week, now: now)
    precondition(!library.storageIssue && library.snapshot.rows.count == 2)
    precondition(BoardFile.load(board)?.rows.map(\.key) == ["new"])
    precondition(
      HubActivity.load(from: store).filter { $0.created < now.addingTimeInterval(-86400) }.map(\.id)
        == [expired.id])
    prefs.set(true, forKey: "orbit.live")
    let restored = Library(prefs: prefs, storage: root)
    precondition(restored.activityRetention == .week && restored.previewRetention == .week)
    precondition(restored.activities.count == library.activities.count)
    library.applyRetention(activities: .memory, previews: .memory)
    library.saveActivities()
    library.updatePreview(force: true)
    precondition(!library.storageIssue && !library.activities.isEmpty)
    precondition(
      !FileManager.default.fileExists(atPath: store.path)
        && !FileManager.default.fileExists(atPath: board.path))
    library.applyRetention(activities: .month, previews: .month)
    library.enforceRetention(now: now.addingTimeInterval(31 * 86400))
    precondition(
      library.activities.isEmpty && library.drafts.isEmpty && BoardFile.load(board) == nil)
    precondition(FileManager.default.fileExists(atPath: cli.path))
    print("Cancelamento, atribuição e retenção OK")
    print("Atividades OK · sessão, retomada, erro, equipe e fontes")
  }
}

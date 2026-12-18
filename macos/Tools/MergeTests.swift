import Foundation

// Every repository, branch and worktree lives inside a disposable test home.
enum MergeTests {
  static func run(home: URL) async throws {
    let git = OrbitGit(home: home)
    let repo = home.appendingPathComponent("Merge com espaços").resolvingSymlinksInPath().path
    try FileManager.default.createDirectory(atPath: repo, withIntermediateDirectories: true)
    func put(_ dir: String, _ path: String, _ value: String) throws {
      try Data(value.utf8).write(to: URL(fileURLWithPath: dir + "/" + path))
    }
    func read(_ path: String) throws -> String {
      try String(contentsOfFile: repo + "/" + path, encoding: .utf8)
    }
    @discardableResult func run(_ args: String...) async throws -> String {
      try await git.text(repo, ["-c", "commit.gpgsign=false"] + args)
    }
    func check(_ value: Bool, _ message: String = "Merge incorreto", line: UInt = #line) {
      precondition(value, "\(message) · linha \(line)")
    }
    try await run("init", "-q", "-b", "principal")
    try await run("config", "user.name", "Orbit")
    try await run("config", "user.email", "orbit@example.invalid")
    try await run("config", "commit.gpgsign", "false")
    let base = "um\ndois\ntrês\nquatro\ncinco\n"
    try put(repo, "texto.txt", base)
    try put(repo, "apagar.txt", "antigo")
    try put(repo, "outro", "original")
    try put(repo, "modo", "run\n")
    try await run("add", ".")
    try await run("commit", "-qm", "Base")
    let a = try await git.create(project: repo, id: UUID(), provider: .claude, basedOn: nil)
    let b = try await git.create(project: repo, id: UUID(), provider: .codex, basedOn: a)
    try put(a.checkout, "texto.txt", base.replacingOccurrences(of: "um", with: "Claude"))
    try put(a.checkout, "novo arquivo.txt", "conteúdo\n")
    try put(a.checkout, "não aprovado", "privado")
    try FileManager.default.removeItem(atPath: a.checkout + "/apagar.txt")
    try FileManager.default.setAttributes(
      [.posixPermissions: 0o755], ofItemAtPath: a.checkout + "/modo")
    try put(b.checkout, "texto.txt", base.replacingOccurrences(of: "um", with: "Codex"))
    try put(repo, "texto.txt", base.replacingOccurrences(of: "cinco", with: "local"))
    try put(repo, "outro", "preparado")
    try await run("add", "outro")
    let staged = try await run("diff", "--cached")
    let first = try await git.planMerge(a)
    let file = first.entries.first { $0.path == "texto.txt" }!
    check(!file.conflict && file.proposal?.text == "Claude\ndois\ntrês\nquatro\nlocal\n")
    let selection: [String: MergeChoice] = [
      "texto.txt": .automatic, "novo arquivo.txt": .automatic, "apagar.txt": .automatic,
      "modo": .automatic,
    ]
    do {
      _ = try await git.applyMerge(first, choices: selection, commit: true)
      fatalError("Incluiu mudanças locais")
    } catch is TreeError {}
    let applied = try await git.applyMerge(first, choices: selection, commit: false)
    check(applied.paths.count == 4)
    check(try read("texto.txt") == file.proposal?.text)
    check(try read("novo arquivo.txt") == "conteúdo\n")
    check(FileManager.default.isExecutableFile(atPath: repo + "/modo"))
    check(!FileManager.default.fileExists(atPath: repo + "/apagar.txt"))
    check(!FileManager.default.fileExists(atPath: repo + "/não aprovado"))
    check(try await run("diff", "--cached") == staged)
    let repeated = try await git.planMerge(a)
    check(repeated.entries.filter(\.integrated).count == 4)
    let second = try await git.planMerge(b)
    let conflict = second.entries.first!
    check(conflict.conflict && conflict.proposal!.text!.contains("<<<<<<< Projeto"))
    let block = MergeBlock(conflict.proposal!.text!)!
    check(block.choosing(.project) == "Claude\ndois\ntrês\nquatro\nlocal\n")
    check(block.choosing(.agent) == "Codex\ndois\ntrês\nquatro\nlocal\n")
    check(block.choosing(.both) == "Claude\nCodex\ndois\ntrês\nquatro\nlocal\n")
    let twice = conflict.proposal!.text! + conflict.proposal!.text!
    let tail = MergeBlock(twice)!.choosing(.project)
    check(MergeBlock(tail)!.choosing(.agent) == block.choosing(.project) + block.choosing(.agent))
    for choice: MergeChoice in [.automatic, .edited(conflict.proposal!.text!)] {
      do {
        _ = try await git.applyMerge(second, choices: ["texto.txt": choice], commit: false)
        fatalError("Aceitou conflito")
      } catch is TreeError {}
    }
    let resolved = "Claude + Codex\ndois\ntrês\nquatro\nlocal\n"
    _ = try await git.applyMerge(second, choices: ["texto.txt": .edited(resolved)], commit: false)
    check(try read("texto.txt") == resolved)
    try put(b.checkout, "arquivo", "um")
    var pending = try await git.planMerge(b)
    try put(b.checkout, "arquivo", "dois")
    do {
      _ = try await git.applyMerge(pending, choices: ["arquivo": .automatic], commit: false)
      fatalError("Aceitou fonte alterada")
    } catch is TreeError {}
    pending = try await git.planMerge(b)
    try put(repo, "texto.txt", "edição externa")
    do {
      _ = try await git.applyMerge(
        pending, choices: ["texto.txt": .agent, "arquivo": .automatic], commit: false)
      fatalError("Aceitou revisão desatualizada")
    } catch is TreeError {}
    check(
      try read("texto.txt") == "edição externa"
        && !FileManager.default.fileExists(atPath: repo + "/arquivo"))
    try FileManager.default.createSymbolicLink(
      atPath: b.checkout + "/atalho", withDestinationPath: repo + "/outro")
    let binary = Data([0, 1, 2, 255])
    try binary.write(to: URL(fileURLWithPath: b.checkout + "/ícone.bin"))
    let oldBranch = try await git.planMerge(b)
    try await run("switch", "-qc", "alternativa")
    do {
      _ = try await git.applyMerge(oldBranch, choices: ["arquivo": .automatic], commit: false)
      fatalError("Aceitou troca de branch")
    } catch is TreeError {}
    try await run("switch", "-q", "principal")
    let final = try await git.planMerge(b)
    check(final.entries.first { $0.path == "atalho" }?.blocked != nil)
    let receipt = try await git.applyMerge(
      final, choices: ["arquivo": .automatic, "ícone.bin": .automatic], commit: true)
    check(try await run("rev-parse", "HEAD") == receipt.commit)
    check(try await run("diff", "--cached") == staged)
    check(try read("texto.txt") == "edição externa")
    check(try read("arquivo") == "dois")
    check(try Data(contentsOf: URL(fileURLWithPath: repo + "/ícone.bin")) == binary)
    check(try await run("show", "HEAD:outro") == "original")
    check(try await run("show", "HEAD:texto.txt") + "\n" == base)
    print(
      "Merge OK · aprovação parcial, três versões, conflitos, proteção do índice, exclusão, binário e commit"
    )
  }
}

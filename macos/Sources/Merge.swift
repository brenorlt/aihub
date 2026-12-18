import Foundation

// The plan and editor buffers stay in memory. nil means deletion, distinct from an empty file.
struct MergeVersion: Equatable, Sendable {
  let bytes: Data
  let executable: Bool
  var text: String? {
    guard !bytes.contains(0) else { return nil }
    return String(data: bytes, encoding: .utf8)
  }
}

enum MergeChoice: Equatable, Sendable {
  case automatic
  case agent
  case edited(String)
}

struct MergeEntry: Identifiable, Sendable {
  let path: String
  let base: MergeVersion?
  let local: MergeVersion?
  let incoming: MergeVersion?
  let proposal: MergeVersion?
  let conflict: Bool
  let diff: String
  var blocked: String?
  var id: String { path }
  var integrated: Bool { blocked == nil && !conflict && proposal == local }
  var selectable: Bool { blocked == nil && !integrated }
  var editable: Bool {
    selectable
      && [base, local, incoming].compactMap { $0 }.allSatisfy {
        $0.text != nil && $0.bytes.count <= 512 * 1024
      }
  }
  var status: String {
    if blocked != nil { return "Indisponível" }
    if integrated { return "Já integrado" }
    if conflict { return "Conflito" }
    if incoming == nil { return "Exclusão" }
    if base == nil { return "Novo" }
    return local != base ? "Combinado" : "Modificado"
  }
  static func hasMarkers(_ text: String) -> Bool {
    text.split(whereSeparator: \.isNewline).contains { line in
      let value = line.trimmingCharacters(in: .whitespaces)
      return value.hasPrefix("<<<<<<<") || value.hasPrefix(">>>>>>>") || value.hasPrefix("|||||||")
        || value == "======="
    }
  }
  func resolved(_ choice: MergeChoice) throws -> MergeVersion? {
    guard selectable else { throw TreeError("Este arquivo não está disponível para merge.") }
    let result: MergeVersion?
    switch choice {
    case .automatic:
      guard !conflict else { throw TreeError("Resolva o conflito em " + path + ".") }
      result = proposal
    case .agent: result = incoming
    case .edited(let body):
      guard editable else { throw TreeError("O arquivo não permite edição de texto.") }
      result = MergeVersion(
        bytes: Data(body.utf8),
        executable: proposal?.executable ?? incoming?.executable ?? local?.executable ?? false)
    }
    if let body = result?.text, Self.hasMarkers(body) {
      throw TreeError("Remova os marcadores de conflito em " + path + ".")
    }
    guard result != local else {
      throw TreeError("O resultado já está no projeto. Desmarque " + path + ".")
    }
    return result
  }
}

struct MergePlan: Sendable {
  let tree: OrbitTree
  let branch: String
  let head: String
  let sourceHead: String
  let entries: [MergeEntry]
}

struct MergeReceipt: Sendable {
  let paths: [String]
  let branch: String
  let commit: String?
  var message: String {
    let count = paths.count == 1 ? "1 arquivo integrado" : "\(paths.count) arquivos integrados"
    return count + " em " + branch + (commit.map { " · commit " + $0.prefix(8) } ?? " · sem commit")
  }
}

extension OrbitGit {
  private func scratch() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(
      "OrbitMerge-" + UUID().uuidString)
    try FileManager.default.createDirectory(
      at: url, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    return url
  }

  private func destination(_ tree: OrbitTree) throws -> (String, String) {
    try validate(tree)
    let repo = tree.repository
    guard canonical(repo) == repo,
      canonical(try text(repo, ["rev-parse", "--show-toplevel"])) == repo,
      repo != tree.checkout,
      let ref = try? text(repo, ["symbolic-ref", "--quiet", "HEAD"]), ref.hasPrefix("refs/heads/")
    else { throw TreeError("Escolha uma branch local na pasta de origem para iniciar o merge.") }
    let gitDir = try text(repo, ["rev-parse", "--absolute-git-dir"])
    for state in [
      "MERGE_HEAD", "CHERRY_PICK_HEAD", "REVERT_HEAD", "REBASE_HEAD", "rebase-merge",
      "rebase-apply", "sequencer", "index.lock",
    ] {
      if FileManager.default.fileExists(atPath: gitDir + "/" + state) {
        throw TreeError(
          "Há outra operação Git em andamento no projeto. Conclua essa operação e atualize a revisão."
        )
      }
    }
    for folder in [repo, tree.checkout] {
      guard try git(folder, ["ls-files", "--unmerged", "-z"]).isEmpty else {
        throw TreeError(
          "Há conflitos anteriores no índice Git. Conclua essa operação antes do merge do AIHub.")
      }
    }
    return (String(ref.dropFirst("refs/heads/".count)), try text(repo, ["rev-parse", "HEAD"]))
  }

  private func checkedPath(_ path: String) throws {
    let parts = path.split(separator: "/", omittingEmptySubsequences: false)
    guard !parts.isEmpty,
      !path.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
      parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && $0.lowercased() != ".git" })
    else { throw TreeError("Caminho de arquivo incompatível.") }
  }

  // Inspect every component using lstat. A link or a nested checkout must never redirect a merge.
  private func diskVersion(_ root: String, _ path: String) throws -> MergeVersion? {
    try checkedPath(path)
    var file = root
    let parts = path.split(separator: "/")
    for (i, component) in parts.enumerated() {
      file += "/" + component
      var info = stat()
      guard lstat(file, &info) == 0 else {
        if errno == ENOENT { return nil }
        throw TreeError("Sem acesso ao caminho de " + path + ".")
      }
      if i < parts.count - 1 {
        guard info.st_mode & S_IFMT == S_IFDIR,
          !FileManager.default.fileExists(atPath: file + "/.git")
        else { throw TreeError("O caminho passa por um link, arquivo ou repositório aninhado.") }
      } else {
        guard info.st_mode & S_IFMT == S_IFREG else {
          throw TreeError("Links, diretórios e submódulos exigem revisão separada.")
        }
        guard info.st_size <= 8 * 1024 * 1024 else {
          throw TreeError("Arquivo maior que 8 MB. Use a exportação de patch.")
        }
        let bytes = try Data(contentsOf: URL(fileURLWithPath: file))
        return MergeVersion(bytes: bytes, executable: info.st_mode & 0o100 != 0)
      }
    }
    return nil
  }

  private func committed(_ repo: String, _ sha: String, _ path: String) throws -> MergeVersion? {
    let row = try text(repo, ["--literal-pathspecs", "ls-tree", "-z", sha, "--", path])
    guard !row.isEmpty else { return nil }
    let fields = row.prefix(while: { $0 != "\t" }).split(separator: " ")
    guard fields.count == 3, ["100644", "100755"].contains(fields[0]), fields[1] == "blob" else {
      throw TreeError("Links e submódulos ficam fora do merge por arquivo.")
    }
    let bytes = try git(repo, ["cat-file", "blob", String(fields[2])])
    guard bytes.count <= 8 * 1024 * 1024 else { throw TreeError("Arquivo de base maior que 8 MB.") }
    return MergeVersion(bytes: bytes, executable: fields[0] == "100755")
  }

  private func changedPaths(_ tree: OrbitTree) throws -> [String] {
    var raw = try git(
      tree.checkout,
      [
        "diff", "--no-ext-diff", "--no-textconv", "--no-renames", "--name-only", "-z", tree.base,
        "--",
      ])
    raw.append(try git(tree.checkout, ["ls-files", "--others", "--exclude-standard", "-z"]))
    guard let text = String(data: raw, encoding: .utf8) else {
      throw TreeError("Há nomes de arquivo incompatíveis com UTF-8.")
    }
    let paths = text.split(separator: "\0").map(String.init)
    var seen = Set<String>()
    return paths.filter { seen.insert($0).inserted }.sorted()
  }

  private func save(_ version: MergeVersion, to url: URL) throws {
    try FileManager.default.createDirectory(
      at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try version.bytes.write(to: url)
    try FileManager.default.setAttributes(
      [.posixPermissions: version.executable ? 0o755 : 0o644], ofItemAtPath: url.path)
  }

  private func compare(_ base: MergeVersion?, _ incoming: MergeVersion?, in dir: URL) throws
    -> String
  {
    if let base { try save(base, to: dir.appendingPathComponent("base")) }
    if let incoming { try save(incoming, to: dir.appendingPathComponent("agente")) }
    let bytes = try git(
      dir.path,
      [
        "diff", "--no-index", "--no-color", "--no-ext-diff", "--no-textconv", "--",
        base == nil ? "/dev/null" : "base", incoming == nil ? "/dev/null" : "agente",
      ], diff: true)
    let str = String(decoding: bytes, as: UTF8.self)
    return str.components(separatedBy: "\n").dropFirst().filter { !$0.hasPrefix("index ") }.joined(
      separator: "\n")
  }

  private func proposed(
    _ base: MergeVersion?, _ local: MergeVersion?, _ incoming: MergeVersion?, in dir: URL
  ) throws -> (MergeVersion?, Bool) {
    if local == incoming || incoming == base { return (local, false) }
    if local == base { return (incoming, false) }
    guard let base, let local, let incoming, base.text != nil, local.text != nil,
      incoming.text != nil
    else {
      return (nil, true)
    }
    // compare() already wrote the base and agent snapshots, including executable modes.
    try save(local, to: dir.appendingPathComponent("projeto"))
    let (merged, status) = try runGit(
      dir.path,
      [
        "merge-file", "-p", "--diff3", "-L", "Projeto", "-L", "Base", "-L", "Agente", "projeto",
        "base", "agente",
      ])
    guard (0...127).contains(status) else {
      throw TreeError("O Git não conseguiu combinar as versões.")
    }
    let mode = incoming.executable == base.executable ? local.executable : incoming.executable
    return (MergeVersion(bytes: merged, executable: mode), status != 0)
  }

  func planMerge(_ tree: OrbitTree) throws -> MergePlan {
    let (branch, head) = try destination(tree)
    let sourceHead = try text(tree.checkout, ["rev-parse", "HEAD"])
    let paths = try changedPaths(tree)
    let dir = try scratch()
    defer { try? FileManager.default.removeItem(at: dir) }
    var entries = [MergeEntry]()
    var budget = 64 * 1024 * 1024
    for path in paths {
      try Task.checkCancellation()
      do {
        let incoming = try diskVersion(tree.checkout, path)
        let local = try diskVersion(tree.repository, path)
        let base = try committed(tree.repository, tree.base, path)
        guard base != incoming else { continue }
        let diff = try compare(base, incoming, in: dir)
        let (proposal, conflict) = try proposed(base, local, incoming, in: dir)
        budget -=
          [base, local, incoming, proposal].compactMap { $0?.bytes.count }.reduce(0, +)
          + diff.utf8.count
        if budget < 0 {
          throw TreeError("A revisão ultrapassa 64 MB. Reduza o conjunto de mudanças.")
        }
        entries.append(
          MergeEntry(
            path: path, base: base, local: local, incoming: incoming, proposal: proposal,
            conflict: conflict, diff: diff))
      } catch {
        if budget < 0 { throw error }
        entries.append(
          MergeEntry(
            path: path, base: nil, local: nil, incoming: nil, proposal: nil, conflict: false,
            diff: "", blocked: error.localizedDescription))
      }
    }
    return MergePlan(
      tree: tree, branch: branch, head: head, sourceHead: sourceHead,
      entries: entries.sorted { $0.conflict && !$1.conflict })
  }
}

extension OrbitGit {
  private func recheck(_ plan: MergePlan, _ entries: [MergeEntry]) throws {
    let tree = plan.tree
    let (branch, head) = try destination(tree)
    guard branch == plan.branch, head == plan.head,
      try text(tree.checkout, ["rev-parse", "HEAD"]) == plan.sourceHead
    else {
      throw TreeError("A branch ou o commit mudou. Atualize a revisão antes de integrar.")
    }
    let candidates = Set(try changedPaths(tree))
    for file in entries {
      guard candidates.contains(file.path),
        try diskVersion(tree.checkout, file.path) == file.incoming,
        try diskVersion(tree.repository, file.path) == file.local
      else {
        throw TreeError(
          "O arquivo " + file.path + " mudou desde a revisão. Atualize e confira novamente.")
      }
    }
  }

  private func prepareCommit(_ plan: MergePlan, _ entries: [MergeEntry], patch: URL) throws
    -> String
  {
    let repo = plan.tree.repository
    let selected = entries.map(\.path)
    guard
      try git(
        repo,
        ["--literal-pathspecs", "diff", "--cached", "--name-only", "-z", plan.head, "--"] + selected
      ).isEmpty
    else {
      throw TreeError(
        "Há mudanças preparadas no Git em arquivos selecionados. Desative o commit para preservar o índice."
      )
    }
    for file in entries {
      guard try committed(repo, plan.head, file.path) == file.local else {
        throw TreeError(
          file.path
            + " contém mudanças locais. Desative o commit para combinar os arquivos sem gravar essas mudanças no histórico."
        )
      }
    }
    // A temporary index ensures that unrelated staged files never enter the squash commit.
    let index = patch.deletingLastPathComponent().appendingPathComponent("index").path
    _ = try git(repo, ["read-tree", plan.head], index: index)
    _ = try git(repo, ["apply", "--cached", "--whitespace=nowarn", patch.path], index: index)
    let changed = try git(
      repo, ["diff", "--cached", "--no-renames", "--name-only", "-z", plan.head], index: index)
    guard
      Set(String(decoding: changed, as: UTF8.self).split(separator: "\0").map(String.init))
        == Set(selected)
    else {
      throw TreeError("A lista de arquivos do commit divergiu da seleção. Atualize a revisão.")
    }
    let tree = String(decoding: try git(repo, ["write-tree"], index: index), as: UTF8.self)
      .trimmingCharacters(in: .newlines)
    let message =
      "AIHub: integrar alterações de " + plan.tree.provider.name + "\n\nWorktree: "
      + plan.tree.branch + "\nBase: " + plan.tree.base
    do {
      return try text(repo, ["commit-tree", tree, "-p", plan.head, "-m", message])
    } catch {
      throw TreeError(
        "Falha ao criar o commit. Confira a identidade Git e a assinatura ou desative a opção de commit."
      )
    }
  }

  func applyMerge(_ plan: MergePlan, choices: [String: MergeChoice], commit: Bool) throws
    -> MergeReceipt
  {
    let entries = plan.entries.filter { choices[$0.path] != nil }
    guard !entries.isEmpty, entries.count == choices.count else {
      throw TreeError("Selecione os arquivos que deseja integrar.")
    }
    let dir = try scratch()
    defer { try? FileManager.default.removeItem(at: dir) }
    for side in ["a", "b"] {
      try FileManager.default.createDirectory(
        at: dir.appendingPathComponent(side), withIntermediateDirectories: true)
    }
    var names = Set<String>()
    for file in entries {
      try checkedPath(file.path)
      guard names.insert(file.path.lowercased()).inserted, let choice = choices[file.path] else {
        throw TreeError("Há nomes de arquivos ambíguos na seleção.")
      }
      let result = try file.resolved(choice)
      if let local = file.local {
        try save(local, to: dir.appendingPathComponent("a/" + file.path))
      }
      if let result { try save(result, to: dir.appendingPathComponent("b/" + file.path)) }
    }
    let patch = dir.appendingPathComponent("approved.patch")
    let data = try git(
      dir.path,
      [
        "diff", "--no-index", "--no-prefix", "--binary", "--no-renames", "--no-color",
        "--no-ext-diff", "--no-textconv", "--", "a", "b",
      ], diff: true)
    guard !data.isEmpty else { throw TreeError("Não há mudanças para aplicar.") }
    try data.write(to: patch)
    let repo = plan.tree.repository
    try recheck(plan, entries)
    let apply = ["-c", "apply.ignoreWhitespace=no", "apply", "--whitespace=nowarn", "-p1"]
    let stats = try git(repo, apply + ["--numstat", "-z", patch.path])
    let paths = String(decoding: stats, as: UTF8.self).split(separator: "\0").compactMap {
      row -> String? in
      let fields = row.split(separator: "\t", maxSplits: 2)
      return fields.count == 3 ? String(fields[2]) : nil
    }
    guard paths.count == entries.count, Set(paths) == Set(entries.map(\.path)) else {
      throw TreeError("O patch gerado divergiu da aprovação. Nenhum arquivo foi integrado.")
    }
    do { _ = try git(repo, apply + ["--check", patch.path]) } catch {
      throw TreeError("A verificação do Git falhou. Confira permissões e atualize a revisão.")
    }
    let revision = commit ? try prepareCommit(plan, entries, patch: patch) : nil
    try recheck(plan, entries)
    try Task.checkCancellation()
    if let revision {
      // Advance only by fast-forward. Never switch branches, stash, force, or publish.
      do {
        _ = try git(
          repo, ["merge", "--ff-only", "--no-overwrite-ignore", "--no-autostash", revision])
      } catch {
        throw TreeError(
          "O Git recusou o avanço da branch. Atualize a revisão ou integre sem commit.")
      }
    } else {
      // One patch for the entire approval, without --reject or --index.
      do { _ = try git(repo, apply + [patch.path]) } catch {
        throw TreeError(
          "O Git não conseguiu aplicar a seleção. Confira o projeto e atualize a revisão.")
      }
    }
    if let revision, try text(repo, ["rev-parse", "HEAD"]) != revision {
      throw TreeError(
        "O Git não confirmou o commit na branch de destino. Confira o projeto antes de tentar novamente."
      )
    }
    return MergeReceipt(paths: entries.map(\.path), branch: plan.branch, commit: revision)
  }
}

// Resolve just the first diff3 block. Preserve automatically combined lines around it.
struct MergeBlock {
  enum Pick { case project, agent, both }
  let before: String
  let project: String
  let agent: String
  let after: String
  init?(_ draft: String) {
    let lines = draft.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    guard let start = lines.firstIndex(of: "<<<<<<< Projeto"),
      let base = lines[(start + 1)...].firstIndex(of: "||||||| Base"),
      let split = lines[(base + 1)...].firstIndex(of: "======="),
      let end = lines[(split + 1)...].firstIndex(of: ">>>>>>> Agente")
    else { return nil }
    // Slice the original string to retain the file's line endings.
    before = String(draft[..<lines[start].startIndex])
    project = String(draft[lines[start + 1].startIndex..<lines[base].startIndex])
    agent = String(draft[lines[split + 1].startIndex..<lines[end].startIndex])
    after = end + 1 < lines.count ? String(draft[lines[end + 1].startIndex...]) : ""
  }
  func choosing(_ pick: Pick) -> String {
    before + (pick == .project ? project : pick == .agent ? agent : project + agent) + after
  }
}

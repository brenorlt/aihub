import Foundation

struct OrbitTree: Identifiable, Equatable, Codable, Sendable {
  let id: UUID  // activity ID for the lead, subtask ID for each worker
  let provider: Provider
  let repository: String
  let base: String
  let checkout: String
  let folder: String
  let branch: String
  var removed = false
}

struct TreeError: LocalizedError {
  let message: String
  init(_ message: String) { self.message = message }
  var errorDescription: String? { message }
}

struct TreeReport: Sendable {
  let files: String
  let newFiles: [String]
  let clean: Bool
  let head: String
  let diff: String
}

// Serialize Git operations, not agent processes. An activity always uses one immutable base.
actor OrbitGit {
  private let root: URL
  init(home: URL = FileManager.default.homeDirectoryForCurrentUser) {
    root = home.appendingPathComponent(".codex/worktrees", isDirectory: true)
  }

  // Whether subagents can get worktrees here. Runs Git, so call it off the main thread.
  nonisolated static func hasCommit(_ folder: String) -> Bool {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    p.environment = environment
    p.arguments = ["-C", folder, "rev-parse", "--verify", "--quiet", "HEAD^{commit}"]
    p.standardOutput = FileHandle.nullDevice
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return false }
    p.waitUntilExit()
    return p.terminationStatus == 0
  }
  nonisolated static var environment: [String: String] {
    ProcessInfo.processInfo.environment.filter { !$0.key.hasPrefix("GIT_") }
  }

  func git(_ cwd: String, _ args: [String], diff: Bool = false, index: String? = nil) throws -> Data
  {
    let (data, status) = try runGit(cwd, args, index: index)
    guard status == 0 || (diff && status == 1) else {
      throw TreeError("O Git não concluiu a operação. Confira a pasta, a branch e as permissões.")
    }
    return data
  }

  func runGit(_ cwd: String, _ args: [String], index: String? = nil) throws -> (Data, Int32) {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    p.currentDirectoryURL = URL(fileURLWithPath: cwd, isDirectory: true)
    p.arguments =
      [
        "--no-pager", "-c", "core.hooksPath=/dev/null", "-c", "core.fsmonitor=false",
        "-c", "core.quotePath=false",
      ] + args
    var env = Self.environment
    env["GIT_INDEX_FILE"] = index
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["GIT_OPTIONAL_LOCKS"] = "0"
    env["LC_ALL"] = "C"
    p.environment = env
    p.standardInput = FileHandle.nullDevice
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = FileHandle.nullDevice
    do { try p.run() } catch {
      throw TreeError("Não foi possível abrir o Git ou a pasta escolhida.")
    }
    var data = Data()
    let limit = 32 * 1024 * 1024
    while true {
      let bytes = pipe.fileHandleForReading.availableData
      if bytes.isEmpty { break }
      if data.count <= limit { data.append(bytes) }
    }
    p.waitUntilExit()
    guard data.count <= limit else {
      throw TreeError("A comparação ultrapassa 32 MB. Confira a cópia no Finder.")
    }
    guard p.terminationReason == .exit else {
      throw TreeError("O processo do Git foi interrompido.")
    }
    return (data, p.terminationStatus)
  }

  func text(_ cwd: String, _ args: [String]) throws -> String {
    var value = String(decoding: try git(cwd, args), as: UTF8.self)
    if value.last == "\n" { value.removeLast() }
    return value
  }

  func canonical(_ path: String) -> String {
    URL(fileURLWithPath: path).standardizedFileURL.resolvingSymlinksInPath().path
  }

  private func checkFolder(_ path: String, root: String) throws {
    var directory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: path, isDirectory: &directory),
      directory.boolValue,
      canonical(path) == root || canonical(path).hasPrefix(root + "/")
    else {
      throw TreeError("A subpasta não existe no commit de base ou aponta para fora da cópia.")
    }
  }

  func create(project: String, id: UUID, provider: Provider, basedOn lead: OrbitTree?) throws
    -> OrbitTree
  {
    try Task.checkCancellation()
    let folder = canonical(project)
    guard let top = try? text(folder, ["rev-parse", "--show-toplevel"]), !top.isEmpty else {
      throw TreeError(
        "Escolha uma pasta de um repositório Git. Nenhum agente foi iniciado na pasta original.")
    }
    let repo = canonical(top)
    try checkFolder(folder, root: repo)
    let base: String
    if let lead {
      guard lead.repository == repo else { throw TreeError("O projeto de origem mudou.") }
      base = lead.base
    } else {
      guard let commit = try? text(repo, ["rev-parse", "--verify", "HEAD^{commit}"]) else {
        throw TreeError(
          "Este repositório ainda não tem commit. Crie o primeiro commit antes de isolar a atividade."
        )
      }
      base = commit
    }
    let relative = String(folder.dropFirst(repo.count)).trimmingCharacters(
      in: CharacterSet(charactersIn: "/"))
    if !relative.isEmpty {
      guard (try? text(repo, ["cat-file", "-t", base + ":" + relative])) == "tree" else {
        throw TreeError("A pasta selecionada ainda não foi incluída no commit de base.")
      }
    }
    let tag = (provider == .claude ? "claude-" : "codex-") + id.uuidString.lowercased()
    let branch = "orbit/" + tag
    let fm = FileManager.default
    try fm.createDirectory(at: root, withIntermediateDirectories: true)
    let container = root.appendingPathComponent("orbit-" + tag, isDirectory: true)
    let destination = container.appendingPathComponent(
      URL(fileURLWithPath: repo).lastPathComponent, isDirectory: true)
    guard !canonical(destination.path).hasPrefix(repo + "/") else {
      throw TreeError("O diretório de worktrees não pode ficar dentro do próprio repositório.")
    }
    try Task.checkCancellation()
    try fm.createDirectory(
      at: container, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    do {
      _ = try git(repo, ["worktree", "add", "--quiet", "-b", branch, destination.path, base])
    } catch {
      _ = rmdir(container.path)
      throw TreeError(
        "Falha ao criar o worktree. Confira o espaço em disco, a branch e as permissões do repositório."
      )
    }
    let checkout = canonical(destination.path)
    return OrbitTree(
      id: id, provider: provider, repository: repo, base: base, checkout: checkout,
      folder: relative.isEmpty ? checkout : checkout + "/" + relative, branch: branch)
  }

  func validate(_ tree: OrbitTree) throws {
    let tag = (tree.provider == .claude ? "claude-" : "codex-") + tree.id.uuidString.lowercased()
    let repoName = URL(fileURLWithPath: tree.repository).lastPathComponent
    guard !tree.removed, tree.branch == "orbit/" + tag,
      tree.checkout == canonical(root.path) + "/" + "orbit-" + tag + "/"
        + repoName,
      canonical(tree.checkout) == tree.checkout,
      tree.base.count == 40 || tree.base.count == 64, tree.base.allSatisfy(\.isHexDigit),
      let top = try? text(tree.checkout, ["rev-parse", "--show-toplevel"]),
      canonical(top) == tree.checkout,
      (try? text(tree.checkout, ["symbolic-ref", "HEAD"])) == "refs/heads/" + tree.branch,
      let shared = try? text(
        tree.checkout, ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
      let origin = try? text(
        tree.repository, ["rev-parse", "--path-format=absolute", "--git-common-dir"]),
      canonical(shared) == canonical(origin)
    else {
      throw TreeError(
        "Worktree indisponível ou branch alterada. Restaure a cópia ou inicie outra atividade.")
    }
    try checkFolder(tree.folder, root: tree.checkout)
  }

  func report(_ tree: OrbitTree) throws -> TreeReport {
    try validate(tree)
    let cwd = tree.checkout
    let options = ["diff", "--no-ext-diff", "--no-textconv", "--no-color"]
    let files = try text(cwd, options + ["--stat", tree.base, "--"])
    let raw = try git(cwd, ["ls-files", "--others", "--exclude-standard", "-z"])
    guard let paths = String(data: raw, encoding: .utf8) else {
      throw TreeError("Há nomes de arquivo incompatíveis com UTF-8. Confira pelo Finder.")
    }
    let added = paths.split(separator: "\0").map(String.init)
    let status = try git(
      cwd, ["status", "--porcelain=v1", "-z", "--ignored", "--untracked-files=normal"])
    let head = try text(cwd, ["rev-parse", "HEAD"])
    let patch = try text(cwd, options + [tree.base, "--"])
    return TreeReport(
      files: files, newFiles: added, clean: status.isEmpty, head: head,
      diff: String(patch.prefix(80000)) + (patch.count > 80000 ? "\n… prévia parcial" : ""))
  }

  func export(_ tree: OrbitTree, including newFiles: [String]) throws -> Data {
    try validate(tree)
    let args = [
      "diff", "--no-ext-diff", "--no-textconv", "--binary", "--full-index", "--no-color",
      "--src-prefix=a/", "--dst-prefix=b/",
    ]
    var patch = try git(tree.checkout, args + [tree.base, "--"])
    for path in newFiles {
      guard AgentChange.relative(path, in: tree.checkout) == path else {
        throw TreeError("Caminho inválido na cópia.")
      }
      let file = URL(fileURLWithPath: tree.checkout).appendingPathComponent(path)
      let attrs = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey])
      guard attrs.isRegularFile == true, attrs.isSymbolicLink != true,
        canonical(file.path).hasPrefix(tree.checkout + "/"),
        !(try git(
          tree.checkout,
          ["--literal-pathspecs", "ls-files", "--others", "--exclude-standard", "-z", "--", path]))
          .isEmpty
      else { throw TreeError("Um arquivo novo mudou ou não é regular. Atualize a comparação.") }
      patch.append(
        try git(tree.checkout, args + ["--no-index", "--", "/dev/null", path], diff: true))
      guard patch.count <= 32 * 1024 * 1024 else { throw TreeError("O patch excede 32 MB.") }
    }
    guard !patch.isEmpty else { throw TreeError("Nenhuma diferença selecionada.") }
    return patch
  }

  func removeClean(_ tree: OrbitTree) throws {
    try validate(tree)
    guard
      try git(
        tree.checkout, ["status", "--porcelain=v1", "-z", "--ignored", "--untracked-files=normal"]
      ).isEmpty
    else {
      throw TreeError(
        "A cópia tem mudanças ou arquivos locais, inclusive ignorados. Ela foi preservada.")
    }
    _ = try git(tree.repository, ["worktree", "remove", tree.checkout])
    _ = rmdir(URL(fileURLWithPath: tree.checkout).deletingLastPathComponent().path)
  }
}

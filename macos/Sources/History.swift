import Foundation
import SQLite3
import libzstd

enum Provider: Int, CaseIterable, Codable, Sendable {
  case claude, codex
  var name: String { self == .claude ? "Claude Code" : "Codex" }
  var executable: String? {
    let bin = self == .claude ? "claude" : "codex"
    var paths = [
      "/opt/homebrew/bin/" + bin, "/usr/local/bin/" + bin,
      NSHomeDirectory() + "/.local/bin/" + bin,
    ]
    if self == .codex {
      paths.insert("/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex", at: 0)
      paths.append("/Applications/Codex.app/Contents/Resources/codex")
    }
    return paths.first { FileManager.default.isExecutableFile(atPath: $0) }
  }
}

struct ChatLine: Identifiable, Codable, Sendable {
  let id: Int
  let user: Bool
  let text: String
  let stamp: Date?
  let question: Bool
  var requests: [Request] = []
}
struct Conversation: Identifiable, Codable, Sendable {
  let source: Provider
  let key: String
  let folder: String
  var title: String
  var messages: [ChatLine]
  let updated: Date
  let children: Int
  let partial: Bool
  var file: String = ""
  var complete: Bool = true
  var id: String { "\(source.rawValue):\(key)" }
  var project: String { folder.isEmpty ? "Sem pasta" : (folder as NSString).lastPathComponent }
  var prompt: Bool { messages.last?.question == true }
  var command: String? {
    guard UUID(uuidString: key) != nil, folder.hasPrefix("/"),
      !folder.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    else { return nil }
    let quoted = "'" + folder.replacingOccurrences(of: "'", with: "'\\''") + "'"
    let exe =
      source.executable.map { "'" + $0.replacingOccurrences(of: "'", with: "'\\''") + "'" }
      ?? (source == .claude ? "claude" : "codex")
    return "cd -- " + quoted + " && " + exe + (source == .claude ? " --resume " : " resume ") + key
  }
}
struct Scan: Sendable {
  var rows: [Conversation] = []
  var warnings: [Provider: String] = [:]
  var indexedOnly = 0
  var compressed = 0
  var filesRead = 0
}
private typealias JSON = [String: Any]
private func object(_ data: Data) -> JSON? {
  try? JSONSerialization.jsonObject(with: data) as? JSON
}
private func clean(_ raw: String) -> String {
  let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
  if [
    "<environment_context>", "<permissions instructions>", "<app-context>", "<system-reminder>",
    "<local-command-", "# AGENTS.md instructions", "<turn_aborted>", "<subagent_notification>",
    "<task-notification>", "<realtime_delegation>",
  ].contains(where: t.hasPrefix) {
    return ""
  }
  return t
}
private func messageText(_ content: Any?) -> String {
  if let s = content as? String { return clean(s) }
  guard let blocks = content as? [JSON] else { return "" }
  return blocks.compactMap { b -> String? in
    let kind = b["type"] as? String ?? ""
    if ["image", "input_image", "localImage"].contains(kind) { return "[Imagem]" }
    guard ["text", "input_text", "output_text"].contains(kind), let text = b["text"] as? String
    else { return nil }
    let t = clean(text)
    return t.isEmpty || t == "<image>" || t == "</image>" ? nil : t
  }.joined(separator: "\n")
}
private struct Draft {
  var lines: [ChatLine] = []
  var folder = "", title = ""
  var last: Date?
  var partial = false
  var ids = Set<String>()
  mutating func append(_ text: String, user: Bool, date: Date?, requests: [Request] = []) {
    guard !text.isEmpty else { return }
    lines.append(
      ChatLine(
        id: lines.count, user: user, text: text, stamp: date, question: !requests.isEmpty,
        requests: requests))
    if let date { last = date }
  }
  func build(
    _ source: Provider, _ key: String, _ fallback: Date, children: Int = 0, file: String = ""
  ) -> Conversation {
    let raw =
      title.isEmpty
      ? (lines.first(where: { $0.user })?.text ?? lines.first?.text ?? "Sessão sem texto") : title
    let label = String(raw.prefix(130)).split(whereSeparator: { $0.isWhitespace }).joined(
      separator: " ")
    return Conversation(
      source: source, key: key, folder: folder, title: label, messages: lines,
      updated: last ?? fallback, children: children, partial: partial, file: file, complete: true)
  }
}
private struct FileStamp: Equatable {
  let size: Int
  let mtime: Date
  init?(_ url: URL) {
    guard
      let v = try? url.resourceValues(forKeys: [
        .fileSizeKey, .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey,
      ]), v.isRegularFile == true, v.isSymbolicLink != true,
      let size = v.fileSize, let mtime = v.contentModificationDate
    else { return nil }
    self.size = size
    self.mtime = mtime
  }
}
private enum Failure: Error { case invalid, read, tooBig }
private func readFile(_ url: URL) throws -> Data {
  guard let stamp = FileStamp(url), stamp.size < 512 * 1024 * 1024 else { throw Failure.tooBig }
  let input = try Data(contentsOf: url, options: .mappedIfSafe)
  if url.pathExtension != "zst" { return input }
  guard let ctx = ZSTD_createDStream() else { throw Failure.read }
  defer { ZSTD_freeDStream(ctx) }
  guard ZSTD_isError(ZSTD_initDStream(ctx)) == 0 else { throw Failure.invalid }
  return try input.withUnsafeBytes { buf in
    var src = ZSTD_inBuffer(src: buf.baseAddress, size: buf.count, pos: 0)
    var result = Data()
    var chunk = [UInt8](repeating: 0, count: 131072)
    var left = 1
    while src.pos < src.size {
      let before = src.pos
      try chunk.withUnsafeMutableBytes { bytes in
        var dst = ZSTD_outBuffer(dst: bytes.baseAddress, size: bytes.count, pos: 0)
        left = ZSTD_decompressStream(ctx, &dst, &src)
        guard ZSTD_isError(left) == 0, src.pos > before || dst.pos > 0 else {
          throw Failure.invalid
        }
        guard result.count + dst.pos < 512 * 1024 * 1024 else { throw Failure.tooBig }
        result.append(bytes.bindMemory(to: UInt8.self).baseAddress!, count: dst.pos)
      }
    }
    if left != 0 { throw Failure.invalid }
    return result
  }
}
// Split on LF without materializing tool output, images or reasoning as Swift strings.
private func parse(_ data: Data, source: Provider, key: String, clock: ISO8601DateFormatter) throws
  -> Draft
{
  var draft = Draft()
  var matchingSession = true
  var openQuestion: String?
  let plain = ISO8601DateFormatter()
  try data.withUnsafeBytes { buf in
    guard let base = buf.baseAddress else { return }
    var index = 0
    while index < buf.count {
      try Task.checkCancellation()
      let p = base.advanced(by: index)
      let length =
        memchr(p, 10, buf.count - index).map { UnsafeRawPointer($0) - p } ?? (buf.count - index)
      index += length + 1
      if length == 0 { continue }
      if length > 32 * 1024 * 1024 {
        draft.partial = true
        continue
      }
      let line = Data(
        bytesNoCopy: UnsafeMutableRawPointer(mutating: p), count: length, deallocator: .none)
      autoreleasepool {
        guard let o = object(line) else {
          draft.partial = true
          return
        }
        let type = o["type"] as? String ?? ""
        func timestamp() -> Date? {
          guard let s = o["timestamp"] as? String else { return nil }
          return clock.date(from: s) ?? plain.date(from: s)
        }
        if source == .claude {
          if type == "custom-title", let t = o["customTitle"] as? String { draft.title = t }
          guard type == "user" || type == "assistant", o["isMeta"] as? Bool != true,
            let m = o["message"] as? JSON
          else { return }
          if draft.folder.isEmpty, let folder = o["cwd"] as? String { draft.folder = folder }
          if let uuid = o["uuid"] as? String, !draft.ids.insert(uuid).inserted { return }
          var text = messageText(m["content"])
          var requests = [Request]()
          if type == "assistant", let blocks = m["content"] as? [JSON] {
            for b in blocks where b["name"] as? String == "AskUserQuestion" {
              if let input = b["input"] as? JSON, let qs = input["questions"] as? [JSON] {
                requests += Request.decode(qs)
                for q in requests where !text.contains(q.title) { text += "\n" + q.title }
              }
            }
          }
          if type == "user", let blocks = m["content"] as? [JSON],
            draft.lines.last?.question == true,
            let answer = blocks.first(where: { $0["type"] as? String == "tool_result" })?["content"]
              as? String,
            answer.hasPrefix("User has answered")
          {
            text = answer
          }
          draft.append(text, user: type == "user", date: timestamp(), requests: requests)
        } else if let payload = o["payload"] as? JSON {
          if type == "session_meta" {
            matchingSession = (payload["id"] as? String) == key
            if !matchingSession {
              draft.partial = true
              return
            }
            draft.folder = payload["cwd"] as? String ?? ""
          }
          guard matchingSession, type == "response_item" else { return }
          let kind = payload["type"] as? String
          if kind == "function_call", payload["name"] as? String == "request_user_input",
            let id = payload["call_id"] as? String, !id.isEmpty,
            let raw = payload["arguments"] as? String,
            let items = object(Data(raw.utf8))?["questions"] as? [JSON]
          {
            let questions = Request.decode(items)
            guard !questions.isEmpty else { return }
            openQuestion = id
            draft.append(
              questions.map(\.title).joined(separator: "\n"), user: false, date: timestamp(),
              requests: questions)
          } else if kind == "function_call_output", let id = openQuestion,
            payload["call_id"] as? String == id, draft.lines.last?.question == true,
            let raw = payload["output"] as? String,
            let answers = object(Data(raw.utf8))?["answers"] as? JSON
          {
            let selected = answers.keys.sorted().flatMap { key in
              (answers[key] as? JSON)?["answers"] as? [String] ?? []
            }
            if !selected.isEmpty {
              draft.append(selected.joined(separator: "\n"), user: true, date: timestamp())
              openQuestion = nil
            }
          } else if kind == "message",
            let role = payload["role"] as? String, ["user", "assistant"].contains(role)
          {
            draft.append(messageText(payload["content"]), user: role == "user", date: timestamp())
          }
        }
      }
    }
  }
  return draft
}
private final class Database {
  private var db: OpaquePointer?
  init(_ url: URL) throws {
    guard FileStamp(url) != nil,
      sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK
    else {
      sqlite3_close(db)
      throw Failure.read
    }
    sqlite3_busy_timeout(db, 1200)
  }
  deinit { sqlite3_close(db) }
  func rows(_ sql: String, _ fn: ([String]) -> Void) throws {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw Failure.invalid }
    defer { sqlite3_finalize(stmt) }
    while true {
      try Task.checkCancellation()
      let rc = sqlite3_step(stmt)
      if rc == SQLITE_DONE { return }
      guard rc == SQLITE_ROW else { throw Failure.read }
      fn(
        (0..<sqlite3_column_count(stmt)).map { i in
          sqlite3_column_text(stmt, i).map { String(cString: $0) } ?? ""
        })
    }
  }
}
private struct CodexMeta {
  let title, folder: String
  let updated: Date
}
actor HistoryReader {
  let home: URL
  private var cache = [URL: (FileStamp, Conversation)]()
  private let clock: ISO8601DateFormatter = {
    let f = ISO8601DateFormatter()
    f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return f
  }()
  init(home: URL = FileManager.default.homeDirectoryForCurrentUser) { self.home = home }

  func scan(_ providers: Set<Provider>, excluded: Set<String> = []) throws -> Scan {
    var output = Scan()
    var keep = Set<URL>()
    for source in providers.sorted(by: { $0.rawValue > $1.rawValue }) {
      let root = home.appendingPathComponent(
        source == .claude ? ".claude/projects" : ".codex/sessions")
      var meta = [String: CodexMeta]()
      var drafts = [String: Draft]()
      var indexed = false
      var manifest = false
      if source == .codex {
        let dir = root.deletingLastPathComponent()
        do {
          let index = try Database(dir.appendingPathComponent("state_5.sqlite"))
          try index.rows("SELECT id, cwd, title, updated_at FROM threads WHERE archived=0") {
            fields in
            meta[fields[0]] = CodexMeta(
              title: fields[2], folder: fields[1],
              updated: Date(timeIntervalSince1970: Double(fields[3]) ?? 0))
          }
          manifest = true
          let db = try Database(dir.appendingPathComponent("thread_history_1.sqlite"))
          try db.rows(
            "SELECT thread_id, item_type, item_json, created_at_ms FROM thread_items WHERE item_type IN ('userMessage','agentMessage') ORDER BY thread_id, rollout_ordinal"
          ) { fields in
            let key = fields[0]
            guard let info = meta[key], !excluded.contains(info.folder),
              let m = object(Data(fields[2].utf8))
            else { return }
            let user = fields[1] == "userMessage"
            var text = user ? messageText(m["content"]) : m["text"] as? String ?? ""
            let questions = Request.decode(m["questions"] as? [JSON] ?? [])
            for q in questions where !text.contains(q.title) { text += "\n" + q.title }
            let stamp = Double(fields[3]).map { Date(timeIntervalSince1970: $0 / 1000) }
            drafts[key, default: Draft()].append(
              text, user: user, date: stamp, requests: questions)
          }
          indexed = true
        } catch is CancellationError { throw CancellationError() } catch {
          drafts.removeAll()
          if !manifest { meta.removeAll() }
        }
      }
      var byKey = [String: Conversation]()
      for (key, info) in meta where !excluded.contains(info.folder) {
        var d = drafts[key] ?? Draft()
        d.folder = info.folder
        d.title = info.title
        byKey[key] = d.build(source, key, info.updated)
      }
      var failures = 0
      let keys: [URLResourceKey] = [
        .fileSizeKey, .contentModificationDateKey, .isRegularFileKey, .isSymbolicLinkKey,
      ]
      if let iter = FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles],
        errorHandler: { _, _ in
          failures += 1
          return true
        })
      {
        for case let url as URL in iter {
          try Task.checkCancellation()
          let name = url.lastPathComponent
          if source == .claude && iter.level > 2 {
            iter.skipDescendants()
            continue
          }
          guard name.hasSuffix(".jsonl") || (source == .codex && name.hasSuffix(".jsonl.zst"))
          else { continue }
          let stem = String(name.prefix(name.count - (name.hasSuffix(".zst") ? 10 : 6)))
          let key = source == .codex ? String(stem.suffix(36)) : stem
          guard UUID(uuidString: key) != nil, let stamp = FileStamp(url) else { continue }
          if source == .codex {
            if manifest && meta[key] == nil { continue }
            if let info = meta[key], excluded.contains(info.folder) { continue }
            if name.hasSuffix(".zst") { output.compressed += 1 }
            if indexed, let row = byKey[key],
              row.messages.contains(where: { $0.user }) && name.hasSuffix(".zst")
            {
              continue
            }
          }
          if var saved = cache[url], saved.0 == stamp,
            meta[key] == nil || meta[key]?.folder == saved.1.folder
          {
            if let title = meta[key]?.title, !title.isEmpty { saved.1.title = title }
            if excluded.contains(saved.1.folder) { continue }
            keep.insert(url)
            if !saved.1.messages.isEmpty
              && (byKey[key] == nil || saved.1.messages.count > (byKey[key]?.messages.count ?? 0))
            {
              byKey[key] = saved.1
            }
            continue
          }
          do {
            var d = try parse(readFile(url), source: source, key: key, clock: clock)
            output.filesRead += 1
            if let info = meta[key] {
              d.title = info.title
              d.folder = info.folder
            }
            guard !excluded.contains(d.folder) else { continue }
            var children = 0
            if source == .claude {
              let sub = url.deletingLastPathComponent().appendingPathComponent(key + "/subagents")
              children =
                (try? FileManager.default.contentsOfDirectory(atPath: sub.path).filter {
                  $0.hasSuffix(".jsonl")
                }.count) ?? 0
            }
            let chat = d.build(source, key, stamp.mtime, children: children, file: url.path)
            cache[url] = (stamp, chat)
            keep.insert(url)
            if chat.messages.isEmpty { continue }
            if let prior = byKey[key], !prior.messages.isEmpty,
              prior.messages.count >= chat.messages.count
            {
              continue
            }
            byKey[key] = chat
          } catch is CancellationError { throw CancellationError() } catch { failures += 1 }
        }
      } else {
        failures += 1
      }
      let rows = byKey.values.filter { !$0.messages.isEmpty || $0.title != "Sessão sem texto" }
      output.indexedOnly += rows.filter { $0.messages.isEmpty }.count
      output.rows += rows
      if failures > 0 {
        output.warnings[source] =
          "Leitura incompleta · \(failures) arquivo(s) ou pasta(s) indisponíveis"
      } else if rows.isEmpty {
        output.warnings[source] = "Nenhuma conversa visível"
      }
    }
    cache = cache.filter { keep.contains($0.key) }
    output.rows.sort { $0.updated == $1.updated ? $0.id < $1.id : $0.updated > $1.updated }
    return output
  }
  func one(_ row: Conversation) throws -> Conversation {
    guard !row.file.isEmpty else { throw Failure.read }
    let url = URL(fileURLWithPath: row.file)
    let draft = try parse(readFile(url), source: row.source, key: row.key, clock: clock)
    var children = row.children
    if row.source == .claude {
      let sub = url.deletingLastPathComponent().appendingPathComponent(row.key + "/subagents")
      children =
        (try? FileManager.default.contentsOfDirectory(atPath: sub.path).filter {
          $0.hasSuffix(".jsonl")
        }.count) ?? children
    }
    return draft.build(row.source, row.key, row.updated, children: children, file: row.file)
  }
}

struct BoardFile: Codable, Sendable {
  var savedAt: Date
  var rows: [Conversation]
  var warnings: [Int: String]
  var indexedOnly: Int
  var compressed: Int
  static var url: URL {
    let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
      .appendingPathComponent("Orbit", isDirectory: true)  // Preserve the original activity store.
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    return folder.appendingPathComponent("board-v1.json")
  }
  static func compact(_ row: Conversation) -> Conversation {
    var copy = row
    copy.complete = false
    copy.messages = row.messages.suffix(4).map { line in
      var text = line.text
      if text.count > 4000 { text = String(text.suffix(4000)) }
      return ChatLine(
        id: line.id, user: line.user, text: text, stamp: line.stamp, question: line.question,
        requests: line.requests)
    }
    return copy
  }
  static func capture(_ scan: Scan, at date: Date) -> BoardFile {
    BoardFile(
      savedAt: date,
      rows: scan.rows.map(compact),
      warnings: Dictionary(uniqueKeysWithValues: scan.warnings.map { ($0.key.rawValue, $0.value) }),
      indexedOnly: scan.indexedOnly,
      compressed: scan.compressed)
  }
  static func load(_ url: URL = url) -> BoardFile? {
    guard let data = try? Data(contentsOf: url) else { return nil }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .secondsSince1970
    return try? decoder.decode(BoardFile.self, from: data)
  }
  private static let writes = DispatchQueue(label: "local.orbit.board", qos: .utility)
  static func cache(_ scan: Scan, to url: URL = url) {
    let date = Date()
    writes.async { save(capture(scan, at: date), to: url) }
  }
  static func replace(_ scan: Scan, at url: URL) -> Bool {
    writes.sync { save(capture(scan, at: Date()), to: url) }
  }
  @discardableResult static func clearCache(at url: URL = url) -> Bool {
    writes.sync { LocalStorage.remove(url) }
  }
  @discardableResult static func save(_ file: BoardFile, to url: URL = url) -> Bool {
    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .secondsSince1970
    guard let data = try? encoder.encode(file) else { return false }
    return LocalStorage.write(data, to: url)
  }
}

enum LocalStorage {
  static func remove(_ url: URL) -> Bool {
    // Only remove the file, never recurse into a directory at the same path.
    unlink(url.path) == 0 || errno == ENOENT
  }
  @discardableResult static func write(_ data: Data, to url: URL) -> Bool {
    do {
      try data.write(to: url, options: .atomic)
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
      return true
    } catch {
      NSLog("AIHub: falha ao salvar dados locais.")
      return false
    }
  }
}

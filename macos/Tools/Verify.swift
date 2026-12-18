import Foundation

@main struct Verify {
  static func main() async throws {
    let reader = HistoryReader()
    let sources = Set(Provider.allCases)
    let a = try await reader.scan(sources)
    print(
      "total", a.rows.count, "projects", Set(a.rows.map(\.folder)).count, "indexed only",
      a.indexedOnly, "compressed", a.compressed, "files read", a.filesRead, "warnings",
      a.warnings.count)
    let board = a.rows.compactMap { Pending($0, now: Date()) }
    print(
      "structured", board.filter { !$0.inferred }.count, "possible",
      board.filter { $0.inferred }.count, "counts only",
      board.filter { !$0.inferred }.map {
        [
          $0.requests.count, $0.requests[0].title.count, $0.requests[0].options.count,
          $0.context.count, Int(Date().timeIntervalSince($0.chat.updated) / 3600),
        ]
      })
    for p in sources {
      let rows = a.rows.filter { $0.source == p }
      print(
        p.name, rows.count, "full", rows.filter { !$0.messages.isEmpty }.count, "partial",
        rows.filter { $0.partial }.count, "messages", rows.reduce(0) { $0 + $1.messages.count },
        "questions", rows.filter { $0.prompt }.count, "projects", Set(rows.map(\.folder)).count,
        "children", rows.reduce(0) { $0 + $1.children }, "resume",
        rows.filter { $0.command != nil }.count)
      precondition(!rows.isEmpty)
    }
    precondition(a.rows.count == Set(a.rows.map(\.id)).count)
    let b = try await reader.scan(sources)
    print("refresh read", b.filesRead, "rows", b.rows.count)
    let c = try await reader.scan([.codex])
    precondition(c.rows.allSatisfy { $0.source == .codex })
  }
}

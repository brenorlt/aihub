import Foundation

@main struct Fixtures {
  static func main() async throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let cl = home.appendingPathComponent(".claude/projects/p")
    let cx = home.appendingPathComponent(".codex/sessions/2026/12/17")
    for d in [cl, cx] {
      try FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
    }
    let a = UUID().uuidString
    let b = UUID().uuidString
    let file = cl.appendingPathComponent(a + ".jsonl")
    let sample = """
      {"type":"user","cwd":"/tmp/Projeto A","message":{"role":"user","content":"Olá"}}
      {"type":"assistant","message":{"role":"assistant","content":[{"type":"thinking","thinking":"not visible"},{"type":"text","text":"Oi"}]}}
      {"type":"user","message":{"role":"user","content":[{"type":"tool_result","content":"private"}]}}
      """
    try Data(sample.utf8).write(to: file)
    let other = """
      {"type":"session_meta","payload":{"id":"\(b)","cwd":"/tmp/D'agua"}}
      {"type":"response_item","payload":{"type":"message","role":"developer","content":[{"type":"input_text","text":"not visible"}]}}
      {"type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"Buscar"}]}}
      {"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Resultado"}]}}
      {"type":"session_meta","payload":{"id":"\(a)","cwd":"/tmp/Other"}}
      {"type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"not visible"}]}}
      """
    try Data(other.utf8).write(to: cx.appendingPathComponent("rollout-" + b + ".jsonl"))
    let reader = HistoryReader(home: home)
    let all = Set(Provider.allCases)
    let first = try await reader.scan(all)
    precondition(first.rows.count == 2 && first.rows.allSatisfy { $0.messages.count == 2 })
    let codex = first.rows.first { $0.source == .codex }!
    precondition(
      codex.messages.last?.text == "Resultado" && codex.partial
        && codex.command!.contains("D'\\''agua"))
    let second = try await reader.scan(all)
    precondition(second.filesRead == 0 && second.rows.count == 2)
    try Data((sample + "\n" + #"{"type":"user","message":{"content":"Novo"}}"#).utf8).write(
      to: file)
    let third = try await reader.scan(all)
    precondition(
      third.filesRead == 1 && third.rows.first { $0.source == .claude }?.messages.count == 3)
    let excluded = try await reader.scan(all, excluded: ["/tmp/Projeto A"])
    precondition(excluded.rows.count == 1)
    let request =
      #"{"type":"assistant","message":{"content":[{"type":"tool_use","name":"AskUserQuestion","input":{"questions":[{"question":"Qual cor?","options":[{"label":"Azul"},{"label":"Verde"}]}]}}]}}"#
    try Data((sample + "\n" + request).utf8).write(to: file)
    let asked = try await reader.scan([.claude])
    let item = Pending(asked.rows[0], now: Date())
    precondition(item?.requests.first?.options == ["Azul", "Verde"])
    let answered =
      #"{"type":"user","message":{"content":[{"type":"tool_result","content":"User has answered: Azul"}]}}"#
    try Data((sample + "\n" + request + "\n" + answered).utf8).write(to: file)
    let done = try await reader.scan([.claude])
    precondition(Pending(done.rows[0], now: Date()) == nil)
    let rollout = cx.appendingPathComponent("rollout-" + b + ".jsonl")
    let question = """
      {"type":"session_meta","payload":{"id":"\(b)","cwd":"/tmp/Test"}}
      {"type":"response_item","payload":{"type":"function_call","name":"request_user_input","call_id":"q1","arguments":"{\\"questions\\":[{\\"question\\":\\"Qual cor?\\",\\"options\\":[{\\"label\\":\\"Verde\\"}]}]}"}}
      {"type":"response_item","payload":{"type":"function_call_output","call_id":"other","output":"sensitive"}}
      """
    try Data(question.utf8).write(to: rollout)
    let unanswered = try await reader.scan([.codex])
    precondition(Pending(unanswered.rows[0], now: Date())?.requests.first?.options == ["Verde"])
    let response =
      #"{"type":"response_item","payload":{"type":"function_call_output","call_id":"q1","output":"{\"answers\":{\"cor\":{\"answers\":[\"Verde\"]}}}"}}"#
    try Data((question + "\n" + response).utf8).write(to: rollout)
    let cleared = try await reader.scan([.codex])
    precondition(cleared.rows[0].messages.last?.text == "Verde")
    precondition(Pending(cleared.rows[0], now: Date()) == nil)
    let disabled = try await reader.scan([])
    precondition(disabled.rows.isEmpty)
    print("Fixtures OK")
  }
}

import SwiftUI

struct SessionOutcome: Equatable {
  enum Tone: Equatable {
    case good, bad, unknown
    var symbol: String {
      switch self {
      case .good: "checkmark.circle"
      case .bad: "xmark.circle"
      case .unknown: "circle.dashed"
      }
    }
    func ink(_ scheme: ColorScheme) -> Color {
      switch self {
      case .good:
        scheme == .dark
          ? Color(red: 0.65, green: 0.93, blue: 0.78) : Color(red: 0.06, green: 0.44, blue: 0.32)
      case .bad:
        scheme == .dark
          ? Color(red: 1, green: 0.65, blue: 0.68) : Color(red: 0.71, green: 0.2, blue: 0.28)
      case .unknown:
        .secondary
      }
    }
    func wash(_ scheme: ColorScheme) -> Color {
      switch self {
      case .good:
        scheme == .dark ? Color.green.opacity(0.18) : Color(red: 0.92, green: 0.97, blue: 0.95)
      case .bad:
        scheme == .dark ? Color.red.opacity(0.18) : Color(red: 1, green: 0.93, blue: 0.94)
      case .unknown:
        Color.primary.opacity(scheme == .dark ? 0.12 : 0.05)
      }
    }
  }
  let tone: Tone
  let label: String
  static let unknown = SessionOutcome(tone: .unknown, label: "Sem verificação")
  static func read(_ chat: Conversation) -> SessionOutcome {
    guard let last = chat.messages.last, !last.user, !last.question else { return .unknown }
    return read(last.text)
  }
  static func read(_ text: String) -> SessionOutcome {
    let tail = String(text.suffix(1500)).folding(
      options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR")
    ).lowercased()
    let failed =
      count(tail, #"(\d+)\s+tests?\s+failed"#) ?? count(tail, #"(\d+)\s+testes?\s+falharam"#)
    let passed =
      count(tail, #"(\d+)\s+tests?\s+passed"#) ?? count(tail, #"(\d+)\s+testes?\s+passaram"#)
    if let failed, failed > 0 {
      return SessionOutcome(
        tone: .bad, label: failed == 1 ? "1 teste falhou" : "\(failed) testes falharam")
    }
    if failed == nil
      && (tail.contains("test failed") || tail.contains("tests failed")
        || tail.contains("teste falhou") || tail.contains("testes falharam"))
    {
      return SessionOutcome(tone: .bad, label: "Falha nos testes")
    }
    if let passed, passed > 0 {
      return SessionOutcome(
        tone: .good, label: passed == 1 ? "1 teste passou" : "\(passed) testes passaram")
    }
    if failed == 0 || passed == 0 { return .unknown }
    if tail.contains("tests passed") || tail.contains("testes passaram")
      || tail.contains("all tests passed")
    {
      return SessionOutcome(tone: .good, label: "Testes passaram")
    }
    return .unknown
  }
  private static func count(_ text: String, _ pattern: String) -> Int? {
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
    let range = NSRange(text.startIndex..., in: text)
    guard let match = regex.firstMatch(in: text, range: range), match.numberOfRanges > 1,
      let hit = Range(match.range(at: 1), in: text)
    else { return nil }
    return Int(text[hit])
  }
}

struct StatusTag: View {
  let outcome: SessionOutcome
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    HStack(spacing: 5) {
      Image(systemName: outcome.tone.symbol)
      Text(outcome.label)
    }
    .font(TypeKit.text(12, .medium))
    .foregroundStyle(outcome.tone.ink(scheme))
    .padding(.horizontal, 8)
    .padding(.vertical, 4)
    .background(outcome.tone.wash(scheme), in: RoundedRectangle(cornerRadius: 7))
    .fixedSize()
    .accessibilityLabel(outcome.label)
  }
}

func checkOutcomes() {
  let passed = SessionOutcome.read("Ran 8 tests passed, 0 failed")
  precondition(passed.tone == .good && passed.label == "8 testes passaram")
  let failed = SessionOutcome.read("1 test failed")
  precondition(failed.tone == .bad && failed.label == "1 teste falhou")
  precondition(SessionOutcome.read("0 tests failed").tone == .unknown)
  precondition(SessionOutcome.read("0 tests passed").tone == .unknown)
  precondition(SessionOutcome.read("7 tests passed, tests failed elsewhere").tone == .bad)
  precondition(SessionOutcome.read("os testes passaram").tone == .good)
  precondition(SessionOutcome.read("o teste falhou no checkout").tone == .bad)
  precondition(SessionOutcome.read("segue o layout da tela").tone == .unknown)
  precondition(AgentMark(.claude).name == "Claude Code" && AgentMark(.codex).name == "Codex")
  precondition(AgentMark.orbit.name == "AIHub")
}

func checkBoard() {
  let text = String(repeating: "x", count: 5000) + " 1 test failed"
  let row = Conversation(
    source: .claude, key: "00000000-0000-0000-0000-000000000001", folder: "/tmp/orbit",
    title: "cache",
    messages: [ChatLine(id: 0, user: false, text: text, stamp: nil, question: false)],
    updated: Date(timeIntervalSince1970: 1_700_000_000), children: 0, partial: false,
    file: "/tmp/orbit.jsonl", complete: true)
  let file = BoardFile.capture(Scan(rows: [row]), at: Date(timeIntervalSince1970: 1_700_000_100))
  let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
  BoardFile.save(file, to: url)
  let back = BoardFile.load(url)
  try? FileManager.default.removeItem(at: url)
  precondition(back?.rows.count == 1)
  precondition(back?.rows[0].complete == false)
  precondition(back?.rows[0].messages[0].text.count == 4000)
  precondition(SessionOutcome.read(back!.rows[0]).tone == .bad)
}

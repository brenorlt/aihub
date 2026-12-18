import CryptoKit
import Foundation

struct Request: Equatable, Codable, Sendable {
  let title: String
  let options: [String]
  init(_ title: String, options: [String] = []) {
    self.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    self.options = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter {
      !$0.isEmpty
    }
  }
  static func decode(_ items: [[String: Any]]) -> [Request] {
    items.compactMap { obj in
      guard let text = (obj["question"] ?? obj["title"]) as? String,
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      else { return nil }
      let options = (obj["options"] as? [Any] ?? []).compactMap { value in
        value as? String ?? (value as? [String: Any])?["label"] as? String
      }
      return Request(text, options: options)
    }
  }
  static func possible(_ raw: String) -> Request? {
    let body = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard body.last == "?", !body.contains("```") else { return nil }
    let part = body.split(separator: "\n").last.map(String.init) ?? body
    let text =
      part.components(separatedBy: ". ").last?.trimmingCharacters(
        in: CharacterSet(charactersIn: "•- *>\t")) ?? ""
    guard text.count >= 6, text.count < 320, !text.contains("://") else { return nil }
    let leads = [
      "você prefere ", "prefere ", "quer que ", "você quer ", "posso ", "devo ", "qual opção ",
      "qual das ", "você autoriza ", "confirma ", "você confirma", "pode confirmar", "pode me ",
      "poderia me ", "pode enviar ", "você pode ", "preciso da sua ", "should i ",
      "would you like ", "do you want ", "can you ", "which option ",
    ]
    guard leads.contains(where: text.lowercased().hasPrefix) else { return nil }
    return Request(text)
  }
}

struct Pending: Identifiable, Sendable {
  let chat: Conversation
  let requests: [Request]
  let inferred: Bool
  let id: String
  let context: String
  init?(_ row: Conversation, now: Date) {
    guard let msg = row.messages.last, !msg.user else { return nil }
    if msg.question {
      requests = msg.requests.isEmpty ? [Request(msg.text)] : msg.requests
      inferred = false
    } else {
      guard !row.partial, now.timeIntervalSince(row.updated) < 7 * 86400,
        let request = Request.possible(msg.text)
      else { return nil }
      requests = [request]
      inferred = true
    }
    chat = row
    let marker =
      row.id + "|" + String(msg.id) + "|" + String(msg.stamp?.timeIntervalSince1970 ?? 0) + "|"
      + msg.text
    id = SHA256.hash(data: Data(marker.utf8)).map { String(format: "%02x", $0) }.joined()
    let prompt = row.messages.last(where: { $0.user && $0.text != "[Imagem]" })?.text ?? row.title
    context = String(prompt.prefix(350)).split(whereSeparator: { $0.isWhitespace }).joined(
      separator: " ")
  }
}

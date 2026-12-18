import Foundation
import SwiftUI

struct UsageWindow: Equatable, Sendable {
  var remaining: Double
  var resetsAt: Date?
}

struct ProviderUsage: Equatable, Sendable {
  var session: UsageWindow?
  var weekly: UsageWindow?
  var message: String?
}

enum UsageDecode {
  static func claude(_ data: Data) -> ProviderUsage {
    decode(data, session: ["five_hour", "session"], weekly: ["seven_day", "weekly_all", "weekly"])
  }
  static func claudeDesktop(_ data: Data, now: Date = Date()) -> ProviderUsage {
    guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
      let samples = json["samples"] as? [[String: Any]],
      let last = samples.last,
      let stamp = number(last["t"]),
      let usage = last["u"] as? [String: Any]
    else { return ProviderUsage(message: "Sem janela de limite") }
    let when = Date(timeIntervalSince1970: stamp > 1_000_000_000_000 ? stamp / 1000 : stamp)
    if now.timeIntervalSince(when) > 6 * 3600 {
      return ProviderUsage(message: "Última leitura do Claude está antiga")
    }
    func remain(_ key: String) -> UsageWindow? {
      guard let used = number(usage[key]) else { return nil }
      return UsageWindow(remaining: min(100, max(0, 100 - usedShare(used))), resetsAt: nil)
    }
    let session = remain("fh")
    let weekly = remain("sd")
    if session == nil && weekly == nil { return ProviderUsage(message: "Sem janela de limite") }
    return ProviderUsage(session: session, weekly: weekly)
  }
  static func codex(_ data: Data) -> ProviderUsage {
    decode(
      data, session: ["primary_window", "five_hour", "session"],
      weekly: ["secondary_window", "weekly", "seven_day"])
  }
  private static func decode(_ data: Data, session: [String], weekly: [String]) -> ProviderUsage {
    guard let json = try? JSONSerialization.jsonObject(with: data) else {
      return ProviderUsage(message: "Resposta ilegível")
    }
    var found: [String: UsageWindow] = [:]
    collect(json, into: &found)
    let five = pick(found, session)
    let week = pick(found, weekly)
    if five == nil && week == nil { return ProviderUsage(message: "Sem janela de limite") }
    return ProviderUsage(session: five, weekly: week)
  }
  private static func pick(_ found: [String: UsageWindow], _ keys: [String]) -> UsageWindow? {
    keys.compactMap { found[$0] }.first
  }
  private static func collect(_ any: Any, into found: inout [String: UsageWindow]) {
    if let list = any as? [Any] {
      list.forEach { collect($0, into: &found) }
      return
    }
    guard let dict = any as? [String: Any] else { return }
    if let minutes = number(dict["window_minutes"]) {
      if (240...360).contains(minutes) { assign("five_hour", dict, &found) }
      if (9000...12000).contains(minutes) { assign("weekly", dict, &found) }
    }
    if let seconds = number(dict["limit_window_seconds"]) {
      if (3 * 3600...8 * 3600).contains(seconds) { assign("five_hour", dict, &found) }
      if (5 * 86400...8 * 86400).contains(seconds) { assign("weekly", dict, &found) }
    }
    for key in [
      "five_hour", "session", "seven_day", "weekly", "weekly_all", "primary_window",
      "secondary_window",
    ] {
      if let child = dict[key] as? [String: Any] { assign(key, child, &found) }
    }
    if let kind = (dict["kind"] as? String) ?? (dict["meter"] as? String),
      let label = [
        "session": "session", "five_hour": "five_hour", "weekly_all": "weekly_all",
        "weekly": "weekly",
      ][kind]
    {
      assign(label, dict, &found)
    }
    dict.values.forEach { collect($0, into: &found) }
  }
  private static func assign(
    _ key: String, _ dict: [String: Any], _ found: inout [String: UsageWindow]
  ) {
    if let window = window(from: dict) { found[key] = window }
  }
  private static func window(from object: [String: Any]) -> UsageWindow? {
    let remaining: Double?
    if let left = number(object["remaining_percent"] ?? object["remainingPercent"]) {
      remaining = left
    } else if let used = number(
      object["utilization"] ?? object["used_percent"] ?? object["used_percentage"])
    {
      remaining = 100 - usedShare(used)
    } else {
      remaining = nil
    }
    guard let remaining else { return nil }
    return UsageWindow(remaining: min(100, max(0, remaining)), resetsAt: date(object))
  }
  private static func usedShare(_ used: Double) -> Double {
    used > 0 && used <= 1 ? used * 100 : used
  }
  private static func number(_ any: Any?) -> Double? {
    if let n = any as? Double { return n }
    if let n = any as? Int { return Double(n) }
    if let n = any as? NSNumber { return n.doubleValue }
    return nil
  }
  private static func date(_ object: [String: Any]) -> Date? {
    for key in ["resets_at", "resetsAt", "reset_at"] {
      if let text = object[key] as? String {
        for formatter in stamps {
          if let date = formatter.date(from: text) { return date }
        }
      }
      if let n = number(object[key]) {
        if n > 1_000_000_000_000 { return Date(timeIntervalSince1970: n / 1000) }
        if n > 1_000_000_000 { return Date(timeIntervalSince1970: n) }
      }
    }
    if let after = number(object["reset_after_seconds"] ?? object["resetAfterSeconds"]), after >= 0
    {
      return Date().addingTimeInterval(after)
    }
    return nil
  }
  private static let stamps: [ISO8601DateFormatter] = {
    let full = ISO8601DateFormatter()
    full.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    let plain = ISO8601DateFormatter()
    plain.formatOptions = [.withInternetDateTime]
    return [full, plain]
  }()
}

enum UsageService {
  static func load(_ sources: Set<Provider>) async -> [Provider: ProviderUsage] {
    await withTaskGroup(of: (Provider, ProviderUsage).self) { group in
      for provider in sources {
        group.addTask {
          let result = provider == .claude ? await claude() : await codex()
          return (provider, result)
        }
      }
      var result = [Provider: ProviderUsage]()
      for await (provider, reading) in group { result[provider] = reading }
      return result
    }
  }
  private static func codex() async -> ProviderUsage {
    await fetch(
      URL(string: "https://chatgpt.com/backend-api/wham/usage")!,
      tokenFile: ".codex/auth.json", tokenKeys: ["access_token", "accessToken"],
      accountKeys: ["account_id", "accountId"], headers: [:], decode: UsageDecode.codex,
      missing: "Codex sem sessão neste Mac")
  }
  private static func claude() async -> ProviderUsage {
    let history = FileManager.default.homeDirectoryForCurrentUser.appending(
      path: "Library/Application Support/Claude/plan-usage-history.json")
    if let data = try? Data(contentsOf: history) {
      let local = UsageDecode.claudeDesktop(data)
      if local.session != nil || local.weekly != nil
        || local.message == "Última leitura do Claude está antiga"
      {
        return local
      }
    }
    return await fetch(
      URL(string: "https://api.anthropic.com/api/oauth/usage")!,
      tokenFile: ".claude/.credentials.json", tokenKeys: ["accessToken"],
      accountKeys: [],
      headers: [
        "anthropic-beta": "oauth-2025-04-20", "anthropic-version": "2023-06-01",
      ], decode: UsageDecode.claude, missing: "Claude aberto, mas sem leitura de limite neste Mac")
  }
  private static func fetch(
    _ url: URL, tokenFile: String, tokenKeys: [String], accountKeys: [String],
    headers: [String: String], decode: @escaping (Data) -> ProviderUsage, missing: String
  ) async -> ProviderUsage {
    let home = FileManager.default.homeDirectoryForCurrentUser
    guard let data = try? Data(contentsOf: home.appendingPathComponent(tokenFile)),
      let json = try? JSONSerialization.jsonObject(with: data),
      let token = string(json, keys: Set(tokenKeys), minimum: 20)
    else { return ProviderUsage(message: missing) }
    var request = URLRequest(url: url)
    request.timeoutInterval = 12
    request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    if let account = string(json, keys: Set(accountKeys), minimum: 8) {
      request.setValue(account, forHTTPHeaderField: "chatgpt-account-id")
    }
    headers.forEach { request.setValue($1, forHTTPHeaderField: $0) }
    do {
      try Task.checkCancellation()
      let session = URLSession(configuration: .ephemeral)
      defer { session.invalidateAndCancel() }
      let (body, response) = try await session.data(for: request)
      let status = (response as? HTTPURLResponse)?.statusCode ?? 0
      if status == 401 { return ProviderUsage(message: "Sessão expirada. Entre de novo no app.") }
      guard (200...299).contains(status) else {
        return ProviderUsage(message: "Limite indisponível")
      }
      return decode(body)
    } catch {
      return ProviderUsage(message: "Não foi possível consultar o limite")
    }
  }
  private static func string(_ any: Any, keys: Set<String>, minimum: Int) -> String? {
    guard let dict = any as? [String: Any] else { return nil }
    for (key, value) in dict {
      if keys.contains(key), let text = value as? String, text.count > minimum, !text.contains(" ")
      {
        return text
      }
    }
    for value in dict.values {
      if let found = string(value, keys: keys, minimum: minimum) { return found }
    }
    return nil
  }
}

func checkUsage() {
  let claude = Data(
    """
    {"five_hour":{"utilization":38.2,"resets_at":"2026-12-18T02:00:00Z"},"seven_day":{"utilization":71,"resets_at":"2026-12-21T00:00:00Z"},"seven_day_opus":{"utilization":9,"resets_at":"2026-12-21T00:00:00Z"}}
    """.utf8)
  let parsed = UsageDecode.claude(claude)
  precondition(parsed.session?.remaining == 61.8 && parsed.weekly?.remaining == 29)
  precondition(parsed.session?.resetsAt != nil)
  let fraction = UsageDecode.claude(
    Data(
      #"{"five_hour":{"utilization":0.25,"resets_at":"2026-12-18T02:00:00Z"},"seven_day":{"utilization":0.5}}"#
        .utf8))
  precondition(fraction.session?.remaining == 75 && fraction.weekly?.remaining == 50)
  let rows = UsageDecode.claude(
    Data(
      #"{"windows":[{"kind":"session","utilization":10,"resets_at":"2026-12-18T02:00:00Z"},{"kind":"weekly_all","utilization":80}]}"#
        .utf8))
  precondition(rows.session?.remaining == 90 && rows.weekly?.remaining == 20)
  let before = Date()
  let codex = UsageDecode.codex(
    Data(
      #"{"rate_limit":{"primary_window":{"used_percent":20,"limit_window_seconds":18000,"reset_after_seconds":3600},"secondary_window":{"used_percent":55,"limit_window_seconds":604800,"reset_at":1766400000}}}"#
        .utf8))
  precondition(codex.session?.remaining == 80 && codex.weekly?.remaining == 45)
  precondition(abs((codex.session?.resetsAt ?? .distantPast).timeIntervalSince(before) - 3600) < 5)
  let named = UsageDecode.codex(
    Data(
      #"{"primary_window":{"remaining_percent":64,"window_minutes":300},"secondary_window":{"remaining_percent":12,"window_minutes":10080}}"#
        .utf8))
  precondition(named.session?.remaining == 64 && named.weekly?.remaining == 12)
  precondition(UsageDecode.claude(Data("{}".utf8)).message != nil)
  let desktop = UsageDecode.claudeDesktop(
    Data(
      #"{"version":2,"samples":[{"t":1000,"u":{"fh":10,"sd":20}},{"t":2000,"u":{"fh":70,"sd":45}}]}"#
        .utf8),
    now: Date(timeIntervalSince1970: 2000))
  precondition(desktop.session?.remaining == 30 && desktop.weekly?.remaining == 55)
  let stale = UsageDecode.claudeDesktop(
    Data(#"{"version":2,"samples":[{"t":1000,"u":{"fh":70,"sd":45}}]}"#.utf8),
    now: Date(timeIntervalSince1970: 1000 + 7 * 3600))
  precondition(stale.session == nil && stale.message != nil)
}

struct UsageStrip: View {
  let usage: [Provider: ProviderUsage]
  let updated: Date?
  let accent: Color
  var compact = false
  var body: some View {
    VStack(alignment: .leading, spacing: compact ? 8 : 10) {
      HStack {
        Text("Capacidade restante").font(
          TypeKit.text(compact ? 13 : 17, compact ? .medium : .semibold)
        )
        .foregroundStyle(compact ? AnyShapeStyle(.secondary) : AnyShapeStyle(.primary))
        Spacer()
        if let updated, !compact {
          Text(updated, format: .dateTime.hour().minute()).font(TypeKit.text(12)).foregroundStyle(
            .secondary)
        }
      }
      if compact {
        VStack(spacing: 8) {
          if usage[.claude] != nil { barRow(.claude) }
          if usage[.codex] != nil { barRow(.codex) }
        }
      } else {
        HStack(alignment: .top, spacing: 12) {
          if usage[.claude] != nil { card(.claude) }
          if usage[.codex] != nil { card(.codex) }
        }
      }
    }
  }
  private func barRow(_ provider: Provider) -> some View {
    let item = usage[provider]
    return HStack(spacing: 12) {
      AgentIcon(provider: provider, size: 18)
      Text(provider == .claude ? "Claude" : "Codex").font(TypeKit.text(13, .medium)).frame(
        width: 58, alignment: .leading)
      if let item, item.session != nil || item.weekly != nil {
        bar("5 h", item.session)
        bar("Semana", item.weekly)
      } else {
        Text(item?.message ?? "Lendo limites…").font(TypeKit.text(12)).foregroundStyle(.secondary)
          .lineLimit(1)
        Spacer()
      }
    }
  }
  private func bar(_ title: String, _ window: UsageWindow?) -> some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Text(title)
        Spacer()
        Text(window.map { "\(Int($0.remaining.rounded()))%" } ?? "—").monospacedDigit()
      }.font(TypeKit.text(11, .medium)).foregroundStyle(.secondary)
      GeometryReader { geo in
        let width = window.map { geo.size.width * $0.remaining / 100 } ?? 0
        ZStack(alignment: .leading) {
          Capsule().fill(Color.primary.opacity(0.1))
          Capsule().fill(window.map { ink($0.remaining) } ?? Color.secondary).frame(width: width)
        }
      }.frame(height: 6).accessibilityLabel(label(title, window))
    }.frame(maxWidth: .infinity)
  }
  private func card(_ provider: Provider) -> some View {
    let item = usage[provider]
    return VStack(alignment: .leading, spacing: 14) {
      HStack(spacing: 8) {
        AgentIcon(provider: provider, size: 22)
        Text(provider.name).font(TypeKit.text(14, .semibold))
      }
      if let item, item.session != nil || item.weekly != nil {
        HStack(spacing: 8) {
          meter("5 horas", item.session)
          meter("Semana", item.weekly)
        }
      } else {
        Text(item?.message ?? "Lendo limites…")
          .font(TypeKit.text(13))
          .foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, minHeight: 92, alignment: .leading)
      }
    }
    .padding(14)
    .frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 16))
  }
  private func meter(_ title: String, _ window: UsageWindow?) -> some View {
    VStack(spacing: 6) {
      ZStack {
        Circle().stroke(Color.primary.opacity(0.1), lineWidth: 8)
        if let window {
          Circle()
            .trim(from: 0, to: window.remaining / 100)
            .stroke(
              ink(window.remaining), style: StrokeStyle(lineWidth: 8, lineCap: .round)
            )
            .rotationEffect(.degrees(-90))
          Text("\(Int(window.remaining.rounded()))%")
            .font(TypeKit.text(18, .semibold)).monospacedDigit()
        } else {
          Text("—").font(TypeKit.text(18, .semibold)).foregroundStyle(.secondary)
        }
      }
      .frame(width: 78, height: 78)
      .accessibilityLabel(label(title, window))
      Text(title).font(TypeKit.text(12, .medium))
      Text(window == nil ? "indisponível" : "resta · " + reset(window)).font(TypeKit.text(11))
        .foregroundStyle(.secondary).multilineTextAlignment(
          .center
        ).frame(minHeight: 28)
    }.frame(maxWidth: .infinity)
  }
  private func ink(_ remaining: Double) -> Color {
    if remaining < 15 { return Color(red: 0.84, green: 0.27, blue: 0.24) }
    if remaining < 40 { return Color(red: 0.86, green: 0.52, blue: 0.16) }
    return accent
  }
  private func reset(_ window: UsageWindow?) -> String {
    guard let window else { return "indisponível" }
    guard let date = window.resetsAt else { return "sem horário de renovação" }
    let seconds = date.timeIntervalSinceNow
    if seconds <= 90 { return "renova agora" }
    if seconds < 3600 { return "renova em \(Int(seconds / 60)) min" }
    if seconds < 86_400 { return "renova em \(Int(seconds / 3600)) h" }
    return "renova " + date.formatted(.dateTime.weekday(.abbreviated).hour().minute())
  }
  private func label(_ title: String, _ window: UsageWindow?) -> String {
    guard let window else { return "\(title), indisponível" }
    return "\(title), \(Int(window.remaining.rounded())) por cento restante. \(reset(window))"
  }
}

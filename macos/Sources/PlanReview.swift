import SwiftUI

// The plan waits here until the person approves it. Nothing runs before "Disparar".
struct PlanReview: View {
  @ObservedObject var library: Library
  let item: HubActivity
  @Environment(\.colorScheme) private var scheme

  private var cards: Binding<[PlanCard]> {
    Binding(
      get: { library.activities.first { $0.id == item.id }?.plan ?? [] },
      set: { library.editPlan(item.id, $0) })
  }
  private var accent: Color { scheme == .dark ? .lilac : .violet }

  var body: some View {
    let count = cards.wrappedValue.count
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        Label("Plano para aprovar", systemImage: "list.bullet.rectangle")
          .font(TypeKit.text(16, .semibold))
        Spacer()
        Text("\(count) de \(HubPlan.limit)").font(TypeKit.text(12)).foregroundStyle(.secondary)
      }
      Text(
        "Nenhum agente começa antes da sua aprovação. Ajuste o objetivo de cada um, onde pode mexer e como saber que terminou."
      )
      .font(TypeKit.text(13)).foregroundStyle(.secondary)
      .fixedSize(horizontal: false, vertical: true)

      ForEach(Array(cards.enumerated()), id: \.element.id) { index, $card in
        PlanCardEditor(
          card: $card, number: index + 1,
          earlier: cards.wrappedValue.prefix(index).enumerated().map { n, other in
            (other.id, HubPlan.number(n) + " · " + other.agent.name)
          }
        ) {
          let id = card.id
          withAnimation(.easeInOut(duration: 0.2)) { cards.wrappedValue.removeAll { $0.id == id } }
        }
      }

      if count < HubPlan.limit {
        Button {
          let fallback: AgentMark = library.available.contains(.claude) ? .claude : .codex
          withAnimation(.easeInOut(duration: 0.2)) {
            cards.wrappedValue.append(
              PlanCard(agent: cards.wrappedValue.last?.agent ?? fallback, task: ""))
          }
        } label: {
          Label("Adicionar subagente", systemImage: "plus")
        }
        .buttonStyle(.plain).font(TypeKit.text(13, .medium)).foregroundStyle(accent)
      }
    }
    .padding(18)
    .background(accent.opacity(scheme == .dark ? 0.1 : 0.05), in: RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).stroke(accent.opacity(0.22)))
  }
}

// Replaces the composer while a plan waits, so the decision stays on screen.
struct PlanActions: View {
  @ObservedObject var library: Library
  let item: HubActivity
  @Environment(\.colorScheme) private var scheme

  private var cards: [PlanCard] { item.plan ?? [] }
  private var offline: [String] {
    Set(cards.map(\.agent)).filter { mark in
      !library.available.contains(mark == .codex ? .codex : .claude)
    }.map(\.name).sorted()
  }
  private var incomplete: Bool {
    cards.contains { $0.task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  }
  private var hint: String {
    if cards.isEmpty { return "Adicione ao menos um subagente ou descarte o plano." }
    if !offline.isEmpty {
      return offline.joined(separator: " e ")
        + " indisponível. Troque o agente do cartão ou conecte antes de disparar."
    }
    if incomplete { return "Preencha o objetivo de cada subagente." }
    let now = startingNow
    if now < cards.count {
      return now == 0
        ? "Todos esperam a vez: os outros subagentes ocupam o limite."
        : (now == 1 ? "1 começa agora" : "\(now) começam agora") + ". Os outros esperam a vez."
    }
    return "Cada subagente trabalha num worktree próprio."
  }
  private var ready: Bool {
    !cards.isEmpty && cards.count <= HubPlan.limit && !incomplete && offline.isEmpty
      && !library.executing(item.id) && !library.hidden.contains(item.folder)
  }
  private var launchTitle: String {
    cards.count == 1 ? "Disparar 1 subagente" : "Disparar \(cards.count) subagentes"
  }
  // Cards with no dependency start now, up to the free slots; the rest wait their turn.
  private var startingNow: Int {
    min(max(0, library.parallel - library.runOwner.count), cards.filter { ($0.after ?? []).isEmpty }.count)
  }

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: ready ? "checkmark.seal" : "exclamationmark.circle")
        .foregroundStyle(ready ? Color.secondary : Color.orange)
      Text(hint).font(TypeKit.text(12)).foregroundStyle(.secondary).lineLimit(2)
        .frame(maxWidth: .infinity, alignment: .leading)
      Menu {
        Picker(
          "Ao mesmo tempo",
          selection: Binding(get: { library.parallel }, set: { library.setParallel($0) })
        ) {
          ForEach(1...HubPlan.limit, id: \.self) { n in Text("\(n)").tag(n) }
        }
        .pickerStyle(.inline)
      } label: {
        Label("\(library.parallel) por vez", systemImage: "square.stack.3d.up")
          .font(TypeKit.text(12))
      }
      .menuStyle(.borderlessButton).fixedSize()
      .help("Quantos subagentes rodam ao mesmo tempo. Cada um usa a cota da sua conta.")
      Button("Descartar", role: .destructive) { library.discardPlan(item.id) }
        .buttonStyle(.plain).font(TypeKit.text(13)).foregroundStyle(.secondary)
        .help("Fecha o plano sem abrir nenhum subagente")
      Button {
        library.approvePlan(item.id)
      } label: {
        Label(launchTitle, systemImage: "paperplane.fill")
          .font(TypeKit.text(14, .semibold)).lineLimit(1).fixedSize()
          .padding(.horizontal, 14).padding(.vertical, 8)
          .background(ready ? Color.violet : Color.primary.opacity(0.12), in: Capsule())
          .foregroundStyle(ready ? Color.white : Color.secondary)
      }
      .buttonStyle(.plain).disabled(!ready)
      .keyboardShortcut(.return, modifiers: .command)
      .help("Abre um worktree para cada subagente e começa a execução (⌘↩)")
    }
    .padding(14)
    .background(
      Color.primary.opacity(scheme == .dark ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: 20)
    )
    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.primary.opacity(0.08)))
    .padding(.horizontal, 22).padding(.bottom, 16)
  }
}

private struct PlanCardEditor: View {
  @Binding var card: PlanCard
  let number: Int
  let earlier: [(UUID, String)]
  let remove: () -> Void

  private var waitsFor: String {
    let picked = earlier.enumerated().filter { (card.after ?? []).contains($0.element.0) }
    return picked.isEmpty
      ? "Começa já" : "Depois de " + picked.map { HubPlan.number($0.offset) }.joined(separator: ", ")
  }
  private func waits(_ id: UUID) -> Binding<Bool> {
    Binding(
      get: { (card.after ?? []).contains(id) },
      set: { on in
        var list = (card.after ?? []).filter { $0 != id }
        if on { list.append(id) }
        card.after = list.isEmpty ? nil : list
      })
  }
  @Environment(\.colorScheme) private var scheme

  private var roles: [String] {
    HubPlan.roles.contains(card.role) ? HubPlan.roles : HubPlan.roles + [card.role]
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(spacing: 10) {
        Text(String(format: "%02d", number))
          .font(TypeKit.text(11, .semibold)).monospacedDigit()
          .frame(width: 24, height: 24)
          .background(Color.violet.opacity(0.14), in: Circle())
          .foregroundStyle(scheme == .dark ? Color.lilac : Color.violet)
        FramedAgent(mark: card.agent, size: 16)
        Picker("Agente", selection: $card.agent) {
          Text("Claude Code").tag(AgentMark.claude)
          Text("Codex").tag(AgentMark.codex)
        }
        .labelsHidden().fixedSize()
        Picker("Papel", selection: $card.role) {
          ForEach(roles, id: \.self) { role in
            Text(role.prefix(1).uppercased() + role.dropFirst()).tag(role)
          }
        }
        .labelsHidden().fixedSize()
        if !earlier.isEmpty {
          Menu {
            ForEach(earlier, id: \.0) { id, title in
              Toggle(title, isOn: waits(id))
            }
          } label: {
            Label(waitsFor, systemImage: (card.after ?? []).isEmpty ? "play" : "hourglass")
              .font(TypeKit.text(12))
          }
          .menuStyle(.borderlessButton).fixedSize()
          .help("Escolha quais subagentes precisam terminar antes deste começar")
        }
        Spacer(minLength: 0)
        Button(action: remove) {
          Image(systemName: "xmark").font(.system(size: 11, weight: .semibold))
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).help("Remover este subagente")
      }
      field("Objetivo", "O que este agente precisa entregar", $card.task, lines: 1...4)
      field("Onde mexer", "Pastas ou arquivos. Vazio libera o projeto todo", $card.scope)
      field("Pronto quando", "Teste, comando ou resultado que prova que terminou", $card.done)
    }
    .padding(14)
    .background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 14))
    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
  }

  private func field(
    _ title: String, _ prompt: String, _ text: Binding<String>, lines: ClosedRange<Int> = 1...2
  ) -> some View {
    VStack(alignment: .leading, spacing: 3) {
      Text(title).font(TypeKit.text(11, .semibold)).foregroundStyle(.secondary)
      TextField(title, text: text, prompt: Text(prompt).foregroundStyle(.tertiary), axis: .vertical)
        .textFieldStyle(.plain).font(TypeKit.text(14)).lineLimit(lines)
    }
  }
}

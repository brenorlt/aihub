import AppKit
import SwiftUI

private struct HourBar: Identifiable {
  let hour: Int
  let count: Int
  var id: Int { hour }
}

private func elapsed(_ stamp: Date) -> String {
  let minutes = max(0, Int(-stamp.timeIntervalSinceNow / 60))
  if minutes < 1 { return "agora" }
  if minutes < 60 { return "há \(minutes) min" }
  if minutes < 1440 { return "há \(minutes/60) h" }
  return stamp.formatted(date: .abbreviated, time: .shortened)
}

struct FocusBoard: View {
  @ObservedObject var library: Library
  @ViewState private var wide = false
  @ViewState private var expanded: String?
  @ViewState private var showPossible = false
  @ViewState private var showLater = false
  @ViewState private var transcript: Conversation?
  @ViewState private var resume: Conversation?
  @ViewState private var decision: Pending?
  @ViewState private var nextSheet: (() -> Void)?
  @Environment(\.colorScheme) private var scheme
  private var accent: Color { scheme == .dark ? .lilac : .violet }
  private var pending: [Pending] { library.activeRequests }
  private var possible: [Pending] {
    library.requests.filter { $0.inferred && !library.isHidden($0) && !library.isPaused($0) }
  }
  private var later: [Pending] {
    library.requests.filter { !library.isHidden($0) && library.isPaused($0) }
  }
  private var featured: Pending? {
    pending.first { $0.id == expanded } ?? pending.first
  }
  private var other: [Pending] { pending.filter { $0.id != featured?.id } }
  private var todayRows: [Conversation] {
    library.snapshot.rows.filter { Calendar.current.isDateInToday($0.updated) }
  }
  private var deliveries: [Conversation] {
    library.progressed(todayRows)
  }
  private var activity: [Conversation] {
    todayRows.sorted { $0.updated > $1.updated }
  }
  private var summaryLine: String {
    let decisions =
      pending.isEmpty
      ? "Nenhuma decisão pendente"
      : (pending.count == 1 ? "1 decisão pendente" : "\(pending.count) decisões pendentes")
    let period = SummaryScope().interval()
    let work = library.visibleActivities.compactMap { $0.summary(in: period) }
    if !work.isEmpty {
      let completed = work.filter { $0.phase == .done }.count
      return "\(completed) de \(work.count) "
        + (work.count == 1 ? "atividade concluída" : "atividades concluídas") + " · "
        + decisions.lowercased()
    }
    if deliveries.isEmpty { return decisions + "." }
    if deliveries.count == 1 { return decisions + " e 1 sessão com resposta hoje." }
    return decisions + " e \(deliveries.count) sessões com resposta hoje."
  }
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView {
        VStack(alignment: .leading, spacing: 22) {
          hero.id("focus-start")
          if let removed = library.undoRequest {
            HStack {
              Text("Conversa removida só do Início.").foregroundStyle(.secondary)
              Button("Desfazer") {
                library.restore()
                expanded = removed.id
              }.buttonStyle(.link)
              Spacer()
              Button {
                library.undoRequest = nil
              } label: {
                Image(systemName: "xmark")
              }.buttonStyle(.plain).help("Fechar aviso")
            }.font(TypeKit.text(13))
          }
          if library.last != nil && !library.enabled.isEmpty {
            HStack(alignment: .firstTextBaseline) {
              VStack(alignment: .leading, spacing: 4) {
                Text("Resumo do dia").font(TypeKit.text(21, .semibold))
                Text(summaryLine).font(TypeKit.text(14)).foregroundStyle(.secondary)
              }
              Spacer()
              if !library.reviewQueue.isEmpty {
                Button("Revisar resultados (\(library.reviewQueue.count))") { library.openReview() }
                  .buttonStyle(.link).help("Abrir atividades concluídas e falhas · ⇧⌘U")
              }
              Button {
                library.summaryScope = SummaryScope()
                library.navigate(3)
              } label: {
                Label("Ver resumo", systemImage: "doc.text")
              }
            }
            if wide {
              HStack(alignment: .top, spacing: 20) {
                decisionsColumn.frame(minWidth: 420)
                activityColumn.frame(minWidth: 260, maxWidth: 340)
              }
            } else {
              VStack(alignment: .leading, spacing: 20) {
                decisionsColumn
                activityColumn
              }
            }
          }
          if !possible.isEmpty {
            DisclosureGroup(isExpanded: $showPossible) {
              VStack(alignment: .leading, spacing: 6) {
                Text(
                  "Perguntas encontradas no fim de mensagens dos últimos sete dias. Podem ser apenas sugestões."
                ).foregroundStyle(.secondary).font(TypeKit.text(13))
                ForEach(possible) { item in compact(item) }
              }.padding(.top, 10)
            } label: {
              Text("Possíveis pedidos (\(possible.count))").font(TypeKit.text(14, .medium))
            }
          }
          if !later.isEmpty {
            DisclosureGroup(isExpanded: $showLater) {
              ForEach(later) { item in
                HStack {
                  Text(item.chat.project).bold()
                  Text(item.requests[0].title).lineLimit(1)
                  Spacer()
                  if let d = library.pauses[item.id] {
                    Text(d, format: .dateTime.day().month().hour().minute()).foregroundStyle(
                      .secondary)
                  }
                  Button("Reativar") {
                    library.deferRequest(item, until: nil)
                    expanded = item.id
                  }
                }.padding(.vertical, 8)
              }
            } label: {
              Text("Adiadas (\(later.count))").font(TypeKit.text(14, .medium))
            }
          }
          if let last = library.last {
            HStack {
              Text("Atualizado às " + last.formatted(date: .omitted, time: .shortened))
                .foregroundStyle(.secondary)
              if library.loading { ProgressView().controlSize(.mini) }
              if !library.snapshot.warnings.isEmpty || library.snapshot.indexedOnly > 0 {
                Button(
                  library.snapshot.warnings.isEmpty
                    ? "\(library.snapshot.indexedOnly) sessões sem texto" : "Cobertura parcial"
                ) { library.settings = true }.buttonStyle(.link)
              }
              Spacer()
              Button("Todas as conversas") { library.navigate(0) }.buttonStyle(.link)
            }.font(TypeKit.text(12))
          }
        }
        .frame(maxWidth: 980, alignment: .leading)
        .background {
          GeometryReader { space in
            Color.clear.onChange(of: space.size.width >= 760, initial: true) { _, fits in
              wide = fits
            }
          }
        }
        .padding(.horizontal, 36).padding(.vertical, 40)
        .frame(maxWidth: .infinity)
      }
      .onChange(of: expanded) { _, _ in proxy.scrollTo("focus-start", anchor: .top) }
    }
    .background(Color(nsColor: .textBackgroundColor))
    .sheet(item: $transcript) { row in
      VStack(spacing: 0) {
        HStack {
          Text("Conversa").font(.headline)
          Spacer()
          Button("Fechar") { transcript = nil }.keyboardShortcut(.cancelAction)
        }.padding(14)
        Divider()
        if let refreshed = library.snapshot.rows.first(where: { $0.id == row.id }) {
          Transcript(library: library, chat: refreshed).onAppear { library.hydrate(refreshed) }
        } else {
          Text("Conversa indisponível.")
        }
      }.frame(width: 645, height: 520)
    }
    .sheet(item: $resume) { row in ResumePanel(chat: row) }
    .sheet(
      item: $decision,
      onDismiss: {
        nextSheet?()
        nextSheet = nil
      }
    ) { item in
      ScrollView {
        RequestCard(
          pending: item, accent: accent,
          open: {
            nextSheet = { transcript = item.chat }
            decision = nil
          },
          resume: {
            nextSheet = { resume = item.chat }
            decision = nil
          },
          hide: {
            library.hide(item)
            decision = nil
            expanded = nil
          },
          snooze: { date in
            library.deferRequest(item, until: date)
            decision = nil
            expanded = nil
          }
        ).padding(8)
      }.frame(width: 660, height: 450)
    }
    .onChange(of: library.requests.map(\.id)) { _, ids in
      if let decision, !ids.contains(decision.id) { self.decision = nil }
    }
    .onChange(of: library.activeRequests.map(\.id)) { _, ids in
      if expanded == nil { expanded = ids.first }
    }
    .onAppear { expanded = pending.first?.id }
  }
  private var hero: some View {
    Group {
      if library.enabled.isEmpty {
        VStack(alignment: .leading, spacing: 12) {
          Text("Conecte uma fonte").font(TypeKit.text(28, .medium)).tracking(-1)
          Text("O Início lê as sessões locais do Claude e do Codex.").foregroundStyle(.secondary)
          Button("Escolher fontes") { library.settings = true }.buttonStyle(.borderedProminent)
            .tint(Color.violet)
        }.padding(23).frame(maxWidth: .infinity, alignment: .leading).surface()
      } else if library.last == nil {
        HStack(spacing: 10) {
          ProgressView().controlSize(.small)
          Text("Lendo as conversas…").font(TypeKit.text(20, .medium))
        }.padding(23).frame(maxWidth: .infinity, alignment: .leading).surface()
      } else if let item = featured {
        let blocked = pending.filter { $0.chat.folder == item.chat.folder }.count
        VStack(alignment: .leading, spacing: 12) {
          HStack(spacing: 8) {
            FramedAgent(item.chat.source, size: 15)
            Text("DECISÃO PRIORITÁRIA").font(TypeKit.text(10, .semibold)).foregroundStyle(accent)
            Text("·  \(item.chat.project)  ·  \(elapsed(item.chat.updated))").foregroundStyle(
              .secondary
            ).lineLimit(1)
          }
          Text(item.requests[0].title).font(TypeKit.text(28, .medium)).tracking(-1.1).lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
          Text(heroNote(item)).foregroundStyle(.secondary).lineLimit(2)
          HStack {
            Button("Ver decisão") { decision = item }.buttonStyle(.borderedProminent).tint(
              Color.violet)
            Menu("Adiar") {
              Button("Uma hora") {
                library.deferRequest(item, until: Date().addingTimeInterval(3600))
                expanded = nil
              }
              Button("Amanhã às 9h") {
                library.deferRequest(item, until: tomorrow())
                expanded = nil
              }
            }.fixedSize()
            Button("Dispensar") {
              library.hide(item)
              expanded = nil
            }.help("Ocultar este pedido no AIHub, sem responder ao agente")
            Spacer()
            Text(blocked == 1 ? "1 pendente neste projeto" : "\(blocked) pendentes neste projeto")
              .foregroundStyle(.secondary).font(TypeKit.text(12))
          }.controlSize(.large).padding(.top, 4)
        }
        .font(TypeKit.text(14))
        .padding(23).frame(maxWidth: .infinity, alignment: .leading)
        .background(
          LinearGradient(
            colors: [
              Color.blue.opacity(0.07), Color.violet.opacity(0.12), Color.pink.opacity(0.045),
            ], startPoint: .topLeading, endPoint: .bottomTrailing),
          in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(accent.opacity(0.16)))
      } else {
        VStack(alignment: .leading, spacing: 12) {
          Text(emptyHeadline).font(
            TypeKit.text(28, .medium)
          ).tracking(-1)
          Text(
            !library.snapshot.warnings.isEmpty
              ? "Confira as fontes antes de concluir que não há perguntas."
              : "Nenhuma pergunta explícita na fila ativa."
          ).foregroundStyle(.secondary)
          Button("Ver conversas") { library.navigate(0) }
        }.font(TypeKit.text(14)).padding(23).frame(maxWidth: .infinity, alignment: .leading)
          .surface()
      }
    }
  }
  private var emptyHeadline: String {
    if !library.snapshot.warnings.isEmpty { return "Leitura parcial do histórico" }
    if !later.isEmpty {
      return later.count == 1 ? "1 pergunta adiada" : "\(later.count) perguntas adiadas"
    }
    if !possible.isEmpty { return "Confira os possíveis pedidos" }
    return todayRows.isEmpty ? "Nada novo hoje" : "Nenhuma decisão pendente"
  }
  private func heroNote(_ item: Pending) -> String {
    if item.inferred { return "Pergunta detectada no fim da mensagem. Confirme se exige resposta." }
    if !item.context.isEmpty && item.context != item.requests[0].title { return item.context }
    return item.chat.source.name + " aguarda sua resposta para continuar."
  }
  private var decisionsColumn: some View {
    VStack(spacing: 18) {
      panel("Outras decisões") {
        if other.isEmpty {
          Text("Nenhuma outra decisão na fila.").foregroundStyle(.secondary).padding(.vertical, 8)
        }
        ForEach(other) { item in
          if item.id != other.first?.id { Divider() }
          compact(item)
        }
      }
      panel("Respostas recentes") {
        if deliveries.isEmpty {
          Text("Nenhuma outra resposta registrada hoje.").foregroundStyle(.secondary).padding(
            .vertical, 8)
        }
        ForEach(deliveries.prefix(4)) { row in
          if row.id != deliveries.first?.id { Divider() }
          Button {
            transcript = row
          } label: {
            HStack(spacing: 11) {
              FramedAgent(row.source, size: 16)
              VStack(alignment: .leading, spacing: 3) {
                Text(library.projectName(row.folder)).font(TypeKit.text(14, .medium)).lineLimit(1)
                Text(row.source.name).font(TypeKit.text(12)).foregroundStyle(.secondary)
              }
              Spacer(minLength: 8)
              StatusTag(outcome: SessionOutcome.read(row))
              Text(elapsed(row.updated)).font(TypeKit.text(12)).foregroundStyle(.secondary)
              Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.padding(.vertical, 11).contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
        if deliveries.count > 4 {
          Button("Mais \(deliveries.count - 4) sessões") { library.navigate(0) }.buttonStyle(.link)
            .padding(.top, 6)
        }
      }
    }
  }
  private var activityColumn: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Atividade dos agentes").font(TypeKit.text(16, .semibold))
        Spacer()
        Button("Histórico") { library.navigate(0) }.buttonStyle(.link)
      }
      if activity.isEmpty {
        Text("Nenhuma atividade nova.").foregroundStyle(.secondary)
      } else {
        activityChart
        ForEach(activity.prefix(4)) { row in
          Button {
            transcript = row
          } label: {
            HStack(alignment: .top, spacing: 10) {
              FramedAgent(row.source, size: 16)
              VStack(alignment: .leading, spacing: 4) {
                HStack {
                  Text(row.source.name).font(TypeKit.text(13, .medium))
                  Spacer()
                  Text(row.updated.formatted(date: .omitted, time: .shortened)).font(
                    .custom(TypeKit.mono, size: 11)
                  ).foregroundStyle(.secondary)
                }
                let copy = activityCopy(row)
                Text(copy.label).font(TypeKit.text(13)).foregroundStyle(copy.tone.ink(scheme))
                Text(library.projectName(row.folder)).font(TypeKit.text(12)).foregroundStyle(
                  .secondary)
              }
            }.contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
      }
      if !library.usage.isEmpty {
        UsageStrip(
          usage: library.usage, updated: library.usageUpdated, accent: accent, compact: true)
      }
    }.padding(17).frame(maxWidth: .infinity, alignment: .leading).surface()
  }
  private var activityChart: some View {
    let bars = hourBars(activity)
    let peak = max(bars.map(\.count).max() ?? 1, 1)
    return VStack(alignment: .leading, spacing: 6) {
      if bars.isEmpty {
        EmptyView()
      } else {
        HStack(alignment: .bottom, spacing: 3) {
          ForEach(bars) { bar in
            RoundedRectangle(cornerRadius: 3)
              .fill(accent.opacity(bar.count == 0 ? 0.12 : 0.82))
              .frame(maxWidth: .infinity)
              .frame(height: bar.count == 0 ? 3 : max(6, 54 * CGFloat(bar.count) / CGFloat(peak)))
              .help("\(bar.hour)h · \(bar.count == 1 ? "1 evento" : "\(bar.count) eventos")")
          }
        }
        .frame(height: 58, alignment: .bottom)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Atividade por hora").accessibilityValue(
          bars.filter { $0.count > 0 }.map { "\($0.hour) horas, \($0.count) eventos" }.joined(
            separator: ". "))
        HStack {
          Text("\(bars[0].hour)h")
          if bars.count > 2 {
            Spacer()
            Text("\(bars[bars.count / 2].hour)h")
          }
          if bars.count > 1 {
            Spacer()
            Text("\(bars[bars.count - 1].hour)h")
          }
        }.font(TypeKit.text(11)).foregroundStyle(.secondary)
      }
    }
  }
  private func activityCopy(_ row: Conversation) -> SessionOutcome {
    if let request = library.requests.first(where: { $0.chat.id == row.id }) {
      return SessionOutcome(
        tone: .unknown, label: request.inferred ? "Possível pedido" : "Pediu uma decisão")
    }
    let outcome = SessionOutcome.read(row)
    if outcome.tone == .unknown {
      return SessionOutcome(tone: .unknown, label: "Atualizou a sessão")
    }
    return outcome
  }
  private func hourBars(_ rows: [Conversation]) -> [HourBar] {
    let calendar = Calendar.current
    var bins: [Int: Int] = [:]
    for row in rows {
      var stamped = false
      for line in row.messages {
        guard let stamp = line.stamp, calendar.isDateInToday(stamp) else { continue }
        bins[calendar.component(.hour, from: stamp), default: 0] += 1
        stamped = true
      }
      if !stamped { bins[calendar.component(.hour, from: row.updated), default: 0] += 1 }
    }
    return (0..<24).map { HourBar(hour: $0, count: bins[$0] ?? 0) }
  }
  private func panel<Content: View>(
    _ title: String, @ViewBuilder content: () -> Content
  ) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title).font(TypeKit.text(16, .semibold)).padding(.bottom, 8)
      content()
    }
    .padding(.horizontal, 17).padding(.vertical, 12)
    .frame(maxWidth: .infinity, alignment: .leading)
    .surface()
  }
  func compact(_ item: Pending) -> some View {
    Button {
      if item.inferred { decision = item } else { expanded = item.id }
    } label: {
      HStack(spacing: 12) {
        FramedAgent(item.chat.source, size: 16)
        VStack(alignment: .leading, spacing: 4) {
          Text(item.requests[0].title).font(TypeKit.text(15, .medium)).lineLimit(2)
          Text(item.chat.project + " · " + item.chat.source.name).font(TypeKit.text(13))
            .foregroundStyle(.secondary)
        }
        Spacer()
        Text(elapsed(item.chat.updated)).font(TypeKit.text(12)).foregroundStyle(.secondary)
        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
      }.padding(.vertical, 10).contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
}

private struct RequestCard: View {
  let pending: Pending
  let accent: Color
  let open: () -> Void
  let resume: () -> Void
  let hide: () -> Void
  let snooze: (Date) -> Void
  @ViewState private var copied: String?
  @ViewState private var more = false
  private var chat: Conversation { pending.chat }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 8) {
        AgentIcon(provider: chat.source, size: 26)
        Text(chat.source.name).font(TypeKit.text(14, .medium))
        Text("·").foregroundStyle(.secondary)
        Text(chat.project).font(TypeKit.text(14)).lineLimit(1).truncationMode(.middle).help(
          shortPath(chat.folder))
        Spacer()
        Text(elapsed(chat.updated)).font(TypeKit.text(13)).foregroundStyle(.secondary)
      }
      if pending.inferred {
        Label(
          "Pergunta detectada pelo texto. Confirme se exige resposta.",
          systemImage: "questionmark.circle"
        ).foregroundStyle(.secondary)
      }
      ForEach(Array(pending.requests.enumerated()), id: \.offset) { index, request in
        if index == 0 || more {
          Text(request.title).font(TypeKit.text(index == 0 ? 23 : 18, .medium)).tracking(-0.55)
            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
          if !request.options.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
              Text("Opções do agente · clique para copiar").font(TypeKit.text(12, .medium))
                .foregroundStyle(.secondary)
              ForEach(Array(request.options.enumerated()), id: \.offset) { _, option in
                Button {
                  copyText(option)
                  copied = option
                } label: {
                  HStack {
                    Text(option).font(TypeKit.text(14)).multilineTextAlignment(.leading)
                    Spacer()
                    if copied == option { Text("Copiado").font(.caption) }
                    Image(systemName: copied == option ? "checkmark" : "doc.on.doc")
                      .foregroundStyle(accent)
                  }.padding(.vertical, 9).padding(.horizontal, 12).background(
                    Color(nsColor: .textBackgroundColor).opacity(0.85),
                    in: RoundedRectangle(cornerRadius: 9))
                }.buttonStyle(.plain).help("Copiar opção, sem enviar ao agente").accessibilityLabel(
                  "Copiar opção: " + option)
              }
            }
          }
        }
      }
      if pending.requests.count > 1 {
        Button(more ? "Mostrar menos" : "Ver as \(pending.requests.count) perguntas") {
          more.toggle()
        }.buttonStyle(.link)
      }
      if let firstRequest = pending.requests.first,
        !pending.context.isEmpty && pending.context != firstRequest.title
      {
        VStack(alignment: .leading, spacing: 4) {
          Text("Seu último pedido").font(TypeKit.text(12, .medium)).foregroundStyle(.secondary)
          Text(pending.context).font(TypeKit.text(14)).lineLimit(2).textSelection(.enabled)
        }
      }
      Divider()
      HStack(spacing: 12) {
        Button("Ver conversa", action: open).buttonStyle(.borderedProminent).tint(Color.violet)
        if chat.command != nil { Button("Retomar…", action: resume) }
        Spacer()
        Menu("Adiar") {
          Button("Uma hora") { snooze(Date().addingTimeInterval(3600)) }
          Button("Amanhã às 9h") { snooze(tomorrow()) }
        }.fixedSize()
        Button("Dispensar", action: hide).help(
          "Ocultar este pedido no AIHub, sem responder ao agente")
      }.controlSize(.large)
    }
    .padding(24).frame(maxWidth: .infinity, alignment: .leading)
    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 18))
    .overlay(RoundedRectangle(cornerRadius: 18).stroke(Color.primary.opacity(0.08)))
  }
}

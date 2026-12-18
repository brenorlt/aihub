import SwiftUI

extension HubActivity {
  var reviewable: Bool { phase == .done || phase == .failed }
  var pendingReview: Bool { reviewable && needsReview == true }
  var files: Set<String> { Set((changes ?? []).map(\.path)) }

  func includes(_ provider: Provider) -> Bool {
    agent == AgentMark(provider)
      || turns.contains { turn in
        turn.subagents.contains { $0.agent == AgentMark(provider) }
      } || changes?.contains(where: { $0.provider == provider }) == true
  }

  func matches(_ query: String) -> Bool {
    if query.isEmpty { return true }
    func found(_ value: String) -> Bool { value.localizedStandardContains(query) }
    return found(title) || found(folder) || found(prompt) || found(agent.name)
      || changes?.contains(where: { found($0.path) }) == true
      || turns.contains { turn in
        found(turn.text) || turn.subagents.contains { found($0.task) || found($0.text) }
      }
  }
}

struct ActivityFilter: Equatable {
  var review = false
  var provider: Provider?
  var folder: String?
  var phase: HubPhase?
  var count: Int { [provider != nil, folder != nil, phase != nil].filter { $0 }.count }

  func apply(_ activities: [HubActivity], search: String) -> [HubActivity] {
    let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
    return activities.filter { item in
      (!review || item.pendingReview)
        && (folder == nil || item.folder == folder)
        && (phase == nil || item.phase == phase)
        && (provider.map(item.includes) ?? true)
        && item.matches(query)
    }.sorted { a, b in
      if (a.pinned == true) != (b.pinned == true) { return a.pinned == true }
      if review && (a.phase == .failed) != (b.phase == .failed) { return a.phase == .failed }
      return a.lastActivity > b.lastActivity
    }
  }
}

extension Library {
  // Plans waiting for approval plus results waiting for review.
  var attentionCount: Int {
    reviewQueue.count + visibleActivities.filter { $0.plan != nil }.count
  }
  var reviewQueue: [HubActivity] {
    ActivityFilter(review: true).apply(visibleActivities, search: "")
  }
  var shownActivities: [HubActivity] { activityFilter.apply(visibleActivities, search: search) }

  func openReview(next: Bool = false) {
    let queue = reviewQueue
    guard let first = queue.first else { return }
    var target = first.id
    if next, page == 5, let index = queue.firstIndex(where: { $0.id == activity }) {
      target = queue[(index + 1) % queue.count].id
    }
    navigate(5)
    activityFilter = ActivityFilter(review: true)
    activity = target
  }

  func setReview(_ id: UUID, pending: Bool) {
    guard let i = activities.firstIndex(where: { $0.id == id }), activities[i].reviewable else {
      return
    }
    activities[i].needsReview = pending
    if activityFilter.review && !pending && activity == id {
      activity = shownActivities.first?.id
      if activity == nil {
        activityFilter = ActivityFilter()
        search = ""
        activity = id
      }
    }
    saveActivities()
  }

  func togglePin(_ id: UUID) {
    guard let i = activities.firstIndex(where: { $0.id == id }) else { return }
    let value = activities[i].pinned != true
    activities[i].pinned = value
    saveActivities()
  }

  func setReviewed(_ id: UUID, operations: [UUID], reviewed: Bool) {
    guard let i = activities.firstIndex(where: { $0.id == id }) else { return }
    var seen = activities[i].reviewedOperations ?? []
    if reviewed { seen.formUnion(operations) } else { seen.subtract(operations) }
    activities[i].reviewedOperations = seen
    saveActivities()
  }

  func prepareFeedback(_ id: UUID, path: String, comment: String) {
    let body = comment.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !body.isEmpty,
      visibleActivities.contains(where: { $0.id == id && $0.files.contains(path) })
    else { return }
    let existing = drafts[id] ?? ""
    drafts[id] =
      existing + (existing.isEmpty ? "" : "\n\n") + "Em \(path), ajuste o seguinte:\n" + body
  }
}

struct ActivityInbox: View {
  @ObservedObject var library: Library
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    let rows = library.shownActivities
    let filter = library.activityFilter
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text("Disparos").font(TypeKit.text(18, .semibold))
        Spacer()
        Button {
          library.showHistory = true
        } label: {
          Image(systemName: "clock.arrow.circlepath")
        }.help("Histórico e privacidade").accessibilityLabel("Histórico e privacidade")
        Button {
          library.navigate(5)
        } label: {
          Image(systemName: "square.and.pencil")
        }.help("Nova atividade").accessibilityLabel("Nova atividade")
      }.buttonStyle(.plain).padding(14)
      HStack(spacing: 9) {
        Picker("Fila", selection: $library.activityFilter.review) {
          Text("Todas").tag(false)
          Text("Revisar (\(library.reviewQueue.count))").tag(true)
        }.labelsHidden().pickerStyle(.segmented)
          .onChange(of: filter.review) { _, review in
            if review && filter.phase != .failed && filter.phase != .done {
              library.activityFilter.phase = nil
            }
          }
        filters
      }.padding(.horizontal, 12).padding(.bottom, 10)
      if filter.count > 0 {
        HStack(spacing: 6) {
          let labels = [
            filter.phase?.label, filter.provider?.name, filter.folder.map(library.projectName),
          ].compactMap { $0 }
          Text(labels.joined(separator: " · ")).lineLimit(1).help(labels.joined(separator: " · "))
          Spacer()
          Button("Limpar") { library.activityFilter = ActivityFilter(review: filter.review) }
            .buttonStyle(.link)
        }.font(.caption).padding(.horizontal, 14).padding(.bottom, 10)
      }
      Divider()
      if rows.isEmpty {
        VStack(spacing: 9) {
          let filtered = filter.count > 0 || !library.search.isEmpty
          Image(
            systemName: filtered
              ? "magnifyingglass"
              : filter.review ? "checkmark.circle" : "bubble.left.and.bubble.right"
          ).font(.title2)
          Text(
            filtered ? "Nenhum resultado" : filter.review ? "Revisão em dia" : "Nenhuma atividade"
          )
          .font(.headline)
          if filtered {
            Button("Limpar busca e filtros") {
              library.search = ""
              library.activityFilter = ActivityFilter(review: filter.review)
            }.buttonStyle(.link)
          } else {
            Text(
              filter.review
                ? "Resultados e falhas aparecem aqui quando a execução termina."
                : "Escolha uma pasta e envie sua primeira tarefa."
            )
            .multilineTextAlignment(.center)
          }
        }.foregroundStyle(.secondary).padding().frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 3) {
              ForEach(rows) { item in
                row(item).id(item.id)
              }
            }.padding(8)
          }
          .onChange(of: library.activity, initial: true) { _, id in
            if let id { proxy.scrollTo(id) }
          }
        }
      }
    }
    .onChange(of: filter.phase) { _, value in
      if let value, value != .done && value != .failed { library.activityFilter.review = false }
    }
    .onChange(of: rows.map(\.id)) { _, ids in
      if let id = library.activity, !ids.contains(id) {
        library.activity = ids.first
      } else if library.activity == nil && filter.review {
        library.activity = ids.first
      }
    }
  }
  private var filters: some View {
    Menu {
      Picker("Estado", selection: $library.activityFilter.phase) {
        Text("Todos").tag(nil as HubPhase?)
        ForEach([HubPhase.running, .waiting, .failed, .done, .cancelled], id: \.self) { phase in
          Text(phase.label).tag(Optional(phase))
        }
      }
      Picker("Agente", selection: $library.activityFilter.provider) {
        Text("Todos").tag(nil as Provider?)
        ForEach(Provider.allCases, id: \.self) { p in Text(p.name).tag(Optional(p)) }
      }
      Picker("Projeto", selection: $library.activityFilter.folder) {
        Text("Todos").tag(nil as String?)
        ForEach(Set(library.visibleActivities.map(\.folder)).sorted(), id: \.self) { path in
          Text(shortPath(path)).tag(Optional(path))
        }
      }
    } label: {
      Image(
        systemName: library.activityFilter.count == 0
          ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
    }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
      .accessibilityLabel("Filtrar atividades").help("Filtrar por estado, agente e projeto")
  }
  private func row(_ item: HubActivity) -> some View {
    Button {
      library.activity = item.id
    } label: {
      HStack(spacing: 9) {
        FramedAgent(mark: item.agent, size: 17)
        VStack(alignment: .leading, spacing: 4) {
          HStack(spacing: 4) {
            if item.pinned == true {
              Image(systemName: "pin.fill").font(.caption2).foregroundStyle(.secondary)
            }
            Text(item.title).font(TypeKit.text(14, .medium)).lineLimit(1)
            Spacer(minLength: 0)
            if item.pendingReview {
              Circle().fill(scheme == .dark ? Color.lilac : Color.violet).frame(width: 7, height: 7)
                .accessibilityLabel("Para revisar")
            }
          }
          HStack(spacing: 4) {
            Image(systemName: item.phase.symbol).foregroundStyle(item.phase.ink(scheme))
            Text(library.cancelling.contains(item.id) ? "Cancelando…" : item.phase.label)
            Text("· " + library.projectName(item.folder)).lineLimit(1).truncationMode(.middle)
            Spacer(minLength: 0)
            if library.drafts[item.id]?.isEmpty == false {
              Image(systemName: "pencil").help("Rascunho")
            }
            if !item.files.isEmpty {
              Label("\(item.fileReviews().count)", systemImage: "doc").help("Arquivos alterados")
            }
          }.font(.caption).foregroundStyle(.secondary)
        }
      }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(
          library.activity == item.id
            ? (scheme == .dark ? Color.lilac : Color.violet).opacity(0.13) : .clear,
          in: RoundedRectangle(cornerRadius: 10)
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).help(shortPath(item.folder) + " · " + item.title)
      .contextMenu {
        Button(item.pinned == true ? "Desafixar" : "Fixar no topo") { library.togglePin(item.id) }
        if item.reviewable {
          Button(item.pendingReview ? "Marcar como visto" : "Voltar para revisão") {
            library.setReview(item.id, pending: !item.pendingReview)
          }
        }
        if library.executing(item.id) {
          Button("Cancelar execução", role: .destructive) { library.cancelActivity(item.id) }
            .disabled(library.cancelling.contains(item.id))
        }
        Button("Histórico e privacidade…") { library.showHistory = true }
      }
  }
}

struct TeamSummary: View {
  let turn: HubTurn
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      if !HubPlan.lateralNote(turn.text) && !turn.text.isEmpty {
        Text(HubPlan.prose(turn.text)).textSelection(.enabled)
      }
      ForEach(turn.subagents) { worker in
        DisclosureGroup {
          VStack(alignment: .leading, spacing: 6) {
            Text(worker.assignment).foregroundStyle(.secondary)
            if !worker.text.isEmpty {
              Text(HubPlan.prose(worker.text)).textSelection(.enabled)
            } else if worker.phase != .running {
              Text("Sem resposta registrada.").foregroundStyle(.secondary)
            }
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 6)
        } label: {
          HStack(spacing: 7) {
            AgentIcon(mark: worker.agent, size: 18)
            Text(worker.agent.name).fontWeight(.medium)
            Text(HubPlan.seatTitle(worker.role)).lineLimit(1).foregroundStyle(.secondary)
            Spacer(minLength: 0)
            Label(worker.phase.label, systemImage: worker.phase.symbol)
              .foregroundStyle(worker.phase.ink(scheme)).font(.caption)
          }
        }
      }
    }.font(TypeKit.text(13)).padding(12).background(
      Color.secondary.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))
  }
}

import SwiftUI

enum KeepHistory: Int, CaseIterable, Identifiable {
  case forever = 0
  case week = 7
  case month = 30
  case quarter = 90
  case memory = -1
  var id: Int { rawValue }
  var label: String {
    switch self {
    case .forever: "Sem prazo"
    case .memory: "Só em memória"
    default: "\(rawValue) dias"
    }
  }
  func allows(_ date: Date, now: Date) -> Bool {
    switch self {
    case .forever: true
    case .memory: false
    default: date >= now.addingTimeInterval(-Double(rawValue) * 86400)
    }
  }
}

extension HubActivity {
  var lastActivity: Date {
    max(created, events.last?.at ?? created, changes?.last?.at ?? created)
  }
}

extension Library {
  func removable(_ item: HubActivity) -> Bool {
    !treeMaintenance.contains(item.id) && !executing(item.id) && !cancelling.contains(item.id)
      && item.phase != .running
  }

  func expired(_ policy: KeepHistory, now: Date) -> Set<UUID> {
    guard policy != .memory else { return [] }
    return Set(
      activities.filter { removable($0) && !policy.allows($0.lastActivity, now: now) }.map(\.id))
  }

  func saveActivities() {
    guard let storage else { return }
    let file = storage.appendingPathComponent("activities-v1.json")
    if activityRetention == .memory || activities.isEmpty {
      if !LocalStorage.remove(file) { storageIssue = true }
    } else if !HubActivity.save(activities, to: file) {
      storageIssue = true
    }
  }

  func deleteActivities(_ ids: Set<UUID>) {
    let allowed = Set(activities.filter { ids.contains($0.id) && removable($0) }.map(\.id))
    guard !allowed.isEmpty else { return }
    activities.removeAll { allowed.contains($0.id) }
    drafts = drafts.filter { !allowed.contains($0.key) }
    if let activity, allowed.contains(activity) { self.activity = nil }
    saveActivities()
  }

  func applyRetention(activities policy: KeepHistory, previews: KeepHistory, now: Date = Date()) {
    storageIssue = false
    activityRetention = policy
    previewRetention = previews
    prefs.set(policy.rawValue, forKey: "orbit.activityRetention")
    prefs.set(previews.rawValue, forKey: "orbit.previewRetention")
    let old = expired(policy, now: now)
    if old.isEmpty { saveActivities() } else { deleteActivities(old) }
    updatePreview(now: now, force: true)
  }

  func enforceRetention(now: Date = Date()) {
    deleteActivities(expired(activityRetention, now: now))
    if let expiration = nextPreviewExpiration, now > expiration {
      updatePreview(now: now, force: true)
    }
  }

  func updatePreview(now: Date = Date(), force: Bool = false) {
    guard let storage else { return }
    let url = storage.appendingPathComponent("board-v1.json")
    var kept = snapshot
    kept.rows = kept.rows.filter { previewRetention.allows($0.updated, now: now) }
    kept.indexedOnly = kept.rows.filter { $0.messages.isEmpty }.count
    nextPreviewExpiration = nil
    if previewRetention.rawValue > 0, let oldest = kept.rows.map(\.updated).min() {
      nextPreviewExpiration = oldest.addingTimeInterval(Double(previewRetention.rawValue) * 86400)
    }
    if kept.rows.isEmpty {
      if !BoardFile.clearCache(at: url) { storageIssue = true }
    } else if force {
      if !BoardFile.replace(kept, at: url) { storageIssue = true }
    } else {
      BoardFile.cache(kept, to: url)
    }
  }
}

struct HistoryControls: View {
  @ObservedObject var library: Library
  @Environment(\.dismiss) private var dismiss
  @ViewState private var activities: KeepHistory
  @ViewState private var previews: KeepHistory
  @ViewState private var confirm = false
  @ViewState private var purge = false
  @ViewState private var purgeIDs = Set<UUID>()
  init(library: Library) {
    self.library = library
    _activities = ViewState(initialValue: library.activityRetention)
    _previews = ViewState(initialValue: library.previewRetention)
  }
  private var removable: Set<UUID> { Set(library.activities.filter(library.removable).map(\.id)) }
  private var impact: String {
    var notes = [String]()
    if activities != library.activityRetention {
      if activities == .memory {
        notes.append(
          "As atividades salvas, inclusive as em andamento, ficam só na memória até sair do modo local."
        )
      } else {
        let count = library.expired(activities, now: Date()).count
        notes.append(
          "O AIHub vai excluir \(count) atividades fora do prazo, incluindo pastas ocultas. Não é possível desfazer."
        )
        if library.activityRetention == .memory {
          notes.append("As demais atividades desta sessão serão salvas no Mac.")
        }
      }
    }
    if previews != library.previewRetention {
      notes.append(
        previews == .memory
          ? "A prévia local será apagada do disco."
          : "O AIHub vai atualizar a prévia com as conversas dentro do prazo.")
    }
    return notes.joined(separator: " ")
  }
  private func picker(_ title: String, _ selection: Binding<KeepHistory>, _ detail: String)
    -> some View
  {
    VStack(alignment: .leading, spacing: 5) {
      HStack {
        Text(title).font(TypeKit.text(15, .medium))
        Spacer()
        Picker(title, selection: selection) {
          ForEach(KeepHistory.allCases) { period in Text(period.label).tag(period) }
        }.labelsHidden().frame(width: 164)
      }
      Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 17) {
      Text("Histórico e privacidade").font(TypeKit.text(22, .semibold))
      Text(
        "Os prazos valem para os dados salvos pelo AIHub neste Mac. Os arquivos do projeto, worktrees, branches e históricos originais dos agentes são preservados."
      )
      .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      Divider()
      picker(
        "Atividades do AIHub", $activities,
        "Mensagens e alterações por agente. O prazo conta desde a última atividade. Execuções em andamento ficam protegidas."
      )
      picker(
        "Prévias de conversas", $previews,
        "A prévia acelera a abertura. O prazo conta desde a última atualização de cada chat. As fontes conectadas continuam disponíveis para leitura."
      )
      if activities == .memory || previews == .memory {
        Text(
          "Só em memória remove a cópia em disco. Ao sair do modo local, os dados temporários são descartados."
        ).font(.callout)
      }
      Divider()
      HStack {
        Text("\(removable.count) atividades fora de execução").foregroundStyle(.secondary)
        Spacer()
        Button("Excluir atividades…", role: .destructive) {
          purgeIDs = removable
          purge = true
        }.disabled(removable.isEmpty)
      }
      if library.storageIssue {
        Text(
          "Não foi possível atualizar os arquivos. Confira as permissões de gravação e tente novamente."
        ).foregroundStyle(.red)
      }
      HStack {
        Button("Fechar") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        Button("Aplicar prazos…") { confirm = true }
          .disabled(
            !library.storageIssue && activities == library.activityRetention
              && previews == library.previewRetention
          )
          .keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 535)
      .alert("Aplicar os novos prazos?", isPresented: $confirm) {
        Button("Cancelar", role: .cancel) {}
        Button("Aplicar", role: .destructive) {
          library.applyRetention(activities: activities, previews: previews)
          if !library.storageIssue { dismiss() }
        }
      } message: {
        Text(impact)
      }
      .alert("Excluir \(purgeIDs.count) atividades?", isPresented: $purge) {
        Button("Cancelar", role: .cancel) {}
        Button("Excluir", role: .destructive) { library.deleteActivities(purgeIDs) }
      } message: {
        Text(
          "Inclui atividades de pastas ocultas e fontes desativadas. Execuções em andamento serão mantidas. Não é possível desfazer."
        )
      }
  }
}

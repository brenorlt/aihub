import AppKit
import SwiftUI

extension Library {
  func executing(_ id: UUID) -> Bool {
    preparations[id] != nil || runs[id] != nil || runOwner.values.contains(id) || waiting(id)
  }
  // Subagents approved but not started yet: in the queue or waiting on another subagent.
  func waiting(_ id: UUID) -> Bool {
    activities.first { $0.id == id }?.turns.last { !$0.subagents.isEmpty }?.subagents.contains(
      where: \.queued) == true
  }

  func cancelActivity(_ id: UUID) {
    guard executing(id), cancelling.insert(id).inserted else { return }
    preparations[id]?.cancel()
    delegationAllowed.remove(id)
    closing.remove(id)
    let targets = runs.filter { ($0.key == id || runOwner[$0.key] == id) }
    // Nothing is running, only queued: there is no process to wait for.
    if targets.isEmpty && preparations[id] == nil {
      completeCancellation(id, run: id)
      return
    }
    for (key, process) in targets {
      let pid = process.processIdentifier
      guard pid > 1 else { continue }
      // Foundation normally gives each CLI its own process group. Never signal AIHub's group.
      let isolated = isolatedRuns.contains(key) && pid != getpgrp()
      if isolated { _ = kill(-pid, SIGTERM) } else if process.isRunning { process.terminate() }
      Task { [weak self] in
        try? await Task.sleep(for: .seconds(2))
        guard let self, self.runs[key] === process, self.cancelling.contains(id) else { return }
        if isolated && pid != getpgrp() {
          _ = kill(-pid, SIGKILL)
        } else if process.isRunning {
          _ = kill(pid, SIGKILL)
        }
      }
    }
  }

  // Called after the pipe drains. Never start a new delegation or final synthesis here.
  func completeCancellation(_ id: UUID, run: UUID) {
    runNotice[run] = nil
    leadDraft[id] = nil
    guard let index = activities.firstIndex(where: { $0.id == id }) else {
      cancelling.remove(id)
      return
    }
    var item = activities[index]
    for t in item.turns.indices {
      for s in item.turns[t].subagents.indices
      where item.turns[t].subagents[s].id == run
        || (run == id && item.turns[t].subagents[s].phase == .running)
        || item.turns[t].subagents[s].queued
      {
        item.turns[t].subagents[s].phase = .cancelled
        item.turns[t].subagents[s].ended = item.turns[t].subagents[s].ended ?? Date()
      }
    }
    activities[index] = item
    if !executing(id) {
      cancelling.remove(id)
      item.needsReview = false
      item.phase = .cancelled
      item.events.append(HubEvent(text: "Cancelada pelo usuário.", phase: .cancelled))
      item.turns.append(
        HubTurn(user: false, text: "Execução cancelada. Os arquivos já alterados foram mantidos."))
    }
    activities[index] = item
    saveActivities()
  }
}

struct ActivityControls: View {
  @ObservedObject var library: Library
  let item: HubActivity
  @ViewState private var trees = false
  @ViewState private var changes = false
  @ViewState private var confirmDelete = false
  var body: some View {
    let running = library.executing(item.id)
    let stopping = library.cancelling.contains(item.id)
    let count = item.fileReviews().count
    HStack(spacing: 8) {
      Label(stopping ? "Cancelando…" : item.phase.label, systemImage: item.phase.symbol)
        .foregroundStyle(.secondary).lineLimit(1).fixedSize()
      Spacer(minLength: 0)
      if item.reviewable && !running {
        Button {
          library.setReview(item.id, pending: !item.pendingReview)
        } label: {
          ViewThatFits(in: .horizontal) {
            Label(
              item.pendingReview ? "Marcar como visto" : "Visto",
              systemImage: item.pendingReview ? "checkmark.circle" : "checkmark.circle.fill")
            Image(systemName: item.pendingReview ? "checkmark.circle" : "checkmark.circle.fill")
          }
        }.help(item.pendingReview ? "Marcar o resultado como visto" : "Voltar para revisão")
      }
      if let copies = item.worktrees, !copies.isEmpty {
        Button {
          trees = true
        } label: {
          let total = copies.filter { !$0.removed }.count
          ViewThatFits(in: .horizontal) {
            Label("Worktrees (\(total))", systemImage: "arrow.triangle.branch")
            Label("\(total)", systemImage: "arrow.triangle.branch")
            Image(systemName: "arrow.triangle.branch")
          }.accessibilityLabel("Worktrees (\(total))")
        }.help("Worktrees · Revisar, integrar ou exportar mudanças por agente")
      }
      Button {
        changes = true
      } label: {
        ViewThatFits(in: .horizontal) {
          Label("Alterações (\(count))", systemImage: "doc.on.doc")
          Label("\(count)", systemImage: "doc.on.doc")
          Image(systemName: "doc.on.doc")
        }.accessibilityLabel("Alterações (\(count))").help("Revisar alterações")
      }
      if running {
        Button(role: .destructive) {
          library.cancelActivity(item.id)
        } label: {
          Label("Cancelar", systemImage: "stop.circle")
        }.disabled(stopping).help(
          "Parar esta execução e suas subtarefas. Os arquivos já alterados serão mantidos.")
      } else {
        Button {
          confirmDelete = true
        } label: {
          Image(systemName: "trash")
        }.help("Excluir atividade do AIHub").accessibilityLabel("Excluir atividade do AIHub")
      }
    }
    .padding(.horizontal, 18).padding(.vertical, 10)
    .sheet(isPresented: $trees) { TreePanel(library: library, id: item.id) }
    .sheet(isPresented: $changes) { ChangeLog(library: library, id: item.id) }
    .alert("Excluir esta atividade do AIHub?", isPresented: $confirmDelete) {
      Button("Cancelar", role: .cancel) {}
      Button("Excluir", role: .destructive) { library.deleteActivities([item.id]) }
    } message: {
      Text(
        "As mensagens e a lista de alterações desta atividade serão removidas do AIHub. Os arquivos, worktrees, branches e históricos originais dos agentes serão preservados."
      )
    }
    Divider()
  }
}

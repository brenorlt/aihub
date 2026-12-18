import SwiftUI

extension Workspace {
  @ViewBuilder var home: some View {
    if let first = model.pending.first {
      let count = model.sources(first).count
      VStack(alignment: .leading, spacing: 12) {
        HStack(spacing: 8) {
          Text("DECISÃO PRIORITÁRIA").font(TypeKit.text(10, .semibold)).foregroundStyle(accent)
          Text("·  \(first.project)  ·  há \(first.age ?? 0) min").foregroundStyle(.secondary)
        }
        (first.i == 0
          ? Text("O reembolso parcial ") + Text("inclui o frete?").foregroundColor(accent)
          : Text(first.question)).font(TypeKit.text(30, .medium)).tracking(-1.2).fixedSize(
            horizontal: false, vertical: true)
        Text(
          count == 2
            ? "Claude Code e Codex aguardam a mesma regra para concluir o cálculo e os testes."
            : first.agent + " aguarda sua resposta para continuar."
        ).foregroundStyle(.secondary)
        HStack {
          Button("Ver decisão") { model.item = first }.buttonStyle(.borderedProminent).tint(
            Color.violet)
          Menu("Adiar") {
            Button("Uma hora") { model.handle(first, until: Date().addingTimeInterval(3600)) }
            Button("Amanhã às 9h") { model.handle(first, until: tomorrow()) }
          }.fixedSize()
          Spacer()
          Text(count == 2 ? "2 tarefas bloqueadas" : "1 tarefa bloqueada").foregroundStyle(
            .secondary
          ).font(TypeKit.text(12))
        }.controlSize(.large).padding(.top, 5)
      }.font(TypeKit.text(14)).padding(23).frame(maxWidth: .infinity, alignment: .leading)
        .background(
          LinearGradient(
            colors: [
              Color.blue.opacity(0.07), Color.violet.opacity(0.12), Color.pink.opacity(0.045),
            ], startPoint: .topLeading, endPoint: .bottomTrailing),
          in: RoundedRectangle(cornerRadius: 18)
        )
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(accent.opacity(0.16)))
    } else {
      Label("Nenhuma decisão aberta nas fontes ativas", systemImage: "checkmark.circle").font(
        TypeKit.text(20, .medium))
    }
    HStack {
      Text("Resumo do dia").font(TypeKit.text(21, .semibold))
      Spacer()
      Button("Ver resumo") { model.go(3) }
    }
    ViewThatFits(in: .horizontal) {
      HStack(alignment: .top, spacing: 20) {
        mainColumn.frame(minWidth: 477)
        activity.frame(minWidth: 264, maxWidth: 340)
      }
      VStack(spacing: 20) {
        mainColumn
        activity
      }
    }
  }
  var mainColumn: some View {
    VStack(spacing: 18) {
      group("Outras decisões", Array(model.pending.dropFirst()), empty: "Nenhuma outra decisão.")
      group("Entregas recentes", model.deliveries)
    }
  }
  var activity: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Atividade dos agentes").font(TypeKit.text(16, .semibold))
      ForEach(model.today.prefix(5)) { r in
        Button {
          model.item = r
        } label: {
          HStack(alignment: .top, spacing: 10) {
            AgentIcon(provider: r.a == 0 ? .claude : .codex)
            VStack(alignment: .leading, spacing: 4) {
              HStack {
                Text(r.agent).font(TypeKit.text(13, .medium))
                Spacer()
                Text(r.t).font(.custom(TypeKit.mono, size: 11)).foregroundStyle(.secondary)
              }
              Text(r.log).font(TypeKit.text(13)).fixedSize(horizontal: false, vertical: true)
              Text(r.project).font(TypeKit.text(12)).foregroundStyle(.secondary)
            }
          }.contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }.padding(17).surface()
  }
  var decisions: some View {
    VStack(alignment: .leading, spacing: 18) {
      Picker("Decisões", selection: $model.tab) {
        ForEach(0..<3, id: \.self) { n in
          Text(
            ["Pendentes", "Adiadas", "Tratadas"][n]
              + " (\(model.decisions.filter{model.bucket($0)==n}.count))"
          ).tag(n)
        }
      }.labelsHidden().pickerStyle(.segmented)
      group(
        ["Aguardando você", "Adiadas", "Tratadas no AIHub"][model.tab],
        model.decisions.filter { model.bucket($0) == model.tab },
        empty: "Nenhuma decisão nesta lista.")
      Text(
        model.tab == 2
          ? "O agente ainda precisa confirmar a retomada."
          : "A ordem considera urgência, tarefas bloqueadas e tempo de espera."
      ).foregroundStyle(.secondary)
    }
  }
  var projects: some View {
    VStack(spacing: 18) {
      ForEach(0..<3, id: \.self) { i in
        if page == 2 || page == i + 4 {
          group(Store.projects[i], model.records.filter { $0.p == i }, tasks: true)
        }
      }
    }
  }
  var reports: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Picker("Data", selection: $model.yesterday) {
          Text("17 dez 2026").tag(false)
          Text("16 dez 2026").tag(true)
        }.fixedSize()
        Picker("Projeto", selection: $model.reportProject) {
          Text("Todos os projetos").tag(-1)
          ForEach(0..<3, id: \.self) { Text(Store.projects[$0]).tag($0) }
        }.fixedSize()
        Spacer()
        Button("Revisar e copiar") { model.showReport = true }.disabled(model.reportRows.isEmpty)
      }.labelsHidden()
      Text(model.coverage).foregroundStyle(.secondary)
      Text("Atividades do AIHub").font(TypeKit.text(20, .semibold))
      SummaryMetrics(totals: model.reportTotals, filter: $model.reportPhase)
      let rows = model.visibleReportRows
      if rows.isEmpty {
        Text("Nenhuma atividade para esses filtros.").foregroundStyle(.secondary)
      }
      ForEach(ActivityTotals.phases, id: \.self) { phase in
        let groupRows = rows.filter { $0.demoPhase == phase }
        if !groupRows.isEmpty { group(ActivityTotals.label(phase), groupRows) }
      }
      if !rows.isEmpty {
        Text("Próximos passos").font(TypeKit.text(17, .medium))
        ForEach(rows) { r in Text(r.project + " · " + r.next).textSelection(.enabled) }
      }
    }
  }
  func group(
    _ title: String, _ rows: [Record], empty: String = "Sem registros para este período.",
    tasks: Bool = false
  ) -> some View {
    VStack(alignment: .leading, spacing: 0) {
      Text(title).font(TypeKit.text(16, .semibold)).padding(.bottom, 8)
      if rows.isEmpty { Text(empty).foregroundStyle(.secondary).padding(.vertical, 12) }
      ForEach(rows) { r in
        if r.id != rows.first?.id { Divider() }
        Row(model: model, r: r, tasks: tasks)
      }
    }.padding(.horizontal, 17).padding(.vertical, 12).frame(
      maxWidth: .infinity, alignment: .leading
    ).surface()
  }
}
extension View {
  func surface() -> some View {
    self.background(Color.primary.opacity(0.016), in: RoundedRectangle(cornerRadius: 15))
      .overlay(RoundedRectangle(cornerRadius: 15).stroke(Color.primary.opacity(0.11)))
  }
}
func tomorrow() -> Date {
  let c = Calendar.current
  return c.date(
    bySettingHour: 9, minute: 0, second: 0, of: c.date(byAdding: .day, value: 1, to: Date())!)!
}
struct Row: View {
  @ObservedObject var model: Store
  let r: Record
  let tasks: Bool
  @ViewState var hover = false
  @Environment(\.colorScheme) var scheme
  var resultColor: Color {
    if r.kind == "good" {
      return scheme == .dark ? .mint : Color(red: 0.06, green: 0.44, blue: 0.32)
    }
    if r.kind == "bad" {
      return scheme == .dark
        ? Color(red: 1, green: 0.65, blue: 0.68) : Color(red: 0.71, green: 0.2, blue: 0.28)
    }
    return .secondary
  }
  var body: some View {
    Button {
      model.item = r
    } label: {
      HStack(spacing: 11) {
        Image(systemName: r.symbol).foregroundStyle(r.color).frame(width: 30, height: 30)
          .background(r.color.opacity(0.1), in: RoundedRectangle(cornerRadius: 9))
        VStack(alignment: .leading, spacing: 3) {
          Text(tasks ? r.task : r.i == 3 ? r.question : r.title).font(TypeKit.text(14, .medium))
            .fixedSize(horizontal: false, vertical: true)
          Text(
            (tasks ? model.goal(r) : r.project) + " · "
              + (model.sources(r).count == 2 && !tasks ? "2 agentes" : r.agent)
          ).font(TypeKit.text(12)).foregroundStyle(.secondary)
        }
        Spacer()
        if model.state.offline.contains(r.a) {
          Text("Sem sinal").foregroundStyle(.secondary)
        } else if let status = r.status {
          Label(status, systemImage: r.statusSymbol).font(TypeKit.text(12, .medium))
            .foregroundStyle(resultColor)
        } else if model.bucket(r) == 1, let later = model.state.later[r.i] {
          Text(later, format: .dateTime.day().month().hour().minute()).foregroundStyle(.secondary)
        } else if model.bucket(r) == 2 {
          Text("Tratada").foregroundStyle(.secondary)
        } else {
          if model.state.urgent.contains(r.i) { Image(systemName: "pin.fill") }
          Text("há \(r.age ?? 0) min").foregroundStyle(.secondary)
        }
        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
      }.padding(.vertical, 11).contentShape(Rectangle())
    }.buttonStyle(.plain).background(
      Color.primary.opacity(hover ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 8)
    ).onHover { hover = $0 }
  }
}

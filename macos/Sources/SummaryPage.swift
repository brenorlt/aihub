import AppKit
import SwiftUI

struct SummaryMetrics: View {
  let totals: ActivityTotals
  @Binding var filter: HubPhase?
  @Environment(\.colorScheme) private var scheme
  private var accent: Color { scheme == .dark ? .lilac : .violet }

  var body: some View {
    VStack(spacing: 13) {
      HStack(spacing: 2) {
        metric(nil)
        ForEach(ActivityTotals.phases, id: \.self) { phase in metric(phase) }
      }
      GeometryReader { proxy in
        HStack(spacing: 0) {
          ForEach(ActivityTotals.phases, id: \.self) { phase in
            Rectangle().fill(phase.ink(scheme))
              .frame(
                width: proxy.size.width * CGFloat(totals.count(phase))
                  / CGFloat(max(1, totals.total)))
          }
        }
      }.frame(height: 6).background(.quaternary).clipShape(Capsule()).accessibilityHidden(true)
    }
  }

  private func metric(_ phase: HubPhase?) -> some View {
    let selected = filter == phase
    let label = ActivityTotals.label(phase)
    let count = totals.count(phase)
    return Button {
      filter = selected ? nil : phase
    } label: {
      VStack(alignment: .leading, spacing: 5) {
        HStack(spacing: 6) {
          Image(systemName: phase?.symbol ?? "square.stack.3d.up")
            .font(.system(size: 14, weight: .medium)).foregroundStyle(phase?.ink(scheme) ?? accent)
          Text(String(count)).font(TypeKit.text(25, .semibold)).monospacedDigit()
        }
        Text(label).font(TypeKit.text(12, .medium)).lineLimit(1).minimumScaleFactor(0.88)
          .foregroundStyle(selected ? Color.primary : Color.secondary)
      }.padding(.vertical, 9).padding(.horizontal, 7)
        .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        .background(selected ? accent.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 10))
    }.buttonStyle(.plain).accessibilityLabel(label + " · " + String(count))
      .accessibilityAddTraits(selected ? .isSelected : [])
      .help(
        phase == nil
          ? "Todas as atividades com movimentação no período" : "Filtrar atividades · " + label)
  }
}

struct SummaryPage: View {
  @ObservedObject var library: Library
  @ViewState private var preview: String?
  @ViewState private var expanded = Set<String>()
  @Environment(\.colorScheme) private var scheme
  private var scope: Binding<SummaryScope> { $library.summaryScope }

  var body: some View {
    let report = WorkReport(library: library)
    ScrollView {
      VStack(alignment: .leading, spacing: 22) {
        header(report)
        if report.partial {
          Label(
            "Algumas conversas têm dados incompletos. Confira as fontes locais.",
            systemImage: "info.circle"
          )
          .foregroundStyle(.secondary)
        }
        VStack(alignment: .leading, spacing: 13) {
          HStack(alignment: .firstTextBaseline) {
            Text("Atividades do AIHub").font(TypeKit.text(20, .semibold))
            Spacer()
            if report.totals.total > 0 {
              Text(
                "\(report.totals.done) de \(report.totals.total) "
                  + (report.totals.total == 1 ? "concluída" : "concluídas")
              )
              .font(TypeKit.text(14, .medium)).foregroundStyle(.secondary)
            }
          }
          SummaryMetrics(totals: report.totals, filter: scope.phase)
          HStack(spacing: 16) {
            Label(
              report.files == 1 ? "1 arquivo alterado" : "\(report.files) arquivos alterados",
              systemImage: "doc.on.doc"
            )
            .help("Arquivos informados pelos agentes. Cada worktree é contado à parte.")
            Label(
              report.integrations == 1 ? "1 merge" : "\(report.integrations) merges",
              systemImage: "arrow.triangle.branch"
            )
            .help("Integrações pelo AIHub · \(report.integratedFiles) arquivos")
            Spacer()
            let reviewCount = report.items.filter(\.review).count
            if reviewCount > 0 { Text("\(reviewCount) para revisar") }
          }.font(TypeKit.text(13)).foregroundStyle(.secondary)
        }
        activities(report)
        if !report.questions.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            Text("Decisões em aberto (\(report.questions.count))").font(TypeKit.text(18, .semibold))
            ForEach(report.questions) { prompt in
              chatLink(prompt.chat, title: prompt.requests[0].title, report: report)
            }
          }
        }
        if !report.answers.isEmpty {
          VStack(alignment: .leading, spacing: 8) {
            Text("Sessões com resposta (\(report.answers.count))").font(TypeKit.text(18, .semibold))
            Text("Conversas pela última atualização. Uma resposta não conta como conclusão.")
              .font(TypeKit.text(13)).foregroundStyle(.secondary)
            ForEach(report.projects, id: \.folder) { project in
              DisclosureGroup(
                isExpanded: Binding(
                  get: { expanded.contains(project.folder) },
                  set: { value in
                    if value {
                      expanded.insert(project.folder)
                    } else {
                      expanded.remove(project.folder)
                    }
                  })
              ) {
                ForEach(
                  report.answers.filter {
                    (report.origins[$0.folder] ?? $0.folder) == project.folder
                  }
                ) { chat in
                  chatLink(chat, title: chat.title, report: report)
                }
              } label: {
                HStack {
                  Text(report.folderLabel(project.folder)).font(TypeKit.text(14, .medium))
                  Spacer()
                  Text(String(project.count)).monospacedDigit().foregroundStyle(.secondary)
                }.padding(.vertical, 6)
              }
              Divider()
            }
          }
        }
        Text(
          "Cada atividade aparece uma vez, no último estado do período. A conclusão indica o fim da execução ou a marcação manual. Os testes e o merge são independentes."
        )
        .font(TypeKit.text(12)).foregroundStyle(.secondary).fixedSize(
          horizontal: false, vertical: true)
      }.padding(.horizontal, 26).padding(.vertical, 22).frame(maxWidth: 1080, alignment: .leading)
        .frame(maxWidth: .infinity)
    }
    .background(Color(nsColor: .textBackgroundColor))
    .onChange(of: report.folders, initial: true) { _, folders in
      if let selected = library.summaryScope.folder, !folders.contains(selected) {
        library.summaryScope.folder = nil
      }
    }
    .sheet(isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } })) {
      if let preview { MarkdownPreview(text: preview) }
    }
  }

  private func header(_ report: WorkReport) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text(report.period.reportLabel).font(TypeKit.text(25, .semibold)).tracking(-0.6)
        Spacer()
        Button {
          preview = report.markdown
        } label: {
          Label("Revisar e copiar", systemImage: "doc.text")
        }.disabled(report.empty).help("Prévia do período com a lista filtrada")
      }
      HStack(spacing: 12) {
        Picker("Período", selection: scope.days) {
          Text("Dia").tag(1)
          Text("7 dias").tag(7)
          Text("30 dias").tag(30)
        }.labelsHidden().pickerStyle(.segmented).fixedSize()
        DatePicker(
          "Até",
          selection: Binding(
            get: { report.scope.endDay ?? Date() }, set: { scope.endDay.wrappedValue = $0 }),
          in: ...Date(), displayedComponents: .date
        )
        .labelsHidden().fixedSize().help("Último dia do período")
        if report.scope.endDay != nil {
          Button("Hoje") { scope.endDay.wrappedValue = nil }.buttonStyle(.link)
        }
        Spacer(minLength: 0)
        Picker("Projeto", selection: scope.folder) {
          Text("Todos os projetos").tag(nil as String?)
          ForEach(report.folders, id: \.self) { folder in
            Text(report.folderLabel(folder)).tag(Optional(folder))
          }
        }.labelsHidden().frame(maxWidth: 215)
      }
    }
  }

  @ViewBuilder private func activities(_ report: WorkReport) -> some View {
    let rows = report.visible
    if rows.isEmpty {
      HStack {
        Text(
          report.items.isEmpty
            ? "Nenhuma atividade registrada neste período." : "Nenhuma atividade com esse estado."
        )
        .foregroundStyle(.secondary)
        Spacer()
        if report.scope.phase != nil {
          Button("Ver todas") { scope.phase.wrappedValue = nil }
        } else if !report.query.isEmpty || report.scope.folder != nil {
          Button("Limpar filtros") {
            library.search = ""
            library.summaryScope.folder = nil
          }
        } else {
          Button("Nova atividade") { library.navigate(5) }
        }
      }.padding(14).background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    } else {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(rows) { row in
          Button {
            library.navigate(5)
            library.activity = row.id
          } label: {
            HStack(spacing: 12) {
              AgentIcon(mark: row.agent, size: 24)
              VStack(alignment: .leading, spacing: 4) {
                Text(verbatim: row.title).font(TypeKit.text(15, .medium)).lineLimit(1)
                  .truncationMode(.tail)
                HStack(spacing: 6) {
                  Text(report.folderLabel(row.folder)).lineLimit(1).truncationMode(.middle)
                  Text("· " + row.agent.name)
                  if !row.files.isEmpty {
                    Text(row.files.count == 1 ? "· 1 arquivo" : "· \(row.files.count) arquivos")
                  }
                  if row.review { Text("· Para revisar") }
                }.font(TypeKit.text(12)).foregroundStyle(.secondary)
                if !row.detail.isEmpty {
                  Text(verbatim: row.detail).font(TypeKit.text(13)).lineLimit(2).foregroundStyle(
                    .secondary)
                }
              }
              Spacer(minLength: 0)
              Label(row.phase.label, systemImage: row.phase.symbol)
                .font(TypeKit.text(13, .medium))
                .foregroundStyle(row.phase == .waiting ? .primary : row.phase.ink(scheme))
                .fixedSize()
              Text(
                row.stamp,
                format: report.scope.days == 1
                  ? .dateTime.hour().minute() : .dateTime.day().month(.abbreviated)
              )
              .font(TypeKit.text(12)).foregroundStyle(.secondary).monospacedDigit().frame(
                width: 58, alignment: .trailing)
              Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.multilineTextAlignment(.leading).padding(.vertical, 12).contentShape(Rectangle())
          }.buttonStyle(.plain).help("Abrir atividade")
          Divider()
        }
      }
    }
  }

  private func chatLink(_ chat: Conversation, title: String, report: WorkReport) -> some View {
    Button {
      library.navigate(0)
      library.selected = chat.id
    } label: {
      HStack {
        AgentIcon(provider: chat.source, size: 18)
        Text(verbatim: title).lineLimit(1)
        Spacer()
        Text(report.folderLabel(report.origins[chat.folder] ?? chat.folder)).foregroundStyle(
          .secondary
        ).lineLimit(1)
        Image(systemName: "arrow.up.right").foregroundStyle(.secondary)
      }.padding(.vertical, 6).contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
}

struct MarkdownPreview: View {
  let text: String
  @Environment(\.dismiss) private var dismiss
  @ViewState private var copied = false
  @ViewState private var issue: String?
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Prévia do relatório").font(TypeKit.text(20, .semibold))
      Text("Confira títulos e perguntas antes de compartilhar.").foregroundStyle(.secondary)
      ScrollView {
        Text(verbatim: text).font(.custom(TypeKit.mono, size: 13)).textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading).padding(14)
      }.background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 9))
      if let issue { Text(issue).foregroundStyle(.secondary) }
      HStack {
        Button("Fechar") { dismiss() }.keyboardShortcut(.cancelAction)
        CoffeeButton()
        Spacer()
        Button("Salvar…") {
          let panel = NSSavePanel()
          panel.nameFieldStringValue = "Resumo AIHub.md"
          guard panel.runModal() == .OK, let url = panel.url else { return }
          do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            issue = "Relatório salvo."
          } catch { issue = error.localizedDescription }
        }
        Button(copied ? "Copiado" : "Copiar Markdown") {
          copyText(text)
          copied = true
        }
        .keyboardShortcut(.defaultAction)
      }
    }.padding(22).frame(width: 590, height: 495)
  }
}

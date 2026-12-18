import AppKit
import SwiftUI

struct LiveView: View {
  @ObservedObject var library: Library
  @AppStorage("appearance") var mode = 0
  @Environment(\.colorScheme) var scheme
  @ViewState var searchOpen = false
  @ViewState var results: [String]?
  @ViewState var columns = NavigationSplitViewVisibility.all
  var accent: Color { scheme == .dark ? .lilac : .violet }
  let sections = ["Conversas", "Salvos", "Projetos", "Resumo"]
  let symbols = ["bubble.left.and.bubble.right", "bookmark", "folder", "doc.text"]
  var visible: [Conversation] {
    let rows = library.scoped
    if library.search.isEmpty { return rows }
    let found = Set(results ?? [])
    return rows.filter { found.contains($0.id) }
  }
  var body: some View {
    Group {
      if library.page == 4 || library.page == 3 {
        NavigationSplitView {
          sidebar.navigationSplitViewColumnWidth(min: 178, ideal: 203, max: 255)
        } detail: {
          Group {
            if library.page == 3 {
              SummaryPage(library: library)
            } else {
              FocusBoard(library: library)
            }
          }
          .navigationTitle(library.page == 3 ? "Resumo" : "Início")
          .toolbar { tools }
        }
      } else {
        NavigationSplitView(columnVisibility: $columns) {
          sidebar.navigationSplitViewColumnWidth(min: 178, ideal: 213, max: 290)
        } content: {
          list.navigationSplitViewColumnWidth(min: 265, ideal: 315, max: 490)
        } detail: {
          detail
            .navigationTitle(
              library.page == 5
                ? (library.visibleActivities.first { $0.id == library.activity }?.title
                  ?? "Atividades")
                : (library.focused?.project ?? "AIHub")
            )
            .navigationSubtitle(subtitle)
            .toolbar { tools }
        }
      }
    }
    .frame(minWidth: 885, minHeight: 575)
    .tint(accent)
    .searchable(
      text: $library.search, isPresented: $searchOpen, placement: .toolbar,
      prompt: library.page == 3
        ? "Buscar no resumo" : library.page == 5 ? "Buscar nas atividades" : "Buscar nos chats"
    )
    .task(id: library.search + String(library.last?.timeIntervalSince1970 ?? 0)) {
      let query = library.search
      if query.isEmpty || library.page == 5 || library.page == 3 {
        results = nil
        return
      }
      try? await Task.sleep(nanoseconds: 230_000_000)
      guard !Task.isCancelled else { return }
      let rows = library.snapshot.rows
      let ids = await Task.detached(priority: .userInitiated) {
        rows.filter { r in
          [r.title, r.key, r.folder, r.source.name].contains { $0.localizedStandardContains(query) }
            || r.messages.contains { $0.text.localizedStandardContains(query) }
        }.map(\.id)
      }.value
      if !Task.isCancelled { results = ids }
    }
    .background(Button("Buscar") { searchOpen = true }.keyboardShortcut("k").hidden())
    .onAppear {
      library.refresh()
      library.refreshUsage()
    }
    .onChange(of: library.selected) { _, id in
      guard let id, let row = library.snapshot.rows.first(where: { $0.id == id }) else { return }
      library.hydrate(row)
    }
    .onChange(of: searchOpen) { _, isOpen in if isOpen && library.page == 4 { library.navigate(0) }
    }
    .onChange(of: library.search) { _, newValue in if !newValue.isEmpty { library.selected = nil } }
    .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { _ in
      library.refresh()
    }
    .onReceive(Timer.publish(every: 180, on: .main, in: .common).autoconnect()) { _ in
      library.refreshUsage()
      library.enforceRetention()
    }
    .sheet(isPresented: $library.showHistory) { HistoryControls(library: library) }
    .alert("Falha ao atualizar o histórico local", isPresented: $library.storageIssue) {
      Button("OK") {}
    } message: {
      Text(
        "Não foi possível salvar todas as alterações. Verifique o espaço e as permissões da pasta de suporte do AIHub."
      )
    }
    .sheet(isPresented: $library.settings) { ConnectionSettings(library: library) }
  }
  var subtitle: String {
    if library.loading { return "Lendo histórico local…" }
    if !library.snapshot.warnings.isEmpty { return "Cobertura parcial · Verifique as fontes" }
    if let t = library.last { return "Local · " + t.formatted(date: .omitted, time: .standard) }
    return "Sessões deste Mac"
  }
  @ToolbarContentBuilder var tools: some ToolbarContent {
    ToolbarItemGroup {
      Button {
        library.refresh()
      } label: {
        Label("Atualizar", systemImage: "arrow.clockwise")
      }.disabled(library.loading).keyboardShortcut("r").help("Atualizar histórico local")
      Button {
        mode = scheme == .dark ? 1 : 2
      } label: {
        Label("Alternar aparência", systemImage: scheme == .dark ? "sun.max" : "moon")
      }.help("Alternar aparência")
      Button {
        library.settings = true
      } label: {
        Label("Fontes locais", systemImage: "slider.horizontal.3")
      }.help("Gerenciar fontes e pastas")
    }
  }
  func link(
    _ label: String, _ icon: String, active: Bool, count: Int? = nil, action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 8) {
        Image(systemName: icon).frame(width: 17).foregroundStyle(accent)
        Text(label).lineLimit(1).truncationMode(.middle)
        Spacer()
        if let count {
          Text(String(count)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
        }
      }.padding(8).background(
        active ? accent.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 9)
      ).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
  }
  var sidebar: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 33, height: 33)
        Text("AIHub").tracking(-1.1).font(TypeKit.text(24, .semibold))
        FreeBadge()
      }.padding(.bottom, 12)
      link(
        "Início", "house", active: library.page == 4,
        count: library.activeRequests.isEmpty ? nil : library.activeRequests.count
      ) { library.navigate(4) }
      link(
        "Atividades", "bubble.left.and.text.bubble.right", active: library.page == 5,
        count: library.reviewQueue.isEmpty ? nil : library.reviewQueue.count
      ) { library.navigate(5) }
      ForEach(0..<4, id: \.self) { n in
        link(
          sections[n], symbols[n],
          active: library.page == n && library.source == nil && library.folder == nil,
          count: nil
        ) {
          library.navigate(n)
        }
      }
      if library.page != 3 && library.page != 4 && library.page != 5 {
        Divider().padding(.vertical, 8)
        Text("Pastas recentes").font(TypeKit.text(12, .medium)).foregroundStyle(.secondary).padding(
          .leading, 7)
        ScrollView {
          LazyVStack(spacing: 2) {
            ForEach(recent.prefix(5), id: \.self) { path in
              link(library.projectName(path), "folder", active: library.folder == path) {
                library.navigate(0, folder: path)
              }.help(shortPath(path))
            }
          }
        }
      } else {
        Spacer()
      }
      CoffeeButton().padding(.horizontal, 8).padding(.vertical, 3)
      Divider()
      Button {
        library.settings = true
      } label: {
        HStack {
          Text("Fontes locais")
          Spacer()
          Image(systemName: "slider.horizontal.3")
        }.foregroundStyle(.secondary).font(.callout)
      }.buttonStyle(.plain).padding(7)
      ForEach(Provider.allCases, id: \.self) { p in
        Button {
          if library.enabled.contains(p) {
            library.navigate(0, source: p)
          } else {
            library.settings = true
          }
        } label: {
          HStack {
            AgentIcon(provider: p, size: 22)
            Text(p.name)
            Spacer()
            if !library.enabled.contains(p) {
              Image(systemName: "minus.circle")
            } else if library.snapshot.warnings[p] != nil {
              Image(systemName: "exclamationmark.circle").foregroundStyle(.orange)
            } else {
              EmptyView()
            }
          }.padding(7).background(
            library.source == p ? accent.opacity(0.14) : Color.clear,
            in: RoundedRectangle(cornerRadius: 8)
          ).contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }.font(TypeKit.text(13)).padding(11).background(Color(nsColor: .windowBackgroundColor))
  }
  var recent: [String] {
    var seen = Set<String>()
    return library.snapshot.rows.map(\.folder).filter { seen.insert($0).inserted }
  }
  @ViewBuilder var list: some View {
    if library.page == 5 {
      ActivityInbox(library: library)
    } else {
      conversationList
    }
  }
  var conversationList: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(library.heading).font(TypeKit.text(18, .semibold)).lineLimit(1)
        Spacer()
        if library.loading { ProgressView().controlSize(.small) }
      }.padding(15)
      if library.folder != nil || library.source != nil {
        Button("Todas as conversas") { library.navigate(0) }.buttonStyle(.link).padding(
          .horizontal, 15
        ).padding(.bottom, 10)
      }
      Divider()
      if library.page == 2 && library.search.isEmpty {
        List(library.folders, id: \.self) { path in
          Button {
            library.navigate(0, folder: path)
          } label: {
            VStack(alignment: .leading, spacing: 5) {
              Label(library.projectName(path), systemImage: "folder").font(.headline)
              Text(shortPath(path)).lineLimit(2).font(.caption).foregroundStyle(.secondary)
            }.padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading).contentShape(
              Rectangle())
          }.buttonStyle(.plain)
        }
      } else {
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 4) {
              ForEach(visible) { row in
                ConversationButton(
                  row: row, marked: library.needsReview(row), active: library.selected == row.id,
                  accent: accent
                ) {
                  library.selected = row.id
                }.id(row.id)
              }
            }.padding(8)
          }
          .onChange(of: library.selected) { _, id in
            if let id { proxy.scrollTo(id) }
          }
          .onMoveCommand { direction in
            guard direction == .up || direction == .down else { return }
            let rows = visible
            guard !rows.isEmpty else { return }
            let index = rows.firstIndex(where: { $0.id == library.selected }) ?? -1
            library.selected =
              rows[min(rows.count - 1, max(0, index + (direction == .up ? -1 : 1)))].id
          }
        }
        .overlay {
          if visible.isEmpty {
            Text(
              library.loading
                ? "Importando sessões…"
                : library.page == 1
                  ? "Nenhuma conversa salva. Use o marcador dentro de uma conversa."
                  : "Nenhuma conversa encontrada."
            )
            .foregroundStyle(.secondary).padding()
          }
        }
      }
    }
  }
  @ViewBuilder var detail: some View {
    if library.page == 5 {
      ActivityChat(library: library, id: library.activity)
    } else if let chat = library.focused {
      Transcript(library: library, chat: chat).id(chat.id)
    } else {
      VStack(alignment: .leading, spacing: 17) {
        Spacer()
        Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 53, height: 53)
        Text(
          library.loading && library.last == nil ? "Lendo suas conversas…" : "Seu histórico local"
        ).font(TypeKit.text(27, .medium)).tracking(-0.8)
        if library.enabled.isEmpty {
          Text("Escolha uma fonte para começar.")
        } else if library.last != nil {
          Text(
            "\(library.snapshot.rows.count) sessões em \(library.folders.count) pastas. Selecione uma conversa para ver as mensagens."
          )
          if library.snapshot.indexedOnly > 0 {
            Text("\(library.snapshot.indexedOnly) sessões têm apenas metadados locais.")
              .foregroundStyle(.secondary)
          }
        }
        Text("Leitura local · Atualização a cada 30 segundos").foregroundStyle(.secondary)
        HStack {
          Button("Gerenciar fontes") { library.settings = true }

        }
        Spacer()
      }.padding(25).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
}

private struct ConversationButton: View {
  let row: Conversation
  let marked, active: Bool
  let accent: Color
  let action: () -> Void
  @ViewState var hovering = false
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    Button(action: action) {
      VStack(alignment: .leading, spacing: 5) {
        HStack {
          FramedAgent(row.source, size: 15)
          Text(row.project).lineLimit(1).truncationMode(.middle)
          Spacer()
          if marked { Image(systemName: "bookmark.fill").foregroundStyle(accent) }
          Text(row.updated, format: .dateTime.day().month(.abbreviated)).font(.caption)
        }.foregroundStyle(.secondary)
        Text(row.title).font(TypeKit.text(14, .medium)).lineLimit(2)
        HStack(spacing: 6) {
          Text(
            row.messages.isEmpty
              ? "Só metadados"
              : "\(row.messages.count) mensagens"
                + (row.children > 0 ? " · \(row.children) subagentes" : "")
          )
          let outcome = SessionOutcome.read(row)
          if outcome.tone != .unknown {
            Text(outcome.label).foregroundStyle(outcome.tone.ink(scheme))
          }
        }.font(.caption).foregroundStyle(.secondary)
      }.padding(10).frame(maxWidth: .infinity, alignment: .leading)
        .background(
          active ? accent.opacity(0.15) : Color.primary.opacity(hovering ? 0.055 : 0),
          in: RoundedRectangle(cornerRadius: 11)
        )
        .contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { hovering = $0 }.accessibilityAddTraits(
      active ? .isSelected : [])
  }
}

import AppKit
import CoreText
import SwiftUI

extension Color {
  static let violet = Color(red: 0.39, green: 0.26, blue: 0.88)
  static let lilac = Color(red: 0.72, green: 0.64, blue: 1)
}
enum TypeKit {
  static var face = "Geist"
  static var mono = "GeistMono"
  static func register() {
    for file in ["Geist", "GeistMono"] {
      guard let url = Bundle.main.url(forResource: file, withExtension: "ttf") else { continue }
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
      if let provider = CGDataProvider(url: url as CFURL),
        let name = CGFont(provider)?.postScriptName
      {
        if file == "Geist" { face = name as String } else { mono = name as String }
      }
    }
  }
  static func text(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
    .custom(face, size: size).weight(weight)
  }
}
#if !ORBIT_INTEGRATION_TEST
  @main
#endif
struct OrbitApp: App {
  @StateObject private var store: Store
  @StateObject private var library = Library()
  @AppStorage("orbit.live") var live = false
  var isLocal: Bool {
    #if FIXTURE_VIEW
      return true
    #else
      return live && !CommandLine.arguments.contains("--capture")
    #endif
  }
  @AppStorage("appearance") var mode = 0
  init() {
    TypeKit.register()
    if CommandLine.arguments.contains("--connect-local") {
      UserDefaults.standard.set(true, forKey: "orbit.live")
      live = true
    }
    let test = CommandLine.arguments.contains("--self-test")
    let capture = CommandLine.arguments.contains("--capture")
    let data = Store(preview: test || capture)
    if test {
      precondition(data.records.count == 9 && data.pending.count == 3)
      precondition(data.sources(data.pending[0]).count == 2)
      data.handle(data.pending[0], done: true)
      precondition(data.pending.count == 2 && data.reportRows.count == 6)
      data.undo()
      data.handle(data.pending[0], until: Date().addingTimeInterval(3600))
      precondition(data.pending[0].p == 1)
      data.now = Date().addingTimeInterval(3700)
      precondition(data.pending[0].p == 0)
      data.state.split = true
      precondition(data.pending.count == 4)
      data.query = "parcelas"
      precondition(!data.matches.isEmpty)
      precondition(!data.markdown.contains("cc-"))
      precondition(
        NSFont(name: TypeKit.face, size: 14) != nil && NSFont(name: TypeKit.mono, size: 12) != nil)
      checkRequestQueue()
      checkUsage()
      checkOutcomes()
      checkBoard()
      checkActivities()
      checkLanes()
      print("AIHub OK · \(TypeKit.face) · \(TypeKit.mono)")
      exit(0)
    }
    _store = StateObject(wrappedValue: data)
    #if PREVIEW_CAPTURE
      if capture {
        // Wait for SwiftUI to install a window, even during a cold launch.
        var attempts = 0
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { timer in
          MainActor.assumeIsolated {
            attempts += 1
            guard attempts < 30 else {
              print("Capture failed: no suitable window", NSApp.windows.map { $0.frame.size })
              exit(2)
            }
            guard
              let window = NSApp.windows.first(where: {
                $0.frame.width > 700 && $0.contentView != nil
              })
            else { return }
            if !window.isKeyWindow {
              window.makeKeyAndOrderFront(nil)
              NSApp.activate(ignoringOtherApps: true)
            }
            guard attempts >= 5, let view = window.contentView?.superview,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds)
            else { return }
            timer.invalidate()
            view.cacheDisplay(in: view.bounds, to: rep)
            let composite = NSImage(size: view.bounds.size)
            composite.lockFocus()
            window.effectiveAppearance.performAsCurrentDrawingAppearance {
              NSColor.windowBackgroundColor.setFill()
              view.bounds.fill()
              rep.draw(in: view.bounds)
            }
            composite.unlockFocus()
            guard let rep = NSBitmapImageRep(data: composite.tiffRepresentation!) else { exit(3) }
            try? rep.representation(using: .png, properties: [:])?.write(
              to: URL(fileURLWithPath: CommandLine.arguments.last!))
            exit(0)
          }
        }
      }
    #endif
  }
  var body: some Scene {
    WindowGroup("AIHub", id: "orbit") {
      Group {
        if isLocal { LiveView(library: library) } else { Workspace(library: library, model: store) }
      }
      .environment(\.locale, Locale(identifier: "pt_BR"))
      .preferredColorScheme(
        ProcessInfo.processInfo.environment["ORBIT_CAPTURE_MODE"] == "dark"
          ? .dark
          : ProcessInfo.processInfo.environment["ORBIT_CAPTURE_MODE"] == "light"
            ? .light : mode == 0 ? nil : mode == 1 ? .light : .dark)
    }
    .defaultSize(width: 1160, height: 790)
    .windowResizability(.contentMinSize)
    .commands {
      SidebarCommands()
      CommandMenu("AIHub · Navegação") {
        if isLocal { Button("Início") { library.navigate(4) }.keyboardShortcut("0") }
        if isLocal {
          Button("Disparos") { library.navigate(5) }.keyboardShortcut("5")
          Button("Próximo resultado para revisar") { library.openReview(next: true) }
            .disabled(library.reviewQueue.isEmpty).keyboardShortcut(
              "u", modifiers: [.command, .shift])
          Button("Histórico e privacidade…") { library.showHistory = true }
        }
        ForEach(0..<4, id: \.self) { i in
          Button(isLocal ? ["Conversas", "Salvos", "Projetos", "Resumo"][i] : Store.pages[i]) {
            if isLocal { library.navigate(i) } else { store.go(i) }
          }.keyboardShortcut(
            KeyEquivalent(Character(String(i + 1))), modifiers: .command)
        }
        Divider()
        Button(isLocal ? "Usar demonstração" : "Conectar histórico local…") {
          if isLocal {
            library.stop()
            live = false
          } else {
            library.configure([], library.hidden)
            live = true
            library.settings = true
          }
        }.disabled(isLocal && library.busy)
        if !isLocal {
          Button("Desfazer alteração") { store.undo() }.disabled(store.previous == nil)
            .keyboardShortcut("z", modifiers: [.command, .shift])
          Button("Reiniciar demonstração") {
            store.change { $0 = Changes() }
            store.reportPhase = nil
            store.reportProject = -1
            store.yesterday = false
            store.go(0)
          }
        }
      }
    }
    Settings {
      Form {
        Picker("Aparência", selection: $mode) {
          Text("Sistema").tag(0)
          Text("Clara").tag(1)
          Text("Escura").tag(2)
        }.pickerStyle(.segmented)
        Text(
          isLocal
            ? "O histórico é somente leitura. Em Disparos, enviar uma tarefa executa os agentes na pasta escolhida."
            : "Demonstração com dados fictícios."
        )
        .foregroundStyle(.secondary)
        Divider()
        VStack(alignment: .leading, spacing: 7) {
          Text("O AIHub é gratuito").font(TypeKit.text(16, .semibold))
          Text(
            "O apoio ao desenvolvedor é opcional. Claude Code e Codex usam as cotas e os planos das suas contas."
          ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          CoffeeButton()
        }
      }.padding(24).frame(width: 420)
    }
  }
}

struct Workspace: View {
  @ObservedObject var library: Library
  @AppStorage("orbit.live") var live = false
  @ObservedObject var model: Store
  @AppStorage("appearance") var mode = 0
  @Environment(\.colorScheme) var scheme
  @ViewState var search = false
  @ViewState var sources = false
  var page: Int { model.page ?? 0 }
  var accent: Color { scheme == .dark ? .lilac : .violet }
  let names = ["sun.max", "tray", "folder", "doc.text"]
  var body: some View {
    NavigationSplitView {
      VStack(alignment: .leading, spacing: 4) {
        ForEach(0..<7, id: \.self) { n in
          if n == 4 {
            Text("Projetos").font(TypeKit.text(12, .medium)).foregroundStyle(.secondary).padding(
              .leading, 10
            ).padding(.top, 20).padding(.bottom, 5)
          }
          Button {
            model.go(n)
          } label: {
            HStack(spacing: 10) {
              Image(systemName: n < 4 ? names[n] : model.records[n - 4].symbol).frame(width: 18)
                .foregroundStyle(n < 4 ? accent : model.records[n - 4].color)
              Text(n < 4 ? Store.pages[n] : Store.projects[n - 4])
              Spacer()
              if n == 1 { Text(String(model.pending.count)).foregroundStyle(.secondary) }
            }
            .font(TypeKit.text(14, n == page ? .semibold : .regular))
            .padding(.horizontal, 11).padding(.vertical, 8)
            .background(
              n == page ? accent.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 10)
            )
            .contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(page == n ? .isSelected : [])
        }
        Spacer()
      }
      .padding(10)
      .safeAreaInset(edge: .top) {
        HStack(spacing: 5) {
          Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 32, height: 32)
          Text("AIHub").font(TypeKit.text(23, .semibold)).tracking(-1.2)
          FreeBadge()
          Spacer()
        }.padding(.horizontal, 14).padding(.vertical, 6)
      }
      .safeAreaInset(edge: .bottom) {
        VStack(alignment: .leading, spacing: 10) {
          CoffeeButton()
          Button("Conectar meus chats…") { sources = true }.buttonStyle(.borderedProminent).tint(
            Color.violet)
          Button {
            sources.toggle()
          } label: {
            HStack {
              Text("Fontes simuladas")
              Spacer()
              Image(systemName: "slider.horizontal.3")
            }
          }.buttonStyle(.plain).foregroundStyle(.secondary)
          ForEach(0..<2, id: \.self) { i in
            HStack {
              AgentIcon(provider: i == 0 ? .claude : .codex)
              Text(i == 0 ? "Claude Code" : "Codex")
              Spacer()
              Circle().fill(model.state.offline.contains(i) ? Color.orange : Color.green).frame(
                width: 7, height: 7
              )
              .accessibilityLabel(model.state.offline.contains(i) ? "Indisponível" : "Ativa")
            }
          }
        }.font(TypeKit.text(12)).padding(18)
      }.scrollContentBackground(.hidden).background(Color(nsColor: .windowBackgroundColor))
      .navigationSplitViewColumnWidth(min: 180, ideal: 212, max: 270)
    } detail: {
      ScrollView {
        VStack(alignment: .leading, spacing: 18) {
          if !model.state.offline.isEmpty {
            Button("Dados parciais · Confira as fontes simuladas") { sources = true }
          }
          if !model.query.isEmpty {
            group("Resultados da busca", model.matches, empty: "Nenhuma conversa encontrada.")
          } else {
            switch page {
            case 0: home
            case 1: decisions
            case 3: reports
            default: projects
            }
          }
        }.padding(.horizontal, 28).padding(.vertical, 22).frame(maxWidth: 1120)
      }
      .id(page)
      .background(Color(nsColor: .textBackgroundColor))
      .navigationTitle(page < 4 ? Store.pages[page] : Store.projects[page - 4])
      .navigationSubtitle("Demonstração · 17 dez 2026")
      .searchable(
        text: $model.query, isPresented: $search, placement: .toolbar, prompt: "Buscar conversas"
      )
      .toolbar {
        ToolbarItemGroup {
          Button {
            model.undo()
          } label: {
            Label("Desfazer", systemImage: "arrow.uturn.backward")
          }.help("Desfazer última alteração").disabled(model.previous == nil)
          Button {
            mode = scheme == .dark ? 1 : 2
          } label: {
            Label("Alternar aparência", systemImage: scheme == .dark ? "sun.max" : "moon")
          }.help("Alternar claro e escuro")
          Button {
            sources.toggle()
          } label: {
            Label("Fontes", systemImage: "slider.horizontal.3")
          }.help("Configurar fontes simuladas")

        }
      }
    }
    .tint(accent)
    .frame(minWidth: 830, minHeight: 580)
    .background(Button("Buscar") { search = true }.keyboardShortcut("k").hidden())
    .onChange(of: model.page) { _, _ in
      model.query = ""
      model.tab = 0
      search = false
    }
    .onReceive(Timer.publish(every: 15, on: .main, in: .common).autoconnect()) { model.now = $0 }
    .sheet(item: $model.item) { row in Detail(model: model, r: row) }
    .sheet(isPresented: $model.showReport) { MarkdownPreview(text: model.markdown) }
    .sheet(isPresented: $sources) {
      VStack(alignment: .leading, spacing: 16) {
        Text("Histórico deste Mac").font(TypeKit.text(21, .semibold))
        Text(
          "Importe o histórico local do Claude Code e do Codex. Uma prévia fica salva no Mac. Em Disparos, você pode enviar tarefas aos agentes."
        )
        Button("Conectar as duas fontes") {
          sources = false
          library.usageEnabled = false
          library.configure(Set(Provider.allCases), library.hidden)
          live = true
        }.buttonStyle(.borderedProminent).tint(Color.violet)
        Divider()
        Text("Fontes simuladas").font(.headline)
        Text(
          "Simule uma interrupção para ver como ela afeta as decisões. Nenhum arquivo de conversa real é acessado."
        ).foregroundStyle(.secondary)
        ForEach(0..<2, id: \.self) { i in
          Toggle(
            i == 0 ? "Claude Code" : "Codex",
            isOn: Binding(
              get: { !model.state.offline.contains(i) },
              set: { on in
                model.change { s in if on { s.offline.remove(i) } else { s.offline.insert(i) } }
              })
          ).toggleStyle(.switch)
        }
        HStack {
          Spacer()
          Button("Concluir") { sources = false }.keyboardShortcut(.defaultAction)
        }
      }.padding(24).frame(width: 420)
    }
  }
}

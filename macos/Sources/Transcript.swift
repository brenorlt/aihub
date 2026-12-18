import AppKit
import SwiftUI

struct Transcript: View {
  @ObservedObject var library: Library
  let chat: Conversation
  @ViewState var limit = 45
  @ViewState var resume = false
  @ViewState var filter = ""
  @ViewState var copied = false
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      VStack(alignment: .leading, spacing: 10) {
        HStack {
          AgentIcon(provider: chat.source, size: 24)
          Text(chat.source.name).font(.headline)
          Text("·").foregroundStyle(.secondary)
          Text(chat.updated, format: .dateTime.day().month().year().hour().minute()).font(.caption)
            .foregroundStyle(.secondary)
          Spacer()
          Button {
            library.toggle(chat)
          } label: {
            Image(systemName: library.needsReview(chat) ? "bookmark.fill" : "bookmark")
          }.help(library.needsReview(chat) ? "Remover dos salvos" : "Salvar conversa")
          Menu {
            Button("Copiar ID") { copyText(chat.key) }
            Button("Copiar caminho") { copyText(chat.folder) }
            if chat.folder.hasPrefix("/") && FileManager.default.fileExists(atPath: chat.folder) {
              Button("Mostrar projeto no Finder") {
                NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: chat.folder)])
              }
            }
          } label: {
            Image(systemName: "ellipsis.circle")
          }.menuStyle(.borderlessButton).fixedSize()
        }
        Text(chat.title).font(TypeKit.text(19, .semibold)).lineLimit(3).textSelection(.enabled)
        if !chat.complete {
          Text("Mostrando o fim da conversa. O restante entra em seguida.").font(.caption)
            .foregroundStyle(.secondary)
        }
        Text(shortPath(chat.folder)).font(.custom(TypeKit.mono, size: 11)).foregroundStyle(
          .secondary
        ).lineLimit(1).truncationMode(.middle).help(chat.folder)
        if chat.partial {
          Label(
            "Histórico parcial. Há registros que não puderam ser validados.",
            systemImage: "exclamationmark.triangle"
          ).font(.caption)
        }
        if chat.prompt {
          Text(
            "O último registro contém uma pergunta. Verifique na origem se ainda precisa de resposta."
          ).foregroundStyle(.secondary)
        }
        HStack {
          TextField("Filtrar mensagens", text: $filter).textFieldStyle(.roundedBorder)
          Button("Retomar…") {
            copied = false
            resume = true
          }.disabled(chat.command == nil)
        }
      }.padding(18)
      Divider()
      if chat.messages.isEmpty {
        ContentUnavailableView(
          "Só metadados", systemImage: "text.bubble",
          description: Text(
            "Há um título no índice, mas não encontramos mensagens de texto disponíveis neste Mac.")
        )
      } else {
        messages
      }
    }
    .onAppear {
      if !library.search.isEmpty
        && chat.messages.contains(where: { $0.text.localizedStandardContains(library.search) })
      {
        filter = library.search
      }
    }
    .onChange(of: filter) { _, _ in limit = 45 }
    .sheet(isPresented: $resume) {
      ResumePanel(chat: chat)
    }
  }
  var messages: some View {
    let matched =
      filter.isEmpty
      ? chat.messages : chat.messages.filter { $0.text.localizedStandardContains(filter) }
    return ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 20) {
          if matched.count > limit {
            Button("Mostrar mensagens anteriores (\(matched.count-limit))") { limit += 50 }
          }
          if matched.isEmpty {
            Text("Nenhuma mensagem correspondente.").foregroundStyle(.secondary)
          }
          ForEach(matched.suffix(limit)) { line in
            VStack(alignment: .leading, spacing: 8) {
              HStack {
                if line.user {
                  Image(systemName: "person.crop.circle").foregroundStyle(.secondary)
                } else {
                  AgentIcon(provider: chat.source, size: 19)
                }
                Text(line.user ? "Você" : chat.source.name).font(TypeKit.text(13, .semibold))
                Spacer()
                if let stamp = line.stamp {
                  Text(stamp, format: .dateTime.day().month().hour().minute()).font(.caption)
                    .foregroundStyle(.secondary)
                }
                Button {
                  copyText(line.text)
                } label: {
                  Image(systemName: "doc.on.doc")
                }.buttonStyle(.plain).foregroundStyle(.secondary).help("Copiar mensagem")
              }
              Text(verbatim: line.text).font(TypeKit.text(14)).lineSpacing(3).textSelection(
                .enabled
              ).fixedSize(horizontal: false, vertical: true)
            }
            .padding(13).background(
              line.user ? Color.violet.opacity(0.075) : Color.clear,
              in: RoundedRectangle(cornerRadius: 14))
          }
          Color.clear.frame(height: 1).id("end")
        }.padding(15)
      }.onAppear {
        if matched.count > 3 { DispatchQueue.main.async { proxy.scrollTo("end", anchor: .bottom) } }
      }
      .overlay(alignment: .bottomTrailing) {
        if matched.count > 5 {
          Button {
            proxy.scrollTo("end")
          } label: {
            Image(systemName: "arrow.down")
          }.help("Última mensagem").padding()
        }
      }
    }
  }
}

struct ResumePanel: View {
  let chat: Conversation
  @Environment(\.dismiss) var dismiss
  @ViewState var copied = false
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack {
        AgentIcon(provider: chat.source, size: 32)
        Text("Retomar no " + chat.source.name).font(TypeKit.text(21, .semibold))
      }
      Text(
        "Confira a pasta e o ID. Cole o comando no Terminal para continuar usando a conta local da ferramenta. A sessão precisa estar disponível no CLI."
      )
      Text(chat.command ?? chat.key).font(.custom(TypeKit.mono, size: 13)).textSelection(.enabled)
        .padding(14).surface()
      HStack {
        Button("Fechar") { dismiss() }.keyboardShortcut(.cancelAction)
        if let terminal = NSWorkspace.shared.urlForApplication(
          withBundleIdentifier: "com.apple.Terminal")
        {
          Button("Copiar e abrir Terminal") {
            copyText(chat.command ?? chat.key)
            copied = true
            NSWorkspace.shared.openApplication(
              at: terminal, configuration: .init(), completionHandler: nil)
          }
        }
        Spacer()
        Button(copied ? "Copiado" : "Copiar comando") {
          copyText(chat.command ?? chat.key)
          copied = true
        }.keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 495)
  }
}

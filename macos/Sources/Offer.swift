import SwiftUI

struct OrbitOffer: Decodable {
  let code: String
  let png: Data

  static let current: OrbitOffer? = {
    guard let file = Bundle.main.url(forResource: "Pix", withExtension: "json"),
      let data = try? Data(contentsOf: file)
    else { return nil }
    return try? JSONDecoder().decode(OrbitOffer.self, from: data)
  }()
}

struct FreeBadge: View {
  @Environment(\.colorScheme) private var scheme
  var body: some View {
    Text("Grátis").font(TypeKit.text(11, .semibold)).fixedSize()
      .padding(.horizontal, 7).padding(.vertical, 3)
      .foregroundStyle(SessionOutcome.Tone.good.ink(scheme))
      .background(SessionOutcome.Tone.good.wash(scheme), in: Capsule())
      .help("Todos os recursos do AIHub são gratuitos")
  }
}

struct CoffeeButton: View {
  @ViewState private var showing = false
  var body: some View {
    Button {
      showing = true
    } label: {
      Label("Pagar um café", systemImage: "cup.and.saucer").font(TypeKit.text(13, .medium))
        .fixedSize().padding(.vertical, 4).contentShape(Rectangle())
    }
    .buttonStyle(.link)
    .help("Apoio voluntário ao desenvolvedor")
    .popover(isPresented: $showing) {
      CoffeePanel(offer: OrbitOffer.current)
    }
  }
}

struct CoffeePanel: View {
  let offer: OrbitOffer?
  @Environment(\.dismiss) private var dismiss
  @ViewState private var copied = false
  @ViewState private var manualCopy = false

  var body: some View {
    VStack(spacing: 12) {
      Label("Pagar um café", systemImage: "cup.and.saucer")
        .font(TypeKit.text(20, .semibold))
      Text("O AIHub é gratuito. Se quiser apoiar o projeto, você escolhe o valor pelo Pix.")
        .fixedSize(horizontal: false, vertical: true)
      if let offer, let qr = NSImage(data: offer.png) {
        Image(nsImage: qr).interpolation(.none).resizable().scaledToFit()
          .frame(width: 204, height: 204)
          .clipShape(RoundedRectangle(cornerRadius: 12))
          .accessibilityLabel("QR Code Pix de valor livre")
        Text(
          "No app do banco, escaneie o QR Code ou cole o código. Digite o valor e confira o destinatário antes de confirmar."
        )
        .foregroundStyle(.primary.opacity(0.76)).fixedSize(horizontal: false, vertical: true)
        if manualCopy {
          Text(offer.code).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
        }
        Button {
          NSPasteboard.general.clearContents()
          copied = NSPasteboard.general.setString(offer.code, forType: .string)
          manualCopy = !copied
        } label: {
          Label(
            copied ? "Código copiado" : "Copiar código Pix",
            systemImage: copied ? "checkmark" : "doc.on.doc")
        }
        .buttonStyle(.borderedProminent).tint(Color.violet).controlSize(.large)
        .task(id: copied) {
          guard copied else { return }
          try? await Task.sleep(for: .seconds(3))
          if !Task.isCancelled { copied = false }
        }
      } else {
        Text("O Pix ainda não está disponível. Obrigado pelo interesse!")
          .foregroundStyle(.primary.opacity(0.76)).fixedSize(horizontal: false, vertical: true)
      }
      Button("Fechar") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(.plain)
        .foregroundStyle(.tint)
    }.font(TypeKit.text(14)).multilineTextAlignment(.center).padding(20).frame(width: 340)
  }
}

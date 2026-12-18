import AppKit
import SwiftUI

struct Detail: View {
  @ObservedObject var model: Store
  let r: Record
  @ViewState var copied = ""
  @ViewState var goal = ""
  @ViewState var session: Record?
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack {
        Label(r.project, systemImage: r.symbol)
        Spacer()
        Button("Fechar") { model.item = nil }.keyboardShortcut(.cancelAction)
      }
      ScrollView {
        VStack(alignment: .leading, spacing: 15) {
          Text(r.question).font(TypeKit.text(24, .semibold))
          if model.sources(r).count == 2 {
            Text(
              "Uma decisão desbloqueia duas tarefas. Os dois agentes aguardam a mesma regra de frete."
            ).foregroundStyle(.secondary)
          }
          ForEach(model.sources(r)) { x in
            VStack(alignment: .leading, spacing: 10) {
              HStack {
                AgentIcon(provider: x.a == 0 ? .claude : .codex)
                Text(x.agent).bold()
                Spacer()
                Text(x.t).foregroundStyle(.secondary)
              }
              Text(x.quote).textSelection(.enabled)
              DisclosureGroup(
                "Ver sessão simulada · " + x.task,
                isExpanded: Binding(
                  get: { session?.i == x.i },
                  set: {
                    session = $0 ? x : nil
                    goal = model.goal(x)
                  })
              ) {
                VStack(alignment: .leading, spacing: 10) {
                  Text(x.file + " · " + x.id).font(.custom(TypeKit.mono, size: 12)).textSelection(
                    .enabled)
                  Button(copied == x.id ? "Referência copiada" : "Copiar referência") {
                    copyText(x.id)
                    copied = x.id
                  }
                  HStack {
                    TextField("Objetivo", text: $goal)
                    Button("Salvar objetivo") {
                      model.change { $0.goals[x.i] = goal }
                      session = nil
                    }.disabled(goal.trimmingCharacters(in: .whitespaces).isEmpty)
                  }
                }.padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
              }
            }.padding(15).surface()
          }
          if let detail = r.detail {
            Label(r.status ?? "Verificação", systemImage: r.statusSymbol).bold()
            Text(detail).font(.custom(TypeKit.mono, size: 13)).textSelection(.enabled)
            if let child = r.child { Text("Subagente · " + child).foregroundStyle(.secondary) }
          }
          Text("Próximo passo").font(TypeKit.text(15, .semibold))
          Text(r.next)
          if r.age != nil && model.bucket(r) == 0 {
            Button(model.state.urgent.contains(r.i) ? "Remover urgência" : "Marcar como urgente") {
              let ids = model.sources(r).map(\.i)
              let pinned = model.state.urgent.contains(r.i)
              model.change {
                if pinned { $0.urgent.subtract(ids) } else { $0.urgent.formUnion(ids) }
              }
              model.item = nil
            }
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      if r.age != nil {
        Divider()
        HStack {
          if model.sources(r).count == 2 {
            Button("Separar pedidos") {
              model.change { $0.split = true }
              model.item = nil
            }
          }
          Spacer()
          if model.bucket(r) == 0 {
            Menu("Adiar") {
              Button("Uma hora") { model.handle(r, until: Date().addingTimeInterval(3600)) }
              Button("Amanhã às 9h") { model.handle(r, until: tomorrow()) }
            }.fixedSize()
          }
          if model.bucket(r) == 1 { Button("Reativar") { model.handle(r) } }
          Button(model.bucket(r) == 2 ? "Reabrir" : "Marcar como tratada") {
            model.handle(r, done: model.bucket(r) != 2)
          }.buttonStyle(.borderedProminent).tint(Color.violet)
        }.disabled(model.state.offline.contains(r.a))
      }
    }.font(TypeKit.text(14)).padding(24).frame(width: 560, height: 520)
  }
}
func copyText(_ text: String) {
  NSPasteboard.general.clearContents()
  NSPasteboard.general.setString(text, forType: .string)
}

import SwiftUI

/// shim 목록(토글)과 선택한 shim의 설정을 보여준다.
struct SettingsView: View {
    @Environment(ShimRegistry.self) private var registry
    @State private var selection: String?

    var body: some View {
        NavigationSplitView {
            List(selection: $selection) {
                ForEach(registry.shims, id: \.id) { shim in
                    HStack {
                        Label(shim.name, systemImage: shim.systemImage)
                        Spacer()
                        Toggle(shim.name, isOn: registry.binding(for: shim))
                            .labelsHidden()
                            .toggleStyle(.switch)
                            .controlSize(.mini)
                    }
                    .tag(shim.id)
                }
            }
            .navigationSplitViewColumnWidth(min: 200, ideal: 220)
        } detail: {
            if let shim = registry.shims.first(where: { $0.id == selection }) {
                ShimDetailView(shim: shim)
            } else {
                Text("왼쪽에서 shim을 선택하세요")
                    .foregroundStyle(.secondary)
            }
        }
        .frame(minWidth: 600, minHeight: 360)
        .onAppear {
            if selection == nil { selection = registry.shims.first?.id }
        }
    }
}

private struct ShimDetailView: View {
    @Environment(ShimRegistry.self) private var registry
    let shim: any Shim

    var body: some View {
        Form {
            Section {
                Toggle("사용", isOn: registry.binding(for: shim))
                Text(shim.summary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } header: {
                Label(shim.name, systemImage: shim.systemImage)
            }
            Section("설정") {
                shim.makeSettingsView()
            }
            .disabled(!registry.isEnabled(shim))
        }
        .formStyle(.grouped)
    }
}

import SwiftUI
import Combine

struct PermissionsPage: View {
    @State private var granted: [PermissionKind: Bool] = [:]
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        Form {
            Section {
                ForEach(PermissionKind.allCases) { kind in
                    HStack(alignment: .top) {
                        Image(systemName: granted[kind] == true ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .foregroundStyle(granted[kind] == true ? .green : .red)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(kind.title).bold()
                                Text(granted[kind] == true ? "許可済み" : "未許可")
                                    .settingsNote().foregroundStyle(.secondary)
                            }
                            Text(kind.purpose).settingsNote().foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("システム設定を開く") {
                            Permissions.request(kind)
                            Permissions.openSettings(kind)
                        }
                    }
                }
            } footer: {
                Text("許可がない機能だけが止まり、ほかの機能は動き続けます。アプリを作り直すと許可が外れることがあります。その場合は一覧から ClipKeeper を一度消して、もう一度オンにしてください。")
                    .settingsNote().foregroundStyle(.secondary)
            }
        }
        .onAppear(perform: refresh)
        .onReceive(timer) { _ in refresh() }
    }

    private func refresh() {
        for kind in PermissionKind.allCases { granted[kind] = Permissions.isGranted(kind) }
    }
}

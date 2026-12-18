import SwiftUI
import AppKit

/// Gemini の API キーの作り方と、何のために使うかの説明。設定画面から小さな窓（シート）で開く。
enum GeminiKeyLinks {
    static let aiStudio = URL(string: "https://aistudio.google.com/api-keys")!
    static let cloudProject = URL(string: "https://console.cloud.google.com/projectcreate")!
}

struct GeminiKeyGuide: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.settingsTextSize) private var size

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Gemini の API キーについて").font(.system(size: size.body + 4, weight: .semibold))
                Spacer()
                Button("閉じる") { dismiss() }.keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section("何のために使うか", symbol: "function") {
                        para("数式の画像を LaTeX に直すとき、Google の Gemini に読ませるために使います。使うのは「研究向け」の「数式を読む方法」で「Gemini API」を選んだときだけです。")
                        bullet("⌃⌘S で範囲を選び、⌥ を押しながら離したとき（画面の数式をコピー）")
                        bullet("パネルで履歴の画像を選び、数式の形で貼るキー（初期値は ⌃J と ⌃U）を押したとき")
                        para("この Mac の中だけで読む方法（画像処理と学習済みモデル）は、TeX で組んだ形の整った式は正しく読めますが、込み入った式や小さい文字はよく読み間違えます。試した結果は次のとおりです。")
                        bullet("むずかしい式 40 問: この Mac の中だけでは 18 問、Gemini では 40 問とも正しく読めた")
                        bullet("1 式にかかる時間: この Mac では 0.1 秒ほど、Gemini では 1〜7 秒ほど")
                        para("キーを入れなくても、このアプリのほかの機能はすべて使えます。")
                    }
                    section("送るものと送らないもの", symbol: "arrow.up.arrow.down") {
                        bullet("送るのは、読ませる数式の画像 1 枚だけです（送り先は Google の generativelanguage.googleapis.com）。")
                        bullet("履歴、スニペット、ほかのコピーの中身は送りません。")
                        bullet("キーを入れただけでは何も送りません。上の操作をしたときだけ送ります。")
                    }
                    section("作る前に", symbol: "checklist") {
                        bullet("18 歳以上の個人の Google アカウント（Gmail）を使ってください。18 歳未満のアカウントでは Google AI Studio を使えません。")
                        bullet("大学や会社のアカウントでは、管理者が止めていて作れないことがあります。そのときは個人のアカウントで作ってください。")
                        bullet("クレジットカードの登録はいりません。")
                    }
                    section("作り方", symbol: "list.number") {
                        step(1, "下の「Google AI Studio を開く」を押し、Google アカウントでログインします。")
                        step(2, "初めてのときは利用規約の画面が出ます。同意すると、キーが 1 つ自動で作られます。")
                        step(3, "一覧にキーがないときは、右上の「API キーを作成」（英語の画面では Create API key）を押し、次の画面で「キーを作成」を押します。")
                        step(4, "一覧のキーの横にあるコピーのボタンを押して、キーの文字をコピーします。")
                        step(5, "この設定画面に戻り、「API キー」の欄に貼り付けて「キーを保存」を押します。「使えるモデルを調べる」を押して、使えるモデルの数が出れば、キーは正しく入っています。")
                        HStack {
                            Button { NSWorkspace.shared.open(GeminiKeyLinks.aiStudio) } label: {
                                Label("Google AI Studio を開く", systemImage: "arrow.up.right.square")
                            }
                            .buttonStyle(.borderedProminent)
                            Text("aistudio.google.com/api-keys").settingsNote().foregroundStyle(.secondary)
                        }
                        .padding(.top, 4)
                    }
                    section("うまくいかないとき", symbol: "wrench.and.screwdriver") {
                        trouble("「API キーを作成」が押せない", "大学や会社のアカウントでログインしているかもしれません。右上のアイコンから個人のアカウントに切り替えてください。")
                        trouble("「プロジェクトの作成に失敗しました」と出る", "先に Google Cloud コンソールでプロジェクトを 1 つ作ります（名前は何でもよく、料金はかかりません）。そのあと AI Studio に戻って「API キーを作成」を押し、作ったプロジェクトを選んで「キーを作成」を押します。一覧に出ないときは「インポート」から選びます。")
                        Button { NSWorkspace.shared.open(GeminiKeyLinks.cloudProject) } label: {
                            Label("Google Cloud コンソールでプロジェクトを作る", systemImage: "arrow.up.right.square")
                        }
                        .padding(.leading, 18)
                        trouble("年齢の確認を求められる", "Google アカウントの生年月日を確かめ、年齢の確認を済ませてください。")
                        trouble("「429」や「回数の上限」と出る", "無料枠の回数を使い切っています。このアプリは別のモデルに替えて読み直し、それでも読めなければこの Mac の中で読みます。時間をおくと、また使えます。")
                        trouble("しばらく使っていなかったキーが使えない", "長く使われないキーは止められることがあります。新しいキーを作って入れ直してください。")
                        trouble("「混雑」や「503」と出る", "Google 側が混んでいます。このアプリは数秒待って送り直し、それでも読めなければ別のモデルに替えます。")
                    }
                    section("料金とデータの扱い", symbol: "yensign.circle") {
                        bullet("支払い方法を登録しなければ、料金はかかりません。無料枠は 1 日に使える回数が決まっています（Flash-Lite でおよそ 500 回、Flash でおよそ 20 回という情報があります）。今日使った回数は設定画面に出ます。")
                        bullet("無料で使っている間は、送った画像が Google のサービスの改善に使われ、人が見ることがあります。未発表の論文、査読中の原稿、秘密の資料の数式には使わないでください。そのような式は「この Mac の学習済みモデル」で読んでください。")
                    }
                    section("キーの扱い", symbol: "key") {
                        bullet("キーはパスワードと同じです。人に教えたり、画面共有で見せたりしないでください。")
                        bullet("キーはこの Mac のキーチェーンにだけ保存します。ほかの Mac には同期せず、設定の書き出しにも含めません。")
                        bullet("送るときも、キーは Google の API にだけ渡し、URL には入れません。このアプリの作者を含め、ほかのところへは送りません。")
                        bullet("漏れたかもしれないときは、AI Studio でそのキーを消し、新しいキーを作ってください。この画面の「キーを消す」で、Mac からも消せます。")
                    }
                }
                .padding(20)
            }
        }
        .frame(width: 600, height: 620)
    }

    // MARK: - 部品

    private func section<C: View>(_ title: LocalizedStringKey, symbol: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol)
                .font(.system(size: size.body + 1, weight: .semibold))
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func para(_ text: LocalizedStringKey) -> some View {
        Text(text).fixedSize(horizontal: false, vertical: true)
    }

    private func bullet(_ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("•").foregroundStyle(.secondary)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func step(_ n: Int, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(n)")
                .font(.system(size: size.note, weight: .bold).monospacedDigit())
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.accentColor))
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func trouble(_ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).fontWeight(.semibold)
            Text(text).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.leading, 18)
    }
}

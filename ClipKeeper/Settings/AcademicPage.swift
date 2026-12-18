import SwiftUI
import UniformTypeIdentifiers
import ClipKeeperCore

/// 研究向けの整形（PDF、数式、BibTeX、句読点と単位）。
struct AcademicPage: View {
    @ObservedObject var store: SettingsStore
    @State private var bibCount: Int?
    @State private var showKeyGuide = false
    @State private var geminiKey = SecretStore.get(SecretStore.geminiAccount) ?? ""
    @State private var geminiModels: [String] = []
    @State private var geminiMessage: String?

    private var keys: KeyBindings { store.settings.keyBindings }

    var body: some View {
        Form {
            Section("パネルで変換して貼る") {
                ForEach([ActionID.pasteLaTeX, .pasteUnicode, .pasteBibTeX, .pasteBibFromDOI, .pastePDFRepaired, .pastePunctuation, .pasteUnits, .pasteCite, .pasteRaw, .pasteMarkdownLink, .pasteImageText], id: \.self) { a in
                    LabeledContent(a.title, value: keys[a]?.displayString ?? String(localized: "なし"))
                }
                Text("履歴は変えずに、変換した文を貼ります。キーは「キー操作」のページで変えられます。すべて Mac の中だけで処理します。")
                    .settingsNote().foregroundStyle(.secondary)
            }

            Section("コピーしたときの自動整形") {
                Toggle("コピーした文を自動で整える", isOn: $store.settings.academic.autoFormatOnCopy)
                Group {
                    Toggle("PDF や文献のアプリ、ブラウザからのコピーだけ", isOn: $store.settings.academic.autoFormatOnlyFromPDFApps)
                    Toggle("PDF の改行と行末のハイフンを直す", isOn: $store.settings.academic.autoPDFRepair)
                    Toggle("全角の英数字と記号を半角にする", isOn: $store.settings.academic.autoWidth)
                    Toggle("句読点をそろえる", isOn: $store.settings.academic.autoPunctuation)
                }
                .disabled(!store.settings.academic.autoFormatOnCopy)
                Text("整えた文でクリップボードを差し替えます。元の文は履歴に残り、パネルで \(keys[.pasteRaw]?.displayString ?? "") を押すと貼れます。")
                    .settingsNote().foregroundStyle(.secondary)
            }

            Section("画面の範囲から読む") {
                Toggle("画面から読み取った文字（⌃⌘S）も、PDF の改行を直す処理に通す", isOn: $store.settings.academic.repairScreenText)
                Text("⌃⌘S で範囲を選んで離すとき、何も押さなければ文字、⇧ を押していれば画像、⌥ を押していれば数式としてコピーします。")
                    .settingsNote().foregroundStyle(.secondary)
                Picker("数式をコピーする形", selection: $store.settings.academic.formulaOutput) {
                    Text("LaTeX（\\frac{a}{b} など）").tag(FormulaOutput.latex)
                    Text("記号の文字（κ、σ² など）").tag(FormulaOutput.unicode)
                }
                Picker("LaTeX を囲む記号", selection: $store.settings.academic.formulaDelimiter) {
                    Text("囲まない").tag(FormulaDelimiter.none)
                    Text("$ … $").tag(FormulaDelimiter.inline)
                    Text("\\[ … \\]").tag(FormulaDelimiter.display)
                }
                Picker("数式を読む方法", selection: $store.settings.academic.formulaEngine) {
                    Text("この Mac の画像処理（通信しない）").tag(FormulaEngine.local)
                    Text("この Mac の学習済みモデル（通信しない）").tag(FormulaEngine.localModel)
                    Text("Gemini API（画像を Google に送る）").tag(FormulaEngine.gemini)
                }
                if store.settings.academic.formulaEngine == .localModel {
                    if FormulaModel.isInstalled {
                        Text("画像処理では自信をもって読めない式だけを、学習済みモデルで読みます（1式およそ 0.1 秒、初回は読み込みに数秒）。このモデルは pix2tex（LaTeX-OCR、MIT ライセンス）を Core ML に変換したものです。")
                            .settingsNote().foregroundStyle(.secondary)
                    } else {
                        Text("学習済みモデルが入っていません。画像処理で読みます。入れ方は docs/ACADEMIC.md を見てください。")
                            .settingsNote().foregroundStyle(.secondary)
                    }
                    Button("モデルの置き場所を Finder で開く") {
                        try? FileManager.default.createDirectory(at: FormulaModel.directory, withIntermediateDirectories: true)
                        NSWorkspace.shared.open(FormulaModel.directory)
                    }
                }
                if store.settings.academic.formulaEngine == .gemini {
                    geminiSection
                } else {
                    HStack {
                        Text("込み入った式は「Gemini API」のほうが正しく読めます（API キーが必要）。")
                            .settingsNote().foregroundStyle(.secondary)
                        Button("詳しく") { showKeyGuide = true }.buttonStyle(.link).settingsNote()
                    }
                }
                Text("「画像処理」での数式の読み取りは、学習済みモデルを使わず、画像処理と字形の見本合わせで行います。TeX で組んだ数式（Latin Modern）に強く、手書きや込み入った式は苦手です。もう一方の形は履歴に残り、\(keys[.pasteRaw]?.displayString ?? "") で貼れます。パネルで履歴の画像を選んで \(keys[.pasteLaTeX]?.displayString ?? "") か \(keys[.pasteUnicode]?.displayString ?? "") を押すと、画像の中の数式を読んで貼ります（ほかの道具で撮った数式の画像にも使えます）。")
                    .settingsNote().foregroundStyle(.secondary)
            }

            Section("貼り付けるアプリごとの数式の形") {
                Text("読み取った数式を貼るとき（パネルから貼るときと、⌃⌘S でコピーするとき）は、貼り付けるアプリに合わせて、LaTeX にするか記号の文字にするかを選びます。一覧にないアプリでは、上の「数式をコピーする形」を使います。")
                    .settingsNote().foregroundStyle(.secondary)
                ForEach($store.settings.academic.formulaAppRules) { $rule in
                    HStack {
                        Text(rule.name)
                        Spacer()
                        Picker("", selection: $rule.output) {
                            Text("LaTeX").tag(FormulaOutput.latex)
                            Text("記号の文字").tag(FormulaOutput.unicode)
                        }
                        .labelsHidden().fixedSize()
                        Button {
                            store.settings.academic.formulaAppRules.removeAll { $0.bundleID == rule.bundleID }
                        } label: { Image(systemName: "minus.circle") }
                        .buttonStyle(.borderless)
                        .help("一覧から外す")
                    }
                }
                HStack {
                    Menu("動いているアプリから足す") {
                        ForEach(formulaCandidateApps(), id: \.bundleID) { app in
                            Button(app.name) { addFormulaRule(bundleID: app.bundleID, name: app.name) }
                        }
                    }
                    .fixedSize()
                    Button("アプリのファイルから足す…") { addFormulaRuleFromFile() }
                    Spacer()
                    Button("初期の一覧に戻す") { store.settings.academic.formulaAppRules = FormulaAppRule.defaults }
                }
            }

            Section("句読点と単位") {
                Picker("句読点", selection: $store.settings.academic.punctuationStyle) {
                    Text("、。").tag(Typography.PunctuationStyle.touten)
                    Text("，．").tag(Typography.PunctuationStyle.commaPeriod)
                    Text("，。").tag(Typography.PunctuationStyle.commaMaru)
                }
                Picker("数値と単位", selection: $store.settings.academic.unitStyle) {
                    Text("10 mm").tag(Typography.UnitStyle.space)
                    Text("10\\,\\mathrm{mm}").tag(Typography.UnitStyle.latex)
                    Text("\\qty{10}{mm}（siunitx）").tag(Typography.UnitStyle.siunitx)
                }
            }

            Section("BibTeX") {
                TextField("引用キーの形", text: $store.settings.academic.bib.keyPattern)
                Text("[auth] 筆頭著者の姓、[Auth] 先頭を大文字、[year] 年、[title] 題名の最初の語、[Title]、[shorttitle] 題名の最初の3語")
                    .settingsNote().foregroundStyle(.secondary)
                Toggle("引用キーを作り直す", isOn: $store.settings.academic.bib.regenerateKey)
                TextField("消す項目（, で区切る）", text: Binding(
                    get: { store.settings.academic.bib.removeFields.joined(separator: ", ") },
                    set: { store.settings.academic.bib.removeFields = $0.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty } }))
                HStack {
                    LabeledContent("引用キーを探す .bib", value: store.settings.academic.bibFile.isEmpty ? String(localized: "未設定") : store.settings.academic.bibFile)
                    Button("選ぶ…", action: chooseBib)
                    if !store.settings.academic.bibFile.isEmpty {
                        Button("外す") { store.settings.academic.bibFile = "" }
                    }
                }
                if let bibCount { Text("\(bibCount) 件の文献を読みました").settingsNote().foregroundStyle(.secondary) }
                TextField("引用の命令", text: $store.settings.academic.citeCommand)
                Text("本文の「Vaswani et al. (2017)」のような文を選んで \(keys[.pasteCite]?.displayString ?? "") を押すと、.bib から合う文献を探して \\\(store.settings.academic.citeCommand){key} を貼ります。")
                    .settingsNote().foregroundStyle(.secondary)
            }
            ResetPageButton { store.settings.academic = AcademicSettings() }
        }
        .sheet(isPresented: $showKeyGuide) {
            GeminiKeyGuide()
                .font(.system(size: store.settings.general.settingsTextSize.body))
                .environment(\.settingsTextSize, store.settings.general.settingsTextSize)
        }
        .onAppear(perform: countBib)
        .onChange(of: store.settings.academic.bibFile) { countBib() }
    }

    @ViewBuilder private var geminiSection: some View {
        Text("Gemini を使うには、Google の API キー（無料で作れます）が必要です。数式の画像を Google に送って読ませるために使います。")
            .settingsNote().foregroundStyle(.secondary)
        HStack {
            Button { NSWorkspace.shared.open(GeminiKeyLinks.aiStudio) } label: {
                Label("Google AI Studio でキーを作る", systemImage: "arrow.up.right.square")
            }
            Button { showKeyGuide = true } label: {
                Label("API キーについて詳しく", systemImage: "questionmark.circle")
            }
        }
        SecureField("API キー", text: $geminiKey)
            .onSubmit(saveKey)
        HStack {
            Button("キーを保存", action: saveKey)
            Button("使えるモデルを調べる", action: fetchModels).disabled(geminiKey.isEmpty)
            Button("キーを消す") { geminiKey = ""; saveKey() }
        }
        if geminiModels.isEmpty {
            TextField("モデル", text: $store.settings.academic.geminiModel)
        } else {
            Picker("モデル", selection: $store.settings.academic.geminiModel) {
                ForEach(geminiModels, id: \.self) { Text($0).tag($0) }
            }
        }
        if let geminiMessage { Text(geminiMessage).settingsNote() }
        LabeledContent("今日使った回数", value: String(localized: "\(GeminiUsage.today) 回"))
        Text("この方法では、選んだ範囲の画像が Google に送られます。未発表の論文や秘密の資料には使わないでください。入れたキーはこの Mac のキーチェーンにだけ保存し、設定の書き出しには含めません。無料枠は1日の回数が限られています（Flash でおよそ 20 回、Flash-Lite でおよそ 500 回という情報があります）。混雑や回数の上限、通信の失敗で読めないときは、待って送り直すか別のモデルに替え、それでも読めなければこの Mac の中で読みます。")
            .settingsNote().foregroundStyle(.secondary)
    }

    private func saveKey() {
        let trimmed = geminiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        geminiMessage = SecretStore.set(trimmed, for: SecretStore.geminiAccount)
            ? (trimmed.isEmpty ? String(localized: "キーを消しました") : String(localized: "キーをキーチェーンに保存しました"))
            : String(localized: "キーを保存できませんでした")
    }

    private func fetchModels() {
        saveKey()
        let key = geminiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        geminiMessage = String(localized: "調べています…")
        Task { @MainActor in
            do {
                let list = try await GeminiFormula.listModels(apiKey: key)
                geminiModels = list
                if !list.contains(store.settings.academic.geminiModel), let first = list.first(where: { $0.contains("flash") }) ?? list.first {
                    store.settings.academic.geminiModel = first
                }
                geminiMessage = String(localized: "\(list.count) 個のモデルが使えます")
            } catch {
                geminiMessage = String(localized: "調べられませんでした: \(String(describing: error))")
            }
        }
    }

    private func chooseBib() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bib") ?? .plainText, .plainText]
        panel.allowsOtherFileTypes = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        var path = url.path
        if path.hasPrefix(home) { path = "~" + path.dropFirst(home.count) }
        store.settings.academic.bibFile = path
    }

    private func countBib() {
        bibCount = CitationLibrary.shared.entries(for: store.settings.academic)?.count
    }

    private func formulaCandidateApps() -> [(bundleID: String, name: String)] {
        let existing = Set(store.settings.academic.formulaAppRules.map(\.bundleID))
        return NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { app -> (bundleID: String, name: String)? in
                guard let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier, !existing.contains(id) else { return nil }
                return (id, app.localizedName ?? id)
            }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private func addFormulaRule(bundleID: String, name: String) {
        guard !store.settings.academic.formulaAppRules.contains(where: { $0.bundleID == bundleID }) else { return }
        // 足したアプリは、今の初期の形と逆の形にしておく（同じなら足す意味がないので）
        let output: FormulaOutput = store.settings.academic.formulaOutput == .latex ? .unicode : .latex
        store.settings.academic.formulaAppRules.append(FormulaAppRule(bundleID: bundleID, name: name, output: output))
    }

    private func addFormulaRuleFromFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier else { continue }
            addFormulaRule(bundleID: id, name: FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: ""))
        }
    }
}

import SwiftUI
import ClipKeeperCore

struct ColorEditorPane: View {
    let original: ColorParser.RGBA
    let actions: EditorActions
    @State private var hueShift = 0.0
    @State private var lightness = 0.0
    @State private var alpha: Double
    @State private var format: ColorFormat

    init(original: ColorParser.RGBA, format: ColorFormat, actions: EditorActions) {
        self.original = original
        self.actions = actions
        _alpha = State(initialValue: original.a)
        _format = State(initialValue: format)
    }

    private var color: ColorParser.RGBA { original.adjusted(hueShift: hueShift, lightnessShift: lightness, alpha: alpha) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 16) {
                VStack {
                    swatch(original).frame(width: 90, height: 90)
                    Text("元の色").font(.caption).foregroundStyle(.secondary)
                }
                Image(systemName: "arrow.right").foregroundStyle(.secondary)
                VStack {
                    swatch(color).frame(width: 90, height: 90)
                    Text("調整後").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(16)
            Form {
                LabeledContent("色合い") {
                    HStack { Slider(value: $hueShift, in: -180...180); Text("\(Int(hueShift))°").monospacedDigit().frame(width: 44) }
                }
                LabeledContent("明るさ") {
                    HStack { Slider(value: $lightness, in: -0.5...0.5); Text("\(Int(lightness * 100))").monospacedDigit().frame(width: 44) }
                }
                LabeledContent("透明度") {
                    HStack { Slider(value: $alpha, in: 0...1); Text("\(Int(alpha * 100))%").monospacedDigit().frame(width: 44) }
                }
                Picker("形式", selection: $format) {
                    Text("HEX").tag(ColorFormat.hex)
                    Text("RGB").tag(ColorFormat.rgb)
                    Text("HSL").tag(ColorFormat.hsl)
                    Text("OKLCH").tag(ColorFormat.oklch)
                }
                .pickerStyle(.segmented)
                ForEach(ColorFormat.allCases, id: \.self) { f in
                    LabeledContent(f.rawValue.uppercased()) {
                        Text(color.formatted(f)).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                            .foregroundStyle(f == format ? .primary : .secondary)
                    }
                }
                Button("元に戻す") { hueShift = 0; lightness = 0; alpha = original.a }
            }
            .formStyle(.grouped)
            EditorButtons(actions: actions, output: { .text(color.formatted(format)) })
        }
        .frame(minWidth: 480, minHeight: 520)
    }

    private func swatch(_ c: ColorParser.RGBA) -> some View {
        RoundedRectangle(cornerRadius: 8)
            .fill(Color(.sRGB, red: c.r, green: c.g, blue: c.b, opacity: c.a))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(.secondary.opacity(0.4)))
    }
}

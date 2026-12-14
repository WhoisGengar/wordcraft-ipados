import SwiftUI
import UIKit

enum Ink {
    // Each column progresses from a base color through five paper tints or shades.
    static let classic = [
        "FFFFFF 000000 E7E6E6 44546A 4472C4 ED7D31 A5A5A5 FFC000 5B9BD5 70AD47",
        "F2F2F2 7F7F7F D0CECE D6DCE4 D9E2F3 FCE4D6 EDEDED FFF2CC DEEBF7 E2EFDA",
        "D9D9D9 595959 AEAAAA ADB9CA B4C6E7 F8CBAD DBDBDB FFE699 BDD7EE C6E0B4",
        "BFBFBF 404040 757171 8497B0 8EA9DB F4B183 C9C9C9 FFD966 9DC3E6 A9D18E",
        "A6A6A6 262626 3B3838 333F50 2F5597 C65911 7B7B7B BF9000 2E75B6 548235",
        "808080 0D0D0D 171717 222A35 203864 833C0C 525252 806000 1F4E79 385723"
    ].flatMap { $0.split(separator: " ").map(String.init) }
    static let modern = [
        "FFFFFF 000000 E8E8E8 0E2841 156082 E97132 196B24 0F9ED5 A02B93 4EA72E",
        "F2F2F2 7F7F7F D1D1D1 BCCFE2 C0E6F5 FBE3D6 C1F0C8 CAEDFB F2CEEF D9F2D0",
        "D9D9D9 595959 AEAEAE 8EACC9 83CCEB F7C7AC 84E291 94DCF8 E49EDD B5E6A2",
        "BFBFBF 404040 747474 507CA6 45B3E1 F3AB83 47D45A 60CBF3 D86DCD 8ED973",
        "A6A6A6 262626 3A3A3A 0B1E31 104862 BE5014 13511B 0B769F 78206E 3A7D22",
        "808080 0D0D0D 171717 071421 0A3041 7E350D 0C3512 074F6A 501549 275317"
    ].flatMap { $0.split(separator: " ").map(String.init) }
    static let standard = ["C00000","FF0000","FFC000","FFFF00","92D050","00B050","00B0F0","0070C0","002060","7030A0"]

    static func parse(_ raw: String) -> String? {
        var code = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if code.hasPrefix("#") { code.removeFirst() }
        guard code.count == 6, code.allSatisfy({ $0.isHexDigit }), UInt32(code, radix: 16) != nil else { return nil }
        return code
    }

    static func ui(_ raw: String) -> UIColor {
        let n = UInt32(raw, radix: 16) ?? 0
        return UIColor(red: CGFloat(n >> 16 & 255) / 255, green: CGFloat(n >> 8 & 255) / 255,
                       blue: CGFloat(n & 255) / 255, alpha: 1)
    }

    static func hex(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0
        guard color.getRed(&r, green: &g, blue: &b, alpha: nil) else { return "000000" }
        return [r,g,b].map { String(format: "%02X", Int((max(0, min(1, $0)) * 255).rounded())) }.joined()
    }
}

struct PaletteButton: View {
    let controls: EditingControls
    let marker: Bool
    @State private var show = false
    @AppStorage("wordcraft.ink.text") private var textInk = "000000"
    @AppStorage("wordcraft.ink.mark") private var markInk = "FFFF00"
    @State private var range: NSRange?
    var body: some View {
        let title: LocalizedStringKey = marker ? "Highlight" : "Font color"
        Button {
            range = controls.view?.selectedRange
            show = true
        } label: {
            VStack(spacing: 2) {
                Image(systemName: marker ? "highlighter" : "textformat").font(.body.bold())
                RoundedRectangle(cornerRadius: 2).fill(Color(uiColor: Ink.ui(marker ? markInk : textInk)))
                    .frame(width: 23, height: 5).overlay(RoundedRectangle(cornerRadius: 2).stroke(.gray.opacity(0.5)))
            }.frame(width: 44, height: 44).contentShape(Rectangle())
        }.help(Text(title)).accessibilityLabel(Text(title))
        .popover(isPresented: $show) {
            InkPalette(marker: marker, code: marker ? markInk : textInk) { value in
                show = false
                if let range, let view = controls.view, NSMaxRange(range) <= view.textStorage.length {
                    view.selectedRange = range
                }
                if marker {
                    if let value { markInk = value }
                    controls.highlight(value.map(Ink.ui) ?? .clear)
                } else {
                    textInk = value ?? "000000"
                    controls.setColor(Ink.ui(textInk))
                }
            }
            .frame(idealWidth: 416, idealHeight: 456)
        }
    }
}

extension Ink {
    static let fern = "4F7942"
    // Eight consistent hue columns. Keep earlier document values unquantized.
    static let palette = [
        "FFFFFF FDE7EA FFE8D6 FFF5CC E2EFDA D4F4ED DEEBF7 F1E5FA",
        "E7E6E6 F8BCC5 F8CBAD FFE699 C6E0B4 99E3D8 BDD7EE E0BFF4",
        "BFBFBF F28B96 F4B183 FFD966 A9D18E 58CDBF 9DC3E6 C79AEF",
        "999999 FF5353 FF943D FFFF00 92D050 17BBA7 5B9BD5 AE67DE",
        "737373 FF0000 ED7D31 FFC000 00B050 009688 0070C0 A02B93",
        "595959 C00000 C65911 BF9000 4F7942 007568 156082 7030A0",
        "333333 940C34 984807 806000 385723 00574F 164678 501549",
        "000000 580E22 673109 52400A 183A1C 073C36 002060 301744"
    ].flatMap { $0.split(separator: " ").map(String.init) }

    static func luminance(_ code: String) -> Double {
        let rgb = UInt32(code, radix: 16) ?? 0
        func channel(_ shift: Int) -> Double {
            let c = Double((rgb >> shift) & 255) / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return channel(16) * 0.2126 + channel(8) * 0.7152 + channel(0) * 0.0722
    }

    static func foreground(on code: String) -> UIColor {
        luminance(code) > 0.179 ? .black : .white
    }

    static func label(_ index: Int) -> String {
        if index == 0 { return String(localized: "White") }
        if index == 56 { return String(localized: "Black") }
        if palette[index] == fern { return String(localized: "Fern green") }
        let families = [String(localized: "Gray"),String(localized: "Red"),String(localized: "Orange"),
                        String(localized: "Yellow"),String(localized: "Green"),String(localized: "Teal"),
                        String(localized: "Blue"),String(localized: "Purple")]
        return families[index % 8] + " · " + String(index / 8 + 1)
    }
}

struct SwatchGrid: View {
    let code: String
    let pick: (String) -> Void

    var body: some View {
        let selection = Ink.parse(code)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(minimum: 20), spacing: 2), count: 8), spacing: 2) {
            ForEach(Ink.palette.indices, id: \.self) { i in
                let hex = Ink.palette[i]
                let selected = selection == hex
                Button { pick(hex) } label: {
                    RoundedRectangle(cornerRadius: 7)
                        .fill(Color(uiColor: Ink.ui(hex)))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(.gray.opacity(0.65), lineWidth: 0.75))
                        .overlay {
                            if selected {
                                Image(systemName: "checkmark").font(.body.bold())
                                    .foregroundStyle(Color(uiColor: Ink.foreground(on: hex)))
                            }
                        }.padding(2).frame(height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: Ink.label(i)))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .help(Text(verbatim: Ink.label(i)))
            }
        }
    }
}

struct InkPalette: View {
    let marker: Bool
    let code: String
    let apply: (String?) -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(marker ? LocalizedStringKey("Highlight") : LocalizedStringKey("Font color")).font(.headline)
                    Spacer()
                    Button { apply(nil) } label: {
                        Text(marker ? LocalizedStringKey("No highlight") : LocalizedStringKey("Automatic"))
                    }.frame(minHeight: 44)
                }
                SwatchGrid(code: code) { apply($0) }
            }.padding(16).frame(maxWidth: 432)
        }
    }
}

struct SwatchButton: View {
    let title: LocalizedStringKey
    let code: String
    let pick: (String) -> Void
    @State private var show = false

    var body: some View {
        Button { show = true } label: {
            HStack {
                Text(title)
                Spacer()
                RoundedRectangle(cornerRadius: 7).fill(Color(uiColor: Ink.ui(code)))
                    .frame(width: 42, height: 26)
                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(.gray.opacity(0.6)))
                Image(systemName: "chevron.down").font(.caption)
            }.frame(minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityValue(Text(verbatim: Ink.palette.firstIndex(of: code).map(Ink.label) ?? code))
        .popover(isPresented: $show) {
            ScrollView {
                VStack(spacing: 12) {
                    Text(title).font(.headline)
                    SwatchGrid(code: code) { hex in
                        pick(hex)
                        show = false
                    }
                }.padding().frame(maxWidth: 432)
            }.frame(idealWidth: 416, idealHeight: 444)
        }
    }
}

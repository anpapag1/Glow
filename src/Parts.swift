// The colours and the small pieces that the settings pages are put together from.
import AppKit
import SwiftUI

enum Skin {
    static let back = Color(red: 0.063, green: 0.067, blue: 0.090)
    static let card = Color.white.opacity(0.055)
    static let line = Color.white.opacity(0.09)
    static let accent = Color(red: 0.45, green: 0.50, blue: 1.0)
}

extension View {
    /// A line of news at the top of a page.
    func newsBox(_ colour: Color = Skin.card) -> some View { padding(12).background(colour, in: RoundedRectangle(cornerRadius: 10, style: .continuous)) }
}

struct Panel<Rows: View>: View {
    @ViewBuilder let rows: () -> Rows
    var body: some View {
        VStack(spacing: 0, content: rows)
            .padding(.horizontal, 16)
            .background(Skin.card, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Skin.line))
    }
}

struct PanelLine: View { var body: some View { Divider().overlay(Skin.line) } }

/// A title with something to set beside it.
struct PanelRow<Control: View>: View {
    let title: String
    @ViewBuilder let control: Control
    var body: some View { HStack(spacing: 10) { Text(title); Spacer(); control }.font(.system(size: 13)).frame(height: 44) }
}

struct SwitchRow: View {
    let title: String, note: String
    @Binding var on: Bool
    var warn = false
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                Text(note).font(.system(size: 11)).foregroundStyle(warn ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
            }
            Spacer()
            Toggle(title, isOn: $on).toggleStyle(.switch).controlSize(.mini).labelsHidden().tint(Skin.accent)
        }
        .frame(minHeight: 54)
    }
}

/// Something that isn't there yet, with a button to add it.
struct OfferRow: View {
    let title: String, note: String
    var symbol: String?
    let full: Bool, add: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            if let symbol { Image(systemName: symbol).font(.system(size: 14)).foregroundStyle(Skin.accent).frame(width: 22) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                Text(note).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            Button(t("Προσθήκη", "Add"), action: add).controlSize(.small).disabled(full).accessibilityLabel(t("Προσθήκη: \(title)", "Add \(title)"))
        }
        .frame(height: 50)
    }
}

func copyText(_ s: String) { NSPasteboard.general.clearContents(); NSPasteboard.general.setString(s, forType: .string) }

/// Copies, and says so for a moment.
struct CopyLink: View {
    let title: String, text: String
    @State private var done = false
    var body: some View {
        Button { copyText(text); done = true; DispatchQueue.main.asyncAfter(deadline: .now() + 2) { done = false } } label: { Text(done ? t("Αντιγράφηκε", "Copied") : title).font(.system(size: 11)) }
            .buttonStyle(.link)
    }
}

/// Says how much, and goes back to 100% when clicked.
struct Percent: View {
    @Binding var value: Double
    var body: some View {
        Button { value = 1 } label: { Text("\(Int((value * 100).rounded()))%").monospacedDigit().frame(width: 46, alignment: .trailing).contentShape(Rectangle()) }
            .buttonStyle(.plain).foregroundStyle(.secondary).help(t("Κλικ για 100%", "Click for 100%")).accessibilityHint(t("Επαναφορά στο 100%", "Back to 100%"))
    }
}

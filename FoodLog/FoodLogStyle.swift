import SwiftUI

// Paired semantic colors keep the journal legible in both appearances.
enum FoodLogStyle {
    static let action = Color(red: 0.141, green: 0.329, blue: 0.251)
    static let forest = color(light: 0x245440, dark: 0xA6D7BB)
    static let page = color(light: 0xF2F5F3, dark: 0x121C17)
    static let paper = color(light: 0xFFFFFF, dark: 0x1D2A23)
    static let sage = color(light: 0xE2EBE5, dark: 0x2C4134)
    static let ink = color(light: 0x20352C, dark: 0xE8F1EB)
    static let ochre = color(light: 0x87501D, dark: 0xF1C488)
    static let pending = color(light: 0xF7EEDC, dark: 0x3F3321)

    private static func color(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: Double((hex >> 16) & 255) / 255,
                           green: Double((hex >> 8) & 255) / 255,
                           blue: Double(hex & 255) / 255, alpha: 1)
        })
    }
}

struct JournalBadge: View {
    let title: String
    let systemImage: String
    var pending = false
    var body: some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.medium))
            .foregroundStyle(pending ? FoodLogStyle.ochre : FoodLogStyle.forest)
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(pending ? FoodLogStyle.pending : FoodLogStyle.sage, in: RoundedRectangle(cornerRadius: 8))
    }
}

struct JournalEmptyView: View {
    let title: String
    let message: String
    let systemImage: String
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Image(systemName: systemImage)
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(FoodLogStyle.forest)
                .frame(width: 72, height: 72)
                .background(FoodLogStyle.sage, in: RoundedRectangle(cornerRadius: 24))
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold)).foregroundStyle(FoodLogStyle.ink)
            Text(message).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(24).background(FoodLogStyle.paper, in: RoundedRectangle(cornerRadius: 24))
    }
}

struct JournalSectionHeading: View {
    let title: String
    let detail: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.headline).foregroundStyle(FoodLogStyle.ink)
            Spacer()
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }.padding(.top, 8)
    }
}

extension View {
    func journalForm() -> some View {
        scrollContentBackground(.hidden)
            .background(FoodLogStyle.page)
            .listRowBackground(FoodLogStyle.paper)
    }
    func journalCard() -> some View {
        padding(20).frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLogStyle.paper, in: RoundedRectangle(cornerRadius: 22))
    }
}

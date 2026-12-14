import SwiftUI

// Paired semantic colors keep the journal legible in both appearances.
enum FoodLogStyle {
    // Bright palette: off-white page, pure white cards with a soft shadow, fresh green primary, warm coral accent.
    static let action = color(light: 0x2E7D4F, dark: 0x3E9A65)
    static let forest = color(light: 0x2E7D4F, dark: 0x8FD3A8)
    /// Warm coral for visit badges, the main "방문 기록" CTA and map highlights.
    static let accent = color(light: 0xE86A33, dark: 0xF08A5D)
    static let page = color(light: 0xF9F9F7, dark: 0x121411)
    static let paper = color(light: 0xF1F3EF, dark: 0x1A1C19)
    static let card = color(light: 0xFFFFFF, dark: 0x1E211D)
    static let dock = color(light: 0x1F2E1E, dark: 0x1F2E1E)
    static let sage = color(light: 0xE3F1E8, dark: 0x2C5A3E)
    static let border = forest.opacity(0.09)
    static let ink = color(light: 0x26241E, dark: 0xE3E3DD)
    static let ochre = color(light: 0x80500F, dark: 0xF1C488)
    static let pending = color(light: 0xFBF0D9, dark: 0x3F3321)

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
                .foregroundStyle(FoodLogStyle.accent)
                .frame(width: 72, height: 72)
                .background(FoodLogStyle.accent.opacity(0.12), in: Circle())
                .accessibilityHidden(true)
            Text(title).font(.title3.weight(.semibold)).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
            Text(message).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .editorialCard(padding: 24)
    }
}

struct JournalSectionHeading: View {
    let title: String
    let detail: String
    @Environment(\.dynamicTypeSize) private var textSize
    var body: some View {
        let layout = textSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline))
        layout {
            Text(title).font(.headline).fontDesign(.serif).foregroundStyle(FoodLogStyle.ink)
            if !textSize.isAccessibilitySize { Spacer() }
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
    /// Every list-style row in the app is a pure white card on the off-white page.
    func journalCard() -> some View { editorialCard(padding: 20) }
}

struct JournalSearchField: View {
    let placeholder: String
    @Binding var text: String
    var identifier: String? = nil
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(placeholder, text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityIdentifier(identifier ?? placeholder)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 32, height: 32)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("검색어 지우기")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
        .background(FoodLogStyle.card, in: RoundedRectangle(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(FoodLogStyle.border, lineWidth: 1) }
        .shadow(color: .black.opacity(0.04), radius: 6, y: 2)
    }
}

struct JournalChip: View {
    let title: String
    let selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(selected ? .semibold : .medium))
                .foregroundStyle(selected ? .white : FoodLogStyle.ink)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(selected ? FoodLogStyle.action : FoodLogStyle.card, in: Capsule())
                .overlay {
                    if !selected { Capsule().strokeBorder(FoodLogStyle.sage, lineWidth: 1) }
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}


// Editorial Journal building blocks: white card with a hairline olive border and serif section titles.
struct EditorialSectionTitle: View {
    let title: String
    var accessibilityTitle: String? = nil
    var body: some View {
        Text(title)
            .font(.title3.weight(.semibold)).fontDesign(.serif)
            .foregroundStyle(FoodLogStyle.ink)
            .padding(.top, 10)
            .accessibilityLabel(accessibilityTitle ?? title)
            .accessibilityAddTraits(.isHeader)
    }
}

struct EditorialTag: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.caption.weight(.medium))
            .foregroundStyle(FoodLogStyle.forest)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(FoodLogStyle.sage, in: Capsule())
    }
}

extension View {
    func editorialCard(padding: CGFloat = 18) -> some View {
        self.padding(padding).frame(maxWidth: .infinity, alignment: .leading)
            .background(FoodLogStyle.card, in: RoundedRectangle(cornerRadius: 20))
            .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(FoodLogStyle.border, lineWidth: 1) }
            .shadow(color: .black.opacity(0.06), radius: 10, y: 3)
    }
}


// MARK: - Brand page kit (replaces system List/Form chrome)

/// Off-white scrolling page with a centered reading column.
struct BrandPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) { content }
                .frame(maxWidth: 720).padding(.horizontal, 20).padding(.vertical, 16)
                .frame(maxWidth: .infinity)
        }
        .background(FoodLogStyle.page)
    }
}

/// White card with an optional serif title and footnote.
struct BrandCard<Content: View>: View {
    var title: String? = nil
    var footer: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { EditorialSectionTitle(title: title).padding(.top, -10) }
            VStack(alignment: .leading, spacing: 12) { content }.editorialCard()
            if let footer {
                Text(footer).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Label/value line used inside brand cards instead of `LabeledContent`.
struct BrandRow: View {
    let label: String
    var systemImage: String? = nil
    let value: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            if let systemImage { Label(label, systemImage: systemImage) } else { Text(label) }
            Spacer(minLength: 12)
            Text(value).foregroundStyle(FoodLogStyle.ink).multilineTextAlignment(.trailing)
        }
        .font(.subheadline).foregroundStyle(.secondary)
        .accessibilityElement(children: .combine)
    }
}

struct BrandButtonStyle: ButtonStyle {
    enum Kind { case primary, accent, secondary, destructive }
    var kind: Kind = .primary
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        let (fg, bg): (Color, Color) = switch kind {
        case .primary: (.white, FoodLogStyle.action)
        case .accent: (.white, FoodLogStyle.accent)
        case .secondary: (FoodLogStyle.forest, FoodLogStyle.sage)
        case .destructive: (.red, Color.red.opacity(0.08))
        }
        configuration.label
            .font(.headline)
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(bg, in: RoundedRectangle(cornerRadius: 14))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
    }
}

import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit
import ExpressiveUI

/// Material 3 Expressive colour roles mapped onto a single Untis+ accent.
/// Provides full M3E colour semantics for expressive components below the theme.
enum UntisExpressiveTheme {
    static func accent(_ color: Color) -> ExpressiveColors {
        ExpressiveColors(
            // Core brand roles
            primary: color,
            onPrimary: .white,
            primaryContainer: color.opacity(0.28),
            onPrimaryContainer: color.opacity(0.88),

            // Surface hierarchy (M3E elevated surfaces)
            surface: Color(uiColor: .systemBackground),
            onSurface: Color(uiColor: .label),
            surfaceContainerLow: color.opacity(0.08),
            surfaceContainer: color.opacity(0.12),
            surfaceContainerHigh: color.opacity(0.16),
            surfaceContainerHighest: color.opacity(0.22),
            onSurfaceVariant: Color(uiColor: .secondaryLabel),

            // Outlines & dividers
            outline: color.opacity(0.48),
            outlineVariant: color.opacity(0.28),

            // Secondary / tertiary for expressive accents
            secondaryContainer: color.opacity(0.14),
            onSecondaryContainer: color.opacity(0.88),
            tertiaryContainer: color.opacity(0.18),
            onTertiaryContainer: color.opacity(0.88),

            // Error / inverse / shadow
            error: Color(uiColor: .systemRed),
            onError: .white,
            inverseSurface: Color(uiColor: .label),
            inverseOnSurface: Color(uiColor: .systemBackground),
            inversePrimary: color.opacity(0.6),
            shadow: Color(uiColor: .systemBackground)
        )
    }

    /// Alarm Live Activity: red, matching the alarm alert UI.
    static let alarm = accent(Color(uiColor: .systemRed))

    /// Lesson Live Activity: blue, matching the schedule.
    static let lesson = accent(Color(uiColor: .systemBlue))

    /// Widget neutral (system) theme for widgets using custom colors.
    static let neutral = ExpressiveColors(
        primary: Color(uiColor: .label),
        onPrimary: .white,
        primaryContainer: Color(uiColor: .systemGray5),
        onPrimaryContainer: Color(uiColor: .label),
        surface: Color(uiColor: .systemBackground),
        onSurface: Color(uiColor: .label),
        surfaceContainerLow: Color(uiColor: .systemGray6),
        surfaceContainer: Color(uiColor: .secondarySystemBackground),
        surfaceContainerHigh: Color(uiColor: .tertiarySystemBackground),
        surfaceContainerHighest: Color(uiColor: .systemGray5),
        onSurfaceVariant: Color(uiColor: .secondaryLabel),
        outline: Color(uiColor: .separator),
        outlineVariant: Color(uiColor: .systemGray4),
        secondaryContainer: Color(uiColor: .systemGray5),
        onSecondaryContainer: Color(uiColor: .label),
        tertiaryContainer: Color(uiColor: .systemGray4),
        onTertiaryContainer: Color(uiCode: .label)
    )
}

func untisWidgetValue(_ key: String, accountId: String? = nil) -> String? {
    let defaults = UserDefaults(suiteName: "group.com.ninocss.untisplus") ?? UserDefaults.standard
    let active = accountId ?? defaults.string(forKey: "widget_active_account") ?? "active"
    if let scoped = defaults.string(forKey: "widget.\(active).\(key)") {
        return scoped
    }
    // A widget explicitly bound to another account must not fall back to the
    // active account's legacy payload while its first refresh is pending.
    if accountId != nil {
        return nil
    }
    return defaults.string(forKey: key)
}

/// Flutter publishes this catalog through HomeWidget whenever the in-app
/// language changes. WidgetKit can therefore render app-language fallbacks
/// even while the Flutter engine is not running.
func untisWidgetCopy(_ key: String, fallback: String) -> String {
    let defaults = UserDefaults(suiteName: "group.com.ninocss.untisplus") ?? UserDefaults.standard
    guard let raw = defaults.string(forKey: "widget_native_copy"),
          let data = raw.data(using: .utf8),
          let values = try? JSONSerialization.jsonObject(with: data) as? [String: String],
          let value = values[key], !value.isEmpty
    else { return fallback }
    return value
}

func untisWidgetURL(accountId: String) -> URL {
    var components = URLComponents()
    components.scheme = "untisplus"
    components.host = "widget"
    if !accountId.isEmpty {
        components.queryItems = [URLQueryItem(name: "account", value: accountId)]
    }
    return components.url ?? URL(string: "untisplus://widget")!
}

/// M3E status chip with expressive rounded shape and tonal container.
struct UntisStatusChip: View {
    let text: String
    let variant: Variant
    @Environment(\.expressiveColors) private var colors

    enum Variant {
        case tonal, outlined, elevated
    }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(backgroundShape)
    }

    private var backgroundShape: some View {
        Capsule()
            .fill(backgroundColor)
            .overlay { variant == .outlined ? Capsule().stroke(colors.outline, lineWidth: 1) : nil }
            .shadow(color: variant == .elevated ? Color.black.opacity(0.12) : .clear, radius: 4, y: 2)
    }

    private var backgroundColor: Color {
        switch variant {
        case .tonal: colors.primaryContainer
        case .outlined: .clear
        case .elevated: colors.surfaceContainerHigh
        }
    }

    private var foregroundColor: Color {
        switch variant {
        case .tonal: colors.onPrimaryContainer
        case .outlined: colors.primary
        case .elevated: colors.onSurface
        }
    }
}

/// M3E expressive lesson card – generously rounded, elevated surface, typographic hierarchy.
struct UntisLessonCard: View {
    let title: String
    let subtitle: String
    let timeRemaining: String?
    let status: String?
    let accent: Color
    @Environment(\.expressiveColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(colors.onSurface)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if let status {
                    UntisStatusChip(text: status, variant: .tonal)
                }
            }

            Text(subtitle)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(colors.onSurfaceVariant)
                .lineLimit(2)

            if let timeRemaining, !timeRemaining.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "clock.fill")
                        .font(.caption2)
                    Text(timeRemaining)
                        .font(.caption.monospacedDigit().weight(.semibold))
                }
                .foregroundStyle(accent)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(accent.opacity(0.14)))
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(colors.surfaceContainer)
                .shadow(color: Color.black.opacity(0.08), radius: 12, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(colors.outlineVariant, lineWidth: 0.5)
        )
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisAccountOptions: DynamicOptionsProvider {
    func results() async throws -> [String] {
        let defaults = UserDefaults(suiteName: "group.com.ninocss.untisplus") ?? UserDefaults.standard
        guard let raw = defaults.string(forKey: "widget_accounts"),
              let data = raw.data(using: .utf8),
              let values = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return values.compactMap { item in
            guard let id = item["id"] as? String, !id.isEmpty else { return nil }
            let label = (item["label"] as? String) ?? "Untis+"
            return "\(id)|\(label)"
        }
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisAccountIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "widget.account.title"
    static var description = IntentDescription("Wähle das Untis+-Konto für dieses Widget.")
    @Parameter(title: "widget.account.parameter", optionsProvider: UntisAccountOptions()) var account: String?

    init() {}
}

@available(iOSApplicationExtension 17.0, *)
func untisAccountId(_ selection: String?) -> String? {
    selection?.split(separator: "|", maxSplits: 1).first.map(String.init)
}

struct UntisLessonEntry: TimelineEntry {
    let date: Date
    let accountId: String
    let accountLabel: String
    let currentLesson: String
    let nextLesson: String
    let timeRemaining: String
    let status: String
    let dailySchedule: String
}

struct UntisLessonProvider: TimelineProvider {
    func placeholder(in context: Context) -> UntisLessonEntry {
        UntisLessonEntry(
            date: Date(),
            accountId: "",
            accountLabel: "Untis+",
            currentLesson: untisWidgetCopy("fallbackCurrent", fallback: "Freistunde"),
            nextLesson: untisWidgetCopy("fallbackNext", fallback: "Heute keine weitere Stunde"),
            timeRemaining: "",
            status: "",
            dailySchedule: ""
        )
    }

    func getSnapshot(in context: Context, completion: @escaping (UntisLessonEntry) -> Void) {
        let entry = loadEntry()
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UntisLessonEntry>) -> Void) {
        let entry = loadEntry()
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }

    func loadEntry(accountId: String? = nil) -> UntisLessonEntry {
        return UntisLessonEntry(
            date: Date(),
            accountId: accountId ?? "",
            accountLabel: untisWidgetValue("account_label", accountId: accountId) ?? "Untis+",
            currentLesson: untisWidgetValue("current_lesson", accountId: accountId) ?? untisWidgetCopy("fallbackCurrent", fallback: "Freistunde"),
            nextLesson: untisWidgetValue("next_lesson", accountId: accountId) ?? untisWidgetCopy("fallbackNext", fallback: "Heute keine weitere Stunde"),
            timeRemaining: untisWidgetValue("time_remaining", accountId: accountId) ?? "",
            status: untisWidgetValue("status", accountId: accountId) ?? "",
            dailySchedule: untisWidgetValue("daily_schedule", accountId: accountId) ?? ""
        )
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisAccountLessonProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> UntisLessonEntry { UntisLessonProvider().placeholder(in: context) }
    func snapshot(for configuration: UntisAccountIntent, in context: Context) async -> UntisLessonEntry {
        UntisLessonProvider().loadEntry(accountId: untisAccountId(configuration.account))
    }
    func timeline(for configuration: UntisAccountIntent, in context: Context) async -> Timeline<UntisLessonEntry> {
        let entry = UntisLessonProvider().loadEntry(accountId: untisAccountId(configuration.account))
        let update = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
        return Timeline(entries: [entry], policy: .after(update))
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisCurrentLessonWidget: Widget {
    let kind: String = "UntisWidget"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: UntisAccountIntent.self, provider: UntisAccountLessonProvider()) { entry in
            UntisCurrentLessonView(entry: entry)
        }
        .configurationDisplayName(LocalizedStringKey("widget.current.name"))
        .description(LocalizedStringKey("widget.current.description"))
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisCurrentLessonView: View {
    var entry: UntisLessonEntry
    @Environment(\.expressiveColors) private var colors

    var body: some View {
        UntisLessonCard(
            title: entry.currentLesson,
            subtitle: entry.nextLesson,
            timeRemaining: entry.timeRemaining.isEmpty ? nil : entry.timeRemaining,
            status: entry.status.isEmpty ? nil : entry.status,
            accent: colors.primary
        )
        .expressiveColors(UntisExpressiveTheme.lesson)
        .containerBackground(for: .widget) { colors.surface }
        .widgetURL(untisWidgetURL(accountId: entry.accountId))
    }
}

struct UntisSummaryEntry: TimelineEntry {
    let date: Date
    let accountId: String
    let title: String
    let body: String
    let accountLabel: String
    let status: String
}

struct UntisStaticSummaryProvider: TimelineProvider {
    let title: String
    let field: String
    func placeholder(in context: Context) -> UntisSummaryEntry { load() }
    func getSnapshot(in context: Context, completion: @escaping (UntisSummaryEntry) -> Void) { completion(load()) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<UntisSummaryEntry>) -> Void) {
        completion(Timeline(entries: [load()], policy: .after(Calendar.current.date(byAdding: .minute, value: 30, to: Date())!)))
    }
    func load(accountId: String? = nil) -> UntisSummaryEntry {
        UntisSummaryEntry(
            date: Date(),
            accountId: accountId ?? "",
            title: title,
            body: untisWidgetValue(field, accountId: accountId) ?? untisWidgetCopy("fallbackRefreshing", fallback: "Wird aktualisiert …"),
            accountLabel: untisWidgetValue("account_label", accountId: accountId) ?? "Untis+",
            status: untisWidgetValue("status", accountId: accountId) ?? ""
        )
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisAccountSummaryProvider: AppIntentTimelineProvider {
    let title: String
    let field: String
    func placeholder(in context: Context) -> UntisSummaryEntry { UntisStaticSummaryProvider(title: title, field: field).load() }
    func snapshot(for configuration: UntisAccountIntent, in context: Context) async -> UntisSummaryEntry {
        UntisStaticSummaryProvider(title: title, field: field).load(accountId: untisAccountId(configuration.account))
    }
    func timeline(for configuration: UntisAccountIntent, in context: Context) async -> Timeline<UntisSummaryEntry> {
        let entry = UntisStaticSummaryProvider(title: title, field: field).load(accountId: untisAccountId(configuration.account))
        return Timeline(entries: [entry], policy: .after(Calendar.current.date(byAdding: .minute, value: 30, to: Date())!))
    }
}

/// M3E summary card for homework / notifications – expressive typography, tonal container.
struct UntisSummaryCard: View {
    let title: String
    let body: String
    let accent: Color
    let status: String?
    @Environment(\.expressiveColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                Text(title.uppercased())
                    .font(.caption.weight(.bold))
                    .foregroundStyle(accent)
                    .kerning(0.5)
                Spacer(minLength: 8)
                if let status {
                    UntisStatusChip(text: status, variant: .outlined)
                }
            }

            Text(body)
                .font(.title3.weight(.medium))
                .foregroundStyle(colors.onSurface)
                .lineLimit(3)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(colors.surfaceContainer)
                .shadow(color: Color.black.opacity(0.08), radius: 12, x: 0, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .stroke(colors.outlineVariant, lineWidth: 0.5)
        )
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisSummaryView: View {
    let entry: UntisSummaryEntry
    @Environment(\.expressiveColors) private var colors

    var body: some View {
        UntisSummaryCard(
            title: entry.title,
            body: entry.body,
            accent: colors.primary,
            status: entry.status.isEmpty ? nil : entry.status
        )
        .expressiveColors(UntisExpressiveTheme.lesson)
        .containerBackground(for: .widget) { colors.surface }
        .widgetURL(untisWidgetURL(accountId: entry.accountId))
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisHomeworkWidget: Widget {
    let kind = "UntisWidgetHomework"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: UntisAccountIntent.self, provider: UntisAccountSummaryProvider(title: untisWidgetCopy("titleHomework", fallback: "AUFGABEN"), field: "homework_summary")) { UntisSummaryView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.homework.name"))
            .description(LocalizedStringKey("widget.homework.description"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisNotificationsWidget: Widget {
    let kind = "UntisWidgetNotifications"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: UntisAccountIntent.self, provider: UntisAccountSummaryProvider(title: untisWidgetCopy("titleNotices", fallback: "MITTEILUNGEN"), field: "notification_summary")) { UntisSummaryView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.notices.name"))
            .description(LocalizedStringKey("widget.notices.description"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisWidgetProfileOptions: DynamicOptionsProvider {
    func results() async throws -> [String] {
        let defaults = UserDefaults(suiteName: "group.com.ninocss.untisplus") ?? UserDefaults.standard
        guard let raw = defaults.string(forKey: "widget_configurations_v1"),
              let data = raw.data(using: .utf8),
              let profiles = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
        return profiles.compactMap { profile in
            guard let id = profile["id"] as? String, !id.isEmpty else { return nil }
            return "\(id)|\((profile["name"] as? String) ?? "Widget")"
        }
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisWidgetProfileIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "widget.profile.title"
    @Parameter(title: "widget.profile.parameter", optionsProvider: UntisWidgetProfileOptions()) var profile: String?
    init() {}
}

struct UntisCustomEntry: TimelineEntry {
    let date: Date
    let accountId: String
    let blocks: [String]
    let values: [String: String]
    let background: Int
    let accent: Int
    let text: Int
    let opacity, radius, scale: Double
    let icons: Bool
}

func untisCustomColor(_ raw: Int, opacity: Double = 1) -> Color {
    let value = UInt32(truncatingIfNeeded: raw)
    return Color(red: Double((value >> 16) & 0xff) / 255, green: Double((value >> 8) & 0xff) / 255, blue: Double(value & 0xff) / 255, opacity: opacity)
}

func untisCustomEntry(profile: String?) -> UntisCustomEntry {
    let defaults = UserDefaults(suiteName: "group.com.ninocss.untisplus") ?? UserDefaults.standard
    let selected = profile?.split(separator: "|", maxSplits: 1).first.map(String.init)
    let profiles: [[String: Any]] = {
        guard let raw = defaults.string(forKey: "widget_configurations_v1"), let data = raw.data(using: .utf8) else { return [] }
        return (try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
    }()
    let item = profiles.first { ($0["id"] as? String) == selected } ?? [:]
    let account = item["accountId"] as? String
    let fields = ["current_lesson", "next_lesson", "daily_schedule", "homework_summary", "exam_summary", "notification_summary", "account_label", "status"]
    var values: [String: String] = [:]
    for field in fields { values[field] = untisWidgetValue(field, accountId: account) ?? "" }
    return UntisCustomEntry(
        date: Date(), accountId: account ?? "", blocks: (item["blocks"] as? [String]) ?? ["current", "next", "status"], values: values,
        background: item["backgroundColor"] as? Int ?? Int(0xFF171C25), accent: item["accentColor"] as? Int ?? Int(0xFF8AB4F8), text: item["textColor"] as? Int ?? Int(0xFFF7F9FF),
        opacity: item["opacity"] as? Double ?? 0.94, radius: item["cornerRadius"] as? Double ?? 24, scale: item["textScale"] as? Double ?? 1, icons: item["showIcons"] as? Bool ?? true)
}

@available(iOSApplicationExtension 17.0, *)
struct UntisCustomProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> UntisCustomEntry { untisCustomEntry(profile: nil) }
    func snapshot(for configuration: UntisWidgetProfileIntent, in context: Context) async -> UntisCustomEntry { untisCustomEntry(profile: configuration.profile) }
    func timeline(for configuration: UntisWidgetProfileIntent, in context: Context) async -> Timeline<UntisCustomEntry> {
        Timeline(entries: [untisCustomEntry(profile: configuration.profile)], policy: .after(Calendar.current.date(byAdding: .minute, value: 15, to: Date())!))
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisCustomWidget: Widget {
    let kind = "UntisWidgetCustom"
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: UntisWidgetProfileIntent.self, provider: UntisCustomProvider()) { UntisCustomView(entry: $0) }
            .configurationDisplayName(LocalizedStringKey("widget.custom.name"))
            .description(LocalizedStringKey("widget.custom.description"))
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .systemExtraLarge])
    }
}

/// M3E custom widget with expressive cards and generously rounded containers.
@available(iOSApplicationExtension 17.0, *)
struct UntisCustomView: View {
    let entry: UntisCustomEntry
    @Environment(\.expressiveColors) private var colors

    func value(_ block: String) -> String {
        let keys = ["current": "current_lesson", "next": "next_lesson", "schedule": "daily_schedule",
                    "homework": "homework_summary", "exams": "exam_summary",
                    "notices": "notification_summary", "account": "account_label", "status": "status"]
        return entry.values[keys[block] ?? "status"] ?? ""
    }

    func icon(_ block: String) -> String {
        ["current": "play.circle.fill", "next": "forward.fill", "schedule": "list.bullet.rectangle",
         "homework": "checklist", "exams": "calendar", "notices": "bell.badge",
         "account": "person.circle.fill", "status": "clock.fill"][block] ?? "square.grid.2x2.fill"
    }

    var accentColor: Color { untisCustomColor(entry.accent) }
    var backgroundColor: Color { untisCustomColor(entry.background, opacity: entry.opacity) }
    var textColor: Color { untisCustomColor(entry.text) }

    var body: some View {
        ZStack {
            // M3E surface with subtle elevation
            RoundedRectangle(cornerRadius: max(entry.radius, 24), style: .continuous)
                .fill(backgroundColor)
                .overlay {
                    RoundedRectangle(cornerRadius: max(entry.radius, 24), style: .continuous)
                        .stroke(accentColor.opacity(0.3), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.15), radius: 16, x: 0, y: 8)

            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(entry.blocks.prefix(4).enumerated()), id: \.offset) { idx, block in
                    let text = value(block)
                    if !text.isEmpty {
                        M3ECustomBlock(
                            icon: icon(block),
                            text: text,
                            isPrimary: block == "current",
                            accentColor: accentColor,
                            textColor: textColor,
                            scale: entry.scale,
                            showIcon: entry.icons
                        )
                        .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(18)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: entry.blocks)
        }
        .containerBackground(for: .widget) { Color.clear }
        .widgetURL(untisWidgetURL(accountId: entry.accountId))
    }
}

/// Individual M3E-styled block within the custom widget.
private struct M3ECustomBlock: View {
    let icon: String
    let text: String
    let isPrimary: Bool
    let accentColor: Color
    let textColor: Color
    let scale: Double
    let showIcon: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            if showIcon {
                ZStack {
                    Circle()
                        .fill(accentColor.opacity(0.14))
                        .frame(width: 32, height: 32)
                    Image(systemName: icon)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(accentColor)
                }
            }
            Text(text)
                .font(.system(size: 15 * scale, weight: isPrimary ? .bold : .semibold))
                .foregroundStyle(textColor)
                .lineSpacing(3.5)
                .lineLimit(isPrimary ? 3 : 2)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Live Activity (iOS 16.1+)
//
// Mirrors Android's ongoing "current lesson" notification: a lock-screen /
// Dynamic Island presentation fed from the app through ActivityKit.
// ─────────────────────────────────────────────────────────────────────────────

@available(iOSApplicationExtension 16.1, *)
struct UntisLessonActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        let lessonName: String
        let nextLesson: String
        let timeRemaining: String
        let lessonStartMs: Int64?
        let lessonEndMs: Int64?
    }
    init() {}
}

@available(iOSApplicationExtension 16.1, *)
func untisLessonCountdownText(_ state: UntisLessonActivityAttributes.ContentState) -> Text {
    if let startMs = state.lessonStartMs, let endMs = state.lessonEndMs {
        let start = Date(timeIntervalSince1970: Double(startMs) / 1000)
        let end = Date(timeIntervalSince1970: Double(endMs) / 1000)
        if start < end, Date() < end {
            return Text(timerInterval: start...end, countsDown: true)
        }
    }
    return Text(state.timeRemaining)
}

@available(iOSApplicationExtension 16.1, *)
func untisLessonProgress(_ state: UntisLessonActivityAttributes.ContentState) -> Double {
    guard let startMs = state.lessonStartMs, let endMs = state.lessonEndMs, endMs > startMs else { return 0 }
    let start = Date(timeIntervalSince1970: Double(startMs) / 1000)
    let end = Date(timeIntervalSince1970: Double(endMs) / 1000)
    let now = Date()
    guard now > start else { return 0 }
    return min(max(now.timeIntervalSince(start) / end.timeIntervalSince(start), 0), 1)
}

@available(iOSApplicationExtension 16.1, *)
struct UntisLessonLiveActivityView: View {
    let context: ActivityViewContext<UntisLessonActivityAttributes>

    var body: some View {
        HStack(spacing: 12) {
            ExpressiveCircularProgressIndicator(progress: untisLessonProgress(context.state))
            VStack(alignment: .leading, spacing: 2) {
                Text(context.state.lessonName)
                    .font(.headline)
                    .lineLimit(1)
                Text(context.state.nextLesson)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            untisLessonCountdownText(context.state)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(.blue)
                .lineLimit(1)
        }
        .padding()
        .expressiveColors(UntisExpressiveTheme.lesson)
        .activityBackgroundTint(Color(UIColor.systemBackground))
    }
}

@available(iOSApplicationExtension 16.1, *)
func untisLiveActivityCompactLabel(_ value: String) -> String {
    let compact = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !compact.isEmpty else { return "" }
    let prefix = String(compact.prefix(3)).uppercased()
    return prefix
}

@available(iOSApplicationExtension 16.1, *)
struct UntisLessonActivityConfiguration: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: UntisLessonActivityAttributes.self) { context in
            UntisLessonLiveActivityView(context: context)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Group {
                        Text(context.state.lessonName)
                            .font(.headline)
                            .lineLimit(1)
                    }
                    .expressiveColors(UntisExpressiveTheme.lesson)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Group {
                        untisLessonCountdownText(context.state)
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(.blue)
                            .lineLimit(1)
                    }
                    .expressiveColors(UntisExpressiveTheme.lesson)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Group {
                        Text(context.state.nextLesson)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .expressiveColors(UntisExpressiveTheme.lesson)
                }
            } compactLeading: {
                Group {
                    Text(untisLiveActivityCompactLabel(context.state.lessonName))
                        .font(.headline)
                        .lineLimit(1)
                }
                .expressiveColors(UntisExpressiveTheme.lesson)
            } compactTrailing: {
                Group {
                    untisLessonCountdownText(context.state)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.blue)
                        .lineLimit(1)
                }
                .expressiveColors(UntisExpressiveTheme.lesson)
            } minimal: {
                Group {
                    untisLessonCountdownText(context.state)
                        .font(.caption2)
                        .fontWeight(.semibold)
                        .foregroundStyle(.blue)
                        .lineLimit(1)
                }
                .expressiveColors(UntisExpressiveTheme.lesson)
            }
            .keylineTint(.blue)
        }
    }
}

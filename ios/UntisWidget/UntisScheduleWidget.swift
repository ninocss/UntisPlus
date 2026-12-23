import WidgetKit
import SwiftUI
import ExpressiveUI

struct UntisScheduleEntry: TimelineEntry {
    let date: Date
    let accountId: String
    let accountLabel: String
    let status: String
    let lessons: [UntisLessonItem]
}

struct UntisLessonItem: Hashable {
    let time: String
    let subject: String
    let room: String?
    let teacher: String?
    let isCurrent: Bool
    let isCancelled: Bool
}

struct UntisScheduleProvider: TimelineProvider {
    func placeholder(in context: Context) -> UntisScheduleEntry {
        UntisScheduleEntry(
            date: Date(), accountId: "", accountLabel: "Untis+", status: "",
            lessons: [
                UntisLessonItem(time: "08:00–08:45", subject: "Mathematik", room: "R101", teacher: "Müller", isCurrent: true, isCancelled: false),
                UntisLessonItem(time: "08:55–09:40", subject: "Deutsch", room: "R102", teacher: "Schmidt", isCurrent: false, isCancelled: false),
            ])
    }

    func getSnapshot(in context: Context, completion: @escaping (UntisScheduleEntry) -> Void) {
        let entry = loadEntry()
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<UntisScheduleEntry>) -> Void) {
        let entry = loadEntry()
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 30, to: Date())!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))
        completion(timeline)
    }

    func loadEntry(accountId: String? = nil) -> UntisScheduleEntry {
        let schedule = untisWidgetValue("daily_schedule_json", accountId: accountId) ?? "[]"
        let lessons: [UntisLessonItem] = {
            guard let data = schedule.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return [] }
            return arr.compactMap { item in
                guard let time = item["time"] as? String,
                      let subject = item["subject"] as? String else { return nil }
                return UntisLessonItem(
                    time: time,
                    subject: subject,
                    room: item["room"] as? String,
                    teacher: item["teacher"] as? String,
                    isCurrent: item["isCurrent"] as? Bool ?? false,
                    isCancelled: item["isCancelled"] as? Bool ?? false
                )
            }
        }()

        return UntisScheduleEntry(
            date: Date(),
            accountId: accountId ?? "",
            accountLabel: untisWidgetValue("account_label", accountId: accountId) ?? "Untis+",
            status: untisWidgetValue("status", accountId: accountId) ?? "",
            lessons: lessons
        )
    }
}

@available(iOSApplicationExtension 17.0, *)
struct UntisAccountScheduleProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> UntisScheduleEntry { UntisScheduleProvider().placeholder(in: context) }
    func snapshot(for configuration: UntisAccountIntent, in context: Context) async -> UntisScheduleEntry {
        UntisScheduleProvider().loadEntry(accountId: untisAccountId(configuration.account))
    }
    func timeline(for configuration: UntisAccountIntent, in context: Context) async -> Timeline<UntisScheduleEntry> {
        let entry = UntisScheduleProvider().loadEntry(accountId: untisAccountId(configuration.account))
        let update = Calendar.current.date(byAdding: .minute, value: 30, to: Date())!
        return Timeline(entries: [entry], policy: .after(update))
    }
}

/// M3E lesson row for schedule widget.
struct UntisScheduleLessonRow: View {
    let lesson: UntisLessonItem
    let isLast: Bool
    @Environment(\.expressiveColors) private var colors

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // Time column
            VStack(alignment: .trailing, spacing: 4) {
                Text(lesson.time)
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(lesson.isCurrent ? colors.primary : colors.onSurfaceVariant)
                if lesson.isCurrent {
                    Circle().fill(colors.primary).frame(width: 6, height: 6)
                }
            }
            .frame(width: 68, alignment: .trailing)

            // Divider line
            Rectangle()
                .fill(lesson.isCurrent ? colors.primary.opacity(0.3) : colors.outlineVariant)
                .frame(width: 1.5)
                .padding(.top, 2)

            // Lesson content
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(lesson.subject)
                        .font(.subheadline.weight(lesson.isCurrent ? .bold : .semibold))
                        .foregroundStyle(colors.onSurface)
                        .lineLimit(1)
                    if lesson.isCurrent {
                        UntisStatusChip(text: "JETZT", variant: .tonal)
                    }
                    if lesson.isCancelled {
                        UntisStatusChip(text: "ENTFÄLLT", variant: .outlined)
                    }
                }

                HStack(spacing: 8) {
                    if let room = lesson.room, !room.isEmpty {
                        Label(room, systemImage: "door.left.hand.open")
                            .font(.caption2)
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                    if let teacher = lesson.teacher, !teacher.isEmpty {
                        Label(teacher, systemImage: "person.fill")
                            .font(.caption2)
                            .foregroundStyle(colors.onSurfaceVariant)
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) {
            if !isLast {
                Rectangle()
                    .fill(colors.outlineVariant.opacity(0.5))
                    .frame(height: 0.5)
                    .padding(.leading, 86)
            }
        }
    }
}

/// M3E daily schedule card with expressive lesson list.
struct UntisDailyScheduleCard: View {
    let entry: UntisScheduleEntry
    @Environment(\.expressiveColors) private var colors

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(untisWidgetCopy("today", fallback: "HEUTE").uppercased())
                        .font(.caption.weight(.bold))
                        .foregroundStyle(colors.primary)
                        .kerning(0.5)
                    Text(entry.accountLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if !entry.status.isEmpty {
                    UntisStatusChip(text: entry.status, variant: .outlined)
                }
            }

            // Lessons
            if entry.lessons.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.title2)
                        .foregroundStyle(colors.onSurfaceVariant.opacity(0.5))
                    Text(untisWidgetCopy("fallbackSchedule", fallback: "Keine Stunden heute"))
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(colors.onSurfaceVariant)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(entry.lessons.prefix(6).enumerated()), id: \.offset) { idx, lesson in
                        UntisScheduleLessonRow(lesson: lesson, isLast: idx == entry.lessons.prefix(6).count - 1)
                    }
                }
            }

            // More indicator
            if entry.lessons.count > 6 {
                Text("+ \(entry.lessons.count - 6) \(untisWidgetCopy("moreLessons", fallback: "weitere Stunden"))")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(colors.primary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 4)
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
struct UntisDailyScheduleWidget: Widget {
    let kind: String = "UntisWidgetDailySchedule"

    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: kind, intent: UntisAccountIntent.self, provider: UntisAccountScheduleProvider()) { entry in
            UntisDailyScheduleCard(entry: entry)
        }
        .configurationDisplayName(LocalizedStringKey("widget.schedule.name"))
        .description(LocalizedStringKey("widget.schedule.description"))
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

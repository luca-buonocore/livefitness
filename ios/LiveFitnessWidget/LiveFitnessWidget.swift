import ActivityKit
import SwiftUI
import WidgetKit

// The app writes these values through home_widget into the shared app group.
private let group = "group.com.live.livefitness"
private let green = Color(red: 15 / 255, green: 138 / 255, blue: 79 / 255)
private let ink = Color(red: 14 / 255, green: 14 / 255, blue: 14 / 255)

struct DayEntry: TimelineEntry {
  let date: Date
  let days: Int
  let label: String
  let progress: String
  let line: String
  let fraction: Double
  let color: Color
  /// Bruno's picture in the widget's own assets, e.g. "bruno-felice-3".
  let bruno: String

  static let placeholder = DayEntry(
    date: Date(), days: 12, label: "giorni di allenamento", progress: "4.200 di 7.000 passi",
    line: "Il 13 non si fa da solo.", fraction: 0.6, color: green, bruno: "bruno-felice-0")
}

private let poses: Set<String> = ["esulta", "felice", "deluso", "offeso", "esausto"]

/// Bruno is drawn from images inside the widget, so he is there even when
/// the app could not write anything yet.
private func brunoName(_ pose: String?, _ fade: Int) -> String {
  let p = pose.flatMap { poses.contains($0) ? $0 : nil } ?? "felice"
  let f = [0, 3, 6, 9].min(by: { abs($0 - fade) < abs($1 - fade) }) ?? 0
  return "bruno-\(p)-\(f)"
}

private func hexColor(_ s: String?) -> Color {
  guard let s = s, s.count == 7, let v = Int(s.dropFirst(), radix: 16) else { return green }
  return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

struct DayProvider: TimelineProvider {
  func read() -> DayEntry {
    let d = UserDefaults(suiteName: group)
    return DayEntry(
      date: Date(),
      days: d?.integer(forKey: "days") ?? 0,
      label: d?.string(forKey: "label") ?? "giorni di allenamento",
      progress: d?.string(forKey: "progress") ?? "Apri l’app per iniziare",
      line: d?.string(forKey: "line") ?? "",
      fraction: d?.double(forKey: "fraction") ?? 0,
      color: hexColor(d?.string(forKey: "color")),
      bruno: brunoName(d?.string(forKey: "pose"), d?.integer(forKey: "fade") ?? 0))
  }

  func placeholder(in context: Context) -> DayEntry { .placeholder }
  func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) { completion(read()) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
    // the app refreshes the widget when something changes; this is a fallback
    completion(Timeline(entries: [read()], policy: .after(Date().addingTimeInterval(30 * 60))))
  }
}

// ---------------------------------------------------------------------------
// Home screen
// ---------------------------------------------------------------------------

struct HomeView: View {
  @Environment(\.widgetFamily) var family
  let e: DayEntry

  /// Flat bar with square ends, as in the app.
  func bar() -> some View {
    GeometryReader { g in
      ZStack(alignment: .leading) {
        Rectangle().fill(Color(red: 243 / 255, green: 243 / 255, blue: 243 / 255))
        Rectangle().fill(e.color).frame(width: g.size.width * min(max(e.fraction, 0), 1))
      }
    }
    .frame(height: 8)
  }

  var body: some View {
    Group {
      if family == .systemSmall {
        ZStack(alignment: .topTrailing) {
          Image(e.bruno).resizable().scaledToFit().frame(width: 62, height: 62).offset(x: 6, y: -6)
          VStack(alignment: .leading, spacing: 0) {
            Text("\(e.days)").font(.system(size: 44, weight: .heavy)).foregroundColor(ink)
              .minimumScaleFactor(0.6).lineLimit(1).frame(maxWidth: 88, alignment: .leading)
            Text(e.label).font(.system(size: 13, weight: .bold)).foregroundColor(.gray)
              .frame(maxWidth: 86, alignment: .leading).lineLimit(2)
            Spacer(minLength: 4)
            bar()
            Text(e.progress).font(.system(size: 12, weight: .bold)).foregroundColor(ink)
              .lineLimit(1).minimumScaleFactor(0.8).padding(.top, 5)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      } else {
        HStack(spacing: 8) {
          Image(e.bruno).resizable().scaledToFit().frame(width: 124, height: 124)
          VStack(alignment: .leading, spacing: 0) {
            Text("\(e.days) giorni").font(.system(size: 22, weight: .heavy)).foregroundColor(ink).lineLimit(1)
            Text(e.line).font(.system(size: 14, weight: .bold)).foregroundColor(ink)
              .lineLimit(3).minimumScaleFactor(0.85).padding(.top, 5)
            Spacer(minLength: 4)
            bar()
            Text(e.progress).font(.system(size: 12, weight: .bold)).foregroundColor(ink)
              .lineLimit(1).padding(.top, 5)
          }
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      }
    }
    .widgetBackground(Color.white)
  }
}

struct LiveFitnessWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LiveFitnessWidget", provider: DayProvider()) { e in HomeView(e: e) }
      .configurationDisplayName("LiveFitness")
      .description("Il numero dei giorni, Bruno e quanto manca a oggi.")
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}

// ---------------------------------------------------------------------------
// Lock screen (iOS 16+)
// ---------------------------------------------------------------------------

@available(iOSApplicationExtension 16.0, *)
struct LockView: View {
  @Environment(\.widgetFamily) var family
  let e: DayEntry

  var body: some View {
    switch family {
    case .accessoryCircular:
      Gauge(value: min(max(e.fraction, 0), 1)) { Text("") } currentValueLabel: {
        Text("\(e.days)").font(.system(size: 16, weight: .heavy))
      }
      .gaugeStyle(.accessoryCircularCapacity)
      .widgetBackground(Color.clear)
    case .accessoryInline:
      Text("\(e.days) giorni · \(e.progress)").widgetBackground(Color.clear)
    default:
      VStack(alignment: .leading, spacing: 2) {
        Text("\(e.days) \(e.label)").font(.system(size: 14, weight: .heavy)).lineLimit(1)
        Text(e.progress).font(.system(size: 12)).lineLimit(1)
        ProgressView(value: min(max(e.fraction, 0), 1))
      }
      .widgetBackground(Color.clear)
    }
  }
}

@available(iOSApplicationExtension 16.0, *)
struct LiveFitnessLockWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "LiveFitnessLockWidget", provider: DayProvider()) { e in LockView(e: e) }
      .configurationDisplayName("LiveFitness")
      .description("I giorni e quanto manca, sulla schermata di blocco.")
      .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
  }
}

// ---------------------------------------------------------------------------
// Live Activity in the gym (live_activities plugin: the name must stay)
// ---------------------------------------------------------------------------

struct LiveActivitiesAppAttributes: ActivityAttributes, Identifiable {
  public typealias LiveDeliveryData = ContentState
  public struct ContentState: Codable, Hashable {}
  var id = UUID()
}

extension LiveActivitiesAppAttributes {
  func prefixedKey(_ key: String) -> String { "\(id)_\(key)" }
}

@available(iOSApplicationExtension 16.1, *)
struct GymLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: LiveActivitiesAppAttributes.self) { context in
      let d = UserDefaults(suiteName: group)!
      let gym = d.string(forKey: context.attributes.prefixedKey("gym")) ?? "Palestra"
      let minutes = d.integer(forKey: context.attributes.prefixedKey("minutes"))
      let goal = max(d.integer(forKey: context.attributes.prefixedKey("goal")), 1)
      let line = d.string(forKey: context.attributes.prefixedKey("line")) ?? ""
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Text(gym).font(.system(size: 15, weight: .bold)).lineLimit(1)
          Spacer()
          Text("\(minutes) di \(goal) min").font(.system(size: 15, weight: .heavy))
        }
        ProgressView(value: min(Double(minutes) / Double(goal), 1)).tint(green)
        Text(line).font(.system(size: 12)).foregroundColor(.gray)
      }
      .padding(14)
      .activityBackgroundTint(Color.white)
    } dynamicIsland: { context in
      let d = UserDefaults(suiteName: group)!
      let minutes = d.integer(forKey: context.attributes.prefixedKey("minutes"))
      let goal = max(d.integer(forKey: context.attributes.prefixedKey("goal")), 1)
      let gym = d.string(forKey: context.attributes.prefixedKey("gym")) ?? "Palestra"
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) { Text(gym).font(.system(size: 14, weight: .bold)).lineLimit(1) }
        DynamicIslandExpandedRegion(.trailing) { Text("\(minutes)/\(goal) min").font(.system(size: 14, weight: .heavy)) }
        DynamicIslandExpandedRegion(.bottom) { ProgressView(value: min(Double(minutes) / Double(goal), 1)).tint(green) }
      } compactLeading: {
        Text("\(minutes)").font(.system(size: 14, weight: .heavy)).foregroundColor(green)
      } compactTrailing: {
        Text("min")
      } minimal: {
        Text("\(minutes)").foregroundColor(green)
      }
    }
  }
}

// ---------------------------------------------------------------------------

@main
struct LiveFitnessWidgets: WidgetBundle {
  @WidgetBundleBuilder
  var body: some Widget {
    // the extension targets iOS 16.1, the first with Live Activities
    LiveFitnessWidget()
    LiveFitnessLockWidget()
    GymLiveActivity()
  }
}

extension View {
  /// iOS 17 wants a container background; older versions use a plain background.
  @ViewBuilder func widgetBackground(_ color: Color) -> some View {
    if #available(iOSApplicationExtension 17.0, *) {
      containerBackground(for: .widget) { color }
    } else {
      background(color)
    }
  }
}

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
  let bruno: UIImage?

  static let placeholder = DayEntry(
    date: Date(), days: 12, label: "giorni di allenamento", progress: "4.200 di 7.000 passi",
    line: "", fraction: 0.6, color: green, bruno: nil)
}

private func hexColor(_ s: String?) -> Color {
  guard let s = s, s.count == 7, let v = Int(s.dropFirst(), radix: 16) else { return green }
  return Color(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
}

struct DayProvider: TimelineProvider {
  func read() -> DayEntry {
    let d = UserDefaults(suiteName: group)
    var image: UIImage? = nil
    if let path = d?.string(forKey: "bruno") { image = UIImage(contentsOfFile: path) }
    return DayEntry(
      date: Date(),
      days: d?.integer(forKey: "days") ?? 0,
      label: d?.string(forKey: "label") ?? "giorni di allenamento",
      progress: d?.string(forKey: "progress") ?? "Apri l’app per iniziare",
      line: d?.string(forKey: "line") ?? "",
      fraction: d?.double(forKey: "fraction") ?? 0,
      color: hexColor(d?.string(forKey: "color")),
      bruno: image)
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

  var body: some View {
    HStack(spacing: 10) {
      if let img = e.bruno {
        Image(uiImage: img).resizable().scaledToFit().frame(width: family == .systemSmall ? 54 : 84)
      }
      VStack(alignment: .leading, spacing: 4) {
        Text("\(e.days)").font(.system(size: family == .systemSmall ? 34 : 44, weight: .heavy)).foregroundColor(ink)
        Rectangle().fill(e.color).frame(width: 28, height: 4)
        Text(e.label).font(.system(size: 12, weight: .bold)).foregroundColor(ink).lineLimit(1)
        Text(e.progress).font(.system(size: 11)).foregroundColor(.gray).lineLimit(1)
        ProgressView(value: min(max(e.fraction, 0), 1)).tint(e.color)
        if family != .systemSmall && !e.line.isEmpty {
          Text(e.line).font(.system(size: 11)).foregroundColor(ink).lineLimit(2)
        }
      }
    }
    .padding(2)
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

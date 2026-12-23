//
//  ChartView.swift
//  feverless
//

import SwiftUI
import SwiftData
import Charts
import UniformTypeIdentifiers
import WidgetKit

enum ChartTimeRange: String, CaseIterable {
    case currentEpisode = "本次发烧"
    case lastEpisode    = "上次发烧"
    case week           = "7天"
    case all            = "全部"
    // Not in allCases iteration; handled via dropdown
    case yesterday      = "昨天"
    case custom         = "自定义"

    // Only these are shown as main chips
    static var mainCases: [ChartTimeRange] { [.currentEpisode, .lastEpisode, .week, .all] }

    var dateRange: (start: Date, end: Date) {
        let now = Date()
        let cal = Calendar.current
        switch self {
        case .currentEpisode, .lastEpisode:
            return (.distantPast, now) // overridden in ChartView using episode range
        case .week:
            return (cal.date(byAdding: .day, value: -7, to: now)!, now)
        case .yesterday:
            let yStart = cal.startOfDay(for: cal.date(byAdding: .day, value: -1, to: now)!)
            let yEnd   = cal.date(byAdding: .day, value: 1, to: yStart)!
            return (yStart, min(yEnd, now))
        case .custom:
            return (.distantPast, now) // overridden in ChartView
        case .all:
            return (.distantPast, now)
        }
    }

    var spansMultipleDays: Bool {
        switch self {
        case .yesterday:            return false
        case .week, .custom, .all,
             .currentEpisode, .lastEpisode: return true
        }
    }
}

struct ChartView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(ProPurchaseStore.self) private var proPurchaseStore
    @Query(sort: \DataRecord.timestamp) private var allRecords: [DataRecord]
    @ObservedObject private var catalog = MedicationCatalog.shared

    let selectedChild: Child?

    // MARK: - View perspective
    enum ChartPerspective: String, CaseIterable {
        case temperature = "体温曲线"
        case trend       = "趋势"
    }
    @State private var perspective: ChartPerspective = .temperature

    // MARK: - Trend sub-tab
    enum TrendTab: String, CaseIterable {
        case interval = "间隔趋势"
        case seasonal = "季节趋势"
    }
    @State private var trendTab: TrendTab = .interval
    @State private var showProPurchase = false

    @State private var timeRange: ChartTimeRange = .currentEpisode
    @State private var customStart: Date = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()
    @State private var customEnd: Date = Date()
    @State private var showingCustomPicker = false

    // Import / Export state
    @State private var childForExport: Child?
    @State private var showFileImporter = false
    @State private var importError: String?
    @State private var showImportError = false
    @State private var importPreviewResult: CSVParseResult? = nil
    @State private var csvRawRows: [[String]] = []
    @State private var pendingConfig: ImportMappingConfig = ImportMappingConfig()
    @State private var showColumnMappingSheet = false
    @State private var valueMappingInput: ValueMappingInput? = nil
    @State private var columnMappingDidComplete: Bool = false
    @State private var valueMappingConfirmed: Bool = false
    @State private var toastMessage: String?

    // Edit / Delete / Multi-select state
    @State private var editingRecord: DataRecord? = nil
    @State private var isSelecting: Bool = false
    @State private var selectedIds: Set<UUID> = []
    @State private var showBatchDeleteConfirm: Bool = false
    @State private var openSwipeRowId: UUID? = nil

    // Chart tap-to-detail selection
    @State private var selectedSeasonalMonth: String?
    @State private var selectedIntervalDate: Date?
    @State private var selectedTempDate: Date?
    @State private var highlightedRecordId: UUID?

    @State private var selectedMonth: Date?

    /// 实际数据起点："全部"模式 range.start 为 distantPast，改用第一个数据点时间
    private var effectiveRangeStart: Date {
        range.start == .distantPast ? (tempPoints.first?.timestamp ?? Date()) : range.start
    }

    private var axisSpanDays: Int {
        Calendar.current.dateComponents([.day], from: effectiveRangeStart, to: range.end).day ?? 0
    }
    private var axisSpanMonths: Int {
        Calendar.current.dateComponents([.month], from: effectiveRangeStart, to: range.end).month ?? 0
    }
    private var useAxisDateOnly: Bool { axisSpanDays > 14 }
    private var useAxisMultiDay: Bool { axisSpanDays > 1 }
    private var useMonthlyAggregation: Bool { axisSpanMonths >= 3 && axisSpanMonths < 12 }

    /// 月度视图横坐标步长：根据实际月份数等间隔抽取，保证屏幕能放下
    private var xAxisMonthStride: Int {
        let totalMonths = max(1, axisSpanMonths)
        let maxFit = 4   // 保守估计屏幕能容纳的最大标签数
        return max(1, Int(ceil(Double(totalMonths) / Double(maxFit))))
    }

    private var customRangeLabel: String {
        let fmt = DateFormatter()
        fmt.dateFormat = "M/d"
        return "\(fmt.string(from: customStart))–\(fmt.string(from: customEnd))"
    }

    private var childRecords: [DataRecord] { ensureCache().childRecords }

    private var allEpisodes: [FeverEpisode] { ensureCache().episodes }

    private var feverEpisode: FeverEpisode? { ensureCache().current }

    // MARK: - Episode cache
    // childRecords/allEpisodes/feverEpisode 原为计算属性，单次 body 渲染会被访问 ~30 次，
    // 每次都全量遍历记录的 temperatures 关系（SwiftData faulting）+ 排序 + 分组，
    // 大数据量下导致点击档位时主线程卡死。此处按廉价签名（id+timestamp）memoize，
    // 仅在数据变化时重算一次。引用类型字段变更不触发 @State 失效，故不会引起重渲染循环。
    private final class EpisodeCache {
        var signature: Int?
        var childRecords: [DataRecord] = []
        var episodes: [FeverEpisode] = []
        var current: FeverEpisode?
    }
    @State private var episodeCache = EpisodeCache()

    @discardableResult
    private func ensureCache() -> EpisodeCache {
        guard let child = selectedChild else {
            if episodeCache.signature != 0 {
                episodeCache.signature = 0
                episodeCache.childRecords = []
                episodeCache.episodes = []
                episodeCache.current = nil
            }
            return episodeCache
        }
        var hasher = Hasher()
        var recs: [DataRecord] = []
        recs.reserveCapacity(allRecords.count)
        for r in allRecords where r.childId == child.id {
            recs.append(r)
            hasher.combine(r.id)
            hasher.combine(r.timestamp)
        }
        let sig = hasher.finalize()
        if episodeCache.signature == sig { return episodeCache }
        episodeCache.signature = sig
        episodeCache.childRecords = recs
        episodeCache.episodes = FeverEpisodeDetector.allEpisodes(for: recs)
        episodeCache.current = FeverEpisodeDetector.currentEpisode(for: recs)
        return episodeCache
    }

    // Range resolved from current timeRange + episode data
    private var parentRange: (start: Date, end: Date) {
        let now = Date()
        switch timeRange {
        case .currentEpisode:
            if let ep = allEpisodes.last {
                return (ep.startDate, ep.endDate ?? now)
            }
            return (Calendar.current.date(byAdding: .day, value: -7, to: now)!, now)
        case .lastEpisode:
            if allEpisodes.count >= 2 {
                let ep = allEpisodes[allEpisodes.count - 2]
                return (ep.startDate, ep.endDate ?? now)
            }
            return (Calendar.current.date(byAdding: .day, value: -7, to: now)!, now)
        case .custom:
            return (Calendar.current.startOfDay(for: customStart), customEnd)
        default:
            return timeRange.dateRange
        }
    }

    private var selectedMonthInterval: DateInterval? {
        guard perspective == .temperature, let selectedMonth else { return nil }
        return Calendar.current.dateInterval(of: .month, for: selectedMonth)
    }

    private var range: (start: Date, end: Date) {
        if let month = selectedMonthInterval {
            return (month.start, min(month.end, Date()))
        }
        return parentRange
    }

    private var recordsInRange: [DataRecord] {
        let bounds = range
        let nextMonthStart = selectedMonthInterval?.end
        return childRecords.filter { record in
            let timestamp = record.timestamp
            return timestamp >= bounds.start && timestamp <= bounds.end && timestamp != nextMonthStart
        }
    }

    private var availableMonths: [Date] {
        let bounds = parentRange
        let calendar = Calendar.current
        let months = childRecords.compactMap { record -> Date? in
            guard record.timestamp >= bounds.start, record.timestamp <= bounds.end,
                  !record.temperatures.isEmpty || !record.medications.isEmpty else { return nil }
            return calendar.dateInterval(of: .month, for: record.timestamp)?.start
        }
        return Set(months).sorted(by: >)
    }

    // Flattened temperature readings with their parent record timestamps
    private struct TempPoint: Identifiable {
        let id = UUID()
        let timestamp: Date
        let value: Double
        let positionRaw: String
        var isFever: Bool { TemperaturePositionCatalog.shared.find(positionRaw).map { value >= $0.feverThreshold } ?? (value >= 37.5) }
    }

    private struct MedPoint: Identifiable {
        let id = UUID()
        let timestamp: Date
        let medicationNameRaw: String
    }

    private var tempPoints: [TempPoint] {
        recordsInRange
            .flatMap { record in
                record.temperatures.map { TempPoint(timestamp: record.timestamp, value: $0.value, positionRaw: $0.positionRaw) }
            }
            .sorted { $0.timestamp < $1.timestamp }
    }

    private var medPoints: [MedPoint] {
        recordsInRange
            .flatMap { record in
                record.medications.map { MedPoint(timestamp: record.timestamp, medicationNameRaw: $0.medicationNameRaw) }
            }
            .sorted { $0.timestamp < $1.timestamp }
    }

    // 数据量超过阈值时，chart 切换到聚合视图以减少 GPU mark 数量
    private let chartPointThreshold = 80

    private var useAggregatedChart: Bool { useMonthlyAggregation || tempPoints.count > chartPointThreshold }

    /// 用于图表渲染的体温点：
    /// - 超过 6 个月 → 每月最高体温
    /// - 超过阈值点数 → 每日最高体温
    private var chartTempPoints: [TempPoint] {
        let cal = Calendar.current
        if useMonthlyAggregation {
            var byMonth: [Date: TempPoint] = [:]
            for pt in tempPoints {
                let comps = cal.dateComponents([.year, .month], from: pt.timestamp)
                let key = cal.date(from: comps)!
                if let existing = byMonth[key] {
                    if pt.value > existing.value { byMonth[key] = pt }
                } else {
                    byMonth[key] = pt
                }
            }
            return byMonth.values.sorted { $0.timestamp < $1.timestamp }
        } else if tempPoints.count > chartPointThreshold {
            var byDay: [Date: TempPoint] = [:]
            for pt in tempPoints {
                let day = cal.startOfDay(for: pt.timestamp)
                if let existing = byDay[day] {
                    if pt.value > existing.value { byDay[day] = pt }
                } else {
                    byDay[day] = pt
                }
            }
            return byDay.values.sorted { $0.timestamp < $1.timestamp }
        } else {
            return tempPoints
        }
    }

    /// 超阈值时每天只保留第一条用药记录；月度聚合时不显示用药
    private var chartMedPoints: [MedPoint] {
        if useMonthlyAggregation { return [] }
        guard useAggregatedChart else { return medPoints }
        let cal = Calendar.current
        var seenDays = Set<Date>()
        return medPoints.filter { pt in
            let day = cal.startOfDay(for: pt.timestamp)
            return seenDays.insert(day).inserted
        }
    }

    // MARK: - Seasonal analysis

    private struct SeasonalPoint: Identifiable {
        let id: Int          // 1–12
        let monthLabel: String
        let ratio: Double    // feverDays / totalCalendarDays
        let feverDays: Int
        let totalCalendarDays: Int
    }

    /// Returns true if child's full data span is >= 12 months
    private var seasonalDataAvailable: Bool {
        guard childRecords.count >= 2 else { return false }
        let firstDate = childRecords.map { $0.timestamp }.min()!
        let lastDate  = childRecords.map { $0.timestamp }.max()!
        let months = Calendar.current.dateComponents([.month], from: firstDate, to: lastDate).month ?? 0
        return months >= 12
    }

    private var seasonalPoints: [SeasonalPoint] {
        guard !childRecords.isEmpty else { return [] }
        let cal = Calendar.current
        // Use ALL child records (not range-filtered) for seasonal analysis
        let allChildRecords = childRecords

        let dataStart = allChildRecords.map { $0.timestamp }.min()!
        let dataEnd   = allChildRecords.map { $0.timestamp }.max()!
        let firstYear = cal.component(.year, from: dataStart)
        let lastYear  = cal.component(.year, from: dataEnd)

        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyy-MM-dd"

        var feverDaysByMonth = [Int: Set<String>]()
        for record in allChildRecords {
            let hasFever = record.temperatures.contains { temp in
                TemperaturePositionCatalog.shared.find(temp.positionRaw)
                    .map { temp.value >= $0.feverThreshold } ?? (temp.value >= 37.5)
            }
            if hasFever {
                let month = cal.component(.month, from: record.timestamp)
                feverDaysByMonth[month, default: []].insert(dayFmt.string(from: record.timestamp))
            }
        }

        let monthFmt = DateFormatter()
        monthFmt.dateFormat = "M月"

        return (1...12).map { month in
            var totalDays = 0
            for year in firstYear...lastYear {
                var comps = DateComponents()
                comps.year = year; comps.month = month; comps.day = 1
                if let d = cal.date(from: comps), let r = cal.range(of: .day, in: .month, for: d) {
                    totalDays += r.count
                }
            }
            var lc = DateComponents(); lc.year = 2000; lc.month = month; lc.day = 1
            let labelDate = cal.date(from: lc)!
            let feverDays = feverDaysByMonth[month]?.count ?? 0
            return SeasonalPoint(
                id: month,
                monthLabel: monthFmt.string(from: labelDate),
                ratio: totalDays > 0 ? Double(feverDays) / Double(totalDays) : 0,
                feverDays: feverDays,
                totalCalendarDays: totalDays
            )
        }
    }

    // MARK: - Interval trend data

    private struct IntervalPoint: Identifiable {
        let id = UUID()
        let startDate: Date
        let intervalDays: Double
    }

    private var intervalPoints: [IntervalPoint] {
        let episodes = allEpisodes
        guard episodes.count >= 2 else { return [] }
        var result: [IntervalPoint] = []
        for i in 1..<episodes.count {
            let gap = episodes[i].startDate.timeIntervalSince(episodes[i - 1].startDate)
            let days = gap / 86400.0
            result.append(IntervalPoint(startDate: episodes[i].startDate, intervalDays: days))
        }
        return result
    }

    /// 间隔趋势 Y 轴上限：数据最大值留 35% 余量（给顶部数值标注留白，替代 chartPlotStyle 顶部 padding），最低 10 天
    private var intervalYMax: Double {
        max((intervalPoints.map(\.intervalDays).max() ?? 10) * 1.35, 10)
    }

    /// 间隔趋势 Y 轴刻度步长：保证大约 4 个刻度，并向上取整到 10 的倍数，使 “0天” 锚定在底部
    private var intervalYStep: Double {
        let raw = intervalYMax / 4
        return max(10, (raw / 10).rounded(.up) * 10)
    }

    private var combinedRecords: [RecordDisplayItem] {
        recordsToDisplayItems(recordsInRange).sorted { $0.date > $1.date }
    }

    private func recordHasFever(_ record: DataRecord) -> Bool {
        record.temperatures.contains { temp in
            TemperaturePositionCatalog.shared.find(temp.positionRaw)
                .map { temp.value >= $0.feverThreshold } ?? (temp.value >= 37.5)
        }
    }

    private func recordsToDisplayItems(_ records: [DataRecord]) -> [RecordDisplayItem] {
        var items: [RecordDisplayItem] = []
        for record in records {
            if let temp = record.temperatures.first, let med = record.medications.first {
                items.append(.combined(record: record, reading: temp, usage: med))
            } else if let temp = record.temperatures.first {
                items.append(.temperature(record: record, reading: temp))
            } else if let med = record.medications.first {
                items.append(.medication(record: record, usage: med))
            }
        }
        return items
    }

    private func monthTitle(_ date: Date) -> String {
        date.formatted(.verbatim("\(year: .defaultDigits)年\(month: .defaultDigits)月",
                                 locale: .current, timeZone: .current, calendar: .current))
    }

    private func groupRecordsByYearMonth(_ items: [RecordDisplayItem]) -> [MonthGroup] {
        groupItemsByMonthAndDay(items, splitByDay: false)
    }

    private func groupItemsByMonthAndDay(_ items: [RecordDisplayItem], splitByDay: Bool = true) -> [MonthGroup] {
        let cal = Calendar.current
        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "M月d日"

        var groups: [MonthGroup] = []
        var monthIndexMap: [String: Int] = [:]
        var dayIndexMaps: [String: [String: Int]] = [:]

        for item in items {
            let comps = cal.dateComponents([.year, .month], from: item.date)
            let monthKey = String(format: "%04d-%02d", comps.year!, comps.month!)

            if monthIndexMap[monthKey] == nil {
                monthIndexMap[monthKey] = groups.count
                dayIndexMaps[monthKey] = [:]
                groups.append(MonthGroup(id: monthKey, header: monthTitle(item.date), dayGroups: []))
            }

            let monthIdx = monthIndexMap[monthKey]!
            var monthGroup = groups[monthIdx]
            var dayGroups = monthGroup.dayGroups

            if splitByDay {
                let dayStart = cal.startOfDay(for: item.date)
                let dayComps = cal.dateComponents([.year, .month, .day], from: dayStart)
                let dayKey = String(format: "%04d-%02d-%02d", dayComps.year!, dayComps.month!, dayComps.day!)

                if let dayIdx = dayIndexMaps[monthKey]![dayKey] {
                    let dayGroup = dayGroups[dayIdx]
                    dayGroups[dayIdx] = DayGroup(id: dayGroup.id, header: dayGroup.header, items: dayGroup.items + [item])
                } else {
                    dayIndexMaps[monthKey]![dayKey] = dayGroups.count
                    dayGroups.append(DayGroup(id: dayKey, header: dayFmt.string(from: dayStart), items: [item]))
                }
            } else {
                if dayGroups.isEmpty {
                    dayGroups.append(DayGroup(id: monthKey + "-all", header: "", items: [item]))
                } else {
                    let dayGroup = dayGroups[0]
                    dayGroups[0] = DayGroup(id: dayGroup.id, header: dayGroup.header, items: dayGroup.items + [item])
                }
            }

            monthGroup = MonthGroup(id: monthGroup.id, header: monthGroup.header, dayGroups: dayGroups)
            groups[monthIdx] = monthGroup
        }
        return groups
    }

    private func nearestIntervalPointDate(to date: Date) -> Date? {
        intervalPoints.min {
            abs($0.startDate.timeIntervalSince(date)) < abs($1.startDate.timeIntervalSince(date))
        }?.startDate
    }

    private var selectedIntervalEpisode: FeverEpisode? {
        guard let date = selectedIntervalDate,
              let snapped = nearestIntervalPointDate(to: date) else { return nil }
        return allEpisodes.first { $0.startDate == snapped }
    }

    private var selectedIntervalRecords: [RecordDisplayItem] {
        guard let ep = selectedIntervalEpisode else { return [] }
        let end = ep.endDate ?? Date()
        let filtered = childRecords
            .filter { $0.timestamp >= ep.startDate && $0.timestamp <= end }
            .sorted { $0.timestamp > $1.timestamp }
        return recordsToDisplayItems(filtered)
    }

    private var selectedSeasonalRecords: [RecordDisplayItem] {
        guard let month = seasonalPoints.first(where: { $0.monthLabel == selectedSeasonalMonth })?.id else {
            return []
        }
        let cal = Calendar.current
        let filtered = childRecords
            .filter { cal.component(.month, from: $0.timestamp) == month && recordHasFever($0) }
            .sorted { $0.timestamp > $1.timestamp }
        return recordsToDisplayItems(filtered)
    }

    private var selectedSeasonalGroupedRecords: [MonthGroup] {
        groupRecordsByYearMonth(selectedSeasonalRecords)
    }

    private func resolvedTempRecordId(for selectedDate: Date) -> UUID? {
        guard let snappedPoint = chartTempPoints.min(by: {
            abs($0.timestamp.timeIntervalSince(selectedDate)) < abs($1.timestamp.timeIntervalSince(selectedDate))
        }) else { return nil }

        let cal = Calendar.current
        let records = recordsInRange

        if useMonthlyAggregation {
            let comps = cal.dateComponents([.year, .month], from: snappedPoint.timestamp)
            return records
                .filter {
                    let rc = cal.dateComponents([.year, .month], from: $0.timestamp)
                    return rc.year == comps.year && rc.month == comps.month
                }
                .sorted { $0.timestamp < $1.timestamp }
                .first?.id
        }

        if useAggregatedChart {
            let day = cal.startOfDay(for: snappedPoint.timestamp)
            return records
                .filter { cal.isDate($0.timestamp, inSameDayAs: day) }
                .sorted { $0.timestamp < $1.timestamp }
                .first?.id
        }

        return records
            .min {
                abs($0.timestamp.timeIntervalSince(snappedPoint.timestamp))
                < abs($1.timestamp.timeIntervalSince(snappedPoint.timestamp))
            }?.id
    }

    private func clearChartSelections() {
        selectedSeasonalMonth = nil
        selectedIntervalDate = nil
        selectedTempDate = nil
        highlightedRecordId = nil
    }

    /// chartXSelection 点击空白或重复点击会传 nil；忽略 nil，保持展示直到选中下一个数据点
    private var stickySeasonalSelection: Binding<String?> {
        Binding(
            get: { selectedSeasonalMonth },
            set: { if let value = $0 { selectedSeasonalMonth = value } }
        )
    }

    private var stickyIntervalSelection: Binding<Date?> {
        Binding(
            get: { selectedIntervalDate },
            set: { if let value = $0 { selectedIntervalDate = value } }
        )
    }

    private var stickyTempSelection: Binding<Date?> {
        Binding(
            get: { selectedTempDate },
            set: { if let value = $0 { selectedTempDate = value } }
        )
    }

    private func rowHighlightBackground(isMultiSelected: Bool, recordId: UUID) -> Color {
        if isMultiSelected { return Color.blue.opacity(0.06) }
        if highlightedRecordId == recordId { return Color.orange.opacity(0.12) }
        return Color.clear
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                VStack(spacing: 16) {
                    // MARK: - Top perspective picker
                    Picker("视角", selection: $perspective) {
                        ForEach(ChartPerspective.allCases, id: \.self) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.top, 4)

                    if perspective == .temperature {
                        chartSection
                        recordsListSection
                    } else if proPurchaseStore.hasAccess(to: .historicalTrends) {
                        trendSection
                    } else if proPurchaseStore.isCheckingEntitlement {
                        ProgressView("正在检查购买状态…")
                            .padding()
                    } else {
                        ContentUnavailableView {
                            Label("历史趋势", systemImage: "lock")
                        } description: {
                            Text("解锁 Feverless Pro，查看发烧间隔趋势和季节趋势。")
                        } actions: {
                            Button("查看 Feverless Pro") { showProPurchase = true }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .onChange(of: selectedTempDate) { _, newValue in
                guard perspective == .temperature, let newValue else { return }
                if let snapped = chartTempPoints.min(by: {
                    abs($0.timestamp.timeIntervalSince(newValue)) < abs($1.timestamp.timeIntervalSince(newValue))
                })?.timestamp, abs(snapped.timeIntervalSince(newValue)) > 60 {
                    selectedTempDate = snapped
                    return
                }
                if let recordId = resolvedTempRecordId(for: newValue) {
                    highlightedRecordId = recordId
                    let hasPinnedHeader = selectedMonth != nil || groupedRecords.count > 1
                    let anchor = UnitPoint(x: 0.5, y: hasPinnedHeader ? 0.35 : 0.5)
                    withAnimation {
                        scrollProxy.scrollTo(recordId, anchor: anchor)
                    }
                }
            }
            .onChange(of: selectedIntervalDate) { _, newValue in
                guard let newValue else { return }
                if let snapped = nearestIntervalPointDate(to: newValue),
                   abs(snapped.timeIntervalSince(newValue)) > 60 {
                    selectedIntervalDate = snapped
                }
            }
            }
            .navigationTitle("图表")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                // Fall back to 7-day if no fever episodes
                if timeRange == .currentEpisode && allEpisodes.isEmpty {
                    timeRange = .week
                }
            }
            .overlay(alignment: .bottom) {
                if let msg = toastMessage {
                    Text(msg)
                        .font(.subheadline)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 20)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.easeInOut(duration: 0.3), value: toastMessage)
            .sheet(isPresented: $showProPurchase) {
                ProPurchaseView(isSheet: true)
            }
            .sheet(item: $childForExport) { child in
                ExportSheet(child: child)
            }
            .sheet(item: $importPreviewResult) { result in
                ImportPreviewSheet(parseResult: result, importConfig: pendingConfig) { count in
                    showToast("已成功导入 \(count) 条记录")
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.commaSeparatedText]
            ) { result in
                handleFileImport(result: result)
            }
            .sheet(isPresented: $showColumnMappingSheet, onDismiss: {
                guard columnMappingDidComplete else { return }
                columnMappingDidComplete = false
                proceedToValueDetection()
            }) {
                ColumnMappingSheet(
                    allHeaders: csvRawRows.first?.map { $0.trimmingCharacters(in: .whitespaces) } ?? [],
                    config: pendingConfig
                ) { updatedConfig in
                    pendingConfig = updatedConfig
                    columnMappingDidComplete = true
                }
            }
            .sheet(item: $valueMappingInput, onDismiss: {
                guard valueMappingConfirmed else { return }
                valueMappingConfirmed = false
                proceedToParse()
            }) { input in
                ValueMappingSheet(
                    valueGroups: input.valueGroups,
                    config: input.config,
                    hasKeywordColumns: input.hasKeywordColumns
                ) { updatedConfig in
                    pendingConfig = updatedConfig
                    valueMappingConfirmed = true
                    valueMappingInput = nil
                }
            }
            .alert("导入失败", isPresented: $showImportError) {
                Button("好") {}
            } message: {
                Text(importError ?? "未知错误")
            }
            .sheet(item: $editingRecord) { record in
                RecordView(mode: .edit(record: record))
            }
            .safeAreaInset(edge: .bottom) {
                if isSelecting {
                    chartMultiSelectBar
                }
            }
            .onChange(of: timeRange) { _, _ in applyMonthFilter(nil) }
            .onChange(of: perspective) { _, _ in applyMonthFilter(nil) }
            .onChange(of: trendTab) { _, _ in applyMonthFilter(nil) }
            .onChange(of: proPurchaseStore.hasAccess(to: .historicalTrends)) { _, canViewTrends in
                if !canViewTrends && perspective == .trend {
                    applyMonthFilter(nil)
                }
            }
            .onChange(of: selectedChild?.id) { _, _ in applyMonthFilter(nil) }
        }
        .confirmationDialog("确认批量删除", isPresented: $showBatchDeleteConfirm, titleVisibility: .visible) {
            Button("删除 \(selectedIds.count) 条记录", role: .destructive) {
                deleteBatch()
            }
            Button("取消", role: .cancel) {}
        }
    }

    // MARK: Chart

    @ViewBuilder
    private var chartSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Header
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        if feverEpisode != nil {
                            Text("本次发烧")
                                .font(.system(size: 15, weight: .bold))
                            if let episode = feverEpisode {
                                Text(
                                    episode.startDate.formatted(date: .abbreviated, time: .omitted)
                                    + " "
                                    + episode.startDate.formatted(date: .omitted, time: .shortened)
                                    + " 起"
                                )
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                            }
                        } else {
                            Text("体温记录")
                                .font(.system(size: 15, weight: .bold))
                            if let last = tempPoints.last {
                                Text("最近记录：" + last.timestamp.formatted(date: .abbreviated, time: .shortened))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    Spacer()
                    Menu {
                        Button {
                            if let child = selectedChild { childForExport = child }
                        } label: {
                            Label("导出数据...", systemImage: "square.and.arrow.up")
                        }
                        .disabled(selectedChild == nil)
                        Button {
                            showFileImporter = true
                        } label: {
                            Label("导入数据...", systemImage: "square.and.arrow.down")
                        }
                        .disabled(selectedChild == nil)
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 18))
                            .foregroundStyle(.secondary)
                    }
                }

                HStack(spacing: 4) {
                    ForEach(ChartTimeRange.mainCases, id: \.self) { r in
                        let isDisabled: Bool = {
                            switch r {
                            case .currentEpisode: return allEpisodes.isEmpty
                            case .lastEpisode: return allEpisodes.count < 2
                            default: return false
                            }
                        }()
                        Button {
                            if timeRange == r && selectedMonth != nil {
                                applyMonthFilter(nil)
                            }
                            timeRange = r
                        } label: {
                            Text(r.rawValue)
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(
                            isDisabled ? Color.secondary.opacity(0.4) :
                            (timeRange == r ? .white : Color.secondary)
                        )
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isDisabled ? Color.gray.opacity(0.05) :
                                      (timeRange == r ? Color.blue : Color.gray.opacity(0.1)))
                        )
                        .buttonStyle(.plain)
                        .disabled(isDisabled)
                    }

                    // Dropdown for yesterday/custom
                    Menu {
                        Button("昨天") { timeRange = .yesterday }
                        Button("自定义") {
                            if timeRange == .custom && selectedMonth != nil {
                                applyMonthFilter(nil)
                            }
                            timeRange = .custom
                            showingCustomPicker = true
                        }
                    } label: {
                        let isDropdownSelected = timeRange == .yesterday || timeRange == .custom
                        HStack(spacing: 3) {
                            if isDropdownSelected {
                                Text(timeRange == .custom ? customRangeLabel : timeRange.rawValue)
                            } else {
                                Image(systemName: "ellipsis")
                            }
                            Image(systemName: "chevron.down").font(.system(size: 8))
                        }
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isDropdownSelected ? .white : Color.secondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(isDropdownSelected ? Color.blue : Color.gray.opacity(0.1))
                        )
                    }
                    .buttonStyle(.plain)

                    Spacer()
                }
            }

            if tempPoints.isEmpty {
                ContentUnavailableView(
                    "暂无记录",
                    systemImage: "chart.line.uptrend.xyaxis",
                    description: Text(selectedMonth != nil
                        ? "该月没有体温记录"
                        : timeRange == .all ? "暂无任何体温记录" : "\(timeRange.rawValue)内没有体温记录")
                )
                .frame(height: 220)
            } else {
            Chart {
                // Normal zone background (below 37°)
                RectangleMark(
                    yStart: .value("lo", yDomain.lowerBound),
                    yEnd: .value("hi", 37.0)
                )
                .foregroundStyle(Color.green.opacity(0.07))

                // Temperature area fill + line + labeled points
                ForEach(chartTempPoints) { point in
                    AreaMark(
                        x: .value("时间", point.timestamp),
                        yStart: .value("底", yDomain.lowerBound),
                        yEnd: .value("体温", point.value)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.red.opacity(0.25), Color.red.opacity(0.04)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.catmullRom)

                    LineMark(
                        x: .value("时间", point.timestamp),
                        y: .value("体温", point.value)
                    )
                    .foregroundStyle(Color.red)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                    .interpolationMethod(.catmullRom)

                    PointMark(
                        x: .value("时间", point.timestamp),
                        y: .value("体温", point.value)
                    )
                    .foregroundStyle(Color.red)
                    .symbolSize(chartTempPoints.count > 20 ? 20 : 50)
                    .annotation(position: .top, spacing: 4) {
                        if chartTempPoints.count <= 20 {
                            Text(String(format: "%.1f", point.value))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(point.isFever ? Color.red : Color.secondary)
                        }
                    }
                }

                // 38.5°C fever threshold line
                RuleMark(y: .value("发烧", 38.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Color.red.opacity(0.55))

                // 37.0°C normal reference line
                RuleMark(y: .value("正常", 37.0))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    .foregroundStyle(Color.teal.opacity(0.5))

                // Medication time markers (only when dataset is small enough)
                ForEach(chartMedPoints) { point in
                    let medColor = MedicationCatalog.shared.color(for: point.medicationNameRaw)
                    RuleMark(x: .value("用药", point.timestamp))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        .foregroundStyle(medColor.opacity(0.6))
                        .annotation(position: .top, spacing: 4) {
                            if chartTempPoints.count <= 20 {
                                MedicationCatalog.shared.iconView(for: point.medicationNameRaw, size: 20)
                            }
                        }
                }
            }
            .chartYScale(domain: yDomain)
            .chartXScale(domain: xDomain)
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let v = value.as(Double.self) {
                            if abs(v - 38.5) < 0.01 {
                                Text("38.5°")
                                    .font(.caption2)
                                    .foregroundStyle(Color.red.opacity(0.85))
                            } else if abs(v - 37.0) < 0.01 {
                                Text("37°")
                                    .font(.caption2)
                                    .foregroundStyle(Color.teal.opacity(0.85))
                            } else {
                                Text(String(Int(v)))
                                    .font(.caption2)
                            }
                        }
                    }
                }
                AxisMarks(values: [38.5]) { _ in
                    AxisGridLine().foregroundStyle(Color.red.opacity(0.2))
                    AxisValueLabel {
                        Text("38.5°")
                            .font(.caption2)
                            .foregroundStyle(Color.red.opacity(0.85))
                    }
                }
            }
            .chartXAxis {
                if useMonthlyAggregation {
                    // 月度聚合视图：每月一个刻度，显示 “N月”，最多展示全部12个
                    AxisMarks(values: .stride(by: .month)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month())
                    }
                } else if chartTempPoints.count <= 8 {
                    // 数据点较少：直接用实际时间戳作为刻度，确保每个点都有标签
                    AxisMarks(values: chartTempPoints.map { $0.timestamp }) { _ in
                        AxisGridLine()
                        if useAxisDateOnly {
                            AxisValueLabel(format: .dateTime.month().day())
                        } else if useAxisMultiDay {
                            AxisValueLabel(format: .dateTime.month().day().hour())
                        } else {
                            AxisValueLabel(format: .dateTime.hour().minute())
                        }
                    }
                } else {
                    AxisMarks(values: .automatic(desiredCount: axisSpanDays > 30 ? 4 : 5)) { _ in
                        AxisGridLine()
                        if useAxisDateOnly {
                            // 超 14 天：简短 M/d 格式，避免重叠
                            AxisValueLabel(format: .dateTime.month().day())
                        } else if useAxisMultiDay {
                            AxisValueLabel(format: .dateTime.month().day().hour())
                        } else {
                            AxisValueLabel(format: .dateTime.hour().minute())
                        }
                    }
                }
            }
            .chartPlotStyle { $0.padding(.top, 26) }  // 为顶部 annotation 预留空间，防止溢出到按钮行
            .chartXSelection(value: stickyTempSelection)
            .chartGesture { proxy in
                SpatialTapGesture()
                    .onEnded { proxy.selectXValue(at: $0.location.x) }
                    .simultaneously(with: DragGesture().onChanged { value in
                        if abs(value.translation.width) > abs(value.translation.height) {
                            proxy.selectXValue(at: value.location.x)
                        }
                    })
            }
            .frame(height: 220)
            } // end if tempPoints.isEmpty

            // Legend
            HStack(spacing: 16) {
                HStack(spacing: 4) {
                    Circle().fill(Color.red).frame(width: 7, height: 7)
                    Text("体温").font(.system(size: 10)).foregroundStyle(.secondary)
                }
                let shownMedNames = Set(medPoints.map { $0.medicationNameRaw }).subtracting(["其他"])
                ForEach(Array(shownMedNames.sorted()), id: \.self) { name in
                    HStack(spacing: 4) {
                        Rectangle().fill(MedicationCatalog.shared.color(for: name)).frame(width: 14, height: 2)
                        Text(name).font(.system(size: 10)).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Color.green.opacity(0.2))
                        .frame(width: 14, height: 9)
                    Text("正常区间").font(.system(size: 10)).foregroundStyle(.secondary)
                }
            }

            // 聚合模式提示
            if useAggregatedChart {
                Text(useMonthlyAggregation ? "数据跨度超过 3 个月，图表显示每月最高体温" : "数据点较多，图表显示每日最高体温")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
        .sheet(isPresented: $showingCustomPicker) { customPickerSheet }
    }

    // MARK: Trend Section

    @ViewBuilder
    private var trendSection: some View {
        VStack(spacing: 12) {
            // Trend sub-tab chips
            HStack(spacing: 8) {
                ForEach(TrendTab.allCases, id: \.self) { tab in
                    let isDisabled: Bool = {
                        switch tab {
                        case .interval: return allEpisodes.count < 3
                        case .seasonal: return !seasonalDataAvailable
                        }
                    }()
                    Button {
                        trendTab = tab
                    } label: {
                        Text(tab.rawValue)
                    }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(
                        isDisabled ? Color.secondary.opacity(0.4) :
                        (trendTab == tab ? .white : Color.secondary)
                    )
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 10)
                            .fill(isDisabled ? Color.gray.opacity(0.05) :
                                  (trendTab == tab ? Color.blue : Color.gray.opacity(0.1)))
                    )
                    .buttonStyle(.plain)
                    .disabled(isDisabled)
                }
                Spacer()
            }
            .padding(.horizontal)

            switch trendTab {
            case .interval:
                intervalTrendCard
                if selectedIntervalDate != nil {
                    trendSelectedRecordsSection(
                        groups: groupRecordsByYearMonth(selectedIntervalRecords),
                        emptyMessage: "无对应记录"
                    )
                }
            case .seasonal:
                seasonalTrendCard
                if let month = selectedSeasonalMonth {
                    let selectedPoint = seasonalPoints.first { $0.monthLabel == month }
                    trendSelectedRecordsSection(
                        groups: selectedSeasonalGroupedRecords,
                        emptyMessage: selectedPoint?.feverDays == 0 ? "该月无发烧记录" : "无对应记录"
                    )
                }
            }
        }
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var intervalTrendCard: some View {
        let points = intervalPoints
        VStack(alignment: .leading, spacing: 12) {
            Text("发烧间隔趋势")
                .font(.system(size: 15, weight: .bold))

            if allEpisodes.count < 3 {
                ContentUnavailableView(
                    "数据不足",
                    systemImage: "chart.line.uptrend.xyaxis",
                    description: Text("至少需要 3 次发烧记录才能分析间隔趋势")
                )
                .frame(height: 220)
            } else {
                Chart {
                    ForEach(points) { point in
                        LineMark(
                            x: .value("日期", point.startDate),
                            y: .value("间隔(天)", point.intervalDays)
                        )
                        .foregroundStyle(Color.orange)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        // 必须用 linear：catmullRom 样条在尖锐波谷（如 39→18→66 天）处会
                        // 向下过冲，使曲线跌破 y=0 轴。linear 保证连线不低于相邻数据点。
                        .interpolationMethod(.linear)

                        PointMark(
                            x: .value("日期", point.startDate),
                            y: .value("间隔(天)", point.intervalDays)
                        )
                        .foregroundStyle(Color.orange)
                        .symbolSize(50)
                        .annotation(position: .top, spacing: 4) {
                            Text(String(format: "%.1f天", point.intervalDays))
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(Color.orange.opacity(0.85))
                        }
                    }
                }
                // 下限固定为 0，配合 linear 插值确保曲线不会渲染到 y=0 轴下方
                .chartYScale(domain: 0...intervalYMax)
                .chartYAxis {
                    // 用 stride 显式从 0 起步打刻度，保证 “0天” 一定落在绘图区最底部，
                    // 而非被 .automatic 选出的“整数刻度”顶到底部上方，造成数据点看似跌破 0。
                    AxisMarks(values: Array(stride(from: 0, through: intervalYMax, by: intervalYStep))) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text(String(format: "%.0f天", v)).font(.caption2)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.year(.twoDigits).month().day())
                    }
                }
                .chartXSelection(value: stickyIntervalSelection)
                .frame(height: 220)

                Text("X轴为每次发烧的起始日期，Y轴为距上次发烧的间隔天数")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    @ViewBuilder
    private var seasonalTrendCard: some View {
        let points = seasonalPoints
        let maxRatio = points.map { $0.ratio }.max() ?? 0.1
        VStack(alignment: .leading, spacing: 12) {
            Text("季节趋势")
                .font(.system(size: 15, weight: .bold))

            if !seasonalDataAvailable {
                ContentUnavailableView(
                    "数据不足",
                    systemImage: "calendar",
                    description: Text("数据跨度需要达到 12 个月才能分析季节趋势")
                )
                .frame(height: 220)
            } else {
                Chart {
                    ForEach(points) { point in
                        BarMark(
                            x: .value("月份", point.monthLabel),
                            yStart: .value("底", 0.0),
                            yEnd: .value("发烧比例", point.ratio)
                        )
                        .foregroundStyle(
                            selectedSeasonalMonth == point.monthLabel
                                ? Color.red
                                : (point.ratio > 0
                                    ? Color.red.opacity(0.35 + point.ratio / max(maxRatio, 0.01) * 0.55)
                                    : Color.gray.opacity(0.15))
                        )
                        .cornerRadius(4)
                        .annotation(position: .top, spacing: 2) {
                            if point.feverDays > 0 {
                                Text("\(Int((point.ratio * 100).rounded()))%")
                                    .font(.system(size: 8, weight: .semibold))
                                    .foregroundStyle(Color.red.opacity(0.75))
                            }
                        }
                    }
                }
                .chartYScale(domain: 0...(max(maxRatio, 0.05) * 1.35))
                .chartYAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let v = value.as(Double.self) {
                                Text("\(Int((v * 100).rounded()))%").font(.caption2)
                            }
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(position: .bottom) { _ in AxisValueLabel().font(.caption2) }
                }
                .chartXSelection(value: stickySeasonalSelection)
                .frame(height: 220)

                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 2).fill(Color.red.opacity(0.7)).frame(width: 12, height: 12)
                    Text("有发烧记录的天数占该月总天数的比例").font(.system(size: 10)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    // MARK: Month grouping

    private struct DayGroup: Identifiable {
        let id: String
        let header: String
        let items: [RecordDisplayItem]
    }

    private struct MonthGroup: Identifiable {
        let id: String
        let header: String
        let dayGroups: [DayGroup]

        var items: [RecordDisplayItem] { dayGroups.flatMap(\.items) }
    }

    private var groupedRecords: [MonthGroup] {
        groupItemsByMonthAndDay(combinedRecords)
    }

    private var recordListGroups: [MonthGroup] {
        let groups = groupedRecords
        guard groups.isEmpty, let selectedMonth else { return groups }
        // Keep the filter reachable if the last record in the selected month is deleted.
        return [MonthGroup(id: "empty-month", header: monthTitle(selectedMonth), dayGroups: [])]
    }

    private func isLastRecord(_ item: RecordDisplayItem, in groups: [MonthGroup]) -> Bool {
        guard let lastGroup = groups.last,
              let lastDay = lastGroup.dayGroups.last,
              let lastItem = lastDay.items.last else { return false }
        return lastItem.id == item.id
    }

    @ViewBuilder
    private var customPickerSheet: some View {
        NavigationStack {
            Form {
                DatePicker("开始日期", selection: $customStart, in: ...customEnd, displayedComponents: .date)
                DatePicker("结束日期", selection: $customEnd, in: customStart...Date(), displayedComponents: .date)
            }
            .navigationTitle("自定义范围")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showingCustomPicker = false }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var yDomain: ClosedRange<Double> {
        let vals = chartTempPoints.map { $0.value }
        let lo = (vals.min() ?? 36.0) - 0.5
        let hi = (vals.max() ?? 39.0) + 0.5
        return min(lo, 35.5)...max(hi, 38.5)
    }

    /// X 轴时间域：当病程仅含单点（start==end，如只有一条记录的"上次发烧"）时，
    /// 域宽度为 0 会导致 Swift Charts 陷入无限布局循环（CPU 100% 卡死）。
    /// 此处保证域至少有半小时宽度。
    private var xDomain: ClosedRange<Date> {
        let lo = effectiveRangeStart
        let hi = range.end
        if hi > lo { return lo...hi }
        let pad: TimeInterval = 1800
        return lo.addingTimeInterval(-pad)...lo.addingTimeInterval(pad)
    }

    // MARK: Records List

    @ViewBuilder
    private func trendSelectedRecordsSection(groups: [MonthGroup], emptyMessage: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("对应记录")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if isSelecting {
                    let allVisible = groups.flatMap(\.items).map(\.id)
                    let allSelected = !allVisible.isEmpty && allVisible.allSatisfy { selectedIds.contains($0) }
                    Button(allSelected ? "取消全选" : "全选") {
                        if allSelected {
                            selectedIds.subtract(allVisible)
                        } else {
                            selectedIds.formUnion(allVisible)
                        }
                    }
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.blue)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 12)

            if groups.isEmpty {
                Text(emptyMessage)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal)
                    .padding(.bottom, 12)
            } else {
                ForEach(groups) { group in
                    if groups.count > 1 {
                        HStack {
                            Text(group.header)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            if isSelecting {
                                Button("全选本组") {
                                    selectedIds.formUnion(group.items.map(\.id))
                                }
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.blue)
                            }
                        }
                        .padding(.horizontal)
                        .padding(.top, 8)
                        .padding(.bottom, 4)
                        .background(Color(.systemGroupedBackground).opacity(0.6))
                    }

                    ForEach(Array(group.items.enumerated()), id: \.element.id) { index, item in
                        chartRecordRow(
                            item,
                            isLast: index == group.items.count - 1 && group.id == groups.last?.id
                        )
                    }

                    if group.id != groups.last?.id {
                        Divider()
                    }
                }
            }
        }
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
        .padding(.horizontal)
    }

    private func applyMonthFilter(_ month: Date?) {
        selectedMonth = month
        isSelecting = false
        selectedIds = []
        openSwipeRowId = nil
        clearChartSelections()
    }

    @ViewBuilder
    private func monthFilterHeader(group: MonthGroup) -> some View {
        HStack {
            Menu {
                Button {
                    applyMonthFilter(nil)
                } label: {
                    if selectedMonth == nil {
                        Label("全部", systemImage: "checkmark")
                    } else {
                        Text("全部")
                    }
                }

                ForEach(availableMonths, id: \.self) { month in
                    let title = monthTitle(month)
                    Button {
                        applyMonthFilter(month)
                    } label: {
                        if selectedMonth == month {
                            Label(title, systemImage: "checkmark")
                        } else {
                            Text(title)
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(group.header)
                        .font(.system(size: 12, weight: .semibold))
                    Image(systemName: "chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityHint("筛选图表和记录明细")

            Spacer()
            if isSelecting && !group.items.isEmpty {
                Button("全选本组") {
                    selectedIds.formUnion(group.items.map(\.id))
                }
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.blue)
            }
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color(.systemGroupedBackground).opacity(0.95))
    }

    @ViewBuilder
    private func dayGroupContent(_ group: MonthGroup, in groups: [MonthGroup], hideDate: Bool) -> some View {
        ForEach(group.dayGroups) { dayGroup in
            if !dayGroup.header.isEmpty {
                HStack {
                    Text(dayGroup.header)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal)
                .padding(.top, 6)
                .padding(.bottom, 2)
            }

            ForEach(Array(dayGroup.items.enumerated()), id: \.element.id) { _, item in
                chartRecordRow(
                    item,
                    isLast: isLastRecord(item, in: groups),
                    hideDate: hideDate
                )
                .id(item.id)
            }
        }
    }

    @ViewBuilder
    private var recordsListSection: some View {
        let groups = recordListGroups
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("记录明细")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    if isSelecting {
                        let allVisible = groups.flatMap(\.items).map(\.id)
                        let allSelected = !allVisible.isEmpty && allVisible.allSatisfy { selectedIds.contains($0) }
                        Button(allSelected ? "取消全选" : "全选") {
                            if allSelected {
                                selectedIds.subtract(allVisible)
                            } else {
                                selectedIds.formUnion(allVisible)
                            }
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.blue)
                    }
                }
                .padding(.horizontal)
                .padding(.vertical, 12)

                if selectedMonth != nil || groups.count > 1 {
                    LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                        ForEach(groups) { group in
                            Section {
                                dayGroupContent(group, in: groups, hideDate: true)
                            } header: {
                                monthFilterHeader(group: group)
                            }
                        }
                    }
                } else {
                    LazyVStack(spacing: 0) {
                        ForEach(groups) { group in
                            dayGroupContent(group, in: groups, hideDate: true)
                        }
                    }
                }
            }
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal)
        }
    }

    @ViewBuilder
    private func chartRecordRow(_ item: RecordDisplayItem, isLast: Bool, hideDate: Bool = false) -> some View {
        let record = item.record
        let isSelected = selectedIds.contains(record.id)

        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if isSelecting {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 20))
                        .foregroundStyle(isSelected ? Color.blue : Color.secondary)
                        .animation(.easeInOut(duration: 0.15), value: isSelected)
                }

                switch item {
                case .temperature(_, let reading):
                    chartTempRowContent(reading: reading, timestamp: record.timestamp, hideDate: hideDate)
                case .medication(_, let usage):
                    chartMedRowContent(usage: usage, timestamp: record.timestamp, hideDate: hideDate)
                case .combined(_, let reading, let usage):
                    chartCombinedRowContent(reading: reading, usage: usage, timestamp: record.timestamp, hideDate: hideDate)
                }
            }
            .padding(.vertical, 10)
            .padding(.horizontal)
            .background(rowHighlightBackground(isMultiSelected: isSelected, recordId: record.id))
            .contentShape(Rectangle())
            .onTapGesture {
                if openSwipeRowId != nil {
                    openSwipeRowId = nil
                    return
                }
                if isSelecting {
                    if isSelected { selectedIds.remove(record.id) } else { selectedIds.insert(record.id) }
                    if selectedIds.isEmpty { isSelecting = false }
                } else {
                    editingRecord = record
                }
            }
            .onLongPressGesture {
                guard !isSelecting else { return }
                isSelecting = true
                selectedIds.insert(record.id)
            }
            .swipeToDelete(id: record.id, openSwipeId: $openSwipeRowId, isActive: !isSelecting) {
                deleteRecord(record)
            }

            if !isLast {
                Divider().padding(.leading, isSelecting ? 68 : 62)
            }
        }
    }

    // MARK: Chart Row Content Builders

    @ViewBuilder
    private func chartTempRowContent(reading: TemperatureReading, timestamp: Date, hideDate: Bool = false) -> some View {
        let isFever = reading.isFever()
        RoundedRectangle(cornerRadius: 10)
            .fill(isFever ? Color.red.opacity(0.08) : Color.green.opacity(0.1))
            .frame(width: 34, height: 34)
            .overlay(
                Image(systemName: "thermometer.medium")
                    .font(.system(size: 14))
                    .foregroundStyle(isFever ? Color.red : Color.green)
            )
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                Text(String(format: "%.1f°C", reading.value))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isFever ? Color.red : Color.primary)
                Text("· " + reading.positionRaw)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(timestamp.formatted(date: hideDate ? .omitted : .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Spacer()
        if isFever {
            Text(reading.value >= 39.0 ? "高烧" : "发烧")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.red)
                .padding(.horizontal, 9)
                .padding(.vertical, 3)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.red.opacity(0.08)))
        }
    }

    @ViewBuilder
    private func chartMedRowContent(usage: MedicationUsage, timestamp: Date, hideDate: Bool = false) -> some View {
        MedicationCatalog.shared.iconView(for: usage.medicationNameRaw)
        VStack(alignment: .leading, spacing: 2) {
            Text(usage.medicationNameRaw)
                .font(.system(size: 14, weight: .semibold))
            Text(timestamp.formatted(date: hideDate ? .omitted : .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        Spacer()
    }

    @ViewBuilder
    private func chartCombinedRowContent(reading: TemperatureReading, usage: MedicationUsage, timestamp: Date, hideDate: Bool = false) -> some View {
        let isFever = reading.isFever()
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 12) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(isFever ? Color.red.opacity(0.08) : Color.green.opacity(0.1))
                    .frame(width: 34, height: 34)
                    .overlay(
                        Image(systemName: "thermometer.medium")
                            .font(.system(size: 14))
                            .foregroundStyle(isFever ? Color.red : Color.green)
                    )
                Text(String(format: "%.1f°C", reading.value))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isFever ? Color.red : Color.primary)
                Text("· " + reading.positionRaw)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if isFever {
                    Text(reading.value >= 39.0 ? "高烧" : "发烧")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.red)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(Color.red.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            HStack(spacing: 12) {
                MedicationCatalog.shared.iconView(for: usage.medicationNameRaw, size: 34)
                Text(usage.medicationNameRaw)
                    .font(.system(size: 14, weight: .medium))
            }
            Text(timestamp.formatted(date: hideDate ? .omitted : .abbreviated, time: .shortened))
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.leading, 46)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Chart Multi-select Bar

    @ViewBuilder
    private var chartMultiSelectBar: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: 0) {
                Button {
                    isSelecting = false
                    selectedIds = []
                } label: {
                    Text("取消")
                        .foregroundStyle(.blue)
                        .frame(maxWidth: .infinity)
                }

                Divider().frame(height: 20)

                Text(selectedIds.isEmpty ? "未选中" : "已选 \(selectedIds.count) 条")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)

                Divider().frame(height: 20)

                Button {
                    showBatchDeleteConfirm = true
                } label: {
                    Text("删除")
                        .foregroundStyle(selectedIds.isEmpty ? Color.gray : Color.red)
                        .frame(maxWidth: .infinity)
                }
                .disabled(selectedIds.isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.bar)
        }
    }

    // MARK: Actions

    private func deleteRecord(_ record: DataRecord) {
        modelContext.delete(record)
        try? modelContext.save()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func deleteBatch() {
        let toDelete = childRecords.filter { selectedIds.contains($0.id) }
        for record in toDelete { modelContext.delete(record) }
        try? modelContext.save()
        WidgetCenter.shared.reloadAllTimelines()
        selectedIds = []
        isSelecting = false
    }

    // MARK: Import flow

    private func handleFileImport(result: Result<URL, Error>) {
        guard selectedChild != nil else { return }
        switch result {
        case .failure:
            break
        case .success(let url):
            do {
                let importer = CSVImporter()
                csvRawRows = try importer.readRawRows(url: url)
                pendingConfig = ImportConfigStore.load()
                // 始终显示列名映射，让用户确认或调整
                showColumnMappingSheet = true
            } catch {
                importError = error.localizedDescription
                showImportError = true
            }
        }
    }

    private func proceedToValueDetection() {
        let importer = CSVImporter()
        let aliasTable = ImportAliasTable()
        let dataRows = Array(csvRawRows.dropFirst())
        let headerRow = csvRawRows.first ?? []
        var groups: [UnresolvedValueGroup] = []
        let enumFields: [(field: String, displayName: String)] = [
            ("method", "测量方式"),
            ("medication_type", "药品列"),
        ]
        for (i, header) in headerRow.enumerated() {
            let trimmed = header.trimmingCharacters(in: .whitespaces)
            guard let resolvedField = aliasTable.resolveColumnName(trimmed, config: pendingConfig) else { continue }
            guard let fieldInfo = enumFields.first(where: { $0.field == resolvedField }) else { continue }
            let unresolved = importer.detectUnresolvedValues(
                rows: dataRows, columnIndex: i,
                field: resolvedField, config: pendingConfig
            )
            if !unresolved.isEmpty {
                groups.append(UnresolvedValueGroup(
                    id: resolvedField,
                    fieldDisplayName: fieldInfo.displayName,
                    items: unresolved
                ))
            }
        }
        let keywordColumnsExist = pendingConfig.columnMappings.values.contains {
            if case .keywordExtract(_, let extracts) = $0 { return extracts }
            return false
        }
        if !groups.isEmpty || keywordColumnsExist {
            valueMappingInput = ValueMappingInput(
                valueGroups: groups,
                config: pendingConfig,
                hasKeywordColumns: keywordColumnsExist
            )
        } else {
            proceedToParse()
        }
    }

    private func proceedToParse() {
        guard let child = selectedChild else { return }
        let importer = CSVImporter()
        do {
            let parsed = try importer.parseRows(csvRawRows, childId: child.id, config: pendingConfig)
            let childId = child.id
            let existingRecords = (try? modelContext.fetch(
                FetchDescriptor<DataRecord>(predicate: #Predicate { $0.childId == childId })
            )) ?? []
            let deduped = importer.deduplicated(parseResult: parsed, existingRecords: existingRecords)
            importPreviewResult = deduped
        } catch let error as CSVImportError {
            importError = error.errorDescription
            showImportError = true
        } catch {
            importError = error.localizedDescription
            showImportError = true
        }
    }

    private func showToast(_ message: String) {
        toastMessage = message
        Task {
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            toastMessage = nil
        }
    }
}

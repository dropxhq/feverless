## 1. 选中状态与重置

- [x] 1.1 在 `ChartView` 新增三个选中态：`@State selectedSeasonalMonth: String?`、`@State selectedIntervalDate: Date?`、`@State selectedTempDate: Date?`
- [x] 1.2 扩展现有 `onChange(of: timeRange / perspective / trendTab)` 重置块，将三个选中态一并置 `nil`

## 2. 选中 → 记录映射（计算属性）

- [x] 2.1 新增 `selectedSeasonalRecords`：当前孩子 `childRecords` 中月份等于 `selectedSeasonalMonth` 且含发烧体温的记录，按年份分组（header "yyyy年M月"），时间倒序
- [x] 2.2 新增 `selectedIntervalEpisode` / `selectedIntervalRecords`：由 `selectedIntervalDate` 就近吸附反查 `FeverEpisode`，取 `[ep.start, ep.end ?? now]` 区间内记录，时间倒序
- [x] 2.3 新增 `selectedTempRecordId`：由 `selectedTempDate` 就近吸附到数据点；聚合模式映射到对应桶时间范围首条记录的 `DataRecord.id`
- [x] 2.4 确认上述映射输入均来自 memoized `childRecords`，不触发 `EpisodeCache` 重建

## 3. 季节趋势柱状图下钻

- [x] 3.1 给季节趋势 `Chart` 添加 `.chartXSelection(value: $selectedSeasonalMonth)`
- [x] 3.2 在 `seasonalTrendCard` 图表正下方按 `selectedSeasonalMonth` 就地展开 inline 卡片，复用 `chartRecordRow` + 年份分组渲染
- [x] 3.3 处理空态：选中 `feverDays == 0` 的月份时显示"该月无发烧记录"占位

## 4. 间隔趋势折线图下钻

- [x] 4.1 给间隔趋势 `Chart` 添加 `.chartXSelection(value: $selectedIntervalDate)`
- [x] 4.2 在 `intervalTrendCard` 图表正下方按选中点展开 inline 卡片，复用 `chartRecordRow` 渲染对应病程记录
- [x] 4.3 重新选中另一个点时正确切换卡片内容

## 5. 体温曲线点击定位

- [x] 5.1 给体温曲线 `Chart` 添加 `.chartXSelection(value: $selectedTempDate)`
- [x] 5.2 用 `ScrollViewReader` 包裹记录明细列表，给每行 `chartRecordRow` 套 `.id(record.id)`
- [x] 5.3 选中体温点时 `scrollTo(selectedTempRecordId, anchor: .center)` 并临时高亮对应行底色
- [x] 5.4 验证聚合模式（每日/每月最高）下定位到桶内首条记录

## 6. 复用交互与一致性

- [x] 6.1 确认 inline 卡片记录行可点击编辑（`editingRecord`）、侧滑删除（`openSwipeRowId`）、长按多选（`isSelecting`/`selectedIds`）
- [x] 6.2 确认趋势视角下多选触发底部多选条 `chartMultiSelectBar` 正常工作

## 7. 验证

- [x] 7.1 通过 `mcp_xcode-tools_XcodeListNavigatorIssues` 或 `XcodeRefreshCodeIssuesInFile` 确认无编译报错
- [x] 7.2 手测：三个图表选中/取消/切档/切视角行为符合 spec，无 X 轴零宽度或主线程卡顿
- [x] 7.3 `openspec validate "chart-tap-to-detail"` 通过

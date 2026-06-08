## Context

图表页（`ChartView.swift`）有三个图表：体温曲线（折线）、间隔趋势（折线）、季节趋势（柱状）。全部为只读，无法从数据点下钻到记录。部署目标 iOS 26，Swift Charts 全套选中 API 可用。

历史上图表多次踩坑：X 轴域宽度为 0 触发布局死循环、`childRecords`/`episodes` 被重复计算导致主线程卡死（已用 `EpisodeCache` 按签名 memoize 解决）。因此本设计须避免在选中态变化时重算昂贵数据，并避免新的零宽度/无限循环风险。

现有可复用资产：
- `RecordDisplayItem` + `combinedRecords` / `groupedRecords`：把 `DataRecord` 拍平为可渲染行。
- `chartRecordRow(_:isLast:)`：渲染单行，已内置点击编辑、长按多选、侧滑删除。
- 选中态重置逻辑：`onChange(of: timeRange/perspective/trendTab)` 已清空 `isSelecting/selectedIds/openSwipeRowId`。

## Goals / Non-Goals

**Goals:**
- 三个图表均支持点击数据点 → 查看对应记录。
- 季节趋势、间隔趋势：在图表正下方就地展开 inline 记录卡片，复用 `chartRecordRow` 的完整交互（编辑/侧滑删除/多选）。
- 体温曲线：点击点 → 高亮并滚动定位到下方既有"记录明细"列表对应行（不新增卡片）。
- 选中态在切换视角/子档/时间范围时清除。

**Non-Goals:**
- 不改数据模型、不引入新依赖。
- 不为图表新增缩放/拖动浏览（仅"选中"）。
- 不改 CSV、Widget、首页。

## Decisions

### 决策 1：选中机制用声明式 `chartXSelection`
- 季节趋势柱状图 X 轴为月份字符串 → `.chartXSelection(value: $selectedSeasonalMonth)`，绑定 `String?`，按 `monthLabel` 反查 `SeasonalPoint`。
- 间隔趋势、体温曲线 X 轴为 `Date` → `.chartXSelection(value: $selectedDate)`，绑定 `Date?`，就近吸附到最近的数据点（取与候选点 `timestamp`/`startDate` 时间差最小者）。
- **替代方案**：`chartOverlay` + `DragGesture` + `proxy.value(atX:)` 手动命中。否决：代码更重，且正是历史上引发布局问题的写法。

### 决策 2：三处选中态用各自独立的 `@State`，互不串扰
- `@State selectedSeasonalMonth: String?`
- `@State selectedIntervalDate: Date?`
- `@State selectedTempDate: Date?`
- 切换 `perspective`/`trendTab`/`timeRange` 时一并置 `nil`（扩展现有 `onChange` 重置块）。

### 决策 3：inline 详情卡片复用 `chartRecordRow`，数据走 memoized 过滤
- 新增计算属性把"选中 → 对应记录"映射为 `[RecordDisplayItem]`：
  - 季节：`childRecords` 中 `month == 选中月 && 该记录含发烧体温`，按年份分组（复用 `groupedRecords` 的分组思路，header 改 `yyyy年M月`）。
  - 间隔：先由选中 `startDate` 反查 `FeverEpisode`，再取 `[ep.start, ep.end ?? now]` 内的 `childRecords`。
- 卡片直接 `ForEach` 调 `chartRecordRow`，多选/侧滑/编辑状态沿用页面级 `isSelecting/selectedIds/openSwipeRowId/editingRecord`，与体温曲线列表共用同一套，零额外状态。
- **性能**：映射只在 `selected*` 变化时随 body 重算，输入是已 memoized 的 `childRecords`，不触发 `EpisodeCache` 重建。

### 决策 4：体温曲线用 ScrollViewReader 高亮+定位，不弹卡片
- 给记录明细每行套 `.id(record.id)`，外层 `ScrollViewReader`。
- 选中体温点 → 解析对应 `DataRecord.id`（聚合模式下点映射到桶内"最高体温"那条记录的当天/当月，定位到该桶首条记录）→ `proxy.scrollTo(id, anchor: .center)` + 临时高亮底色。
- **替代方案**：体温曲线也弹独立卡片。否决：下方已有完整列表，重复展示且割裂体验（已与用户确认选 X 高亮方案）。

### 决策 5：空/边界态
- 选中后无对应记录（理论上柱>0 必有记录，但聚合/数据竞态可能为空）→ inline 卡片显示轻量"无对应记录"占位，而非空白。
- 季节柱 `feverDays == 0`（灰柱）→ 允许选中但卡片提示该月无发烧记录。

## Risks / Trade-offs

- [声明式 `chartXSelection` 对字符串 X 轴（季节月份）的吸附行为需实测] → 若行为不稳，回退为按选中标签精确匹配 `monthLabel`；月份是离散类目轴，命中应稳定。
- [inline 卡片复用页级多选状态，可能与体温曲线列表的多选语义混淆] → 切换视角/子档已重置选中态；趋势视角下只有 inline 卡片这一处列表，不会与体温列表同时出现。
- [聚合模式下体温点 → 记录定位不唯一（一个点代表一天/一月多条）] → 约定定位到该桶时间范围内首条记录，文档化此行为。
- [选中态变化引起 body 重算，担心卡顿] → 过滤输入均为 memoized 数据，且数据集已有阈值聚合，重算成本可控。

## Open Questions

- 无（方向性决策已与用户确认：全部图表、就地展开、体温曲线用高亮定位、inline 行完整复用编辑/删除/多选）。

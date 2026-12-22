## Context

体温曲线视角（`ChartView.swift`）当前结构：整页一个 `ScrollView` + `ScrollViewReader`，依次为「视角 Picker → 区间档 → 体温折线图 → 记录明细」。记录明细由 `recordsListSection` 渲染：`groupedRecords` 把 `combinedRecords` 按「yyyy年M月」分组为 `MonthGroup`，当 `groups.count > 1` 时显示普通（非吸顶）月份头，行用 `chartRecordRow` 渲染（内置点击编辑、长按多选、侧滑删除）。

`range`（由区间档 `timeRange` 解析）是**唯一时间真相**，同时驱动图表 X 轴与 `combinedRecords`（列表数据）。

历史约束：
- 图表 X 轴域宽度为 0 会触发布局死循环；`childRecords`/`episodes` 经 `EpisodeCache` 按签名 memoize，避免选中态变化时重算。
- 刚完成的 chart-tap-to-detail 依赖**最外层 `ScrollViewReader` + 行 `.id(record.id)`**：点体温点 → 解析 `DataRecord.id` → `scrollProxy.scrollTo(id, anchor: .center)` + 高亮。

参考交互：银行流水——固定筛选栏 + 日期分组头。本设计把「固定筛选栏」与「月份分组头」合并为**可点击筛选的 sticky 月份头**。

## Goals / Non-Goals

**Goals:**
- 跨多月时，月份头吸顶；上滑时图表/视角 Picker/区间档滚走，当前月份头钉顶并被下一月顶替。
- sticky 月份头即筛选入口：弹菜单（全部 + 各可用月份），选某月 → 收窄 `range` 到该月（图表 X 轴与列表统一，方案 A）。
- 月内新增按日分组头（不吸顶），行内时间简化为时刻。
- 保持单一 `ScrollView` + `ScrollViewReader`，不破坏 chart-tap-to-detail。
- 仅体温曲线视角；趋势视角下钻卡片不变。

**Non-Goals:**
- 不拆分为嵌套滚动容器。
- 不改数据模型、CSV、Widget、首页、趋势视角 inline 卡片。
- 不为短区间（本次/上次发烧、7天、昨天）引入月份头。

## Decisions

### 决策 1：sticky 用 `LazyVStack(pinnedViews: [.sectionHeaders])`，留在同一 ScrollView
- `recordsListSection` 内层由 `VStack` 改为 `LazyVStack(pinnedViews: [.sectionHeaders])`，每个 `MonthGroup` → 一个 `Section { 日分组+行 } header: { monthFilterHeader }`。
- 因为仍是最外层那个 `ScrollView` 的子内容，`ScrollViewReader` 与行 `.id(record.id)` 保持不变 → chart-tap-to-detail 无需改动滚动架构。
- **替代方案**：拆成「固定栏 + 独立列表 ScrollView」（最贴近银行）。否决：需把 tap 定位的 proxy 迁到内层、处理嵌套滚动手势，改动大且有回归风险。

### 决策 2：月份筛选并入 `range`（方案 A，单一真相）
- 新增 `@State selectedMonth: Date?`（自然月月初，`nil` = 由区间档主导）。
- `range` 解析在 `timeRange` 基础上叠加：当 `selectedMonth != nil` 时，覆盖为该自然月 `[月初, min(下月初, now)]`。
- 图表 X 轴与 `combinedRecords` 都读 `range` → 选月后图表与列表同时收窄到该月，二者始终一致。
- **替代方案 B**：选月只缩图表 X 轴、列表仍多月并滚动定位。否决：图表与列表数据不一致，已与用户确认采用 A。

### 决策 3：月份头是 `Menu`，菜单含「全部」+ 可用月份
- 可用月份来自当前区间档下数据的去重月份集合（`selectedMonth == nil` 时即 `groupedRecords` 的各 key；已选某月时需基于父区间重新枚举，见决策 5）。
- 选「全部」→ `selectedMonth = nil`；选某月 → 将该月月初存入 `selectedMonth`。
- 这样切月 / 回到全部都不必滚回顶部去点区间档。

### 决策 4：月内按日分组（不吸顶）
- 在 `MonthGroup` 内对 `items` 按 `Calendar.startOfDay` 再分组为日级子组，日头为普通视图（如「5月31日」）随内容滚动。
- 行内时间显示从「日期+时刻」简化为仅时刻（日期已在日头）。`chartRecordRow` 增加一个「是否隐藏日期」的参数或新增轻量变体，避免影响趋势视角复用处。
- 仅月份头进入 `pinnedViews`，日头不 pin。

### 决策 5：显示条件与父区间记忆
- sticky 月份头 + 筛选仅在「跨多月」时出现，沿用 `groups.count > 1` 判定（主要为「全部」档；7天恰好跨月边界时也会出现 2 组，可接受）。
- 选中某月后 `range` 收窄为单月 → `groups.count == 1`，此时月份头**仍需显示且可切换**。因此「是否显示月份头」的判断不能只看收窄后的 `groups`，需基于**父区间**（`selectedMonth == nil ? groupedRecords.count > 1 : true`）。
- 月份菜单的「可用月份」列表在已选月时基于父区间（`timeRange` 对应范围）的全部记录枚举，保证能切到其它月与「全部」。

### 决策 6：选中态重置
- 切换 `perspective` / `timeRange` / `trendTab` 时，连同既有 `isSelecting/selectedIds/openSwipeRowId/clearChartSelections()` 一并把 `selectedMonth` 置 `nil`（扩展现有 `onChange` 重置块）。

## Risks / Trade-offs

- [pinned 月份头可能遮挡 chart-tap-to-detail 的 `scrollTo` 目标行] → `scrollTo` 的 `anchor` 由 `.center` 调整为略偏上或在定位时考虑 header 高度；回归测试体温点击定位。
- [上滑后视角 Picker/区间档滚走，仅剩月份头] → 接受（更像银行、腾出空间）；切月/回全部改由月份头菜单完成，无需滚回。
- [`LazyVStack` 懒加载下 `.id(record.id)` 行未渲染时 `scrollTo` 可能不命中] → `scrollTo` 会驱动懒加载滚动到目标；若实测不稳，回退为先定位月/日再高亮。
- [日期简化时刻后趋势视角复用 `chartRecordRow` 处显示异常] → 用参数控制，仅体温曲线明细传「隐藏日期」，趋势 inline 卡片保持原样。
- [7天档跨月边界出现 2 组月份头略显多余] → 可接受；如需更严格可把显示条件收紧为仅 `.all`/跨月 `.custom`。

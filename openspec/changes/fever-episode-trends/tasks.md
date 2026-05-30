## 1. 底层：发烧病程检测

- [x] 1.1 在 `FeverEpisode` 增加 `endDate: Date?` 字段
- [x] 1.2 在 `FeverEpisodeDetector` 新增 `allEpisodes(for:) -> [FeverEpisode]`：高温读数按 `record.timestamp` 排序，相邻间隔 > 24h 切段，每段回填 start/end/isOngoing
- [x] 1.3 将回溯断点常量由 12h 统一为 24h；`currentEpisode` 复用 `allEpisodes().last` 并回填 endDate
- [x] 1.4 验证首页 `HomeView` 的"发烧中"判定在 24h 断点下行为正确（跨夜复烧归为同一次）

## 2. 图表页：分析视角分层

- [x] 2.1 在 `ChartView` 顶部加入 `Picker(.segmented)` 切换"体温曲线 / 趋势"，新增视角 `@State`
- [x] 2.2 `body` 按视角条件渲染：体温曲线显示区间档 + 折线图 + 明细列表；趋势显示趋势卡片
- [x] 2.3 视角切换、子档切换时复用 `onChange` 重置 `isSelecting / selectedIds / openSwipeRowId`

## 3. 体温曲线：病程区间档

- [x] 3.1 `ChartTimeRange` 增加 `.currentEpisode`、`.lastEpisode` 档位
- [x] 3.2 区间档主档位改为 本次发烧/上次发烧/7天/全部；昨天/自定义 移入下拉菜单
- [x] 3.3 `range` 计算支持病程档：返回 `[episode.start, episode.end ?? now]`
- [x] 3.4 无发烧史时"本次发烧"置灰、病程 < 2 次时"上次发烧"置灰；默认档无发烧史时回退"7天"

## 4. 趋势：间隔趋势图

- [x] 4.1 计算当前孩子全部历史 `allEpisodes`，生成相邻病程起点间隔（天，保留一位小数）数据
- [x] 4.2 用 Swift Charts 渲染间隔趋势图：X=起始日期，Y=间隔天数
- [x] 4.3 病程 < 3 次时子档置灰并提示"至少需要 3 次发烧记录才能分析间隔趋势"

## 5. 趋势：季节趋势子档

- [x] 5.1 将 `seasonalPoints` 提级为"季节趋势"子档，移除原"全部 + 跨度>1年"隐式触发
- [x] 5.2 判定口径改为当前孩子全程数据跨度 ≥ 12 个月，不足时子档置灰

## 6. 验证

- [x] 6.1 通过 Xcode 确认无编译报错
- [ ] 6.2 手测：单次发烧、多次发烧、跨夜复烧、无发烧史、跨度<1年与>1年各场景下视角与档位行为正确

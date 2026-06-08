## ADDED Requirements

### Requirement: 体温趋势折线图
图表页 SHALL 使用 Swift Charts 渲染当前发烧周期内的体温折线图。数据源改为查询 `DataRecord`，遍历 `DataRecord.temperatures` 展开 `TemperatureReading` 作为图表点；Y 轴参考线（37.0°C）和发烧阈值线通过 `TemperaturePositionCatalog` 动态获取（默认腋下阈值 37.5°C）。

#### Scenario: 展示折线图
- **WHEN** 存在当前发烧周期的 DataRecord 含 TemperatureReading
- **THEN** 折线图展示各读数点，Y 轴包含 36–40°C 范围

#### Scenario: 无数据时
- **WHEN** 无任何 DataRecord 或所有 DataRecord.temperatures 均为空
- **THEN** 展示空状态占位图

---
### Requirement: 用药标记
图表页 SHALL 在折线图上用 `RuleMark`（竖线）标注每次用药时间。数据源改为遍历 `DataRecord.medications`，取父 `DataRecord.timestamp` 作为标注时间；颜色通过 `MedicationCatalog.shared.findByCanonicalName()` 查找（布洛芬黄色、对乙酰氨基酚蓝色，其他灰色）。

#### Scenario: 用药时间标注
- **WHEN** DataRecord.medications 包含布洛芬 MedicationUsage
- **THEN** 对应 timestamp 出现黄色竖线标注

---
### Requirement: 时间范围筛选
体温曲线视角 SHALL 提供区间筛选档，主档位为"本次发烧 / 上次发烧 / 7天 / 全部"，默认"本次发烧"（无发烧史时回退到"7天"）；"昨天 / 自定义"收纳进下拉菜单。日历档（7天/全部/昨天/自定义）按日历区间筛选，病程档（本次/上次发烧）按发烧病程区间筛选。

#### Scenario: 切换时间范围
- **WHEN** 用户点击"7天"
- **THEN** 图表 X 轴扩展为最近 7 天，展示全部记录

#### Scenario: 下拉菜单选择昨天
- **WHEN** 用户在下拉菜单中选择"昨天"
- **THEN** 图表展示昨天的记录

### Requirement: 记录明细列表
图表页 SHALL 在图表下方展示当前时间范围内的所有 DataRecord，按 timestamp 倒序排列。每个 DataRecord 可展开显示其所有 TemperatureReading 和 MedicationUsage。测量方式显示 `TemperatureReading.positionRaw`（即 canonicalName，如"腋下"）。

#### Scenario: 展示含多体温的记录
- **WHEN** DataRecord 包含两个 TemperatureReading
- **THEN** 记录行展示"腋下 38.0°C · 额温 37.8°C · 10:30"

---

### Requirement: 分析视角分层
图表页 SHALL 在顶部提供分段控制器（`Picker(.segmented)`）切换"体温曲线 / 趋势"两个分析视角，默认"体温曲线"。区间筛选档与记录明细列表 SHALL 仅在"体温曲线"视角显示；"趋势"视角 SHALL 隐藏区间筛选档与常驻记录明细列表，但当用户在趋势图表中选中某个数据点时，SHALL 在该图表正下方就地展开对应记录的 inline 明细卡片。

#### Scenario: 默认体温曲线视角
- **WHEN** 用户进入图表页
- **THEN** 顶部分段控制器选中"体温曲线"，展示区间筛选档、体温折线图与记录明细列表

#### Scenario: 切换到趋势视角
- **WHEN** 用户点击"趋势"
- **THEN** 区间筛选档与常驻记录明细列表隐藏，展示趋势卡片（未选中任何数据点时不展示 inline 明细卡片）

#### Scenario: 视角切换重置选择状态
- **WHEN** 用户在多选状态下切换视角或区间档
- **THEN** 多选状态、已选记录、侧滑状态被重置，且各图表的数据点选中态（季节月份、间隔点、体温点）被清空

---

### Requirement: 病程区间档
体温曲线视角 SHALL 在区间筛选档中提供"本次发烧""上次发烧"两档，与"7天""全部"并列。"本次发烧" SHALL 对应 `allEpisodes` 的最近一段（不论是否进行中）；"上次发烧" SHALL 对应倒数第二段。选中病程区间档时，体温折线图与记录明细列表 SHALL 仅展示 `[episode.start, episode.end ?? now]` 区间内的记录。"昨天""自定义"档 SHALL 收纳进下拉菜单。

#### Scenario: 查看本次发烧
- **WHEN** 用户选择"本次发烧"
- **THEN** 折线图与明细列表展示最近一段发烧病程区间内的记录

#### Scenario: 上次发烧不存在时置灰
- **WHEN** 当前孩子发烧病程少于 2 次
- **THEN** "上次发烧"档位置灰不可点

#### Scenario: 从未发烧时本次发烧置灰
- **WHEN** 当前孩子无任何发烧病程
- **THEN** "本次发烧"档位置灰不可点

---

### Requirement: 发烧间隔趋势图
趋势视角 SHALL 提供"间隔趋势"子档，使用 Swift Charts 渲染相邻发烧病程**起点之间**的间隔（方案 B）随时间的变化。X 轴 SHALL 为每次发烧的起始日期，Y 轴 SHALL 为距上次发烧的天数（保留一位小数）。趋势点数 SHALL 为当前孩子全部历史病程数减一（进行中的最后一段贡献最后一个点）。当前孩子全部历史发烧病程少于 3 次时，子档 SHALL 置灰并提示"至少需要 3 次发烧记录才能分析间隔趋势"。

#### Scenario: 展示间隔趋势
- **WHEN** 当前孩子有 4 次发烧病程
- **THEN** 间隔趋势图展示 3 个数据点，Y 轴为相邻病程起点间隔天数

#### Scenario: 发烧次数不足
- **WHEN** 当前孩子发烧病程少于 3 次
- **THEN** "间隔趋势"子档置灰并提示需要至少 3 次发烧记录

#### Scenario: 间隔随时间收窄
- **WHEN** 相邻病程间隔逐次减小
- **THEN** 趋势线整体向下，提示发烧趋于频繁

---

### Requirement: 季节趋势子档
趋势视角 SHALL 提供"季节趋势"子档，复用既有月度发烧占比统计（`seasonalPoints`），展示各月份有发烧记录天数占该月总天数的比例。该子档 SHALL 仅在当前孩子**全程数据跨度 ≥ 12 个月**（首条到末条记录）时可用，不足时置灰。原"全部档 + 跨度 > 1 年自动触发季节图"的隐式入口 SHALL 移除。

#### Scenario: 数据跨度满足时可用
- **WHEN** 当前孩子首条与末条记录跨度超过 12 个月
- **THEN** "季节趋势"子档可用，展示各月份发烧天数占比柱状图

#### Scenario: 数据跨度不足时置灰
- **WHEN** 当前孩子数据跨度不足 12 个月
- **THEN** "季节趋势"子档置灰

---

### Requirement: 季节趋势柱状图下钻
季节趋势子档 SHALL 支持通过 `chartXSelection` 选中某月柱子。选中后 SHALL 在图表正下方就地展开该月的发烧记录 inline 卡片，记录来源为当前孩子全部 `DataRecord` 中**月份等于选中月且含发烧体温**的记录，跨年份聚合并按年份分组（header 形如"2026年7月"），按时间倒序排列。记录行 SHALL 复用既有 `chartRecordRow` 渲染，支持点击编辑、侧滑删除与长按多选。

#### Scenario: 点击月份柱子展开记录
- **WHEN** 用户点击"7月"柱子
- **THEN** 图表下方展开卡片，按年份分组列出所有 7 月发烧记录

#### Scenario: 切换子档清除季节选中
- **WHEN** 用户从"季节趋势"切换到"间隔趋势"或切回"体温曲线"
- **THEN** 季节柱选中态被清除，inline 卡片消失

#### Scenario: 选中无发烧记录的月份
- **WHEN** 用户点击 `feverDays == 0` 的灰色月份柱
- **THEN** inline 卡片提示该月无发烧记录

---

### Requirement: 间隔趋势折线图下钻
间隔趋势子档 SHALL 支持通过 `chartXSelection` 选中折线上的数据点（按时间就近吸附）。选中后 SHALL 在图表正下方就地展开该点对应那一段发烧病程的记录 inline 卡片，记录来源为 `[episode.startDate, episode.endDate ?? now]` 区间内当前孩子的全部 `DataRecord`，按时间倒序排列。记录行 SHALL 复用既有 `chartRecordRow` 渲染，支持点击编辑、侧滑删除与长按多选。

#### Scenario: 点击间隔点展开病程记录
- **WHEN** 用户点击间隔趋势上的某个数据点
- **THEN** 图表下方展开卡片，列出该点对应发烧病程区间内的所有记录

#### Scenario: 重新选中另一个点
- **WHEN** 用户已选中一个点后点击另一个数据点
- **THEN** inline 卡片内容切换为新选中点对应病程的记录

---

### Requirement: 体温曲线点击定位
体温曲线子档 SHALL 支持通过 `chartXSelection` 选中折线上的数据点（按时间就近吸附）。选中后 SHALL 不新增 inline 卡片，而是在下方既有"记录明细"列表中高亮并滚动定位（`ScrollViewReader`）到对应 `DataRecord` 行。聚合模式（每日/每月最高）下，选中点 SHALL 定位到对应聚合桶时间范围内的首条记录。

#### Scenario: 点击体温点定位记录
- **WHEN** 用户点击体温曲线上的某个数据点
- **THEN** 下方记录明细列表滚动到对应记录行并临时高亮

#### Scenario: 聚合模式下定位
- **WHEN** 图表处于每日/每月聚合模式，用户点击某聚合点
- **THEN** 列表定位到该聚合桶时间范围内的首条记录
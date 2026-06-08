## MODIFIED Requirements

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

## ADDED Requirements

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

### Requirement: 间隔趋势折线图下钻
间隔趋势子档 SHALL 支持通过 `chartXSelection` 选中折线上的数据点（按时间就近吸附）。选中后 SHALL 在图表正下方就地展开该点对应那一段发烧病程的记录 inline 卡片，记录来源为 `[episode.startDate, episode.endDate ?? now]` 区间内当前孩子的全部 `DataRecord`，按时间倒序排列。记录行 SHALL 复用既有 `chartRecordRow` 渲染，支持点击编辑、侧滑删除与长按多选。

#### Scenario: 点击间隔点展开病程记录
- **WHEN** 用户点击间隔趋势上的某个数据点
- **THEN** 图表下方展开卡片，列出该点对应发烧病程区间内的所有记录

#### Scenario: 重新选中另一个点
- **WHEN** 用户已选中一个点后点击另一个数据点
- **THEN** inline 卡片内容切换为新选中点对应病程的记录

### Requirement: 体温曲线点击定位
体温曲线子档 SHALL 支持通过 `chartXSelection` 选中折线上的数据点（按时间就近吸附）。选中后 SHALL 不新增 inline 卡片，而是在下方既有"记录明细"列表中高亮并滚动定位（`ScrollViewReader`）到对应 `DataRecord` 行。聚合模式（每日/每月最高）下，选中点 SHALL 定位到对应聚合桶时间范围内的首条记录。

#### Scenario: 点击体温点定位记录
- **WHEN** 用户点击体温曲线上的某个数据点
- **THEN** 下方记录明细列表滚动到对应记录行并临时高亮

#### Scenario: 聚合模式下定位
- **WHEN** 图表处于每日/每月聚合模式，用户点击某聚合点
- **THEN** 列表定位到该聚合桶时间范围内的首条记录

# 第一章敌人重做：实施与验证记录

日期：2026-10-31。依据：[获批实施计划](../plans/2026-10-29-chapter-one-enemy-rework.md)。

本会话在原工作区顺序完成任务1～11，之后使用三名Terra审查者分别审查战斗结算、意图决策和随机／存档。未提交或推送，未运行全量测试。数值是获批首版基线，不能将规则诊断通过等同于平衡验收。

## 已实现

| 任务 | 结果与主要职责 |
| --- | --- |
| 1 | 第六条整局battle随机流；布局与出生点冻结、开战工作快照、战后随机及角色状态原子提交 |
| 2 | AttackComponentRules统一近战／远程／不限，双模组默认组件；两版同名打击和招架 |
| 3 | BattleCardPathMovement固定目的地重验；玩家／怪物冲锋共享规则，退射和静水潜伏及AI组合选点 |
| 4 | BattleDeathService＋TenacityStatus，在死亡开头拦截含斩杀的死亡，最高9层且战后清理 |
| 5 | EnemyDecisionTree分层加权抽选、真实手牌方案证明、指定／类别／不限步骤、独立预算、实际目标继承、健康时软留牌 |
| 6 | 刀手、弩手、饥饿鱼人、鱼叉鱼人固定8张牌组与专属意图；水域／坚韧新能力替代旧分支 |
| 7 | 敌方爪牙物件与胜利判断；腕足所有权、共享打击覆盖、目标和显示 |
| 8 | KrakenAbility生腕／回收／清理；两张专属牌、10张牌组与两套方案，删除旧AP倍率与额外抽牌 |
| 9 | 沉湖猎团双模组牵引切割、1＋3／4＋0公开轰落、协作顺序、两版险恶预兆真实牌库检索 |
| 10 | 首次精英入场排除上次并固定消费一次enemies随机；预览仅类型、冻结结果、重载与失败回滚 |
| 11 | 敌人详情、公开区域预警、腕足显示；项目skill随机契约、ID表、设计／更新状态及本记录 |

新增17张静态怪物卡（enemy_043～059）；完整登记143种卡牌定义，含117项静态与26项动态定义。没有改变玩家牌池统计。猎团使用现有立绘占位，腕足采用简单图形；本计划没有新增美术任务。

BattleController仅增加流程委托／共享接口调用，专属能力、方案证明、协作评分、随机快照、结果写回分别有独立模块。

## 独立审查与修复

| 发现 | 修复与验证 |
| --- | --- |
| 自动进入精英格可能以普通战斗等级构建 | SetupService按房间类型统一校正；elite_entry_sequence通过真实自动入口验证 |
| 战斗结束在结果存档成功前写回真实角色 | BattleResult携带角色副本，由AdventureBattlePartyCommit写入事务草稿；保存失败保留原角色、随机和待处理战斗 |
| 当前存档仍可能接受缺完整布局的旧战斗格式 | 待处理战斗必须generation版本2且布局有效；构建有battle_id的场景同样拒绝旧版本 |
| 牵引投影误把移动者旧格当阻挡 | 只移除移动者旧身体占格，仍检查其他单位、物件和地表；加入旧格物件断言 |
| AP不足时开场移动要求完整组合证明，导致可执行前半段也不移动 | 完整方案不可达时按独立预算评分可执行步骤，继承目标仍受真实前一步约束 |
| 扑食评分仅看距离，未验证移动后是否真能攻击 | 使用行动的假想起点与共享移动投影；可达＋10、被围堵不加分均有断言 |
| 追斩物件支持中的动态类型推断错误 | 显式float类型；实际伤害基线复测通过 |
| 默认双模组的资料槽与组件不一致，反向配置未覆盖 | 敌人默认槽统一解析；反向近战默认及实际槽断言通过 |

随机与意图审查者已对各自问题的最终修复做只读复核，未报告确定的剩余阻塞；战斗审查者未报告确定问题。后续新增回归均由主智能体运行。

## 实际测试范围

使用本机Godot 4.7.2。下列31个相关诊断场景最后一次运行均退出0；新诊断有PASS，旧诊断有completed／failures=0，最终日志没有解析错误或SCRIPT ERROR。发现失败后修复并只复跑对应项目。没有执行全仓诊断脚本。

| 分组 | 相关诊断（文件均在tools/diagnostics，后缀_check） |
| --- | --- |
| 随机与冒险 | battle_random_stream、run_random_streams、run_random_content、run_random_transaction、battlefield_features、elite_entry_sequence、adventure_encounter_content、adventure_encounter_preview、adventure_hex_save |
| 组件与相邻共享功能 | enemy_attack_modes、card_identity_rules、ranger_weapons、ranger_basic_split、ranger_traps |
| 移动与死亡 | nested_card_movement、charge_landing、druid_common_cards、chapter_two_enemy、tenacity_death、curse_system |
| 意图与展示 | enemy_decision_tree、enemy_special_schemes、enemy_intent_schemes、enemy_intent_v2、enemy_inspection |
| 本批敌人 | chapter_one_common_rework、chapter_one_enemy、enemy_minion_objects、kraken_rework、sunken_hunt、sinister_omen |

重点自动断言包括：保存失败与干净入场的一致性、同场重开／两场续接／错误ID与重复结果、首领布局恢复、精英三候选与单候选准确消费、实际入场A→B→A、角色结果原子性；真实牌实体预留、目标死亡不重选、AP不足部分组合、无预警区域牌过滤；退射后代位移／占格／击杀／眩晕边界；坚韧斩杀／生命损失／重复通知；四普通敌人实际伤害基线、水上回合收益；腕足所有权、数量与生命、回收收益与优先级、绞杀不叠加、区域伤害及中心占格、险恶预兆真实抽牌。

日志目录：`../mydeck-artifacts/logs/enemy-rework/`。部分测试曾有失败的历史日志，最终优先读同名`-final2.log`，其次`-final.log`，再读原名`.log`；不将历史失败日志覆盖删除。过程记录：`../mydeck-artifacts/workspaces/enemy-rework/ledger.md`。

## 视觉检查

使用实际OpenGL兼容渲染器运行enemy_rework_visual_check，在1280×720、1920×1080、2560×1080三种尺寸捕获详情顶部及滚动至意图区域的截图，并人工查看：数值、1／3 AP预算、显式中心、备用上限、腕足图形和预警格可读；小尺寸通过详情滚动查看完整内容。

截图目录：`../mydeck-artifacts/screenshots/enemy-rework/`。这是固定战场展示夹具，不是完整冒险试玩；画面中的部署提示为夹具保留的初始化日志。

## 限制与后续验证

- 未执行全量测试或完整冒险平衡试玩；每条设计关注点的所有跨系统组合并未穷举，不声称没有任何缺陷。
- 若干诊断及渲染进程退出时仍报告ObjectDB／资源／纹理未释放。断言通过不代表该清理问题消失；本轮未定位其全部根因，也未将其改报为干净日志。
- 长时间连续战斗的资源占用、复杂地表与其他职业被动的所有交叉组合、实际难度及权重体感仍需后续试玩或专项验证。
- 提交／推送和大版本全量测试分别需要后续授权。本记录没有执行这些操作。

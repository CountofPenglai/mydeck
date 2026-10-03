# 项目临时文件

本目录统一保存可重新生成的开发产物，不存放正式资源、存档或唯一美术源文件。

- `screenshots/`：诊断截图、布局预览，按诊断用途分目录。
- `logs/`：运行与验收日志；无头检查脚本默认创建独立运行目录。
- `drafts/`：一次性脚本、文本草稿等；任务完成后清理。

临时内容不纳入 Git，并通过 `.gdignore` 排除 Godot 资源扫描。仅此说明和 `.gdignore` 保留在版本管理中。诊断自动创建需要的子目录；手动运行 Godot 并指定日志路径前先创建 `temp/logs`。

已经作为正式报告附件保存到 `docs/superpowers/reports/` 的截图继续按对应报告维护，不在临时清理范围内。

本轮最终战斗 UI 验收截图在 `screenshots/tactical_ui/`，对应日志在 `logs/tactical-battle-2026-10-03/`。正式验收结论保存在 `docs/superpowers/reports/`；需要清理临时证据时，可从诊断场景重新生成。

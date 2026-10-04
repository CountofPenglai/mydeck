# 临时产物存放约定

统一位置是项目上一层的 `../mydeck-artifacts/`。本目录只保留迁移说明，不再保存生成内容。

- `logs/`：诊断、运行和验收日志。
- `screenshots/`：调试截图和布局预览，按用途建子目录。
- `drafts/`：一次性脚本、复现脚本和草稿。
- `workspaces/`：临时审查副本及计划执行工作区。

GDScript 诊断调用 `DiagnosticArtifacts.path("screenshots/example/preview.png")` 获取项目外路径并创建父目录。`run_headless_checks.sh` 不传日志目录时自动在该位置创建独立运行目录；性能诊断只采样 10 次。

2026-10-04 已迁移本目录原有日志、截图和上轮战斗模板审查副本，迁移清单保存在统一目录的 `drafts/temp-migration-2026-10-04.json`。正式报告已选入版本管理的附件继续随报告维护；后续诊断先输出到项目外，再按需要选择附件。

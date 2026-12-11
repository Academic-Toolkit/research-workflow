<!-- SPECTRA:START v1.3.0 -->

# Spectra Instructions

This project uses Spectra for Spec-Driven Development(SDD). Specs live in `docs/spectra/specs/`, change proposals in `docs/spectra/changes/`.

## Skills

Each `/spectra-*` skill carries its own trigger description; these are the groups:

- Shape and plan → `/spectra-discuss`, `/spectra-propose`
- Continue tasks for an identified change → `/spectra-apply`
- Update requirements or plans for an identified change → `/spectra-ingest`
- Quality gate → `/spectra-verify`, `/spectra-review`, `/spectra-analyze`, `/spectra-audit`, `/spectra-drift`, `/spectra-debug`
- Finish → `/spectra-archive`, `/spectra-commit`

Explicit skill invocation takes precedence. Apply existing authorization within its unchanged scope.

## Workflow

discuss? → propose → apply ⇄ ingest → verify / review → archive

- `discuss` is optional — skip if requirements are clear
- Requirements change mid-work? Plan mode → `ingest` → resume `apply`

## Parked Changes

Changes can be parked（暫存）— temporarily moved out of `docs/spectra/changes/`. Parked changes won't appear in `spectra list` but can be found with `spectra list --parked`. To restore: `spectra unpark <name>`. The `/spectra-apply` and `/spectra-ingest` skills disclose parking and restore when the named operation is already explicitly requested; respect a known refusal, otherwise ask for missing authorization.

<!-- SPECTRA:END -->

## 只支援 macOS，程式用 Swift（2026-12-12 起，#42）

這個 repo 的 plugin 只給 Mac 使用者用，程式一律用 Swift：

- 新程式用 Swift（SwiftPM）。既有的 Python script 動到時改寫成 Swift；research-submission 在 #42 整個遷移。
- 給使用者的是 Developer ID 簽章、Apple 公證過的 universal binary，放在 GitHub release，由 plugin 的 wrapper 下載；裝的人不需要 Swift 工具鏈。wrapper 在 macOS 以外的系統要明確失敗。
- 簽章用的憑證與公證設定只從環境變數讀（`DEVELOPER_ID`、`NOTARY_PROFILE`），不寫進 repo。
- release 還沒發布之前，skill 不改呼叫方式：main 上的 skill 不能指向一個還不存在的 binary。

為什麼：維護者把 Swift 當成自己生態系的特色，生態系只打算給 Mac 使用者（#42 的 Decision comment）。

# Shelfline

Shelfline 是一个 macOS 顶部卡片栏，支持文件、文件夹、图片、便签、应用、最近文件和待办事项卡片。内容库提供分组、标签、全局搜索、状态筛选、归档恢复和持久回收站；便签草稿会自动保存，卡片可设置系统通知提醒。支持 JSON 备份导入导出、五种外观主题、可配置全局快捷键、卡片叠放翻页与拆分，以及保留人工分类的智能整理。

## 构建与运行

```bash
swift build
./scripts/build-app.sh
open build/Shelfline.app
```

运行核心测试：

```bash
swift test
```

如果命令行工具提示找不到 `XCTest`，改用 Xcode 中的完整工具链：

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift test
```

运行完整验证（核心测试、真实 AppKit 视图测试、发布构建和六份 UI 冒烟预览）：

```bash
./scripts/verify.sh
```

macOS CI 位于 `.github/workflows/ci.yml`，会执行同一套验证并上传界面证据。

生成界面预览：

```bash
./build/Shelfline.app/Contents/MacOS/Shelfline \
  --render-preview="$PWD/build/preview.png"
```

`--show-line` 会让面板常驻，仅用于界面验证；正常运行不要携带此参数。

## 模块结构

```text
Sources/Shelfline/
├── App/        # 应用入口、菜单、快捷键和卡片创建协调
├── Models/     # 可编码的卡片与待办数据模型
├── Storage/    # 卡片状态、排序、最近文件和持久化
├── Panel/      # 顶部面板的显示、隐藏与键盘行为
├── Cards/      # 卡片渲染、拖拽、动作和容器布局
├── Editors/    # 便签、待办、最近文件、分类编辑和内容库
├── Services/   # 文件夹、剪贴板监控与 Quick Look
└── Shared/     # 跨层通知名称等共享定义
Tests/ShelflineTests/
└── Store 持久化、兼容性与模型规则测试
```

`ShelfStore` 默认将状态保存在 `~/Library/Application Support/Shelfline/state.json`，并通过 `ShelfStateRepository` 管理显式版本号和修订号。每次保存会将上一版写入 `state.bak.json`；主文件损坏时会保留 `state.corrupt-*.json` 并尝试从备份恢复，遇到更高版本或不可恢复的数据会禁止覆盖。测试通过注入独立状态文件运行，不会读取或修改用户数据。

卡片创建使用统一的 `CardMenuAction` 入口。卡片视图负责显示和拖拽，`ShelfCardActionController` 负责打开、复制、编辑、固定和移除。文件夹与剪贴板监控由 `FolderWatchingController` 统一管理。`LibraryController` 统一处理全局搜索、分组与标签筛选、分类编辑、归档、回收站恢复和彻底删除。`ReminderController` 负责提醒调度与通知点击定位。

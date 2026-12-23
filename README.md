# AtWill（随意录）

AtWill 是一个使用 Flutter 开发的本地事项记录应用。本仓库当前实现 Linux 桌面版，数据保存在本机 SQLite 数据库中。

## 当前功能

- 固定单列时间线，按日期和开始时间升序展示未完成事项
- 新增、编辑、标记完成和永久删除事项
- 开始时间和结束时间均可留空；两者都填写时校验结束时间晚于开始时间
- 完成后从主页隐藏，支持短时撤销，也可在数据库页面恢复
- 查看全部记录的数据库表格，窄窗口下可横向滚动
- 将全部记录导出为 UTF-8 BOM CSV，并使用 Linux 原生保存对话框选择位置
- 跟随系统自动切换浅色和深色主题
- 应用内图标全部使用 SVG

## 环境与依赖

当前开发环境为 NixOS。项目不包含 `shell.nix`，按 [notes.md](notes.md) 的约定使用临时 Nix shell：

```bash
nix-shell -p flutter --run 'flutter pub get'
```

项目使用 Flutter 3.50.1 / Dart 3.14.0。`sqlite3` 的预编译动态库会通过 Flutter 的 native assets 机制自动打包进应用，无需另装 SQLite 开发包。

## 运行

开发模式：

```bash
nix-shell -p flutter --run 'flutter run -d linux'
```

构建 release 并运行：

```bash
nix-shell -p flutter --run 'flutter build linux --release'
./build/linux/x64/release/bundle/atwill_list
```

窗口大小、平铺和最大化行为交由 Hyprland 管理。应用没有写死窗口尺寸或最小尺寸。

## 测试与检查

```bash
nix-shell -p flutter --run 'flutter analyze'
nix-shell -p flutter --run 'flutter test'
```

测试覆盖时间与日期校验、SQLite 排序和 CRUD、完成/恢复/撤销逻辑、CSV 转义和 BOM、主页交互以及数据库页面交互。

## 数据位置

Linux 版通过 XDG 应用数据目录保存数据库。通常路径为：

```text
${XDG_DATA_HOME:-$HOME/.local/share}/com.atwill.list/atwill_list.sqlite
```

应用标识为 `com.atwill.list`。删除事项属于永久删除，删除前会显示确认对话框。

## 目录结构

```text
lib/
  data/        SQLite 实现与存储接口
  domain/      数据模型与校验规则
  services/    CSV 导出与 Linux 保存对话框桥接
  state/       应用状态控制器
  theme/       浅色与深色主题
  ui/          主页、数据库页面、表单和通用组件
assets/
  icons/       功能 SVG 图标
  app_icon.svg 应用图标源文件
linux/
  runner/      GTK runner、原生文件选择器和窗口图标
test/          单元测试与 Widget 测试
```

版本功能记录见 [v1.md](v1.md)。

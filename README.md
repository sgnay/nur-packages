# sgnur-packages

**sgnay 的个人 [NUR](https://github.com/nix-community/NUR) 仓库**

![Build and populate cache](https://github.com/sgnay/sgnur-packages/workflows/Build%20and%20populate%20cache/badge.svg)

## 包含的包

| 包名 | 描述 | 状态 |
|---|---|---|
| `univpn` | Leagsoft UniVPN 客户端 | ✅ 可用 |
| `univpn-nixos-module` | UniVPN NixOS 模块（`services.univpn.enable`） | ✅ 可用 |
| `sunloginclient` | 向日葵远程控制客户端 (AweSun Client) | ✅ 可用 |
| `sunloginclient-nixos-module` | 向日葵远程控制 NixOS 模块（`services.sunloginclient.enable`） | ✅ 可用 |
| `velotype` | [Velotype](https://github.com/manyougz/velotype) — 基于 Rust + GPUI 的原生 Markdown 编辑器 (WYSIWYG/源码) | ✅ 可用 |
| `goose-desktop` | [Goose Desktop](https://github.com/aaif-goose/goose) — Goose AI Agent 桌面图形应用 | ✅ 可用 |
| `syncclipboard` | [SyncClipboard](https://github.com/Jeric-X/SyncClipboard) — 跨平台剪贴板同步与历史记录管理客户端 | ✅ 可用 |
| `syncclipboard-nixos-module` | SyncClipboard NixOS 模块（`programs.syncclipboard.enable`，配置 `/dev/uinput` 访问权限） | ✅ 可用 |

## 使用方式

### 通过 Flake

在 `flake.nix` 中添加输入：

```nix
{
  inputs.sgnur-packages.url = "github:sgnay/sgnur-packages";
}
```

#### 运行包

```bash
# 运行 UniVPN
nix run github:sgnay/sgnur-packages#univpn

# 运行 Goose Desktop
nix run github:sgnay/sgnur-packages#goose-desktop

# 运行 SyncClipboard
nix run github:sgnay/sgnur-packages#syncclipboard
```

#### 作为 NixOS 模块启用

```nix
{
  imports = [
    inputs.sgnur-packages.nixosModules.univpn
    inputs.sgnur-packages.nixosModules.sunloginclient
    inputs.sgnur-packages.nixosModules.syncclipboard
  ];
  services.univpn.enable = true;
  services.sunloginclient.enable = true;

  # SyncClipboard 的全局快捷键在 Wayland 下需要读写 /dev/uinput
  programs.syncclipboard = {
    enable = true;
    users = [ "sgnay" ];
  };
}
```

### 通过 NUR

如果你已配置 [NUR](https://github.com/nix-community/NUR)：

```nix
{ pkgs, ... }:
{
  # 示例：通过 NUR 引入包
  environment.systemPackages = [
    pkgs.nur.repos.sgnay.univpn
    pkgs.nur.repos.sgnay.sunloginclient
  ];
}
```

### 通过 Overlay

```nix
{ config, pkgs, ... }:
let
  overlays = [ (import ./overlay.nix) ];
  pkgs' = import <nixpkgs> { inherit overlays; };
in {
  environment.systemPackages = [
    pkgs'.univpn
    pkgs'.sunloginclient
  ];
}
```

## 开发

```bash
# 构建单个包
nix build .#univpn
nix build .#sunloginclient
nix build .#syncclipboard

# 检查评估
nix-env -f . -qa \* --meta --xml --drv-path --show-trace
```

## 项目结构

```
:.
├── flake.nix              # Flake 入口
├── default.nix            # 包集合入口
├── overlay.nix            # nixpkgs overlay
├── ci.nix                 # CI 构建定义
├── pkgs/
│   ├── univpn/            # UniVPN 包
│   ├── sunloginclient/    # 向日葵远程控制客户端包
│   ├── velotype/          # Velotype Markdown 编辑器
│   ├── goose-desktop/     # Goose Desktop AI Agent
│   └── syncclipboard/     # SyncClipboard 剪贴板同步客户端
├── nixos-modules/
│   ├── default.nix        # NixOS 模块索引
│   ├── univpn.nix         # UniVPN NixOS 模块
│   ├── sunloginclient.nix # 向日葵远程控制 NixOS 模块
│   └── syncclipboard.nix  # SyncClipboard 输入设备权限模块
├── lib/                   # 库函数
└── overlays/              # Overlays
```

## 许可

MIT License — 本仓库基于 [nur-packages-template](https://github.com/nix-community/nur-packages-template)（Copyright (c) 2018 Francesco Gazzetta）。

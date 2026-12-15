# SyncClipboard 的 Linux 输入设备权限
#
# 背景：SyncClipboard 用 uiohook 做全局快捷键的监听与模拟。在 Wayland 下它
# 不能走 X11 的 XRecord，只能直接读 /dev/input/event*（监听按键）和写
# /dev/uinput（模拟按键），因此当前登录用户需要这两个设备的访问权限。
#
# ── 为什么不能直接用 services.udev.extraRules + uaccess ──────────────────
# NixOS 把 extraRules 固定写到 /etc/udev/rules.d/99-local.rules。而真正处理
# `TAG=="uaccess"` 的 73-seat-late.rules 名字更小，udev 按文件名字典序遍历，
# 99 > 73，所以写在这里的 uaccess 标签**永远不会被处理**——规则看着对，实际
# 是死代码。
#
# ── event* 为什么反而没问题 ─────────────────────────────────────────────
# event* 的 ACL 来自 logind 对带 `seat` 标签设备的授权，键盘/鼠标天然带 seat
# 标签，所以登录用户本来就有权限，不需要额外处理。
#
# ── /dev/uinput 差在哪 ─────────────────────────────────────────────────
# /dev/uinput 是 SUBSYSTEM=="misc" 的虚拟设备，不在 input 子系统里，也不带
# seat/uaccess 标签，logind 不碰它；它只有 50-udev-default.rules 给的
# GROUP="input" MODE="0660"。普通用户默认不在 input 组里，于是表现成
# 「权限看着有、实际 Permission denied」。
#
# ── 修法 ───────────────────────────────────────────────────────────────
# 不依赖 uaccess（时序上拿不到），改用最直接的方式：建一个专用组，把 uinput
# 归到该组，把用户加进去。组权限与 ACL 都在 open() 时生效，和排序无关。
{
  config,
  lib,
  pkgs,
  ...
}:

with lib;

let
  cfg = config.programs.syncclipboard;
in
{
  options.programs.syncclipboard = {
    enable = mkEnableOption "SyncClipboard 桌面客户端的可用环境（/dev/uinput 访问权限）";

    package = mkOption {
      type = types.package;
      default = pkgs.syncclipboard or (throw "programs.syncclipboard.package: 未在 pkgs 中找到 syncclipboard，请通过 overlay 或 flake packages 引入");
      defaultText = literalExpression "pkgs.syncclipboard";
      description = "使用的 SyncClipboard 包。";
    };

    installPackage = mkOption {
      type = types.bool;
      default = true;
      description = "是否把包加入 environment.systemPackages。关闭后仅配置权限，包由 Home Manager 等自行提供。";
    };

    group = mkOption {
      type = types.str;
      default = "uinput";
      description = ''
        /dev/uinput 归属的专用组。默认单独建组，避免把用户塞进 input 组
        （那会顺带获得所有输入设备的裸访问权）。
      '';
    };

    users = mkOption {
      type = types.listOf types.str;
      default = [ ];
      example = [ "alice" ];
      description = ''
        需要访问 /dev/uinput 的用户名列表，会被加入 {option}`programs.syncclipboard.group`。
        留空时不做任何用户改动（适合由 Home Manager 或别处统一管理用户）。
      '';
    };
  };

  config = mkIf cfg.enable {
    environment.systemPackages = mkIf cfg.installPackage [ cfg.package ];

    # /dev/uinput：归到专用组、组内可读写。
    # KERNEL=="uinput" 已含 SUBSYSTEM=="misc"，无需再写。
    services.udev.extraRules = ''
      KERNEL=="uinput", GROUP="${cfg.group}", MODE="0660", OPTIONS+="static_node=uinput"
    '';

    users.groups.${cfg.group} = { };

    users.users = listToAttrs (
      map (user: nameValuePair user {
        extraGroups = [ cfg.group ];
      }) cfg.users
    );

    # 让 uinput 模块尽早加载，保证 /dev/uinput 在规则执行时就存在
    # （否则 static_node 只建节点、拿不到新属主）。
    boot.kernelModules = [ "uinput" ];

    # 验证用：
    #   udevadm info -q all -n /dev/uinput | grep -E 'TAGS|GROUP'
    #   id -nG <user>   # 应含 uinput（改 extraGroups 后需重新登录/newgrp）
    # 不启用服务端；同步后端（内置服务器 / WebDAV / S3）在图形界面里配置。
  };
}

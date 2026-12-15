# SyncClipboard 桌面客户端
#
# 上游只发布自包含的 .NET 构建（自带 CoreCLR，无需系统 dotnet 运行时）。
# 这里直接解官方 rpm，而不是 AppImage：rpm 里的程序本身就是普通 ELF，
# 不必再套一层 AppImage 运行时（FUSE / 解包脚本），autoPatchelf 也更好处理。
#
# 实测要点（NixOS 26.11）：
#   * 缺 libicu  → 启动即 FailFast："Couldn't find a valid ICU package installed"
#   * 缺 libssl  → 启动即退出："No usable version of libssl was found"
#   两者都是 .NET 在运行时 dlopen 的，NEEDED 扫描抓不到，必须显式进 LD_LIBRARY_PATH。
#
# 上游发布物还有 SyncClipboard.Updater（自更新器）：在 Nix 下删掉，
# 版本由这个 derivation 负责，留着只会出现"更新到自己没法写的路径"。
#
# 全局快捷键后端（uiohook）分 X11 / XRecord / Wayland 三个 .so，它们把
# X11、XTest、libinput、libudev、wayland 全都链成了硬 NEEDED，所以这些库
# 必须进 buildInputs —— 否则 autoPatchelfHook 直接失败，跟用不用得上无关。
{
  lib,
  stdenv,
  fetchurl,
  makeWrapper,
  autoPatchelfHook,
  rpm,
  cpio,
  icu,
  openssl,
  libx11,
  libice,
  libsm,
  libxext,
  libxt,
  libxtst,
  libxrandr,
  libxinerama,
  libxfixes,
  libxkbcommon,
  libinput,
  systemd,
  wayland,

  fontconfig,
  freetype,
  zlib,
}:

let
  # 运行时 dlopen 的库（.NET 的 NativeLibrary 解析、Avalonia 的 FreeDesktop 后端、
  # Skia 的字体栈）autoPatchelf 只能补 RPATH 里能查到的 NEEDED，dlopen 路径
  # 取决于是否真的存在，统一由 wrapper 的 LD_LIBRARY_PATH 兜住。
  runtimeLibs = [
    icu
    openssl
    libx11
    libice
    libsm
    libxext
    libxt
    libxtst
    libxrandr
    libxinerama
    libxfixes
    libxkbcommon
    libinput
    systemd
    wayland
    fontconfig
    freetype
    zlib
    stdenv.cc.cc.lib
  ];
in
stdenv.mkDerivation (finalAttrs: {
  pname = "syncclipboard";
  version = "3.3.5";

  src = fetchurl {
    url = "https://github.com/Jeric-X/SyncClipboard/releases/download/v${finalAttrs.version}/SyncClipboard_linux_x64.rpm";
    hash = "sha256-GHn6j5jGwUMYqAeGSeiiBJL9U5DRa3oBCA8EFM1+/R4=";
  };

  # rpm 只是打包壳，解出里面的 /opt 树；不走 rpm 包管理器，避免往 $out 里写
  # /usr/lib/rpm 之类的数据库残留。
  nativeBuildInputs = [
    rpm
    cpio
    autoPatchelfHook
    makeWrapper
  ];

  buildInputs = runtimeLibs;

  # libcoreclrtraceptprovider.so（.NET 的 EventPipe/LTTng 追踪后端）链的是
  # liblttng-ust.so.0，而 nixpkgs 的 lttng-ust 2.15 已升到 soname .so.1。
  # 两者 ABI 不兼容，硬造符号链接会在开启追踪时崩溃；而该 .so 只在
  # dotnet-trace 一类诊断场景被 dlopen，剪贴板功能完全不经过它。
  # 因此只对这**一个**库名放行缺失，不做全局 ignore。
  autoPatchelfIgnoreMissingDeps = [ "liblttng-ust.so.0" ];

  unpackPhase = ''
    runHook preUnpack

    rpm2cpio "$src" | cpio -idm --quiet --no-absolute-filenames
    # 上游把程序装在 /opt/xyz.jericx.desktop.syncclipboard
    mv "opt/xyz.jericx.desktop.syncclipboard" syncclipboard

    runHook postUnpack
  '';

  dontBuild = true;
  dontConfigure = true;

  # 自带的 dotnet 宿主与 CoreCLR 已经是可用状态，不要 strip（会破坏 .NET 的
  # 调试符号映射）；rpath 由 autoPatchelf 补。
  dontStrip = true;

  installPhase = ''
    runHook preInstall

    mkdir -p "$out/lib/syncclipboard" "$out/bin" \
             "$out/share/applications" "$out/share/icons/hicolor/scalable/apps"

    cp -r syncclipboard/. "$out/lib/syncclipboard/"

    # 自更新器在 Nix 下不可用（会尝试替换 $out 内文件），且本 derivation 已固定版本
    rm -f "$out/lib/syncclipboard/SyncClipboard.Updater" \
          "$out/lib/syncclipboard/update_info.json"

    # rpm 里的 desktop 项写死了 Exec=/opt/...，这里整份重写，
    # 保证 launcher 走 $out/bin 的 wrapper（不在 Exec 里用 nix-shell）。
    cat > "$out/share/applications/xyz.jericx.desktop.syncclipboard.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=SyncClipboard
Comment=跨平台剪贴板同步与历史记录管理
Exec=syncclipboard
TryExec=syncclipboard
Icon=xyz.jericx.desktop.syncclipboard
Terminal=false
Categories=Utility;Network;
StartupWMClass=SyncClipboard.Desktop.Default
Keywords=clipboard;sync;paste;
EOF

    install -Dm644 \
      syncclipboard/Assets/icon.svg \
      "$out/share/icons/hicolor/scalable/apps/xyz.jericx.desktop.syncclipboard.svg"

    runHook postInstall
  '';

  # .NET 在运行时 dlopen libicu / libssl，NEEDED 里没有，autoPatchelf 补不进去，
  # 只能由 wrapper 注入。
  postFixup = ''
    makeWrapper "$out/lib/syncclipboard/SyncClipboard.Desktop.Default" \
      "$out/bin/syncclipboard" \
      --prefix LD_LIBRARY_PATH : "${lib.makeLibraryPath runtimeLibs}" \
      --set DOTNET_SYSTEM_GLOBALIZATION_INVARIANT 0
  '';

  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck

    test -x "$out/bin/syncclipboard"
    test -f "$out/share/applications/xyz.jericx.desktop.syncclipboard.desktop"
    # 包装脚本必须真的带上 LD_LIBRARY_PATH，否则 libicu 缺失会在启动时 FailFast
    grep -q "LD_LIBRARY_PATH" "$out/bin/syncclipboard" || {
      echo "installCheck: wrapper 未注入 LD_LIBRARY_PATH" >&2
      exit 1
    }

    runHook postInstallCheck
  '';

  meta = {
    description = "跨平台剪贴板同步与历史记录管理工具（桌面客户端）";
    longDescription = ''
      SyncClipboard 在多台设备间实时同步剪贴板（文本、图片、文件），并管理
      剪贴板历史。同步可走自建 SyncClipboard 服务端、内置局域网服务器，
      或已有的 WebDAV / S3 存储。
    '';
    homepage = "https://syncclipboard.top/";
    downloadPage = "https://github.com/Jeric-X/SyncClipboard/releases";
    changelog = "https://github.com/Jeric-X/SyncClipboard/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.mit;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "syncclipboard";
  };
})

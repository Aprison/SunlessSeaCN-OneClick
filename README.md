# SunlessSeaCN-OneClick

《无光之海》（Sunless Sea）Steam 64 位版的一键汉化安装包。

本仓库只提供自动安装脚本与打包脚本，用于把界面汉化项目 [tinygrox/SunlessSeaCN](https://github.com/tinygrox/SunlessSeaCN) 发布的 `SunlessSeaChineseTranslation 6.0.0` 和 BepInEx 5.4.23.5 部署到游戏目录；游戏文本汉化内容追溯至最初的项目 [InstantComet/SunlessSea](https://github.com/InstantComet/SunlessSea)。原汉化内容未作修改。

## 下载与使用

前往 [Releases](../../releases) 下载 `SunlessSeaCN-OneClick-6.0.0.zip`，完整解压后双击 `Install.cmd`，按弹窗提示确认游戏根目录。安装完成后会弹出“安装完成”窗口，点击确定即可；本安装包不会自动启动游戏，请随后手动从 Steam 启动。

详细步骤、根目录确认方法和常见问题见 [installer/使用说明.txt](installer/使用说明.txt)。

## 安装脚本功能

- 通过 Steam 注册表、`libraryfolders.vdf` 和 `appmanifest_304650.acf` 定位游戏，支持多个 Steam 库、旧版 VDF 以及手动选择目录。
- 校验安装包和关键文件的 SHA-256。
- 安装前检查游戏是否为 64 位、游戏是否正在运行、目标文件是否被占用以及目录写入权限。
- 备份会被替换的旧文件；安装过程中出错时自动回滚。
- 安装完成后弹出完成提示，不自动启动游戏。
- 运行时不联网、不收集或上传数据；备份和日志只保存在本机 `%LOCALAPPDATA%\SunlessSeaCN\`。

## 测试版本

- 游戏：Steam Windows 64 位《Sunless Sea》（AppID 304650）
- Steam BuildID：24437295
- Unity：6000.3.2f1
- 汉化插件：SunlessSeaChineseTranslation 6.0.0
- BepInEx：5.4.23.5（win x64）

游戏后续更新后仍可尝试安装，安装脚本不会因版本号不同而拒绝 64 位游戏；但如果更新改动了游戏内部实现，汉化可能需要等待原汉化插件更新。旧版 32 位游戏不受支持。

## 从源码构建

需要 Windows PowerShell 5.1 或 PowerShell 7。

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build-package.ps1
```

首次构建时会从官方 GitHub Release 下载固定版本的 BepInEx 和汉化插件到 `.cache/payload/`，并校验 SHA-256；最终压缩包输出到 `dist/SunlessSeaCN-OneClick-6.0.0.zip`。

## 许可与致谢

- 游戏文本汉化：[InstantComet/SunlessSea](https://github.com/InstantComet/SunlessSea)，最初的《Sunless Sea》游戏文本汉化项目，项目 README 说明其延续自 [diskrubbish/Sunless_Sea_Chinese_Translation_Mod_Re](https://github.com/diskrubbish/Sunless_Sea_Chinese_Translation_Mod_Re)，最新版本为 24.12.10。该仓库未提供明确许可证文件，本仓库仅作署名与来源说明，相关权利归原作者及贡献者所有。
- 界面汉化插件：[tinygrox/SunlessSeaCN](https://github.com/tinygrox/SunlessSeaCN)，作者 tinygrox。仓库根目录的 `LICENSE` 为 GNU GPL v3.0，README 同时声明 CC-BY 4.0；本包按原样再分发，并附上许可证文本与署名说明，详见 [installer/licenses/THIRD-PARTY-NOTICES.txt](installer/licenses/THIRD-PARTY-NOTICES.txt)。
- BepInEx 5.4.23.5：MIT License（Copyright (c) 2018 Bepis），全文见 [installer/licenses/BepInEx-LICENSE.txt](installer/licenses/BepInEx-LICENSE.txt)。
- 本仓库新增的安装脚本、打包脚本与文档：MIT License，见根目录 [LICENSE](LICENSE)。第三方组件仍适用其各自许可证，不在本仓库 MIT 授权范围内。
- 本安装包不包含《Sunless Sea》游戏本体；游戏及相关素材的权利归其各自权利人所有。

## 开发说明

本仓库新增的安装脚本与打包脚本由模型 DeepSeek 在 ZCode 上完成。

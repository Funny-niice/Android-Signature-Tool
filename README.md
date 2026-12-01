# Android Signature Tool

Windows APK 反编译、回编译与 V1/V2/V3 签名工具，提供中文单键菜单和命令行入口。默认使用随项目提供的 Apktool 2.7、zipalign 和本地 framework。

## 快速开始

1. 安装 Windows PowerShell 5.1 和 Java。`java.exe` 优先从 `PATH` 查找，找不到时回退到 `JAVA_HOME\bin\java.exe`。V1 签名需要 JDK 的 `jarsigner.exe`，V2/V3 签名需要 Android SDK Build-Tools 的 `apksigner`。
2. 将 `config.ini.example` 复制为 `config.ini`，按需填写工具路径和各签名方式的证书信息，以 UTF-8 保存。只做反编译或回编译时可不配置证书。
3. 双击 `apk_tool.bat`。主菜单、签名子菜单及 Y/N 确认按单键立即执行；输入或拖入文件、目录路径后按回车。
4. 生成结果在 `output`，执行日志在 `logs`。菜单选项 4 或 `--check` 可检查依赖。

两个 BAT 入口继续保留，兼容已有脚本和调用方式。日常使用 `apk_tool.bat`，它转交给 `apk_tool_core.bat`，后者启动 PowerShell 并返回退出码。

| 文件 | 用途 |
| --- | --- |
| `apk_tool.bat` | 推荐主入口，转交给启动器 |
| `apk_tool_core.bat` | 兼容启动器，调用 PowerShell 并返回退出码 |
| `apk_tool.ps1` | 配置解析、工具发现、编译签名和菜单逻辑 |
| `ui_zh.ps1` | 中文菜单和提示文本 |

## 配置

首次使用时，将 `config.ini.example` 复制为本机的 `config.ini`，以 UTF-8 保存，再填写 Android SDK、构建工具、证书路径、别名和口令。配置只在第一个 `=` 处分隔；口令中的 `!`、`%`、`&`、`=` 均按原样读取，不需要添加引号。`config.ini` 已在 `.gitignore` 中排除，模板不含私密数据。

最小配置示例（路径可使用相对项目根目录的写法）：

```ini
APKTOOL_JAR=tools\apktool.jar
ZIPALIGN_PATH=tools\zipalign.exe

V1_JARSIGNER_PATH=C:\Program Files\Java\jdk1.8.0_91\bin\jarsigner.exe
V1_KEYSTORE_PATH=keystores\myks.keystore
V1_KEYSTORE_ALIAS=myks
V1_KEYSTORE_PASSWORD=填写仓库密码
V1_KEY_PASSWORD=填写私钥密码
```

若仓库密码与私钥密码一致，`V1_KEY_PASSWORD` 可以留空。V2 和 V3 分别填写同结构的 `V2_*`、`V3_*` 项；`V2_APKSIGNER_PATH`、`V3_APKSIGNER_PATH` 可指向 Android SDK Build-Tools 中的 `apksigner.bat`。`SDK_DIR` 与 `BUILD_TOOLS_VERSION` 可用于统一指定 SDK 位置和版本。

仅当需要补齐当前签名模式所需的 Build-Tools 时，检查 SDK 配置。显式 `SDK_DIR` 不存在，或显式 `BUILD_TOOLS_VERSION` 在所选 SDK 的 `build-tools` 下不存在时直接报错。当前模式所需工具已通过显式路径配置完整时，跳过 SDK 解析。

明确配置的 `ZIPALIGN_PATH`、`V1_JARSIGNER_PATH`、`V2/V3_APKSIGNER_PATH` 优先，路径无效时直接报错。未配置的 Build-Tools 从 `SDK_DIR`（可指定 `BUILD_TOOLS_VERSION`）查找；未设置 `SDK_DIR` 时依次查找 `ANDROID_HOME`、`ANDROID_SDK_ROOT`，之后查找 `PATH`；`zipalign.exe` 最后回退到 `tools\zipalign.exe`。SDK 版本按数字排序，稳定版优先于预览版。标准 `apksigner.bat` 通过其相邻的 `apksigner.jar` 执行，避免 SDK 批处理启动器再次展开路径中的 `%`。

签名信息统一写入 `config.ini`：V1、V2、V3 分别使用 `V1_*`、`V2_*`、`V3_*` 配置项。V1 使用 `jarsigner.exe` 和 `V1_KEYSTORE_*`；V2/V3 使用 `apksigner` 及各自的证书配置。`config.ini` 包含明文口令，已在 `.gitignore` 中排除，切勿共享或提交。

## 命令行与签名方式

在项目目录的 cmd 中运行：

```bat
apk_tool.bat --check
apk_tool.bat --help
apk_tool.bat --decode "D:\input.apk"
apk_tool.bat --build "D:\decoded"
apk_tool.bat --sign-v1 "D:\unsigned.apk"
apk_tool.bat --sign-v2 "D:\unsigned.apk"
apk_tool.bat --sign-v3 "D:\unsigned.apk"
```

PowerShell 中调用时在命令前加 `.\`（例如 `.\apk_tool.bat --check`）。

`--decode` 默认不打开资源管理器。交互菜单反编译成功后打开结果目录，PowerShell 函数调用可通过 `Decode-Apk -OpenOutput` 显式启用。输入路径先去除外侧空白，再去除首尾双引号。回编译保留盘符根目录的末尾反斜杠，根目录输入使用 `root_rebuilt.apk` 输出名并遵循重名编号规则。

| 菜单 / 命令 | 实际签名方案 | 配置前缀 |
| --- | --- | --- |
| 1 / `--sign-v1` | V1，使用 jarsigner | `V1_*` |
| 2 / `--sign-v2` | V1 + V2，使用 apksigner | `V2_*` |
| 3 / `--sign-v3` | V1 + V2 + V3，使用 apksigner | `V3_*` |

程序内部保留路径和口令中的特殊字符，但调用它的 shell 仍会先解析命令。直接在 cmd 键入含 `%NAME%` 的路径时会发生变量展开；此类路径可通过交互菜单输入。

经 `.bat` 或 `.cmd` 执行子进程时，工具路径或任一参数包含双引号、回车或换行会被拒绝。

`--check` 分别报告反编译/回编译、V1、V1+V2、V1+V2+V3 的工具文件是否存在；任一组缺失时返回非零。它不验证证书或口令。实际编译、签名或签名验证失败也会返回非零。

## 输出与文件保护

所有结果放在 `output`，以 `app.apk` 为例：

| 操作 | 输出名称 |
| --- | --- |
| 反编译 | `app_decoded` |
| 回编译 | `app_rebuilt.apk` |
| 签名 | `app_signed_v1.apk`、`app_signed_v2.apk` 或 `app_signed_v3.apk` |

同名时追加 `_1`、`_2` 等编号。连续处理会移除末尾已有的操作标记、旧版时间戳和编号，避免名称逐步变长；原始名称恰好以这些标记结尾时也按同一规则处理。已有文件不会自动改名。

工具按单人本地操作设计。它保留输入 APK 和已有签名文件，交互菜单反编译成功后打开结果目录，CLI 默认不打开；签名对齐中间文件只写入本次创建的 `temp\sign_<GUID>`，成功或失败后清理。`--check` 不修改 APK。

V1 先用 jarsigner 签名，再用 zipalign 对齐，最后执行 jarsigner 验证。V2/V3 先对齐，再执行 apksigner 签名与验证。所有模式均在本次 `temp\sign_<GUID>` 内生成和验证签名 APK，通过后才移动到 `output`。签名或验证失败会清理本次临时目录，最终输出目录中不会新增失败产物。

## 日志与中文路径

每次启动都会创建 `logs\时间戳_随机标识.log`，菜单显示本次日志路径。日志记录工具输出、退出码和错误；口令通过环境变量传给签名工具，写日志时也会过滤配置口令。

Apktool 2.7 的 Windows aapt 对部分中文路径支持不完整。回编译遇到非 ASCII 路径时，脚本会复制工作目录和 framework 到系统临时目录中的独立 ASCII 目录，检查生成 APK 的二进制 Manifest 文件头后再移回 `output`，最后清理工作副本。这需要额外的临时磁盘空间；若系统临时路径包含中文，则尝试使用 `PUBLIC` 目录。该检查不能代替真实设备安装和启动测试。

## 验证

不需要用户证书的隔离回归及单键菜单测试：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests/regression.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File tests/menu_input.ps1
.\apk_tool.bat --check
git diff --check
```

回归测试覆盖配置与口令过滤、路径规范化和盘符根目录、JAVA_HOME 回退、SDK 配置校验、批处理参数拒绝、反编译弹窗开关、三种签名调用顺序、验证失败无输出残留和临时目录清理。菜单测试覆盖 9 个单键输入用例。

真实 APK 流程测试需要 SDK Build-Tools 29.0.2、Android 28 平台和 JDK（默认读取 `JAVA_HOME`）：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File tests/integration.ps1 -SdkDir "D:\Android\Sdk"
```

集成测试在系统临时目录生成独立 APK 和两天有效的测试证书，不使用本机 `config.ini` 或用户证书。它检查真实反编译、回编译、三种签名及证书指纹、各签名结果的 `zipalign -c -v 4` 对齐校验、验证失败不新增输出 APK、失败退出码、重名保护、输入哈希、临时目录清理和日志口令过滤，不自动安装到设备。

测试成功后自动清理产物；失败时保留现场并输出 `ARTIFACTS` 路径。需要保留成功产物时，在集成测试命令末尾加 `-KeepArtifacts`。检查完成后可删除对应的 `apk-integration-<GUID>` 测试目录。

已在 Windows PowerShell 5.1、JDK 8、SDK Build-Tools 29.0.2 下验证上述流程。设备安装与启动、其他工具版本的兼容性需另行验证。

## 目录与本机文件

```text
.agents/     本机协作配置（不提交）
tools/       默认 apktool、zipalign 与本机备用工具
tests/       隔离回归、单键菜单和真实 APK 流程测试
keystores/   本地签名证书与密钥（不提交）
archive/     历史脚本与已退役入口
private/     含敏感信息的旧记录（不提交）
framework/   apktool framework 文件
output/      生成的 APK 与反编译目录
logs/        运行日志
temp/        签名临时文件
```

`config.ini`、证书、私密记录、`.agents/` 协作配置、历史归档、日志、输出和临时目录均不提交 Git。版本库只保留默认 `tools/apktool.jar` 和 `tools/zipalign.exe`；本机备用工具可通过配置使用。

`archive/retired-launchers/`、`archive/scripts/` 保存本机旧入口和历史脚本；`archive/validation-artifacts/` 保存旧验证 APK。它们不参与正常运行。`private/legacy_notes/` 中的敏感旧说明和 `keystores/` 中的用户证书应继续保留在本机。

关闭相关处理任务后，可按需清理 `logs/` 的历史日志和 `temp/` 的残留文件。`output/` 可能包含用户业务 APK 和反编译工程，应由用户确认用途后管理。本机配置、证书、私密记录、协作配置、历史归档和备用工具需保留。

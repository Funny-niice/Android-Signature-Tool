# Android Signature Tool

这是一个 Windows 批处理版 APK 反编译、回编译与签名工具。推荐直接运行 `apk_tool.bat`；它会启动中文界面并调用 ASCII 核心 `apk_tool_core.bat`。`apk处理工具_已修复.bat` 仍保留为兼容入口。默认使用 `tools\apktool.jar`（Apktool 2.7）与根目录的 `framework`。如需改用其他版本，可在本机 `config.ini` 中设置 `APKTOOL_JAR`。

旧的启动与辅助脚本已移至 `archive\retired-launchers\`；历史备份位于 `archive\scripts\`，不参与正常运行。

## 配置

首次使用时，将 `config.ini.example` 复制为本机的 `config.ini`，再填写 Android SDK、构建工具、证书路径、别名和口令。`config.ini` 已在 `.gitignore` 中排除，模板不含私密数据。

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

签名时，脚本按以下顺序查找 Build-Tools：`config.ini` 的 `SDK_DIR`（可指定 `BUILD_TOOLS_VERSION`）、`ANDROID_HOME`、`ANDROID_SDK_ROOT`、`PATH`；`zipalign.exe` 最后回退到 `tools\zipalign.exe`。若查找失败，错误信息和日志会列出已检查的位置。

签名信息统一写入 `config.ini`：V1、V2、V3 分别使用 `V1_*`、`V2_*`、`V3_*` 配置项。V1 使用 `jarsigner.exe` 和 `V1_KEYSTORE_*`；V2/V3 使用 `apksigner` 及各自的证书配置。`config.ini` 包含明文口令，已在 `.gitignore` 中排除，切勿共享或提交。

## 使用

运行前需安装可在 `PATH` 中找到的 Java；V1 签名需要 JDK 提供的 `jarsigner.exe`，V2/V3 签名需要 Android SDK Build-Tools 提供的 `apksigner`。双击 `apk_tool.bat` 使用反编译、回编译和 V1/V2/V3 签名菜单。也可使用：

```bat
apk_tool.bat --check
apk_tool.bat --decode "D:\\input.apk"
apk_tool.bat --build "D:\\decoded"
apk_tool.bat --sign-v1 "D:\\unsigned.apk"
apk_tool.bat --sign-v2 "D:\\unsigned.apk"
apk_tool.bat --sign-v3 "D:\\unsigned.apk"
```

签名菜单的选项与配置一一对应：选项 1 使用 V1 `jarsigner`；选项 2 使用 V1+V2 `apksigner`；选项 3 使用 V1+V2+V3 `apksigner`。

`--check` 只探测依赖，不会修改 APK。所有解包目录、回编译 APK 和签名 APK 都放到 `output` 下，文件名带毫秒级时间戳；若仍发生同名冲突会追加编号。反编译成功后会自动在资源管理器打开生成目录。脚本不会删除或覆盖用户输入的 APK，也不会删除任何已有签名文件。对齐中间文件只创建于 `temp\\sign_*`，完成或失败时仅清理该脚本本次创建的临时目录。

## 日志与迁移

每次启动都会创建 `logs\\时间戳.log`，菜单会显示本次日志路径。日志记录各主步骤、命令结果和错误；签名命令的口令不会写入日志。

密钥与证书集中在 `keystores\`；含有旧敏感记录的说明文件集中在 `private\legacy_notes\`。两者均已在 `.gitignore` 中排除，且未被删除或改写。

## 目录结构

```text
tools/       apktool 与 zipalign
keystores/   本地签名证书与密钥（不提交）
archive/     历史脚本与已退役入口
private/     含敏感信息的旧记录（不提交）
framework/   apktool framework 文件
output/      生成的 APK 与反编译目录
logs/        运行日志
temp/        签名临时文件
```

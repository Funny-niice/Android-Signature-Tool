param(
    [Parameter(Mandatory = $true)][string]$Key,
    [string]$Value1,
    [string]$Value2,
    [string]$Value3
)

$text = switch ($Key) {
    'main_menu' { @'
[APK 签名处理工具]
==================================================
1. 反编译 APK 文件
2. 回编译 APK 目录
3. 签名 APK 文件（V1 / V2 / V3）
4. 检查依赖与配置
5. 退出
==================================================
'@ }
    'menu_prompt' { '请选择 [1-5]：' }
    'decode_intro' { '请拖入 APK 文件后按回车。' }
    'build_intro' { '请拖入已反编译的 APK 目录后按回车。' }
    'sign_intro' { '请拖入 APK 文件后按回车。' }
    'apk_prompt' { 'APK 路径：' }
    'directory_prompt' { '目录路径：' }
    'build_now_prompt' { '是否立即回编译？[Y/N]：' }
    'sign_menu' { @'
[签名方式]
==================================================
1. V1 签名（jarsigner）
2. V1 + V2 签名（apksigner）
3. V1 + V2 + V3 签名（apksigner）
4. 返回
==================================================
'@ }
    'sign_prompt' { '请选择 [1-4]：' }
    'log_file' { '日志文件："' + $Value1 + '"' }
    'input_file' { '输入文件："' + $Value1 + '"' }
    'decoded_directory' { '反编译目录："' + $Value1 + '"' }
    'build_output' { '回编译输出："' + $Value1 + '"' }
    'signed_apk' { '已签名 APK："' + $Value1 + '"' }
    'sign_failed' { '【错误】签名失败，请查看日志文件。' }
    'help' { @"
用法：
  "$Value1"                       （交互式菜单）
  "$Value1" --decode "input.apk"
  "$Value1" --build "decoded-directory"
  "$Value1" --sign-v1 "input.apk"
  "$Value1" --sign-v2 "input.apk"
  "$Value1" --sign-v3 "input.apk"
  "$Value1" --check

所有生成的 APK 和反编译目录均放在 "$Value2"。
当前日志："$Value3"
"@ }
    'dependency_check' { '[依赖检查]' }
    'apktool_ok' { '[正常] Apktool："' + $Value1 + '"' }
    'apktool_missing' { '[缺失] Apktool："' + $Value1 + '"' }
    'framework_ok' { '[正常] 本地 framework 目录："' + $Value1 + '"' }
    'framework_missing' { '[缺失] 本地 framework 目录："' + $Value1 + '"' }
    'java_ok' { '[正常] 已在 PATH 中找到 java。' }
    'java_missing' { '[缺失] PATH 中未找到 java。' }
    'build_tools_missing' { '[提示] 未找到 Android Build-Tools；反编译和回编译仍可使用，但无法签名。' }
    'zipalign_ok' { '[正常] zipalign："' + $Value1 + '"' }
    'apksigner_ok' { '[正常] apksigner："' + $Value1 + '"' }
    'config_ok' { '[正常] 本地配置："' + $Value1 + '"' }
    'config_missing' { '[提示] 未找到 config.ini；签名前请复制 config.ini.example 为 config.ini。' }
    default { '' }
}

if ($Key -in @('menu_prompt', 'apk_prompt', 'directory_prompt', 'build_now_prompt', 'sign_prompt')) {
    [Console]::Write($text)
} else {
    [Console]::WriteLine($text)
}

@echo off
setlocal EnableExtensions EnableDelayedExpansion

rem Official core script. Compatible with Java 8 and cmd.exe.
set "TOOL_DIR=%~dp0"
set "TOOLS_DIR=%TOOL_DIR%tools\"
set "CONFIG_FILE=%TOOL_DIR%config.ini"
set "DEFAULT_APKTOOL_JAR=%TOOLS_DIR%apktool.jar"
set "FRAMEWORK_DIR=%TOOL_DIR%framework"
set "OUTPUT_DIR=%TOOL_DIR%output"
set "LOG_DIR=%TOOL_DIR%logs"
set "TEMP_ROOT=%TOOL_DIR%temp"
set "SDK_DIR="
set "BUILD_TOOLS_VERSION="
set "APKTOOL_JAR="
set "CONFIG_ZIPALIGN_PATH="
set "V1_JARSIGNER_PATH="
set "V2_APKSIGNER_PATH="
set "V3_APKSIGNER_PATH="
set "V1_KEYSTORE_PATH="
set "V1_KEYSTORE_ALIAS="
set "V1_KEYSTORE_PASSWORD="
set "V1_KEY_PASSWORD="
set "V2_KEYSTORE_PATH="
set "V2_KEYSTORE_ALIAS="
set "V2_KEYSTORE_PASSWORD="
set "V2_KEY_PASSWORD="
set "V3_KEYSTORE_PATH="
set "V3_KEYSTORE_ALIAS="
set "V3_KEYSTORE_PASSWORD="
set "V3_KEY_PASSWORD="
set "KEYSTORE_PATH="
set "KEYSTORE_ALIAS="
set "KEYSTORE_PASSWORD="
set "KEY_PASSWORD="
if not defined DISPLAY_NAME set "DISPLAY_NAME=%~nx0"

call :INITIALIZE
if errorlevel 1 goto EXIT_TOOL

if /i "%~1"=="--help" goto HELP
if /i "%~1"=="-h" goto HELP
if /i "%~1"=="--check" goto CHECK_DEPENDENCIES
if /i "%~1"=="--decode" goto CLI_DECODE
if /i "%~1"=="--build" goto CLI_BUILD
if /i "%~1"=="--sign-v1" goto CLI_SIGN_V1
if /i "%~1"=="--sign-v2" goto CLI_SIGN_V2
if /i "%~1"=="--sign-v3" goto CLI_SIGN_V3
if not "%~1"=="" goto HELP

:MAIN_MENU
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" main_menu
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" log_file "%LOG_FILE%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" menu_prompt
choice /c 12345 /n >nul
set "MENU_CHOICE=!errorlevel!"
if "!MENU_CHOICE!"=="1" goto MENU_DECODE
if "!MENU_CHOICE!"=="2" goto MENU_BUILD
if "!MENU_CHOICE!"=="3" goto MENU_SIGN
if "!MENU_CHOICE!"=="4" goto CHECK_DEPENDENCIES_PAUSE
goto EXIT_TOOL

:MENU_DECODE
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" decode_intro
set "INPUT_APK="
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" apk_prompt
set /p "INPUT_APK="
if "!INPUT_APK!"=="" goto MAIN_MENU
set "INPUT_APK=!INPUT_APK:"=!"
call :DECODE_APK "!INPUT_APK!"
if errorlevel 1 (pause & goto MAIN_MENU)
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" decoded_directory "!DECODED_DIR!"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" build_now_prompt
choice /c YN /n >nul
if errorlevel 2 goto MAIN_MENU
call :BUILD_DIRECTORY "!DECODED_DIR!"
if not errorlevel 1 powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" build_output "!BUILT_APK!"
pause
goto MAIN_MENU

:MENU_BUILD
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" build_intro
set "INPUT_DIR="
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" directory_prompt
set /p "INPUT_DIR="
if "!INPUT_DIR!"=="" goto MAIN_MENU
set "INPUT_DIR=!INPUT_DIR:"=!"
call :BUILD_DIRECTORY "!INPUT_DIR!"
if not errorlevel 1 powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" build_output "!BUILT_APK!"
pause
goto MAIN_MENU

:MENU_SIGN
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" sign_intro
set "INPUT_APK="
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" apk_prompt
set /p "INPUT_APK="
if "!INPUT_APK!"=="" goto MAIN_MENU
set "INPUT_APK=!INPUT_APK:"=!"
if not exist "!INPUT_APK!" (echo [ERROR] APK does not exist: "!INPUT_APK!" & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Sign input not found: !INPUT_APK!" & pause & goto MAIN_MENU)

:SIGN_MENU
cls
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" sign_menu
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" input_file "!INPUT_APK!"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" log_file "%LOG_FILE%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" sign_prompt
choice /c 1234 /n >nul
set "SIGN_CHOICE=!errorlevel!"
if "!SIGN_CHOICE!"=="1" call :SIGN_APK "!INPUT_APK!" "1"
if "!SIGN_CHOICE!"=="2" call :SIGN_APK "!INPUT_APK!" "2"
if "!SIGN_CHOICE!"=="3" call :SIGN_APK "!INPUT_APK!" "3"
if "!SIGN_CHOICE!"=="4" goto MAIN_MENU
if errorlevel 1 (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" sign_failed) else (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" signed_apk "!SIGNED_APK!")
pause
goto MAIN_MENU

:CLI_DECODE
if "%~2"=="" goto HELP
call :DECODE_APK "%~2"
goto EXIT_TOOL
:CLI_BUILD
if "%~2"=="" goto HELP
call :BUILD_DIRECTORY "%~2"
goto EXIT_TOOL
:CLI_SIGN_V1
if "%~2"=="" goto HELP
call :SIGN_APK "%~2" "1"
goto EXIT_TOOL
:CLI_SIGN_V2
if "%~2"=="" goto HELP
call :SIGN_APK "%~2" "2"
goto EXIT_TOOL
:CLI_SIGN_V3
if "%~2"=="" goto HELP
call :SIGN_APK "%~2" "3"
goto EXIT_TOOL

:HELP
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" help "%DISPLAY_NAME%" "%OUTPUT_DIR%" "%LOG_FILE%"
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Help displayed"
goto EXIT_TOOL

:CHECK_DEPENDENCIES_PAUSE
call :CHECK_DEPENDENCIES
pause
goto MAIN_MENU
:CHECK_DEPENDENCIES
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" dependency_check
powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" log_file "%LOG_FILE%"
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Dependency check started"
set "CHECK_FAILED=0"
if exist "%APKTOOL_JAR%" (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" apktool_ok "%APKTOOL_JAR%") else (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" apktool_missing "%APKTOOL_JAR%" & set "CHECK_FAILED=1")
if exist "%FRAMEWORK_DIR%\." (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" framework_ok "%FRAMEWORK_DIR%") else (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" framework_missing "%FRAMEWORK_DIR%" & set "CHECK_FAILED=1")
where java >nul 2>&1
if errorlevel 1 (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" java_missing & set "CHECK_FAILED=1") else (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" java_ok)
call :RESOLVE_BUILD_TOOLS
if errorlevel 1 (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" build_tools_missing) else (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" zipalign_ok "%ZIPALIGN_PATH%" & if defined APKSIGNER_PATH powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" apksigner_ok "%APKSIGNER_PATH%")
if exist "%CONFIG_FILE%" (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" config_ok "%CONFIG_FILE%") else (powershell -NoProfile -ExecutionPolicy Bypass -File "%TOOL_DIR%ui_zh.ps1" config_missing)
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Dependency check finished"
if "!CHECK_FAILED!"=="1" exit /b 1
exit /b 0

:DECODE_APK
set "DECODED_DIR="
if not exist "%~1" (echo [ERROR] APK does not exist: "%~1" & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Decode input not found: %~1" & exit /b 1)
call :REQUIRE_FILE "%APKTOOL_JAR%" "Apktool JAR" || exit /b 1
call :REQUIRE_DIRECTORY "%FRAMEWORK_DIR%" "local framework directory" || exit /b 1
for %%I in ("%~1") do set "APK_BASE=%%~nI"
call :GET_RUN_ID
call :UNIQUE_DIRECTORY "%OUTPUT_DIR%\!APK_BASE!_decoded_!RUN_ID!"
set "DECODED_DIR=!UNIQUE_PATH!"
echo Decoding to: "!DECODED_DIR!"
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] java -jar apktool d -p local-framework -o !DECODED_DIR!"
java -jar "%APKTOOL_JAR%" d -p "%FRAMEWORK_DIR%" -o "%DECODED_DIR%" "%~1" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] apktool decode exit code !CMD_RC!"
if not "!CMD_RC!"=="0" (echo [ERROR] Decode failed. See "%LOG_FILE%". & exit /b !CMD_RC!)
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Decode completed: !DECODED_DIR!"
start "" explorer.exe "!DECODED_DIR!"
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Requested Explorer to open decoded directory: !DECODED_DIR!"
exit /b 0

:BUILD_DIRECTORY
set "BUILT_APK="
if not exist "%~1\." (echo [ERROR] Directory does not exist: "%~1" & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Build directory not found: %~1" & exit /b 1)
call :REQUIRE_FILE "%APKTOOL_JAR%" "Apktool JAR" || exit /b 1
call :REQUIRE_DIRECTORY "%FRAMEWORK_DIR%" "local framework directory" || exit /b 1
for %%I in ("%~1") do set "APK_BASE=%%~nxI"
call :GET_RUN_ID
call :UNIQUE_FILE "%OUTPUT_DIR%\!APK_BASE!_rebuilt_!RUN_ID!.apk"
set "BUILT_APK=!UNIQUE_PATH!"
echo Building to: "!BUILT_APK!"
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] java -jar apktool b -p local-framework -o !BUILT_APK!"
java -jar "%APKTOOL_JAR%" b -p "%FRAMEWORK_DIR%" -o "%BUILT_APK%" "%~1" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] apktool build exit code !CMD_RC!"
if not "!CMD_RC!"=="0" (echo [ERROR] Build failed. See "%LOG_FILE%". & exit /b !CMD_RC!)
if not exist "!BUILT_APK!" (echo [ERROR] Apktool reported success but no APK was found. & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Apktool build reported success without output: !BUILT_APK!" & exit /b 1)
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Build completed: !BUILT_APK!"
exit /b 0

:SIGN_APK
set "SIGNED_APK="
set "SIGN_MODE=%~2"
if not exist "%~1" (echo [ERROR] APK does not exist: "%~1" & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Sign input not found: %~1" & exit /b 1)
call :RESOLVE_BUILD_TOOLS "%SIGN_MODE%" || exit /b 1
call :GET_SIGNING_CONFIGURATION "%SIGN_MODE%" || exit /b 1
for %%I in ("%~1") do set "APK_BASE=%%~nI"
call :GET_RUN_ID
call :UNIQUE_FILE "%OUTPUT_DIR%\!APK_BASE!_signed_v!SIGN_MODE!_!RUN_ID!.apk"
set "SIGNED_APK=!UNIQUE_PATH!"
set "TEMP_DIR=%TEMP_ROOT%\sign_!RUN_ID!_!RANDOM!"
md "%TEMP_DIR%" >nul 2>&1
if not exist "%TEMP_DIR%\." (echo [ERROR] Cannot create temporary directory: "%TEMP_DIR%" & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Cannot create temporary directory: !TEMP_DIR!" & exit /b 1)
set "ALIGNED_APK=%TEMP_DIR%\aligned.apk"
echo Signing output: "!SIGNED_APK!"
echo Temporary files: "!TEMP_DIR!"
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] zipalign -v -p 4 ^<input^> ^<owned temp output^>"
"%ZIPALIGN_PATH%" -v -p 4 "%~1" "%ALIGNED_APK%" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] zipalign exit code !CMD_RC!"
if not "!CMD_RC!"=="0" goto SIGN_FAIL
if "!SIGN_MODE!"=="1" goto SIGN_V1
if "!SIGN_MODE!"=="2" goto SIGN_V2
if "!SIGN_MODE!"=="3" goto SIGN_V3
set "CMD_RC=1"
goto SIGN_FAIL
:SIGN_V1
call :RESOLVE_JARSIGNER || goto SIGN_FAIL
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] jarsigner V1 ^(password omitted^), output: !SIGNED_APK!"
"%JARSIGNER_PATH%" -sigalg SHA256withRSA -digestalg SHA-256 -keystore "%KEYSTORE_PATH%" -storepass "%KEYSTORE_PASSWORD%" -keypass "%KEY_PASSWORD%" -signedjar "%SIGNED_APK%" "%ALIGNED_APK%" "%KEYSTORE_ALIAS%" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] jarsigner sign exit code !CMD_RC!"
if not "!CMD_RC!"=="0" goto SIGN_FAIL
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] jarsigner -verify !SIGNED_APK!"
"%JARSIGNER_PATH%" -verify "%SIGNED_APK%" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] jarsigner verify exit code !CMD_RC!"
if not "!CMD_RC!"=="0" goto SIGN_FAIL
goto SIGN_SUCCESS
:SIGN_V2
if not defined APKSIGNER_PATH (echo [ERROR] apksigner is required for V2/V3 signing. & set "CMD_RC=1" & goto SIGN_FAIL)
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] apksigner sign V1+V2 ^(password omitted^), output: !SIGNED_APK!"
call "%APKSIGNER_PATH%" sign --ks "%KEYSTORE_PATH%" --ks-key-alias "%KEYSTORE_ALIAS%" --ks-pass pass:"%KEYSTORE_PASSWORD%" --key-pass pass:"%KEY_PASSWORD%" --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled false --out "%SIGNED_APK%" "%ALIGNED_APK%" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] apksigner V2 sign exit code !CMD_RC!"
if not "!CMD_RC!"=="0" goto SIGN_FAIL
goto VERIFY_APKSIGNER
:SIGN_V3
if not defined APKSIGNER_PATH (echo [ERROR] apksigner is required for V2/V3 signing. & set "CMD_RC=1" & goto SIGN_FAIL)
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] apksigner sign V1+V2+V3 ^(password omitted^), output: !SIGNED_APK!"
call "%APKSIGNER_PATH%" sign --ks "%KEYSTORE_PATH%" --ks-key-alias "%KEYSTORE_ALIAS%" --ks-pass pass:"%KEYSTORE_PASSWORD%" --key-pass pass:"%KEY_PASSWORD%" --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true --out "%SIGNED_APK%" "%ALIGNED_APK%" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] apksigner V3 sign exit code !CMD_RC!"
if not "!CMD_RC!"=="0" goto SIGN_FAIL
:VERIFY_APKSIGNER
>> "%LOG_FILE%" echo [%date% %time%] "[CMD] apksigner verify --verbose --print-certs !SIGNED_APK!"
call "%APKSIGNER_PATH%" verify --verbose --print-certs "%SIGNED_APK%" >> "%LOG_FILE%" 2>&1
set "CMD_RC=!errorlevel!"
>> "%LOG_FILE%" echo [%date% %time%] "[RESULT] apksigner verify exit code !CMD_RC!"
if not "!CMD_RC!"=="0" goto SIGN_FAIL
:SIGN_SUCCESS
call :CLEAN_TEMP
set "KEYSTORE_PASSWORD="
set "KEY_PASSWORD="
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Signing completed: !SIGNED_APK!"
exit /b 0
:SIGN_FAIL
if not defined CMD_RC set "CMD_RC=1"
call :CLEAN_TEMP
set "KEYSTORE_PASSWORD="
set "KEY_PASSWORD="
echo [ERROR] Signing failed; no existing APK was overwritten. See "%LOG_FILE%".
>> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Signing failed with exit code !CMD_RC!"
exit /b !CMD_RC!

:GET_SIGNING_CONFIGURATION
set "KEYSTORE_PATH="
set "KEYSTORE_ALIAS="
set "KEYSTORE_PASSWORD="
set "KEY_PASSWORD="
if "%~1"=="1" goto LOAD_V1_SIGNING_CONFIG
if "%~1"=="2" goto LOAD_V2_SIGNING_CONFIG
if "%~1"=="3" goto LOAD_V3_SIGNING_CONFIG
echo [ERROR] Unsupported signing mode: "%~1"
exit /b 1
:LOAD_V1_SIGNING_CONFIG
set "KEYSTORE_PATH=%V1_KEYSTORE_PATH%"
set "KEYSTORE_ALIAS=%V1_KEYSTORE_ALIAS%"
set "KEYSTORE_PASSWORD=%V1_KEYSTORE_PASSWORD%"
set "KEY_PASSWORD=%V1_KEY_PASSWORD%"
goto VALIDATE_SIGNING_CONFIG
:LOAD_V2_SIGNING_CONFIG
set "KEYSTORE_PATH=%V2_KEYSTORE_PATH%"
set "KEYSTORE_ALIAS=%V2_KEYSTORE_ALIAS%"
set "KEYSTORE_PASSWORD=%V2_KEYSTORE_PASSWORD%"
set "KEY_PASSWORD=%V2_KEY_PASSWORD%"
goto VALIDATE_SIGNING_CONFIG
:LOAD_V3_SIGNING_CONFIG
set "KEYSTORE_PATH=%V3_KEYSTORE_PATH%"
set "KEYSTORE_ALIAS=%V3_KEYSTORE_ALIAS%"
set "KEYSTORE_PASSWORD=%V3_KEYSTORE_PASSWORD%"
set "KEY_PASSWORD=%V3_KEY_PASSWORD%"
:VALIDATE_SIGNING_CONFIG
if not defined KEYSTORE_PATH (echo [ERROR] The selected signing mode has no KEYSTORE_PATH in config.ini. & exit /b 1)
if not defined KEYSTORE_ALIAS (echo [ERROR] The selected signing mode has no KEYSTORE_ALIAS in config.ini. & exit /b 1)
if not defined KEYSTORE_PASSWORD (echo [ERROR] The selected signing mode has no KEYSTORE_PASSWORD in config.ini. & exit /b 1)
if not exist "%KEYSTORE_PATH%" if exist "%TOOL_DIR%%KEYSTORE_PATH%" set "KEYSTORE_PATH=%TOOL_DIR%%KEYSTORE_PATH%"
for %%I in ("%KEYSTORE_PATH%") do set "KEYSTORE_PATH=%%~fI"
if not exist "%KEYSTORE_PATH%" (echo [ERROR] Keystore does not exist: "%KEYSTORE_PATH%" & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Keystore not found: %KEYSTORE_PATH%" & exit /b 1)
if not defined KEY_PASSWORD set "KEY_PASSWORD=%KEYSTORE_PASSWORD%"
exit /b 0

:RESOLVE_BUILD_TOOLS
set "ZIPALIGN_PATH=%CONFIG_ZIPALIGN_PATH%" & set "APKSIGNER_PATH=" & set "RESOLVED_BUILD_TOOLS="
if "%~1"=="2" set "APKSIGNER_PATH=%V2_APKSIGNER_PATH%"
if "%~1"=="3" set "APKSIGNER_PATH=%V3_APKSIGNER_PATH%"
if defined ZIPALIGN_PATH if not exist "%ZIPALIGN_PATH%" if exist "%TOOL_DIR%%ZIPALIGN_PATH%" set "ZIPALIGN_PATH=%TOOL_DIR%%ZIPALIGN_PATH%"
if defined APKSIGNER_PATH if not exist "%APKSIGNER_PATH%" if exist "%TOOL_DIR%%APKSIGNER_PATH%" set "APKSIGNER_PATH=%TOOL_DIR%%APKSIGNER_PATH%"
if defined SDK_DIR goto RESOLVE_FROM_CONFIG
if defined ANDROID_HOME set "SDK_DIR=%ANDROID_HOME%"
if not defined SDK_DIR if defined ANDROID_SDK_ROOT set "SDK_DIR=%ANDROID_SDK_ROOT%"
:RESOLVE_FROM_CONFIG
if defined SDK_DIR if exist "%SDK_DIR%\." (
    for %%I in ("%SDK_DIR%") do set "SDK_DIR=%%~fI"
    if defined BUILD_TOOLS_VERSION (set "RESOLVED_BUILD_TOOLS=%SDK_DIR%\build-tools\%BUILD_TOOLS_VERSION%") else (for /f "delims=" %%I in ('dir /b /ad /o-n "%SDK_DIR%\build-tools" 2^>nul') do if not defined RESOLVED_BUILD_TOOLS set "RESOLVED_BUILD_TOOLS=%SDK_DIR%\build-tools\%%I")
)
if defined RESOLVED_BUILD_TOOLS if exist "%RESOLVED_BUILD_TOOLS%\zipalign.exe" set "ZIPALIGN_PATH=%RESOLVED_BUILD_TOOLS%\zipalign.exe"
if defined RESOLVED_BUILD_TOOLS if exist "%RESOLVED_BUILD_TOOLS%\apksigner.bat" set "APKSIGNER_PATH=%RESOLVED_BUILD_TOOLS%\apksigner.bat"
if not defined ZIPALIGN_PATH for /f "delims=" %%I in ('where zipalign.exe 2^>nul') do if not defined ZIPALIGN_PATH set "ZIPALIGN_PATH=%%I"
if not defined APKSIGNER_PATH for /f "delims=" %%I in ('where apksigner.bat 2^>nul') do if not defined APKSIGNER_PATH set "APKSIGNER_PATH=%%I"
if not defined APKSIGNER_PATH for /f "delims=" %%I in ('where apksigner.exe 2^>nul') do if not defined APKSIGNER_PATH set "APKSIGNER_PATH=%%I"
if not defined ZIPALIGN_PATH if exist "%TOOLS_DIR%zipalign.exe" set "ZIPALIGN_PATH=%TOOLS_DIR%zipalign.exe"
if not defined ZIPALIGN_PATH (
    echo [ERROR] zipalign was not found.
    echo Checked config.ini SDK_DIR, ANDROID_HOME, ANDROID_SDK_ROOT, PATH, and local zipalign.exe.
    echo Set SDK_DIR and optional BUILD_TOOLS_VERSION in config.ini.example, then copy it to config.ini.
    >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] zipalign could not be resolved from SDK, PATH, or local fallback"
    exit /b 1
)
exit /b 0

:RESOLVE_JARSIGNER
set "JARSIGNER_PATH=%V1_JARSIGNER_PATH%"
if defined JARSIGNER_PATH if not exist "%JARSIGNER_PATH%" if exist "%TOOL_DIR%%JARSIGNER_PATH%" set "JARSIGNER_PATH=%TOOL_DIR%%JARSIGNER_PATH%"
for /f "delims=" %%I in ('where jarsigner.exe 2^>nul') do if not defined JARSIGNER_PATH set "JARSIGNER_PATH=%%I"
if not defined JARSIGNER_PATH if defined JAVA_HOME if exist "%JAVA_HOME%\bin\jarsigner.exe" set "JARSIGNER_PATH=%JAVA_HOME%\bin\jarsigner.exe"
if not defined JARSIGNER_PATH (echo [ERROR] jarsigner.exe was not found on PATH or JAVA_HOME\bin. & >> "%LOG_FILE%" echo [%date% %time%] "[ERROR] jarsigner.exe could not be resolved" & exit /b 1)
exit /b 0

:INITIALIZE
if not exist "%OUTPUT_DIR%\." md "%OUTPUT_DIR%" >nul 2>&1
if not exist "%LOG_DIR%\." md "%LOG_DIR%" >nul 2>&1
if not exist "%TEMP_ROOT%\." md "%TEMP_ROOT%" >nul 2>&1
if not exist "%OUTPUT_DIR%\." exit /b 1
if not exist "%LOG_DIR%\." exit /b 1
if not exist "%TEMP_ROOT%\." exit /b 1
call :GET_RUN_ID
set "LOG_FILE=%LOG_DIR%\!RUN_ID!.log"
call :LOAD_CONFIG
if not defined APKTOOL_JAR set "APKTOOL_JAR=%DEFAULT_APKTOOL_JAR%"
if not exist "%APKTOOL_JAR%" if exist "%TOOL_DIR%%APKTOOL_JAR%" set "APKTOOL_JAR=%TOOL_DIR%%APKTOOL_JAR%"
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Session started. Tool directory: %TOOL_DIR%"
>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Log file: !LOG_FILE!"
if exist "%CONFIG_FILE%" (>> "%LOG_FILE%" echo [%date% %time%] "[INFO] Loaded local configuration: %CONFIG_FILE%") else (>> "%LOG_FILE%" echo [%date% %time%] "[INFO] No local config.ini found; environment discovery and prompts are enabled")
exit /b 0

:LOAD_CONFIG
if not exist "%CONFIG_FILE%" exit /b 0
for /f "usebackq tokens=1,* delims==" %%A in ("%CONFIG_FILE%") do (
    if /i "%%A"=="SDK_DIR" set "SDK_DIR=%%B"
    if /i "%%A"=="BUILD_TOOLS_VERSION" set "BUILD_TOOLS_VERSION=%%B"
    if /i "%%A"=="APKTOOL_JAR" set "APKTOOL_JAR=%%B"
    if /i "%%A"=="ZIPALIGN_PATH" set "CONFIG_ZIPALIGN_PATH=%%B"
    if /i "%%A"=="V1_JARSIGNER_PATH" set "V1_JARSIGNER_PATH=%%B"
    if /i "%%A"=="V2_APKSIGNER_PATH" set "V2_APKSIGNER_PATH=%%B"
    if /i "%%A"=="V3_APKSIGNER_PATH" set "V3_APKSIGNER_PATH=%%B"
    if /i "%%A"=="V1_KEYSTORE_PATH" set "V1_KEYSTORE_PATH=%%B"
    if /i "%%A"=="V1_KEYSTORE_ALIAS" set "V1_KEYSTORE_ALIAS=%%B"
    if /i "%%A"=="V1_KEYSTORE_PASSWORD" set "V1_KEYSTORE_PASSWORD=%%B"
    if /i "%%A"=="V1_KEY_PASSWORD" set "V1_KEY_PASSWORD=%%B"
    if /i "%%A"=="V2_KEYSTORE_PATH" set "V2_KEYSTORE_PATH=%%B"
    if /i "%%A"=="V2_KEYSTORE_ALIAS" set "V2_KEYSTORE_ALIAS=%%B"
    if /i "%%A"=="V2_KEYSTORE_PASSWORD" set "V2_KEYSTORE_PASSWORD=%%B"
    if /i "%%A"=="V2_KEY_PASSWORD" set "V2_KEY_PASSWORD=%%B"
    if /i "%%A"=="V3_KEYSTORE_PATH" set "V3_KEYSTORE_PATH=%%B"
    if /i "%%A"=="V3_KEYSTORE_ALIAS" set "V3_KEYSTORE_ALIAS=%%B"
    if /i "%%A"=="V3_KEYSTORE_PASSWORD" set "V3_KEYSTORE_PASSWORD=%%B"
    if /i "%%A"=="V3_KEY_PASSWORD" set "V3_KEY_PASSWORD=%%B"
)
exit /b 0

:UNIQUE_FILE
set "UNIQUE_PATH=%~1" & set /a "UNIQUE_INDEX=1" >nul
:UNIQUE_FILE_LOOP
if not exist "%UNIQUE_PATH%" exit /b 0
for %%I in ("%~1") do set "UNIQUE_PATH=%%~dpnI_!UNIQUE_INDEX!%%~xI"
set /a "UNIQUE_INDEX+=1" >nul
goto UNIQUE_FILE_LOOP
:UNIQUE_DIRECTORY
set "UNIQUE_PATH=%~1" & set /a "UNIQUE_INDEX=1" >nul
:UNIQUE_DIRECTORY_LOOP
if not exist "%UNIQUE_PATH%" exit /b 0
set "UNIQUE_PATH=%~1_!UNIQUE_INDEX!"
set /a "UNIQUE_INDEX+=1" >nul
goto UNIQUE_DIRECTORY_LOOP
:CLEAN_TEMP
if defined TEMP_DIR if exist "%TEMP_DIR%\." (rmdir /s /q "%TEMP_DIR%" >nul 2>&1 & >> "%LOG_FILE%" echo [%date% %time%] "[INFO] Removed owned temporary directory: !TEMP_DIR!")
set "TEMP_DIR="
exit /b 0
:REQUIRE_FILE
if exist "%~1" exit /b 0
echo [ERROR] Missing %~2: "%~1"
>> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Missing %~2: %~1"
exit /b 1
:REQUIRE_DIRECTORY
if exist "%~1\." exit /b 0
echo [ERROR] Missing %~2: "%~1"
>> "%LOG_FILE%" echo [%date% %time%] "[ERROR] Missing %~2: %~1"
exit /b 1
:GET_RUN_ID
set "RUN_ID="
for /f %%I in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd_HHmmss_fff" 2^>nul') do set "RUN_ID=%%I"
if not defined RUN_ID set "RUN_ID=%RANDOM%_%RANDOM%"
exit /b 0
:LOG
>> "%LOG_FILE%" echo [%date% %time%] %~1
exit /b 0
:EXIT_TOOL
set "EXIT_CODE=%errorlevel%"
if defined LOG_FILE >> "%LOG_FILE%" echo [%date% %time%] "[INFO] Session ended with exit code %EXIT_CODE%"
endlocal & exit /b %EXIT_CODE%

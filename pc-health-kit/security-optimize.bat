@echo off
chcp 65001 >nul 2>&1
setlocal EnableDelayedExpansion
title 安全优化与加固 Security Hardening

rem ===================================================================
rem  Windows 安全优化 / 加固脚本
rem  特点：
rem    1. 执行任何修改前先自动备份（注册表 / 防火墙策略 / 服务启动类型）
rem    2. 每一项都会打印结果，全过程写入日志
rem    3. 可通过 security-restore.bat 一键还原
rem  必须以管理员身份运行。
rem ===================================================================

net session >nul 2>&1
if errorlevel 1 (
  echo 需要管理员权限，正在尝试提权...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" >nul 2>&1
  if errorlevel 1 (
    echo 提权失败，请右键此文件选择“以管理员身份运行”。
    pause
  )
  exit /b 0
)

where powershell >nul 2>&1
if errorlevel 1 (
  echo 未找到 powershell.exe，脚本无法运行。
  pause
  exit /b 1
)

for /f "delims=" %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "TS=%%i"
if not defined TS set "TS=manual"

set "BASE=%ProgramData%\PCSecurityKit"
set "BACKUP=%BASE%\Backup\%TS%"
set "LOG=%BACKUP%\apply-log.txt"
set "UNDO=%BACKUP%\undo-extra.cmd"
set "IDX=0"
set "OK=0"
set "NG=0"

if not exist "%BACKUP%\" mkdir "%BACKUP%" >nul 2>&1
if not exist "%BACKUP%\" (
  echo 无法创建备份目录 %BACKUP%
  pause
  exit /b 1
)
>"%LOG%" echo ==== 安全加固日志  %DATE% %TIME% ====
>"%UNDO%" echo @echo off
>>"%UNDO%" echo rem 本文件由 security-optimize.bat 生成，用于删除“原本不存在”的注册表值。
>>"%UNDO%" echo rem 由 security-restore.bat 自动调用，一般无需手动执行。

:menu
set "WITHCLEAN="
cls
echo ==================================================================
echo    Windows 安全优化与加固
echo ==================================================================
echo    本次备份目录: %BACKUP%
echo.
echo    [1] 一键安全加固（推荐项，兼容性好）
echo    [2] 一键安全加固 + 清理垃圾文件
echo    [3] 仅清理垃圾文件（临时文件/回收站/DNS缓存）
echo    [4] 高级加固项（更安全，但可能影响某些功能，逐项确认）
echo    [5] 只做备份，不修改任何设置
echo    [6] 查看当前安全状态
echo    [0] 退出
echo.
set "CH="
set /p "CH=请输入选项并回车: "
if "%CH%"=="1" goto :do_basic
if "%CH%"=="2" goto :do_basic_clean
if "%CH%"=="3" goto :backup_then_clean
if "%CH%"=="4" goto :do_advanced
if "%CH%"=="5" goto :only_backup
if "%CH%"=="6" goto :status
if "%CH%"=="0" exit /b 0
goto :menu

rem ==================================================================
:only_backup
call :backup
echo.
echo 备份完成: %BACKUP%
pause
goto :menu

:backup_then_clean
call :backup
call :cleanup
pause
goto :menu

:do_basic_clean
set "WITHCLEAN=1"
goto :do_basic

rem ==================================================================
:do_basic
set "IDX=0"
set "OK=0"
set "NG=0"
call :backup
echo.
echo ==================================================================
echo   开始执行推荐加固项
echo ==================================================================
echo.

call :item "开启 Windows 防火墙的全部三个配置文件"
netsh advfirewall set allprofiles state on >nul 2>&1
call :res

call :item "防火墙默认策略设为：阻止入站、允许出站"
netsh advfirewall set allprofiles firewallpolicy blockinbound,allowoutbound >nul 2>&1
call :res

call :item "开启防火墙拦截日志，便于事后排查"
netsh advfirewall set allprofiles logging droppedconnections enable >nul 2>&1
call :res

call :item "启动并设置防火墙服务为自动启动"
sc config MpsSvc start= auto >nul 2>&1 & sc start MpsSvc >nul 2>&1 & sc query MpsSvc | findstr /I "RUNNING" >nul 2>&1
call :res

call :item "开启 Defender 实时保护、云保护与 PUA 可疑软件防护"
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Set-MpPreference -DisableRealtimeMonitoring $false -EA Stop;Set-MpPreference -MAPSReporting Advanced -EA SilentlyContinue;Set-MpPreference -SubmitSamplesConsent 1 -EA SilentlyContinue;Set-MpPreference -PUAProtection Enabled -EA SilentlyContinue;Set-MpPreference -DisableBehaviorMonitoring $false -EA SilentlyContinue;Set-MpPreference -DisableScriptScanning $false -EA SilentlyContinue;exit 0}catch{exit 1}"
call :res

call :item "更新病毒特征库"
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Update-MpSignature -EA Stop;exit 0}catch{exit 1}"
call :res

call :item "恢复 UAC 用户账户控制到安全默认值"
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" EnableLUA REG_DWORD 1
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" ConsentPromptBehaviorAdmin REG_DWORD 5
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" PromptOnSecureDesktop REG_DWORD 1
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" EnableInstallerDetection REG_DWORD 1
call :res

call :item "禁用 SMBv1 协议（永恒之蓝/勒索病毒常见入口）"
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Set-SmbServerConfiguration -EnableSMB1Protocol $false -Force -EA Stop;exit 0}catch{exit 1}"
call :res
dism /online /norestart /quiet /disable-feature /featurename:SMB1Protocol >nul 2>&1

call :item "禁用 U盘/光盘 自动播放与自动运行"
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" NoDriveTypeAutoRun REG_DWORD 255
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" NoAutorun REG_DWORD 1
call :setreg "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" NoAutoplayfornonVolume REG_DWORD 1
call :res

call :item "禁用 Guest 来宾账户"
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{$g=Get-LocalUser -EA Stop | Where-Object {$_.SID.Value -like '*-501'};if($g){Disable-LocalUser -SID $g.SID -EA Stop};exit 0}catch{exit 1}"
call :res

call :item "关闭远程协助（不影响远程桌面）"
call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Remote Assistance" fAllowToGetHelp REG_DWORD 0
call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Remote Assistance" fAllowFullControl REG_DWORD 0
call :res

call :item "远程桌面强制网络级身份验证 NLA（防暴力破解与漏洞利用）"
call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" UserAuthentication REG_DWORD 1
call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp" SecurityLayer REG_DWORD 2
call :res

call :item "开启 SmartScreen 恶意程序与网站拦截"
call :setreg "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" EnableSmartScreen REG_DWORD 1
call :setreg "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" ShellSmartScreenLevel REG_SZ Warn
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer" SmartScreenEnabled REG_SZ Warn
call :res

call :item "显示文件真实扩展名（防止 xx.jpg.exe 伪装）"
call :setreg "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" HideFileExt REG_DWORD 0
call :res

call :item "确保 Windows 更新服务未被禁用"
sc qc wuauserv | findstr /I "DISABLED" >nul 2>&1 && (sc config wuauserv start= demand >nul 2>&1)
sc qc wuauserv >nul 2>&1
call :res

call :item "开启登录、注销、账户锁定的安全审计日志"
auditpol /set /subcategory:{0CCE9215-69AE-11D9-BED3-505054503030} /success:enable /failure:enable >nul 2>&1
auditpol /set /subcategory:{0CCE9216-69AE-11D9-BED3-505054503030} /success:enable /failure:enable >nul 2>&1
auditpol /set /subcategory:{0CCE9217-69AE-11D9-BED3-505054503030} /success:enable /failure:enable >nul 2>&1
call :res

call :item "设置本地账户最小密码长度为 8 位"
net accounts /minpwlen:8 >nul 2>&1
call :res

call :item "禁止匿名枚举本机账户与共享"
call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" RestrictAnonymous REG_DWORD 1
call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" RestrictAnonymousSAM REG_DWORD 1
call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" EveryoneIncludesAnonymous REG_DWORD 0
call :res

call :item "禁止在锁屏界面显示上次登录的用户名"
call :setreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" DontDisplayLastUserName REG_DWORD 1
call :res

echo.
echo ------------------------------------------------------------------
echo   推荐加固完成：成功 !OK! 项，失败/跳过 !NG! 项
echo ------------------------------------------------------------------
>>"%LOG%" echo ==== 推荐加固结束: 成功 !OK! 失败 !NG! ====

if "%WITHCLEAN%"=="1" call :cleanup

echo.
call :verify
echo.
echo   日志: %LOG%
echo   如需还原本次改动，运行 security-restore.bat
echo   注意：UAC 相关改动需要重启后完全生效。
echo.
pause
goto :menu

rem ==================================================================
:do_advanced
set "IDX=0"
set "OK=0"
set "NG=0"
call :backup
echo.
echo ==================================================================
echo   高级加固项 - 安全性更高，但可能影响部分功能，请逐项确认
echo ==================================================================
echo.

echo   [A] 禁用远程桌面 RDP
echo       说明：如果你或他人需要远程连接这台电脑，请选 N。
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "禁用远程桌面 RDP"
  call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server" fDenyTSConnections REG_DWORD 1
  netsh advfirewall firewall set rule group="remote desktop" new enable=No >nul 2>&1
  call :res
)

echo.
echo   [B] 禁用 LLMNR 多播名称解析
echo       说明：可防御局域网内的凭据窃取攻击，家用环境几乎无影响。
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "禁用 LLMNR"
  call :setreg "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" EnableMulticast REG_DWORD 0
  call :res
)

echo.
echo   [C] 禁用远程注册表服务
echo       说明：普通个人电脑不需要该服务。
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "禁用 RemoteRegistry 服务"
  sc stop RemoteRegistry >nul 2>&1
  sc config RemoteRegistry start= disabled >nul 2>&1
  call :res
)

echo.
echo   [D] 禁用打印后台处理程序 Spooler
echo       说明：可防御 PrintNightmare 类漏洞，但会导致无法打印。
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "禁用 Spooler 服务"
  sc stop Spooler >nul 2>&1
  sc config Spooler start= disabled >nul 2>&1
  call :res
)

echo.
echo   [E] 启用账户锁定策略：错误 5 次锁定 15 分钟
echo       说明：能防暴力破解，但自己输错密码多次也会被锁。
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "设置账户锁定策略"
  net accounts /lockoutthreshold:5 /lockoutduration:15 /lockoutwindow:15 >nul 2>&1
  call :res
)

echo.
echo   [F] 开启 Defender 勒索软件防护（受控文件夹访问）
echo       说明：安全性高，但某些软件写入文档目录时可能被拦截。
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "开启受控文件夹访问"
  powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Set-MpPreference -EnableControlledFolderAccess Enabled -EA Stop;exit 0}catch{exit 1}"
  call :res
)

echo.
echo   [G] 开启 LSA 保护 RunAsPPL，防止窃取内存中的密码
echo       说明：极少数老旧驱动或输入法可能不兼容，重启后生效。
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "启用 LSA 保护"
  call :setreg "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" RunAsPPL REG_DWORD 1
  call :res
)

echo.
echo   [H] 开启进程创建审计，记录可疑程序的启动
choice /C YN /N /M "       是否执行？[Y/N] "
if not errorlevel 2 (
  call :item "开启进程创建审计"
  auditpol /set /subcategory:{0CCE922B-69AE-11D9-BED3-505054503030} /success:enable /failure:enable >nul 2>&1
  call :res
)

echo.
echo ------------------------------------------------------------------
echo   高级项完成：成功 !OK! 项，失败/跳过 !NG! 项
echo ------------------------------------------------------------------
echo   部分改动需要重启后生效。
echo.
pause
goto :menu

rem ==================================================================
:status
echo.
echo ==================================================================
echo   当前安全状态
echo ==================================================================
call :verify
echo.
pause
goto :menu

rem ==================================================================
rem  子程序
rem ==================================================================

:backup
echo.
echo   正在备份当前配置到 %BACKUP% ...
call :bkreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System" policies-system
call :bkreg "HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer" policies-explorer
call :bkreg "HKLM\SOFTWARE\Policies\Microsoft\Windows\System" gp-windows-system
call :bkreg "HKLM\SOFTWARE\Policies\Microsoft\Windows\Explorer" gp-windows-explorer
call :bkreg "HKLM\SOFTWARE\Policies\Microsoft\Windows NT\DNSClient" gp-dnsclient
call :bkreg "HKLM\SYSTEM\CurrentControlSet\Control\Lsa" control-lsa
call :bkreg "HKLM\SYSTEM\CurrentControlSet\Control\Remote Assistance" control-remote-assistance
call :bkreg "HKLM\SYSTEM\CurrentControlSet\Control\Terminal Server" control-terminal-server
call :bkreg "HKLM\SYSTEM\CurrentControlSet\Services\LanmanServer\Parameters" lanmanserver-params
call :bkreg "HKCU\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer\Advanced" hkcu-explorer-advanced

netsh advfirewall export "%BACKUP%\firewall.wfw" >nul 2>&1
if errorlevel 1 (
  >>"%LOG%" echo [备份失败] 防火墙策略
) else (
  >>"%LOG%" echo [已备份] 防火墙策略 firewall.wfw
)

powershell -NoProfile -ExecutionPolicy Bypass -Command "$n=@('MpsSvc','WinDefend','wuauserv','Spooler','RemoteRegistry','TermService','WinRM','LanmanServer','SharedAccess');Get-CimInstance Win32_Service | Where-Object {$n -contains $_.Name} | Select-Object Name,StartMode,State | Export-Csv -NoTypeInformation -Encoding UTF8 -LiteralPath '%BACKUP%\services.csv'" >nul 2>&1

>"%BACKUP%\before.txt" echo ==== 修改前的状态快照  %DATE% %TIME% ====
>>"%BACKUP%\before.txt" netsh advfirewall show allprofiles 2>&1
>>"%BACKUP%\before.txt" auditpol /get /category:* 2>&1
>>"%BACKUP%\before.txt" net accounts 2>&1
>>"%BACKUP%\before.txt" powershell -NoProfile -Command "try{Get-MpPreference | Select-Object DisableRealtimeMonitoring,MAPSReporting,PUAProtection,EnableControlledFolderAccess,DisableBehaviorMonitoring | Format-List | Out-String -Width 200}catch{'无法读取 Defender 配置'}" 2>&1

echo   备份完成。
>>"%LOG%" echo ==== 备份完成 ====
exit /b 0

:bkreg
reg export "%~1" "%BACKUP%\%~2.reg" /y >nul 2>&1
if errorlevel 1 (
  >>"%LOG%" echo [备份跳过] 注册表键不存在: %~1
) else (
  >>"%LOG%" echo [已备份] %~1
)
exit /b 0

:setreg
rem %1=键 %2=值名 %3=类型 %4=数据
rem 若该值原本不存在，则把删除命令写入 undo-extra.cmd，供还原时使用
reg query "%~1" /v "%~2" >nul 2>&1
if errorlevel 1 (
  >>"%UNDO%" echo reg delete "%~1" /v "%~2" /f
)
reg add "%~1" /v "%~2" /t %~3 /d "%~4" /f >nul 2>&1
if errorlevel 1 set "SETFAIL=1"
exit /b !errorlevel!

:item
set "ITEM=%~1"
set "SETFAIL="
set /a IDX+=1
echo   [!IDX!] !ITEM!
exit /b 0

:res
set "RC=%errorlevel%"
if defined SETFAIL set "RC=1"
if not "!RC!"=="0" (
  set /a NG+=1
  echo        结果: 失败 / 跳过 / 当前系统不支持
  >>"%LOG%" echo [FAIL] !ITEM!
) else (
  set /a OK+=1
  echo        结果: 完成
  >>"%LOG%" echo [ OK ] !ITEM!
)
exit /b 0

:cleanup
echo.
echo ==================================================================
echo   清理垃圾文件
echo ==================================================================
powershell -NoProfile -ExecutionPolicy Bypass -Command "$before=(Get-CimInstance Win32_LogicalDisk | Where-Object {$_.DeviceID -eq $env:SystemDrive}).FreeSpace;Set-Content -LiteralPath '%BACKUP%\_freespace.txt' -Value $before" >nul 2>&1

echo   清理用户临时目录...
call :purge "%TEMP%"
echo   清理系统临时目录...
call :purge "%SystemRoot%\Temp"
echo   清理 Windows 更新下载缓存...
net stop wuauserv >nul 2>&1
call :purge "%SystemRoot%\SoftwareDistribution\Download"
net start wuauserv >nul 2>&1
echo   清空回收站...
powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Clear-RecycleBin -Force -EA Stop}catch{}" >nul 2>&1
echo   刷新 DNS 缓存...
ipconfig /flushdns >nul 2>&1

powershell -NoProfile -ExecutionPolicy Bypass -Command "$b=[double]((Get-Content -LiteralPath '%BACKUP%\_freespace.txt' -EA SilentlyContinue) -join '');$a=(Get-CimInstance Win32_LogicalDisk | Where-Object {$_.DeviceID -eq $env:SystemDrive}).FreeSpace;if($b -gt 0){'  本次释放约 '+[math]::Round(($a-$b)/1MB,1)+' MB，当前系统盘可用 '+[math]::Round($a/1GB,2)+' GB'}else{'  当前系统盘可用 '+[math]::Round($a/1GB,2)+' GB'}"
del /f /q "%BACKUP%\_freespace.txt" >nul 2>&1
>>"%LOG%" echo ==== 垃圾清理完成 ====
exit /b 0

:purge
rem 清空一个目录的内容，带安全校验：路径为空或为盘根目录时直接跳过
set "P=%~1"
if not defined P exit /b 0
if "!P:~3!"=="" exit /b 0
if not exist "!P!\" exit /b 0
del /f /s /q "!P!\*" >nul 2>&1
for /d %%d in ("!P!\*") do rd /s /q "%%d" >nul 2>&1
exit /b 0

:verify
echo   -- 加固后状态复核 --
powershell -NoProfile -ExecutionPolicy Bypass -Command "$r=@();$pr=Get-NetFirewallProfile -EA SilentlyContinue;if($pr){$r+=@{k='防火墙三个配置文件';v=$(if(@($pr|Where-Object{$_.Enabled -eq $false}).Count -eq 0){'全部开启'}else{'仍有关闭项'})};$r+=@{k='默认入站策略';v=(($pr.DefaultInboundAction | Select-Object -Unique) -join ',')}};try{$m=Get-MpComputerStatus -EA Stop;$r+=@{k='Defender 实时保护';v=$m.RealTimeProtectionEnabled};$r+=@{k='病毒库天数';v=[string]$m.AntivirusSignatureAge+' 天'}}catch{$r+=@{k='Defender';v='无法读取或被第三方杀软接管'}};$u=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -EA SilentlyContinue;$r+=@{k='UAC';v=$(if($u.EnableLUA -eq 1){'已开启'}else{'未开启'})};try{$r+=@{k='SMBv1';v=$(if((Get-SmbServerConfiguration -EA Stop).EnableSMB1Protocol){'仍启用'}else{'已禁用'})}}catch{};$ar=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' -EA SilentlyContinue;$r+=@{k='自动播放';v=$(if($ar.NoDriveTypeAutoRun -eq 255){'已全部禁用'}else{'未完全禁用'})};try{$g=Get-LocalUser -EA Stop | Where-Object {$_.SID.Value -like '*-501'};$r+=@{k='Guest 账户';v=$(if($g.Enabled){'启用'}else{'已禁用'})}}catch{};$t=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -EA SilentlyContinue;$r+=@{k='远程桌面';v=$(if($t.fDenyTSConnections -eq 0){'已启用'}else{'已禁用'})};foreach($x in $r){'    '+$x.k.PadRight(22,[char]46)+' '+$x.v}"
exit /b 0

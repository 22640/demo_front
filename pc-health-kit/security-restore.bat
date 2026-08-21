@echo off
chcp 65001 >nul 2>&1
setlocal EnableDelayedExpansion
title 还原安全设置 Security Restore

rem ===================================================================
rem  把 security-optimize.bat 做过的修改还原回备份时的状态
rem  还原内容：注册表键值 / 防火墙策略 / 服务启动类型
rem  必须以管理员身份运行。
rem ===================================================================

net session >nul 2>&1
if errorlevel 1 (
  echo 需要管理员权限，正在尝试提权...
  powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" >nul 2>&1
  exit /b 0
)

set "ROOT=%ProgramData%\PCSecurityKit\Backup"
if not exist "%ROOT%\" (
  echo 未找到任何备份目录: %ROOT%
  echo 说明：只有运行过 security-optimize.bat 才会生成备份。
  pause
  exit /b 1
)

echo ==================================================================
echo   可用的备份（目录名即备份时间 yyyyMMdd-HHmmss）
echo ==================================================================
set "LATEST="
for /f "delims=" %%d in ('dir /b /ad /o-n "%ROOT%" 2^>nul') do (
  echo    %%d
  if not defined LATEST set "LATEST=%%d"
)
if not defined LATEST (
  echo 备份目录为空。
  pause
  exit /b 1
)

echo.
echo   直接回车 = 使用最新备份 %LATEST%
set "SEL="
set /p "SEL=请输入要还原的备份目录名: "
if not defined SEL set "SEL=%LATEST%"
set "B=%ROOT%\%SEL%"
if not exist "%B%\" (
  echo 目录不存在: %B%
  pause
  exit /b 1
)

echo.
echo   将从以下备份还原: %B%
choice /C YN /N /M "   确认还原？[Y/N] "
if errorlevel 2 exit /b 0

echo.
echo   [1] 还原注册表键值...
for %%f in ("%B%\*.reg") do (
  reg import "%%f" >nul 2>&1
  if errorlevel 1 (echo        失败: %%~nxf) else (echo        已导入: %%~nxf)
)

echo   [2] 删除加固时新增、原本不存在的注册表值...
if exist "%B%\undo-extra.cmd" (
  call "%B%\undo-extra.cmd" >nul 2>&1
  echo        已处理
) else (
  echo        无需处理
)

echo   [3] 还原防火墙策略...
if exist "%B%\firewall.wfw" (
  netsh advfirewall import "%B%\firewall.wfw" >nul 2>&1
  if errorlevel 1 (echo        失败，可尝试手动执行: netsh advfirewall import "%B%\firewall.wfw") else (echo        已还原)
) else (
  echo        无防火墙备份文件
)

echo   [4] 还原服务启动类型...
if exist "%B%\services.csv" (
  powershell -NoProfile -ExecutionPolicy Bypass -Command "$map=@{'Auto'='auto';'Manual'='demand';'Disabled'='disabled';'Boot'='boot';'System'='system'};foreach($s in Import-Csv -LiteralPath '%B%\services.csv'){$m=$map[$s.StartMode];if($m){$null=& sc.exe config $s.Name start= $m 2>$null;'        '+$s.Name+' -> '+$m}}"
) else (
  echo        无服务备份文件
)

echo.
echo ==================================================================
echo   还原完成。以下项目无法自动还原，如需恢复请手动处理：
echo ==================================================================
echo    - Windows Defender 的实时保护 / 云保护 / PUA / 受控文件夹访问
echo      （这些都是"更安全"的设置，一般不建议关闭；
echo        如确需修改：Windows 安全中心 - 病毒和威胁防护 - 设置）
echo    - 审计策略 auditpol（可执行 auditpol /clear 恢复默认）
echo    - 密码与账户锁定策略（可执行 net accounts /minpwlen:0 /lockoutthreshold:0）
echo    - SMBv1 功能（如确需启用：控制面板 - 程序和功能 - 启用或关闭 Windows 功能）
echo    - 备份时的原始状态记录在: %B%\before.txt
echo.
echo   部分设置需要重启后生效。
echo.
pause
endlocal
exit /b 0

@echo off
chcp 65001 >nul 2>&1
setlocal EnableDelayedExpansion
title 电脑健康体检 PC Health Check

rem ===================================================================
rem  电脑健康体检脚本（只读，不修改任何系统设置）
rem  检查项：系统 / CPU / 内存 / C盘 / 网络 / 启动项 / 防火墙与安全
rem  报告输出：桌面 PC-Health-Report-<时间戳>.txt
rem ===================================================================

where powershell >nul 2>&1
if errorlevel 1 (
  echo 未找到 powershell.exe，本脚本需要 Windows PowerShell 5.1 或更高版本。
  pause
  exit /b 1
)

set "ADMIN=0"
net session >nul 2>&1 && set "ADMIN=1"
if "%ADMIN%"=="0" (
  echo.
  echo 提示：当前不是管理员权限，防火墙详情 / Defender 状态 / 计划任务等项目可能读取不全。
  set /p "ELEV=是否以管理员身份重新运行？[Y/N] "
  if /I "!ELEV!"=="Y" (
    powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs" >nul 2>&1
    exit /b 0
  )
)

set "OUTDIR=%USERPROFILE%\Desktop"
if not exist "%OUTDIR%\" set "OUTDIR=%~dp0"
for /f "delims=" %%i in ('powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmmss"') do set "TS=%%i"
if not defined TS set "TS=report"
set "REPORT=%OUTDIR%\PC-Health-Report-%TS%.txt"

cls
echo ==================================================================
echo   电脑健康体检   正在采集数据，请稍候（约 30 秒 - 2 分钟）
echo ==================================================================
echo   报告将保存到: %REPORT%
echo.

>"%REPORT%" echo ==================================================================
>>"%REPORT%" echo  电脑健康体检报告
>>"%REPORT%" echo  生成时间: %DATE% %TIME%
>>"%REPORT%" echo  管理员权限: %ADMIN%  ^(1=是, 0=否，为 0 时部分项目可能缺失^)
>>"%REPORT%" echo ==================================================================

rem ------------------------------------------------------------------
call :sec "一、系统概览"
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$os=Get-CimInstance Win32_OperatingSystem;$cs=Get-CimInstance Win32_ComputerSystem;$up=(Get-Date)-$os.LastBootUpTime;'  计算机名     : '+$cs.Name;'  当前用户     : '+$env:USERNAME;'  操作系统     : '+$os.Caption+'  ('+$os.OSArchitecture+')';'  版本号       : '+$os.Version+'   Build '+$os.BuildNumber;'  安装日期     : '+$os.InstallDate;'  上次开机     : '+$os.LastBootUpTime;'  已连续运行   : '+[int]$up.TotalDays+' 天 '+$up.Hours+' 小时 '+$up.Minutes+' 分';'  制造商/型号  : '+$cs.Manufacturer+' / '+$cs.Model;'  加入域/工作组: '+$cs.Domain" 2>&1

rem ------------------------------------------------------------------
call :sec "二、CPU"
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "foreach($p in Get-CimInstance Win32_Processor){'  型号         : '+$p.Name;'  物理核心     : '+$p.NumberOfCores+'    逻辑处理器: '+$p.NumberOfLogicalProcessors;'  标称频率     : '+$p.MaxClockSpeed+' MHz';'  当前负载     : '+$p.LoadPercentage+' %%';'  L2/L3 缓存   : '+[int]($p.L2CacheSize/1024)+' MB / '+[int]($p.L3CacheSize/1024)+' MB';'  虚拟化       : '+$p.VirtualizationFirmwareEnabled}" 2>&1
>>"%REPORT%" echo.
>>"%REPORT%" echo   -- CPU 占用最高的 8 个进程（CPU%% 为所有核心合计，可能大于 100） --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_PerfFormattedData_PerfProc_Process -EA SilentlyContinue | Where-Object {$_.Name -ne '_Total' -and $_.Name -ne 'Idle'} | Sort-Object PercentProcessorTime -Descending | Select-Object -First 8 @{n='进程';e={$_.Name}},@{n='PID';e={$_.IDProcess}},@{n='CPU%%';e={$_.PercentProcessorTime}},@{n='内存MB';e={[int]($_.WorkingSetPrivate/1MB)}},@{n='线程';e={$_.ThreadCount}} | Format-Table -AutoSize | Out-String -Width 200" 2>&1

rem ------------------------------------------------------------------
call :sec "三、内存"
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$os=Get-CimInstance Win32_OperatingSystem;$t=$os.TotalVisibleMemorySize/1MB;$f=$os.FreePhysicalMemory/1MB;$u=$t-$f;'  物理内存     : 总 '+[math]::Round($t,2)+' GB    已用 '+[math]::Round($u,2)+' GB    可用 '+[math]::Round($f,2)+' GB';'  内存使用率   : '+[math]::Round($u/$t*100,1)+' %%';$b=Get-CimInstance Win32_PhysicalMemory -EA SilentlyContinue;'  内存条数量   : '+@($b).Count;foreach($m in $b){'    插槽 '+$m.DeviceLocator+' : '+[int]($m.Capacity/1GB)+' GB  '+$m.Speed+' MHz  '+$m.Manufacturer};$pf=Get-CimInstance Win32_PageFileUsage -EA SilentlyContinue;if($pf){foreach($p in $pf){'  虚拟内存     : '+$p.Name+'  已分配 '+$p.AllocatedBaseSize+' MB  当前 '+$p.CurrentUsage+' MB  峰值 '+$p.PeakUsage+' MB'}}else{'  虚拟内存     : 未检测到分页文件'}" 2>&1
>>"%REPORT%" echo.
>>"%REPORT%" echo   -- 内存占用最高的 8 个进程 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-Process | Sort-Object WorkingSet64 -Descending | Select-Object -First 8 @{n='进程';e={$_.ProcessName}},@{n='PID';e={$_.Id}},@{n='内存MB';e={[int]($_.WorkingSet64/1MB)}},@{n='句柄';e={$_.HandleCount}} | Format-Table -AutoSize | Out-String -Width 200" 2>&1

rem ------------------------------------------------------------------
call :sec "四、磁盘与 C 盘空间"
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$d=Get-CimInstance Win32_LogicalDisk -EA SilentlyContinue | Where-Object {$_.DeviceID -eq $env:SystemDrive};if($d){$pct=[math]::Round(($d.Size-$d.FreeSpace)/$d.Size*100,1);'  系统盘       : '+$d.DeviceID+'   文件系统 '+$d.FileSystem;'  总容量       : '+[math]::Round($d.Size/1GB,2)+' GB';'  可用空间     : '+[math]::Round($d.FreeSpace/1GB,2)+' GB';'  已用比例     : '+$pct+' %%';if($d.FreeSpace/1GB -lt 10){'  >> 警告：系统盘可用空间不足 10 GB，会影响系统更新与性能'}elseif($pct -gt 90){'  >> 提醒：系统盘已用超过 90%%，建议清理'}else{'  >> 系统盘空间正常'}}" 2>&1
>>"%REPORT%" echo.
>>"%REPORT%" echo   -- 所有本地磁盘 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_LogicalDisk -EA SilentlyContinue | Where-Object {$_.DriveType -eq 3} | Select-Object @{n='盘符';e={$_.DeviceID}},@{n='总GB';e={[math]::Round($_.Size/1GB,1)}},@{n='可用GB';e={[math]::Round($_.FreeSpace/1GB,1)}},@{n='可用%%';e={[math]::Round($_.FreeSpace/$_.Size*100,1)}},@{n='格式';e={$_.FileSystem}} | Format-Table -AutoSize | Out-String -Width 200" 2>&1
>>"%REPORT%" echo   -- 物理磁盘健康状态 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Get-PhysicalDisk -EA Stop | Select-Object @{n='磁盘';e={$_.FriendlyName}},@{n='类型';e={$_.MediaType}},@{n='健康';e={$_.HealthStatus}},@{n='状态';e={$_.OperationalStatus}},@{n='容量GB';e={[int]($_.Size/1GB)}} | Format-Table -AutoSize | Out-String -Width 200}catch{'  (无法读取物理磁盘健康状态，可能需要管理员权限)'}" 2>&1
>>"%REPORT%" echo   -- 可清理的临时目录（统计可能需要几秒） --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "foreach($p in @($env:TEMP,($env:SystemRoot+'\Temp'),($env:SystemRoot+'\SoftwareDistribution\Download'))){if(Test-Path $p){$s=(Get-ChildItem $p -Recurse -Force -EA SilentlyContinue | Measure-Object -Property Length -Sum).Sum;'  '+$p+'  约 '+[math]::Round($s/1MB,1)+' MB'}}" 2>&1

rem ------------------------------------------------------------------
call :sec "五、网络"
>>"%REPORT%" echo   -- 已连接的网卡 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetAdapter -EA SilentlyContinue | Where-Object {$_.Status -eq 'Up'} | Select-Object @{n='网卡';e={$_.Name}},@{n='描述';e={$_.InterfaceDescription}},@{n='速率';e={$_.LinkSpeed}},@{n='MAC';e={$_.MacAddress}} | Format-Table -AutoSize | Out-String -Width 200" 2>&1
>>"%REPORT%" echo   -- IP 配置 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetIPConfiguration -EA SilentlyContinue | ForEach-Object{'  接口: '+$_.InterfaceAlias;'    IPv4  : '+(($_.IPv4Address.IPAddress) -join ', ');'    网关  : '+(($_.IPv4DefaultGateway.NextHop) -join ', ');'    DNS   : '+((Get-DnsClientServerAddress -InterfaceIndex $_.InterfaceIndex -AddressFamily IPv4 -EA SilentlyContinue).ServerAddresses -join ', ');''}" 2>&1
>>"%REPORT%" echo   -- 系统代理设置 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$p=Get-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -EA SilentlyContinue;'  代理状态     : '+$(if($p.ProxyEnable -eq 1){'已启用 -> '+$p.ProxyServer}else{'未启用'})" 2>&1

for /f "delims=" %%i in ('powershell -NoProfile -Command "(Get-NetIPConfiguration -EA SilentlyContinue | Where-Object {$_.IPv4DefaultGateway} | Select-Object -First 1).IPv4DefaultGateway.NextHop"') do set "GW=%%i"
>>"%REPORT%" echo.
>>"%REPORT%" echo   -- 连通性测试：默认网关 --
if defined GW (
  >>"%REPORT%" ping -n 4 %GW% 2>&1
) else (
  >>"%REPORT%" echo   未检测到默认网关，可能未联网
)
>>"%REPORT%" echo   -- 连通性测试：公共 DNS 223.5.5.5 --
>>"%REPORT%" ping -n 4 223.5.5.5 2>&1
>>"%REPORT%" echo   -- 域名解析测试 --
>>"%REPORT%" nslookup www.baidu.com 2>&1

>>"%REPORT%" echo.
>>"%REPORT%" echo   -- 对外监听的端口（重点安全项） --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$risky=@(21,22,23,135,139,445,1433,3306,3389,5432,5900,6379);$all=Get-NetTCPConnection -State Listen -EA SilentlyContinue;'  监听端口总数 : '+@($all).Count;$open=$all | Where-Object {$risky -contains $_.LocalPort -and ($_.LocalAddress -eq '0.0.0.0' -or $_.LocalAddress -eq '::')};if($open){'  >> 以下高风险端口正在对所有网络接口开放，请确认是否必要：';$open | Select-Object @{n='端口';e={$_.LocalPort}},@{n='地址';e={$_.LocalAddress}},@{n='进程';e={(Get-Process -Id $_.OwningProcess -EA SilentlyContinue).ProcessName}} | Format-Table -AutoSize | Out-String -Width 200}else{'  >> 未发现常见高风险端口对外开放'}" 2>&1
>>"%REPORT%" echo   -- 监听端口明细（前 25 条） --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-NetTCPConnection -State Listen -EA SilentlyContinue | Sort-Object LocalPort | Select-Object -First 25 @{n='地址';e={$_.LocalAddress}},@{n='端口';e={$_.LocalPort}},@{n='PID';e={$_.OwningProcess}},@{n='进程';e={(Get-Process -Id $_.OwningProcess -EA SilentlyContinue).ProcessName}} | Format-Table -AutoSize | Out-String -Width 200" 2>&1
>>"%REPORT%" echo   -- hosts 文件检查（被篡改时常用于劫持/屏蔽杀软更新） --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$h=Join-Path $env:SystemRoot 'System32\drivers\etc\hosts';$l=@(Get-Content $h -EA SilentlyContinue | Where-Object {$_ -notmatch '^\s*#' -and $_.Trim() -ne ''});if($l.Count -gt 0){'  自定义条目 '+$l.Count+' 条：';$l | ForEach-Object {'    '+$_}}else{'  hosts 文件干净，无自定义条目'}" 2>&1

rem ------------------------------------------------------------------
call :sec "六、开机启动项"
>>"%REPORT%" echo   -- 注册表 Run / RunOnce --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "foreach($k in @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run','HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce','HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Run','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run','HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\RunOnce')){if(Test-Path $k){'  ['+$k+']';$it=Get-Item $k;$names=$it.GetValueNames();if($names.Count -eq 0){'    (空)'}else{$pp=Get-ItemProperty $k;foreach($n in $names){'    '+$n+'  =  '+$pp.$n}}}}" 2>&1
>>"%REPORT%" echo.
>>"%REPORT%" echo   -- 启动文件夹 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "foreach($d in @([Environment]::GetFolderPath('Startup'),[Environment]::GetFolderPath('CommonStartup'))){'  ['+$d+']';$x=@(Get-ChildItem $d -EA SilentlyContinue | Where-Object {$_.Name -ne 'desktop.ini'});if($x.Count -gt 0){$x | ForEach-Object {'    '+$_.Name}}else{'    (空)'}}" 2>&1
>>"%REPORT%" echo.
>>"%REPORT%" echo   -- 登录/开机触发的计划任务（已排除微软自带） --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Get-ScheduledTask -EA Stop | Where-Object {$_.State -ne 'Disabled' -and $_.TaskPath -notlike '\Microsoft\*' -and (($_.Triggers.CimClass.CimClassName) -join ' ') -match 'Logon|Boot'} | Select-Object @{n='任务';e={$_.TaskPath+$_.TaskName}},@{n='状态';e={$_.State}},@{n='作者';e={$_.Author}} | Format-Table -AutoSize | Out-String -Width 200}catch{'  (无法读取计划任务，通常需要管理员权限)'}" 2>&1
>>"%REPORT%" echo   -- 第三方自动启动服务 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$s=@(Get-CimInstance Win32_Service -EA SilentlyContinue | Where-Object {$_.StartMode -eq 'Auto'});'  自动启动服务总数: '+$s.Count;$third=$s | Where-Object {$_.PathName -and $_.PathName -notmatch '\\windows\\system32' -and $_.PathName -notmatch '\\windows\\syswow64'};'  其中非系统目录的第三方服务: '+@($third).Count;$third | Select-Object @{n='服务名';e={$_.Name}},@{n='显示名';e={$_.DisplayName}},@{n='状态';e={$_.State}} | Format-Table -AutoSize | Out-String -Width 200" 2>&1

rem ------------------------------------------------------------------
call :sec "七、防火墙与安全状态"
>>"%REPORT%" echo   -- Windows 防火墙 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$pr=Get-NetFirewallProfile -EA SilentlyContinue;if($pr){$pr | Select-Object @{n='配置文件';e={$_.Name}},@{n='已启用';e={$_.Enabled}},@{n='默认入站';e={$_.DefaultInboundAction}},@{n='默认出站';e={$_.DefaultOutboundAction}},@{n='记录被拦截';e={$_.LogBlocked}} | Format-Table -AutoSize | Out-String -Width 200;if($pr | Where-Object {$_.Enabled -eq $false}){'  >> 警告：存在被关闭的防火墙配置文件'}else{'  >> 三个配置文件均已开启'}}else{'  (无法读取防火墙配置，请以管理员身份运行)'}" 2>&1
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$r=@(Get-NetFirewallRule -EA SilentlyContinue);if($r.Count -gt 0){'  规则总数            : '+$r.Count;'  已启用的入站放行规则: '+@($r | Where-Object {$_.Enabled -eq 'True' -and $_.Direction -eq 'Inbound' -and $_.Action -eq 'Allow'}).Count}" 2>&1
>>"%REPORT%" echo.
>>"%REPORT%" echo   -- Windows Defender / 杀毒软件 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "try{$m=Get-MpComputerStatus -EA Stop;'  防病毒服务   : '+$m.AMServiceEnabled;'  实时保护     : '+$m.RealTimeProtectionEnabled;'  云保护       : '+$m.AMRunningMode;'  篡改保护     : '+$m.IsTamperProtected;'  病毒库版本   : '+$m.AntivirusSignatureVersion+'   更新于 '+$m.AntivirusSignatureLastUpdated;'  病毒库天数   : '+$m.AntivirusSignatureAge+' 天';'  上次快速扫描 : '+$m.QuickScanEndTime;'  上次全盘扫描 : '+$m.FullScanEndTime;if($m.AntivirusSignatureAge -gt 7){'  >> 警告：病毒库超过 7 天未更新'}}catch{'  (无法读取 Defender 状态：可能被第三方杀软接管，或需要管理员权限)'}" 2>&1
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Get-CimInstance -Namespace root/SecurityCenter2 -ClassName AntiVirusProduct -EA Stop | Select-Object @{n='已安装杀软';e={$_.displayName}},@{n='状态码';e={$_.productState}} | Format-Table -AutoSize | Out-String -Width 200}catch{'  (无法枚举安全中心中的杀毒软件)'}" 2>&1
>>"%REPORT%" echo   -- 系统安全开关 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$u=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -EA SilentlyContinue;'  UAC 用户账户控制 : '+$(if($u.EnableLUA -eq 1){'已开启'}else{'已关闭 (高风险)'});'  管理员提示级别   : '+$u.ConsentPromptBehaviorAdmin+'  (0=不提示 5=默认提示)';$e=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Explorer' -EA SilentlyContinue;'  SmartScreen      : '+$(if($e.SmartScreenEnabled){$e.SmartScreenEnabled}else{'未配置/默认'});try{'  SMBv1 服务端     : '+$(if((Get-SmbServerConfiguration -EA Stop).EnableSMB1Protocol){'已启用 (高风险，勒索病毒常用)'}else{'已禁用'})}catch{'  SMBv1 服务端     : 需管理员权限才能读取'};$t=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server' -EA SilentlyContinue;'  远程桌面 RDP     : '+$(if($t.fDenyTSConnections -eq 0){'已启用'}else{'已禁用'});$n=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Terminal Server\WinStations\RDP-Tcp' -EA SilentlyContinue;'  RDP 网络级认证   : '+$(if($n.UserAuthentication -eq 1){'已启用'}else{'未启用'});$ra=Get-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Remote Assistance' -EA SilentlyContinue;'  远程协助         : '+$(if($ra.fAllowToGetHelp -eq 1){'已启用'}else{'已禁用'});$ar=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' -EA SilentlyContinue;'  自动播放限制     : '+$(if($ar.NoDriveTypeAutoRun -eq 255){'已全部禁用'}else{'未完全禁用 (U盘病毒风险)'})" 2>&1
>>"%REPORT%" echo   -- 账户 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "try{$g=Get-LocalUser -EA Stop | Where-Object {$_.SID.Value -like '*-501'};'  Guest 账户   : '+$(if($g.Enabled){'已启用 (建议禁用)'}else{'已禁用'});'  本地管理员组成员:';Get-LocalGroupMember -Group (Get-LocalGroup -SID S-1-5-32-544).Name -EA Stop | ForEach-Object {'    '+$_.Name+'   ('+$_.ObjectClass+')'};'  无密码的本地账户:';$np=@(Get-LocalUser | Where-Object {$_.Enabled -and $_.PasswordRequired -eq $false});if($np.Count -gt 0){$np | ForEach-Object {'    '+$_.Name+'  >> 建议设置密码'}}else{'    无'}}catch{'  (无法读取本地账户信息)'}" 2>&1
>>"%REPORT%" echo   -- 磁盘加密 BitLocker --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "try{Get-BitLockerVolume -EA Stop | Select-Object @{n='卷';e={$_.MountPoint}},@{n='加密状态';e={$_.VolumeStatus}},@{n='保护';e={$_.ProtectionStatus}} | Format-Table -AutoSize | Out-String -Width 200}catch{'  (未启用 BitLocker，或家庭版不支持)'}" 2>&1
>>"%REPORT%" echo   -- 系统更新 --
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_QuickFixEngineering -EA SilentlyContinue | Sort-Object InstalledOn -Descending | Select-Object -First 5 @{n='补丁';e={$_.HotFixID}},@{n='说明';e={$_.Description}},@{n='安装日期';e={$_.InstalledOn}} | Format-Table -AutoSize | Out-String -Width 200;$pending=@();if(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending'){$pending+='系统组件'};if(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'){$pending+='Windows 更新'};'  待重启标记   : '+$(if($pending.Count -gt 0){($pending -join ', ')+'  >> 建议尽快重启'}else{'无'})" 2>&1

rem ------------------------------------------------------------------
call :sec "八、体检结论与建议"
>>"%REPORT%" powershell -NoProfile -ExecutionPolicy Bypass -Command "$score=100;$bad=New-Object System.Collections.ArrayList;$warn=New-Object System.Collections.ArrayList;$os=Get-CimInstance Win32_OperatingSystem;$t=$os.TotalVisibleMemorySize;$f=$os.FreePhysicalMemory;$memPct=[math]::Round(($t-$f)/$t*100,1);if($memPct -gt 90){[void]$bad.Add('内存使用率 '+$memPct+'%%，已接近耗尽，建议关闭占用高的程序或加装内存');$score-=10}elseif($memPct -gt 80){[void]$warn.Add('内存使用率 '+$memPct+'%%，偏高');$score-=5};$cpu=(Get-CimInstance Win32_Processor | Measure-Object -Property LoadPercentage -Average).Average;if($cpu -gt 85){[void]$bad.Add('CPU 当前负载 '+$cpu+'%%，存在高占用进程');$score-=10}elseif($cpu -gt 60){[void]$warn.Add('CPU 当前负载 '+$cpu+'%%，略高');$score-=3};$d=Get-CimInstance Win32_LogicalDisk | Where-Object {$_.DeviceID -eq $env:SystemDrive};$freeGB=[math]::Round($d.FreeSpace/1GB,1);$dp=[math]::Round($d.FreeSpace/$d.Size*100,1);if($freeGB -lt 10 -or $dp -lt 5){[void]$bad.Add('系统盘仅剩 '+$freeGB+' GB ('+$dp+'%%)，请立即清理');$score-=15}elseif($dp -lt 15){[void]$warn.Add('系统盘剩余 '+$freeGB+' GB ('+$dp+'%%)，建议清理');$score-=5};$up=(Get-Date)-$os.LastBootUpTime;if($up.TotalDays -gt 14){[void]$warn.Add('已连续运行 '+[int]$up.TotalDays+' 天未重启，建议重启释放资源并完成更新');$score-=3};$pr=Get-NetFirewallProfile -EA SilentlyContinue;if($pr){$off=@($pr | Where-Object {$_.Enabled -eq $false});if($off.Count -gt 0){[void]$bad.Add('防火墙配置文件 '+(($off.Name) -join '/')+' 处于关闭状态');$score-=15}};try{$m=Get-MpComputerStatus -EA Stop;if(-not $m.RealTimeProtectionEnabled){[void]$bad.Add('Defender 实时保护未开启');$score-=15};if($m.AntivirusSignatureAge -gt 7){[void]$warn.Add('病毒库已 '+$m.AntivirusSignatureAge+' 天未更新');$score-=5}}catch{};$u=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' -EA SilentlyContinue;if($u.EnableLUA -ne 1){[void]$bad.Add('UAC 用户账户控制被关闭，恶意程序可静默提权');$score-=15};try{if((Get-SmbServerConfiguration -EA Stop).EnableSMB1Protocol){[void]$bad.Add('SMBv1 协议仍启用，是勒索病毒的常见入口');$score-=10}}catch{};$ar=Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' -EA SilentlyContinue;if($ar.NoDriveTypeAutoRun -ne 255){[void]$warn.Add('未完全禁用自动播放，插入U盘可能自动执行程序');$score-=3};try{$g=Get-LocalUser -EA Stop | Where-Object {$_.SID.Value -like '*-501'};if($g.Enabled){[void]$bad.Add('Guest 来宾账户已启用');$score-=8}}catch{};if(Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired'){[void]$warn.Add('有更新等待重启生效');$score-=2};if($score -lt 0){$score=0};'  综合评分     : '+$score+' / 100';'  评级         : '+$(if($score -ge 90){'优秀'}elseif($score -ge 75){'良好'}elseif($score -ge 60){'一般，建议按下方建议优化'}else{'较差，存在明显风险，建议尽快处理'});'';'  [需要处理的问题]';if($bad.Count -gt 0){$i=1;foreach($x in $bad){'   '+$i+'. '+$x;$i++}}else{'   无'};'';'  [可以优化的地方]';if($warn.Count -gt 0){$i=1;foreach($x in $warn){'   '+$i+'. '+$x;$i++}}else{'   无'};'';'  提示：可运行同目录下的 security-optimize.bat 自动修复其中的安全类问题（会先自动备份）。'" 2>&1

>>"%REPORT%" echo.
>>"%REPORT%" echo ==================================================================
>>"%REPORT%" echo  报告结束
>>"%REPORT%" echo ==================================================================

echo.
echo ==================================================================
echo   体检完成，报告已保存：
echo   %REPORT%
echo ==================================================================
echo.
echo   -- 结论摘要 --
powershell -NoProfile -Command "$c=Get-Content -LiteralPath '%REPORT%' -Encoding UTF8; $i=($c | Select-String -SimpleMatch '八、体检结论与建议' | Select-Object -First 1).LineNumber; if($i){$c[($i)..($c.Count-1)] -join [Environment]::NewLine}"
echo.
choice /C YN /N /M "是否用记事本打开完整报告？[Y/N] "
if errorlevel 2 goto :done
start "" notepad "%REPORT%"

:done
echo.
pause
endlocal
exit /b 0

rem ===================== 子程序 =====================
:sec
>>"%REPORT%" echo.
>>"%REPORT%" echo ------------------------------------------------------------------
>>"%REPORT%" echo  %~1
>>"%REPORT%" echo ------------------------------------------------------------------
echo   [采集中] %~1
exit /b 0

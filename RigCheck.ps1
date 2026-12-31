# SPDX-License-Identifier: MIT
[CmdletBinding()]
param(
    [string]$OutputDirectory = (Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'RigCheck'),
    [switch]$NoOpen,
    [switch]$SelfTest
)
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version 2.0

function Get-SafeText([object]$value) {
    if ($null -eq $value -or [string]::IsNullOrWhiteSpace([string]$value)) { return 'Unavailable' }
    return [string]$value
}
function ConvertTo-HtmlSafe([object]$value) {
    return [System.Net.WebUtility]::HtmlEncode((Get-SafeText $value))
}
function Format-GiB([object]$bytes) {
    if ($null -eq $bytes) { return 'Unavailable' }
    return ('{0:N1} GiB' -f ([double]$bytes / 1GB))
}
function Read-Section([string]$name, [scriptblock]$query) {
    try {
        $rows = @(& $query)
        if ($rows.Count -eq 0) { return [pscustomobject]@{name=$name;status='Unavailable';rows=@()} }
        return [pscustomobject]@{name=$name;status='OK';rows=$rows}
    } catch {
        # Errors can include usernames or paths. Do not store their raw messages.
        return [pscustomobject]@{name=$name;status='Unavailable';rows=@()}
    }
}
function New-ReportHtml([object]$report) {
    $sections = foreach ($section in $report.sections) {
        $heading = ConvertTo-HtmlSafe $section.name
        $status = ConvertTo-HtmlSafe $section.status
        $body = if ($section.rows.Count -eq 0) { '<p class="muted">Not reported by Windows on this device.</p>' }
        else {
            $rows = foreach ($row in $section.rows) {
                $props = foreach ($prop in $row.PSObject.Properties) {
                    '<div class="row"><span>{0}</span><strong>{1}</strong></div>' -f (ConvertTo-HtmlSafe $prop.Name), (ConvertTo-HtmlSafe $prop.Value)
                }
                '<div class="record">' + ($props -join '') + '</div>'
            }
            $rows -join ''
        }
        '<section><h2>{0} <small>{1}</small></h2>{2}</section>' -f $heading,$status,$body
    }
    $generated = ConvertTo-HtmlSafe $report.generatedUtc
    @"
<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'"><title>RigCheck | PC health report</title><style>
:root{color-scheme:dark;--bg:#09111d;--card:#111d2c;--line:#21334a;--text:#edf4ff;--muted:#91a5bd;--blue:#66b2ff}*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--text);font:15px/1.5 system-ui,sans-serif}main{max-width:1120px;margin:auto;padding:36px 22px}.brand{letter-spacing:.18em;color:var(--blue);font-weight:800;font-size:13px}h1{font-size:clamp(28px,5vw,48px);margin:8px 0 4px;letter-spacing:-.045em}p{margin:0 0 18px}.muted{color:var(--muted)}.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,310px),1fr));gap:14px}section{background:var(--card);border:1px solid var(--line);border-radius:16px;padding:18px;min-width:0}h2{font-size:17px;margin:0 0 14px}small{float:right;font-size:11px;color:var(--blue);font-weight:600}.record+.record{border-top:1px solid var(--line);margin-top:12px;padding-top:12px}.row{display:flex;justify-content:space-between;gap:14px;padding:5px 0;color:var(--muted)}strong{color:var(--text);font-weight:600;text-align:right;overflow-wrap:anywhere}footer{margin:22px 0 0;color:var(--muted);font-size:13px}.pill{display:inline-block;border:1px solid var(--line);border-radius:99px;padding:5px 12px;font-size:12px;color:var(--blue)}@media print{body,section{background:white;color:black}strong,h2{color:black}.muted,.row,footer{color:#444}section{break-inside:avoid}}
</style></head><body><main><div class="brand">ORIVE / RIGCHECK</div><h1>PC health report</h1><p class="muted">Local snapshot · $generated UTC</p><p class="pill">Read-only · No network · No telemetry</p><div class="grid">$($sections -join '')</div><footer>Not a stress test or guarantee of performance. Missing readings are not failures. Temperatures depend on hardware and Windows provider support. Review all values before sharing this report.</footer></main></body></html>
"@
}
function Get-RigReport {
    $sections = @(
        (Read-Section 'Windows and memory' {
            $os = Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 10
            $total = [double]$os.TotalVisibleMemorySize * 1KB
            $free = [double]$os.FreePhysicalMemory * 1KB
            [pscustomobject]@{'Windows'=$os.Caption;'Version'=$os.Version;'Architecture'=$os.OSArchitecture;'RAM total'=(Format-GiB $total);'RAM available'=(Format-GiB $free);'RAM used'=$(if($total -gt 0){'{0:N0}%' -f (100*($total-$free)/$total)}else{'Unavailable'})}
        })
        (Read-Section 'Processor' {
            foreach ($cpu in @(Get-CimInstance Win32_Processor -OperationTimeoutSec 10)) {
                [pscustomobject]@{'CPU'=$cpu.Name;'Cores'=$cpu.NumberOfCores;'Threads'=$cpu.NumberOfLogicalProcessors;'Reported load'=$(if($null -ne $cpu.LoadPercentage){ "$($cpu.LoadPercentage)%" }else{'Unavailable'});'Reported clock'=$(if($cpu.CurrentClockSpeed -gt 0){ "$($cpu.CurrentClockSpeed) MHz" }else{'Unavailable'})}
            }
        })
        (Read-Section 'Graphics' {
            foreach ($gpu in @(Get-CimInstance Win32_VideoController -OperationTimeoutSec 10)) {
                [pscustomobject]@{'GPU'=$gpu.Name;'Driver version'=$gpu.DriverVersion;'Resolution'=$(if($gpu.CurrentHorizontalResolution -gt 0 -and $gpu.CurrentVerticalResolution -gt 0){ "$($gpu.CurrentHorizontalResolution) x $($gpu.CurrentVerticalResolution)" }else{'Unavailable'})}
            }
        })
        (Read-Section 'Physical memory modules' {
            foreach ($ram in @(Get-CimInstance Win32_PhysicalMemory -OperationTimeoutSec 10)) {
                [pscustomobject]@{'Capacity'=(Format-GiB $ram.Capacity);'Manufacturer'=$ram.Manufacturer;'Configured speed'=$(if($ram.ConfiguredClockSpeed -gt 0){ "$($ram.ConfiguredClockSpeed) MT/s (reported)" }else{'Unavailable'})}
            }
        })
        (Read-Section 'Local storage' {
            foreach ($disk in @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -OperationTimeoutSec 10)) {
                [pscustomobject]@{'Drive'=$disk.DeviceID;'File system'=$disk.FileSystem;'Capacity'=(Format-GiB $disk.Size);'Free'=(Format-GiB $disk.FreeSpace);'Free percent'=$(if($disk.Size -gt 0){'{0:N0}%' -f (100*[double]$disk.FreeSpace/[double]$disk.Size)}else{'Unavailable'})}
            }
        })
        (Read-Section 'Disk reliability' {
            foreach ($disk in @(Get-PhysicalDisk -ErrorAction Stop)) {
                $temp='Unavailable'
                try {
                    $r=Get-StorageReliabilityCounter -PhysicalDisk $disk -ErrorAction Stop
                    if ($null -ne $r.Temperature -and $r.Temperature -ge 1 -and $r.Temperature -le 120) { $temp="$($r.Temperature) °C" }
                } catch {}
                [pscustomobject]@{'Media'=$disk.MediaType;'Capacity'=(Format-GiB $disk.Size);'Windows health'=$disk.HealthStatus;'Temperature'=$temp}
            }
        })
        (Read-Section 'Recent Windows errors' {
            $events = @(Get-WinEvent -FilterHashtable @{LogName='System';Level=1,2;StartTime=(Get-Date).AddDays(-7)} -MaxEvents 100 -ErrorAction SilentlyContinue)
            if($events.Count -eq 0) { [pscustomobject]@{'Last 7 days'='No critical/error entries returned (or log access unavailable)'} }
            else {
                foreach($group in @($events | Group-Object Id | Sort-Object Count -Descending | Select-Object -First 8)){
                    [pscustomobject]@{'Event ID'=$group.Name;'Occurrences (latest 100)'=$group.Count}
                }
            }
        })
        (Read-Section 'Installed drivers (sample)' {
            $drivers=Get-CimInstance Win32_PnPSignedDriver -OperationTimeoutSec 15 | Where-Object { $_.DeviceClass -in @('DISPLAY','NET','HDC','SCSIADAPTER','SYSTEM') -and $_.DeviceName } | Sort-Object DeviceClass,DeviceName | Select-Object -First 30
            foreach ($driver in @($drivers)) {
                [pscustomobject]@{'Class'=$driver.DeviceClass;'Device'=$driver.DeviceName;'Version'=$driver.DriverVersion;'Provider'=$driver.DriverProviderName}
            }
        })
    )
    [pscustomobject]@{version='0.1.0';generatedUtc=(Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss');sections=$sections}
}
if ($SelfTest) {
    $fixture=[pscustomobject]@{generatedUtc='2026-12-30 00:00:00';sections=@(
        [pscustomobject]@{name='<unsafe>';status='OK';rows=@([pscustomobject]@{'Name'='<script>alert(1)</script>'})},
        [pscustomobject]@{name='Missing';status='Unavailable';rows=@()}
    )}
    $html=New-ReportHtml $fixture
    if ($html -match '<script>' -or $html -notmatch '&lt;script&gt;' -or $html -notmatch 'Not reported') { throw 'HTML test failed' }
    if ((Format-GiB 1073741824) -notmatch '^1[.,]0 GiB$') { throw 'Unit conversion failed' }
    if ((Read-Section 'test' {throw 'secret'}).status -ne 'Unavailable') {throw 'Failure handling failed'}
    if ((Read-Section 'test' { }).status -ne 'Unavailable') {throw 'Empty handling failed'}
    Write-Host 'PASS: escaping, unavailable values, unit conversion, and provider fallback.'
    exit 0
}
if ($env:OS -ne 'Windows_NT') { throw 'RigCheck requires Windows 10 or 11.' }
$report=Get-RigReport
$folder=New-Item -ItemType Directory -Force -Path $OutputDirectory
$stamp=Get-Date -Format 'yyyyMMdd-HHmmss-fff'
$path=Join-Path $folder.FullName "RigCheck-$stamp.html"
$json=Join-Path $folder.FullName "RigCheck-$stamp.json"
New-ReportHtml $report | Set-Content -LiteralPath $path -Encoding UTF8
$report | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $json -Encoding UTF8
Write-Host "Local report saved: $path"
Write-Host "Machine-readable JSON: $json"
if (-not $NoOpen) { Invoke-Item -LiteralPath $path }

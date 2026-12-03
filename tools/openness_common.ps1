# Shared helpers for TIA Portal V21 Openness scripts (WinCC Unified).
# Run scripts with Windows PowerShell 5.1 (powershell.exe), not pwsh, because
# Openness targets .NET Framework 4.8.

$ErrorActionPreference = 'Stop'
$script:ApiDir = 'C:\Program Files\Siemens\Automation\Portal V21\PublicAPI\V21\net48'
$script:BinDir = 'C:\Program Files\Siemens\Automation\Portal V21\Bin'

# Resolve Openness dependencies from the PublicAPI and Bin folders.
# Written in C# because a PowerShell scriptblock resolver recurses into itself
# (StackOverflowException) when PowerShell needs assemblies to run the handler.
if (-not ('OpennessResolver' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.IO;
using System.Reflection;
public static class OpennessResolver {
    static string[] dirs;
    public static void Install(string apiDir, string binDir) {
        dirs = new string[] { apiDir, binDir };
        AppDomain.CurrentDomain.AssemblyResolve += Resolve;
    }
    static Assembly Resolve(object sender, ResolveEventArgs e) {
        string name = new AssemblyName(e.Name).Name;
        if (name.EndsWith(".resources")) return null;
        foreach (string d in dirs) {
            string p = Path.Combine(d, name + ".dll");
            if (File.Exists(p)) return Assembly.LoadFrom(p);
        }
        return null;
    }
}
'@
}
[OpennessResolver]::Install($script:ApiDir, $script:BinDir)

foreach ($dll in 'Siemens.Engineering.Base.dll', 'Siemens.Engineering.WinCCUnified.dll', 'Siemens.Engineering.Step7.dll') {
    [void][System.Reflection.Assembly]::LoadFrom((Join-Path $script:ApiDir $dll))
}

function Invoke-Generic($obj, [string]$method, [type]$typeArg, [object[]]$args2) {
    $m = $obj.GetType().GetMethods() | Where-Object {
        $_.Name -eq $method -and $_.IsGenericMethodDefinition -and $_.GetParameters().Count -eq $args2.Count
    } | Select-Object -First 1
    if (-not $m) { throw "Generic method $method not found on $($obj.GetType().FullName)" }
    return $m.MakeGenericMethod($typeArg).Invoke($obj, $args2)
}

function Connect-Tia {
    $procs = [Siemens.Engineering.TiaPortal]::GetProcesses()
    if ($procs.Count -eq 0) { throw 'No running TIA Portal found.' }
    $proc = $procs | Where-Object { $_.ProjectPath } | Select-Object -First 1
    if (-not $proc) { throw 'TIA Portal is running but no project is open.' }
    Write-Host "Attaching to TIA process $($proc.Id): $($proc.ProjectPath)"
    $tia = $proc.Attach()
    return $tia
}

function Get-AllDeviceItems($items) {
    foreach ($di in $items) {
        $di
        Get-AllDeviceItems $di.DeviceItems
    }
}

function Get-HmiSoftware($project) {
    $scType = [Siemens.Engineering.HW.Features.SoftwareContainer]
    foreach ($dev in $project.Devices) {
        foreach ($di in (Get-AllDeviceItems $dev.DeviceItems)) {
            $sc = Invoke-Generic $di 'GetService' $scType @()
            if ($sc -and $sc.Software -is [Siemens.Engineering.HmiUnified.HmiSoftware]) {
                return @{ Device = $dev; Software = $sc.Software }
            }
        }
    }
    throw 'No WinCC Unified HMI software found in the project.'
}

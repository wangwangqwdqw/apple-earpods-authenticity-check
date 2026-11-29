<#
.SYNOPSIS
    Verify Apple EarPods (Lightning / USB-C digital models) via Windows USB descriptors.

.DESCRIPTION
    Digital EarPods contain a DAC chip that reports USB descriptors to the host:
    vendor ID, product ID, serial number and product string. This script reads
    them and cross-checks the serial against the laser-etched marking on the cable.

    Three-way agreement (OS readout = cable etching = box printing) is much
    stronger evidence than visual inspection alone.

.NOTES
    Only works for digital models (Lightning / USB-C).
    The 3.5 mm analog model has no chip and cannot be checked this way.

    Examples:
      .\Check-EarPods.ps1
      .\Check-EarPods.ps1 -ExpectedSerial "YOUR_SERIAL"
#>

[CmdletBinding()]
param(
    [string]$ExpectedSerial
)

$ErrorActionPreference = 'Stop'

# Known legitimate identifiers (usb.ids / observed on genuine hardware)
$AppleVid = '05AC'
$KnownPids = @{
    '110B' = 'EarPods (Lightning)'
    # Add additional verified digital-model PIDs here, e.g.:
    # 'XXXX' = 'EarPods (USB-C)'
}

function Get-InstanceIdTail {
    param([string]$InstanceId)
    # Device instance ID format: USB\VID_xxxx&PID_yyyy\SERIAL
    # The final segment is the USB iSerialNumber descriptor.
    $parts = $InstanceId -split '\\'
    if ($parts.Count -ge 3) { return $parts[-1] }
    return $null
}

# 1. Enumerate Apple USB devices
Write-Host "[1/3] Enumerating Apple USB devices (VID_$AppleVid) ..." -ForegroundColor Cyan

$appleDevices = Get-PnpDevice -PresentOnly |
    Where-Object { $_.InstanceId -like "USB\VID_$AppleVid*" }

if (-not $appleDevices) {
    Write-Host "No Apple USB device found. Check the connection and try again." -ForegroundColor Red
    exit 1
}

# Top-level composite device: instance ID has no MI_xx segment
$composite = $appleDevices |
    Where-Object { $_.InstanceId -notmatch '&MI_' } |
    Select-Object -First 1

if (-not $composite) {
    Write-Host "Apple device found but no composite device layer detected." -ForegroundColor Yellow
    exit 1
}

# 2. Parse descriptors
Write-Host "[2/3] Reading USB descriptors ..." -ForegroundColor Cyan

$instanceId = $composite.InstanceId
$serial     = Get-InstanceIdTail -InstanceId $instanceId
$pidMatch   = [regex]::Match($instanceId, 'PID_([0-9A-Fa-f]{4})')
$vidMatch   = [regex]::Match($instanceId, 'VID_([0-9A-Fa-f]{4})')
$revMatch   = [regex]::Match($instanceId, 'REV_([0-9A-Fa-f]{4})')

$productId = if ($pidMatch.Success)   { $pidMatch.Groups[1].Value.ToUpper() } else { 'UNKNOWN' }
$vendorId  = if ($vidMatch.Success)   { $vidMatch.Groups[1].Value.ToUpper() } else { 'UNKNOWN' }
$revision  = if ($revMatch.Success)  { $revMatch.Groups[1].Value.ToUpper() } else { 'not reported' }

$props       = Get-PnpDeviceProperty -InstanceId $instanceId
$busDescProp = $props | Where-Object { $_.KeyName -eq 'DEVPKEY_Device_BusReportedDeviceDesc' }
$busDesc     = if ($busDescProp) { $busDescProp.Data } else { '(not reported)' }

$prefix    = ($instanceId -replace '\\[^\\]+$','') + '\'
$interfaceList = $appleDevices |
    Where-Object { $_.InstanceId.StartsWith($prefix) -and $_.InstanceId.Contains('&MI_') } |
    ForEach-Object { [regex]::Match($_.InstanceId, 'MI_([0-9A-Fa-f]{2})').Groups[1].Value } |
    Sort-Object -Unique
$interfaces = $interfaceList -join ', '

Write-Host ""
"  {0,-22}: {1}" -f 'Vendor ID (VID)',  "$vendorId  $(if ($vendorId -eq $AppleVid) { '= Apple, Inc. [OK]' } else { '[!] NOT Apple' })"
"  {0,-22}: {1}" -f 'Product ID (PID)', "$productId  $(if ($KnownPids.ContainsKey($productId)) { '= ' + $KnownPids[$productId] + ' [OK]' } else { '[!] unknown PID, verify manually' })"
"  {0,-22}: {1}" -f 'Serial (iSerial)',  $serial
"  {0,-22}: {1}" -f 'Product (iProduct)', $busDesc
"  {0,-22}: {1}" -f 'Revision (REV)',   $revision
"  {0,-22}: {1}" -f 'Interfaces (MI_xx)', $interfaces
"  {0,-22}: {1}" -f 'Instance ID',      $instanceId
Write-Host ""

# 3. Verdict
Write-Host "[3/3] Verdict ..." -ForegroundColor Cyan

$issues = [System.Collections.Generic.List[string]]::new()

if ($vendorId -ne $AppleVid) {
    $issues.Add('VID is not Apple 05AC')
}
if (-not $KnownPids.ContainsKey($productId)) {
    $issues.Add("PID $productId is not in the known list (new model or counterfeit)")
}
if (-not $serial -or $serial -notmatch '^[A-Za-z0-9]{10,12}$') {
    $issues.Add("Serial format looks wrong: '$serial' (Apple serials are typically 10 or 12 alphanumeric chars)")
}
if ($busDesc -notmatch 'EarPods') {
    $issues.Add("Product name does not contain 'EarPods': $busDesc")
}

if ($ExpectedSerial) {
    if ($serial -eq $ExpectedSerial) {
        Write-Host "Serial cross-check: matches cable etching / box printing [OK]" -ForegroundColor Green
    } else {
        $issues.Add("Serial mismatch: OS=$serial, expected=$ExpectedSerial")
    }
} else {
    Write-Host "No -ExpectedSerial supplied; skipping automatic cross-check." -ForegroundColor Yellow
    Write-Host "Manually verify that the cable etching and box printing both read: $serial" -ForegroundColor Yellow
}

Write-Host ""
if ($issues.Count -eq 0) {
    Write-Host 'RESULT: All automated checks passed.' -ForegroundColor Green
    Write-Host 'If the serial also matches the cable etching and box printing, the EarPods are genuine.' -ForegroundColor Green
} else {
    Write-Host "RESULT: $($issues.Count) issue(s) found:" -ForegroundColor Red
    $issues | ForEach-Object { Write-Host "  - $_" -ForegroundColor Red }
    Write-Host 'Check cable etching, packaging, build quality and sound before concluding.' -ForegroundColor Yellow
}

Write-Host ""
Write-Host 'Reference: VID 05AC = Apple, Inc.; PID 110B = EarPods (Lightning).' -ForegroundColor DarkGray
Write-Host 'Note: VID/PID can be spoofed and serials copied. Three-way agreement is the key evidence.' -ForegroundColor DarkGray

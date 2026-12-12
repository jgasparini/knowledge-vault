#Requires -Version 5.1
# keep-source.ps1 — choose the file that is safe to store under sources/
#
# Usage:
#   powershell -File keep-source.ps1 <original> <converted-md-or-> <dest-dir> <redacted:0|1>
#
# Mirrors keep-source.sh.

param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Original,
    [Parameter(Mandatory = $true, Position = 1)]
    [string]$Converted,
    [Parameter(Mandatory = $true, Position = 2)]
    [string]$Dest,
    [Parameter(Mandatory = $true, Position = 3)]
    [string]$Redacted
)

New-Item -ItemType Directory -Path $Dest -Force | Out-Null

if ($Redacted -eq "1" -and $Converted -ne "-" -and (Test-Path -LiteralPath $Converted -PathType Leaf)) {
    $target = Join-Path $Dest ([System.IO.Path]::GetFileName($Converted))
    Copy-Item -LiteralPath $Converted -Destination $target -Force
    Write-Output $target
    exit 0
}

$target = Join-Path $Dest ([System.IO.Path]::GetFileName($Original))
Copy-Item -LiteralPath $Original -Destination $target -Force
Write-Output $target

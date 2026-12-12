#Requires -Version 5.1
# already-ingested.ps1 — decide whether an inbox file is already in the wiki
#
# Usage:
#   powershell -File already-ingested.ps1 <inbox-file> <wiki-dir>
#
# Mirrors already-ingested.sh.

param(
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Src,
    [Parameter(Mandatory = $true, Position = 1)]
    [string]$Wiki
)

if (-not (Test-Path -LiteralPath $Src -PathType Leaf)) {
    Write-Error "already-ingested: ${Src}: no such file"
    exit 1
}

$base = [System.IO.Path]::GetFileName($Src)
$srcHash = (Get-FileHash -LiteralPath $Src -Algorithm SHA256).Hash

$candidates = @()
if (Test-Path -LiteralPath $Wiki) {
    $candidates = @(Get-ChildItem -LiteralPath $Wiki -Recurse -File -Filter $base -ErrorAction SilentlyContinue |
        Where-Object { $_.FullName -match '[\\/]sources[\\/]' } |
        Sort-Object FullName)
}

if ($candidates.Count -eq 0) {
    Write-Output "NEW"
    exit 0
}

foreach ($candidate in $candidates) {
    $candHash = (Get-FileHash -LiteralPath $candidate.FullName -Algorithm SHA256).Hash
    if ($candHash -eq $srcHash) {
        Write-Output "SAME $($candidate.FullName)"
    } else {
        Write-Output "DIFF $($candidate.FullName)"
    }
}

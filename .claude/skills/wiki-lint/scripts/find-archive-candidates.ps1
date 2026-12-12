#Requires -Version 5.1
# find-archive-candidates.ps1 — list pages that look ready to archive
#
# Usage:
#   .\find-archive-candidates.ps1 C:\path\to\vault
#
# Projects with status complete are candidates.
# Resource and area pages with status active or stub, age >= 90 days, and
# zero inbound links are candidates. A page is referenced when another
# markdown file links to it, or when CHANGELOG.md mentions its basename.

param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Vault
)

. (Join-Path $PSScriptRoot "lib.ps1")

$Vault = (Get-Item $Vault).FullName.TrimEnd('\', '/')
$Wiki = Join-Path $Vault "wiki"
$Changelog = Join-Path $Vault "CHANGELOG.md"

$results = [System.Collections.Generic.List[string]]::new()
$checked = 0
$candidates = 0
$today = Get-Date

function Get-FrontmatterField {
    param([string]$Path, [string]$Field)
    $lines = Get-Content -Path $Path -ErrorAction SilentlyContinue
    if (-not $lines -or $lines[0] -ne '---') { return $null }
    for ($i = 1; $i -lt $lines.Count; $i++) {
        if ($lines[$i] -eq '---') { return $null }
        if ($lines[$i] -match ("^" + [regex]::Escape($Field) + ":\s*(.*)$")) {
            return $Matches[1].Trim().Trim('"').Trim("'")
        }
    }
    return $null
}

$catalog = $null
$allFiles = @()
if (Test-Path $Wiki) {
    $catalog = Get-PageCatalog -Wiki $Wiki
    $allFiles = @(Get-ChildItem -Path $Wiki -Recurse -Filter "*.md" -ErrorAction SilentlyContinue | Sort-Object FullName)
}

foreach ($page in $allFiles) {
    if (-not (Test-ContentPage -Path $page.FullName)) { continue }
    $checked++
    $relpath = ($page.FullName.Substring($Wiki.Length + 1)) -replace '\\', '/'
    $type = Get-PageType -Path $page.FullName
    $status = Get-FrontmatterField -Path $page.FullName -Field 'status'
    $base = [System.IO.Path]::GetFileNameWithoutExtension($page.Name)

    if ($type -eq 'project' -and $status -eq 'complete') {
        $results.Add("ARCHIVE_CANDIDATE complete $relpath")
        $candidates++
        continue
    }

    if ($relpath -notmatch '^(resources|areas)/') { continue }
    if ($status -ne 'active' -and $status -ne 'stub') { continue }

    $stamp = Get-FrontmatterField -Path $page.FullName -Field 'updated'
    if (-not $stamp) { $stamp = Get-FrontmatterField -Path $page.FullName -Field 'created' }
    if (-not $stamp) { continue }
    $parsed = [datetime]::MinValue
    if (-not [datetime]::TryParse($stamp, [ref]$parsed)) { continue }
    $days = [int](($today - $parsed).TotalDays)
    if ($days -lt 90) { continue }

    $target = $relpath
    if ($target.EndsWith('.md')) { $target = $target.Substring(0, $target.Length - 3) }
    $inbound = 0
    foreach ($other in $allFiles) {
        if ($other.FullName -eq $page.FullName) { continue }
        foreach ($link in (Get-FileWikiLinks -Path $other.FullName)) {
            $resolved = Resolve-WikiLink -Catalog $catalog -RawLink $link
            if ($resolved -eq $target) { $inbound++; break }
        }
    }
    if ($inbound -ne 0) { continue }
    if ((Test-Path $Changelog) -and ((Get-Content -LiteralPath $Changelog -Raw -ErrorAction SilentlyContinue) -like "*$base*")) {
        continue
    }

    $results.Add("ARCHIVE_CANDIDATE unreferenced $relpath")
    $candidates++
}

$results | ForEach-Object { Write-Output $_ }
Write-Output "SUMMARY $checked $candidates"

#Requires -Version 5.1
# find-orphans.ps1 — find wiki pages with fewer than 2 inbound wikilinks
#
# Usage:
#   powershell -File find-orphans.ps1 C:\path\to\vault\wiki
#   .\find-orphans.ps1 C:\path\to\vault\wiki
#
# Always runs across the full wiki (inbound links must be checked globally).
#
# output (one line per orphan):
#   ORPHAN <inbound_count> <relative_path>
# Final line:
#   SUMMARY pages_checked orphan_count

param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Wiki
)

. (Join-Path $PSScriptRoot "lib.ps1")

$Wiki = (Get-Item $Wiki).FullName.TrimEnd('\', '/')

$navPattern = [regex]"[/\\](INDEX|QUESTIONS|CHANGELOG)\.md$"

$allFiles = Get-ChildItem -Path $Wiki -Recurse -Filter "*.md" -ErrorAction SilentlyContinue
$catalog = Get-PageCatalog -Wiki $Wiki

$contentPages = $allFiles |
    Where-Object { $_.FullName -notmatch $navPattern -and (Test-LinkablePage $_.FullName) } |
    Sort-Object FullName

$total = 0
$orphanCount = 0
$results = [System.Collections.Generic.List[string]]::new()

foreach ($page in $contentPages) {
    $total++
    $target = ($page.FullName.Substring($Wiki.Length + 1)) -replace '\\', '/'
    if ($target.EndsWith('.md')) { $target = $target.Substring(0, $target.Length - 3) }

    $inbound = 0
    foreach ($other in $allFiles) {
        if ($other.FullName -eq $page.FullName) { continue }
        $otherType = Get-PageType -Path $other.FullName
        if ($otherType -eq 'output' -or $otherType -eq 'query' -or $otherType -eq 'thinking-log') { continue }
        $links = Get-FileWikiLinks -Path $other.FullName
        foreach ($link in $links) {
            $resolved = Resolve-WikiLink -Catalog $catalog -RawLink $link
            if ($resolved -eq $target) {
                $inbound++
                break
            }
        }
    }

    if ($inbound -lt 2) {
        $relpath = ($page.FullName.Substring($Wiki.Length + 1)) -replace '\\', '/'
        $results.Add("ORPHAN $inbound $relpath")
        $orphanCount++
    }
}

$results | ForEach-Object { Write-Output $_ }
Write-Output "SUMMARY $total $orphanCount"

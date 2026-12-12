#Requires -Version 5.1
# find-missing-pages.ps1 — find wikilinks that reference non-existent pages
#
# Usage:
#   powershell -File find-missing-pages.ps1 C:\path\to\vault\wiki
#   .\find-missing-pages.ps1 C:\path\to\vault\wiki
#
# Always runs across the full wiki. Project scoping is done by the lint skill.
#
# output (one line per missing page with 2+ references):
#   MISSING <ref_count> [[link-name]]
# singly referenced missing pages are reported without changing the summary:
#   MISSING_ONCE <ref_count> [[link-name]]
# Final line:
#   SUMMARY links_checked missing_count

param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Wiki
)

. (Join-Path $PSScriptRoot "lib.ps1")

$Wiki = (Get-Item $Wiki).FullName.TrimEnd('\', '/')

$ignorePattern = [regex]"^(INDEX|QUESTIONS|CHANGELOG|page-name|concept-name|entity-name|source-name|topic-name|link|page|concept|entity)$"
$linkRegex     = [regex]"\[\[([^\]]+)\]\]"

$linkCounts = @{}

$allFiles = Get-ChildItem -Path $Wiki -Recurse -Filter "*.md" -ErrorAction SilentlyContinue
foreach ($f in $allFiles) {
    $content = Get-Content -Path $f.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
    if (-not $content) { continue }

    foreach ($m in $linkRegex.Matches($content)) {
        $rawlink = ($m.Groups[1].Value -replace '\|.*$', '').Trim()
        if ($linkCounts.ContainsKey($rawlink)) {
            $linkCounts[$rawlink]++
        } else {
            $linkCounts[$rawlink] = 1
        }
    }
}

$total        = $linkCounts.Count
$missingCount = 0
$results      = [System.Collections.Generic.List[string]]::new()
$once         = [System.Collections.Generic.List[string]]::new()
$catalog      = Get-PageCatalog -Wiki $Wiki

foreach ($kvp in ($linkCounts.GetEnumerator() | Sort-Object Value -Descending)) {
    $rawlink = $kvp.Key
    $count   = $kvp.Value

    $linkname = $rawlink -replace '^.*[/\\]', ''
    $linkname = ($linkname -split '#')[0]
    if (-not $linkname) { $linkname = $rawlink }

    if ($ignorePattern.IsMatch($linkname)) { continue }

    $found = Resolve-WikiLink -Catalog $catalog -RawLink $rawlink
    if ($found) { continue }

    if ($count -ge 2) {
        $results.Add("MISSING $count [[$rawlink]]")
        $missingCount++
    } elseif ($count -eq 1) {
        $once.Add("MISSING_ONCE $count [[$rawlink]]")
    }
}

$results | ForEach-Object { Write-Output $_ }
$once | ForEach-Object { Write-Output $_ }
Write-Output "SUMMARY $total $missingCount"

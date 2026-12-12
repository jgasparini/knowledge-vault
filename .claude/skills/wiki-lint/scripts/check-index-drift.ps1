#Requires -Version 5.1
# check-index-drift.ps1 — detect pages missing from indexes, and broken index entries
#
# Usage:
#   .\check-index-drift.ps1 C:\path\to\vault\wiki
#   .\check-index-drift.ps1 C:\path\to\vault\wiki projects/ai-native-engineering
#
# Arguments:
#   $Wiki   Path to the wiki/ directory (required)
#   $Scope  Optional: relative path to a project or area folder.
#           When given, checks the scoped INDEX.md + root INDEX.md, and reports
#           NOT_INDEXED only for pages under that folder or whose basename appears
#           in the scoped INDEX.md.
#           When omitted, checks all INDEX.md files against all content pages.
#
# output:
#   NOT_INDEXED <relative_path>        — content file not found in any INDEX.md
#   BROKEN_ENTRY [link] in <index>    — INDEX.md entry with no corresponding file
# Final line:
#   SUMMARY not_indexed_count broken_count

param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Wiki,
    [Parameter(Mandatory=$false, Position=1)]
    [string]$Scope = ""
)

. (Join-Path $PSScriptRoot "lib.ps1")

$Wiki = (Get-Item $Wiki).FullName.TrimEnd('\', '/')

$navPattern = [regex]"[/\\](INDEX|QUESTIONS|CHANGELOG)\.md$"
$ignoreLink = [regex]"^(INDEX|QUESTIONS|CHANGELOG|page-name|concept-name|entity-name)$"

$results = [System.Collections.Generic.List[string]]::new()
$catalog = Get-PageCatalog -Wiki $Wiki
$allIndexFiles = @(Get-ChildItem -Path $Wiki -Recurse -Filter "INDEX.md" -ErrorAction SilentlyContinue)

function Test-PageIndexed {
    param([string]$Target)
    foreach ($idx in $allIndexFiles) {
        $links = Get-FileWikiLinks -Path $idx.FullName
        foreach ($link in $links) {
            $resolved = Resolve-WikiLink -Catalog $catalog -RawLink $link
            if ($resolved -eq $Target) { return $true }
        }
    }
    return $false
}

function Test-InProjectScope {
    param([string]$RelPath)
    if (-not $Scope) { return $true }
    $scopeNorm = ($Scope -replace '\\', '/').TrimEnd('/')
    if ($RelPath.StartsWith("$scopeNorm/")) { return $true }
    $base = [System.IO.Path]::GetFileNameWithoutExtension($RelPath)
    $scopeIndex = Join-Path (Join-Path $Wiki ($scopeNorm -replace '/', [IO.Path]::DirectorySeparatorChar)) "INDEX.md"
    if ($base -ne '_overview' -and (Test-Path $scopeIndex)) {
        $indexText = Get-Content -LiteralPath $scopeIndex -Raw -ErrorAction SilentlyContinue
        $pattern = '(^|[^A-Za-z0-9_-])' + [regex]::Escape($base) + '([^A-Za-z0-9_-]|$)'
        if ($indexText -and [regex]::IsMatch($indexText, $pattern)) { return $true }
    }
    return $false
}

$contentPages = Get-ChildItem -Path $Wiki -Recurse -Filter "*.md" -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -notmatch $navPattern -and (Test-LinkablePage $_.FullName) } |
    Sort-Object FullName

foreach ($page in $contentPages) {
    $relpath = ($page.FullName.Substring($Wiki.Length + 1)) -replace '\\', '/'
    $target = $relpath
    if ($target.EndsWith('.md')) { $target = $target.Substring(0, $target.Length - 3) }
    if (-not (Test-PageIndexed -Target $target)) {
        if (Test-InProjectScope -RelPath $relpath) {
            $results.Add("NOT_INDEXED $relpath")
        }
    }
}

if ($Scope) {
    $scopeNorm = $Scope -replace '/', '\'
    $checkIndexPaths = @(
        (Join-Path (Join-Path $Wiki $scopeNorm) "INDEX.md"),
        (Join-Path $Wiki "INDEX.md")
    )
    $checkIndexFiles = $checkIndexPaths | Where-Object { Test-Path $_ }
} else {
    $checkIndexFiles = $allIndexFiles | Select-Object -ExpandProperty FullName | Sort-Object
}

foreach ($indexfile in $checkIndexFiles) {
    if (-not (Test-Path $indexfile)) { continue }
    $relindex = ($indexfile.Substring($Wiki.Length + 1)) -replace '\\', '/'
    $links = Get-FileWikiLinks -Path $indexfile
    foreach ($rawlink in $links) {
        $linkname = $rawlink -replace '^.*[/\\]', ''
        $linkname = ($linkname -split '#')[0]
        if (-not $linkname) { $linkname = $rawlink }
        if ($ignoreLink.IsMatch($linkname)) { continue }

        $found = Resolve-WikiLink -Catalog $catalog -RawLink $rawlink
        if (-not $found) {
            $results.Add("BROKEN_ENTRY [[$rawlink]] in $relindex")
        }
    }
}

$results | ForEach-Object { Write-Output $_ }

$notIndexed = @($results | Where-Object { $_ -match '^NOT_INDEXED' }).Count
$broken     = @($results | Where-Object { $_ -match '^BROKEN_ENTRY' }).Count

Write-Output "SUMMARY $notIndexed $broken"

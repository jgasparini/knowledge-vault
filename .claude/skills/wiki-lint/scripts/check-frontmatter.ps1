#Requires -Version 5.1
# check-frontmatter.ps1 — validate page frontmatter against meta/CLAUDE.md Section 3
#
# Usage:
#   powershell -File check-frontmatter.ps1 C:\path\to\vault\wiki
#   .\check-frontmatter.ps1 C:\path\to\vault\wiki
#
# Scope: only pages whose frontmatter `type:` is one of the seven Section 3 page
# types (source, concept, entity, topic, project, area, person) are validated.
# Pages with no `type:` field (raw sources, web-clip imports with non-schema
# frontmatter) or a `type:` outside this set (e.g. output, query — outputs/
# working docs use an ad-hoc schema, not Section 3) are out of scope and skipped.
#
# Enums and required fields below are a hardcoded mirror of meta/CLAUDE.md
# Section 3. check-enum-drift.sh guards the closed enums against that schema.
# If the schema changes, update this script to match.
#
# output (one line per violation):
#   BAD_FRONTMATTER <field> <value> <relative_path>
#   MISSING_FIELD <field> <relative_path>
# Final line:
#   SUMMARY pages_checked violation_count

param(
    [Parameter(Mandatory=$true, Position=0)]
    [string]$Wiki
)

$Wiki = (Get-Item $Wiki).FullName.TrimEnd('\', '/')

$pageTypes = @('source', 'concept', 'entity', 'topic', 'project', 'area', 'person')
$sourceTypes = @('article', 'paper', 'report', 'book-chapter', 'meeting', 'email', 'letter', 'video', 'dataset')
$reliabilities = @('primary', 'practitioner', 'secondary', 'speculative')
$entityKinds = @('person', 'company', 'tool', 'model', 'paper', 'research-group', 'standard', 'publication', 'regulation')
$relationships = @('colleague', 'stakeholder', 'external', 'vendor', 'peer')
$decayRates = @('fast', 'slow', 'stable')

$requiredFields = @{
    source  = @('status', 'created', 'updated', 'tags', 'source-type', 'reliability', 'origin')
    concept = @('status', 'created', 'updated', 'tags', 'sources')
    entity  = @('entity-kind', 'status', 'created', 'updated', 'tags', 'sources')
    topic   = @('status', 'created', 'updated', 'tags', 'sources')
    project = @('status', 'created', 'updated', 'tags', 'goal', 'deadline', 'stakeholders', 'review-date')
    area    = @('status', 'created', 'updated', 'tags')
    person  = @('status', 'created', 'updated', 'tags', 'organisation', 'role', 'relationship', 'last-contact')
}

$validStatus = @{
    source  = @('processed', 'stub')
    concept = @('stub', 'active', 'evergreen', 'archived')
    entity  = @('stub', 'active', 'evergreen', 'archived')
    topic   = @('stub', 'active', 'evergreen', 'archived')
    project = @('active', 'on-hold', 'complete', 'archived')
    area    = @('active', 'archived')
    person  = @('active', 'archived')
}

function Get-PreparedLines {
    param([string]$Path)
    $raw = Get-Content -Path $Path -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
    if ($null -eq $raw) { return @() }
    if ($raw.Length -gt 0 -and [int][char]$raw[0] -eq 0xFEFF) {
        $raw = $raw.Substring(1)
    }
    $lines = @($raw -split "`r?`n")
    $start = 0
    while ($start -lt $lines.Count -and $lines[$start] -match '^\s*$') { $start++ }
    if ($start -ge $lines.Count) { return @() }
    return @($lines[$start..($lines.Count - 1)])
}

function Test-FrontmatterClosed {
    param([string[]]$Lines)
    if ($Lines.Count -eq 0 -or $Lines[0] -ne '---') { return $false }
    for ($i = 1; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -eq '---') { return $true }
    }
    return $false
}

function Add-TagFindings {
    param([string[]]$FmLines, [string]$RelPath)
    if (-not (Test-HasField -FmLines $FmLines -Field 'tags')) { return }
    $items = [System.Collections.Generic.List[string]]::new()
    $raw = Get-FieldValue -FmLines $FmLines -Field 'tags'
    $block = $false
    foreach ($line in $FmLines) {
        if ($line -match '^tags:\s*$') { $block = $true; continue }
        if ($block) {
            if ($line -match '^\s*-\s*(.*)$') {
                $items.Add($Matches[1].Trim().Trim('"').Trim("'"))
                continue
            }
            break
        }
    }
    if (-not $block -and $raw) {
        $inner = $raw.Trim()
        if ($inner.StartsWith('[') -and $inner.EndsWith(']')) {
            $inner = $inner.Substring(1, $inner.Length - 2)
        }
        foreach ($part in $inner.Split(',')) {
            $item = $part.Trim().Trim('"').Trim("'")
            if ($item) { $items.Add($item) }
        }
    }
    foreach ($item in $items) {
        $tag = $item
        if ($tag.StartsWith('#')) { $tag = $tag.Substring(1) }
        if ($tag -cnotmatch '^[a-z0-9]+(-[a-z0-9]+)*$') {
            $script:results.Add("BAD_FRONTMATTER tags $item $RelPath")
        }
    }
    if ($items.Count -ne 0 -and ($items.Count -lt 3 -or $items.Count -gt 6)) {
        $script:results.Add("BAD_FRONTMATTER tags $($items.Count) $RelPath")
    }
}

function Add-FilenameFindings {
    param([string]$Path, [string]$RelPath)
    $base = [System.IO.Path]::GetFileName($Path)
    $stem = [System.IO.Path]::GetFileNameWithoutExtension($Path)
    if ($base -in @('INDEX.md', 'QUESTIONS.md', 'CHANGELOG.md', '_overview.md')) { return }
    if ($stem -match '[0-9]{4}(-[0-9]{2}-[0-9]{2})?') {
        $script:results.Add("BAD_FILENAME $base $RelPath")
        return
    }
    if ($stem -cnotmatch '^[a-z0-9]+(-[a-z0-9]+)*$') {
        $script:results.Add("BAD_FILENAME $base $RelPath")
    }
}

# Get-Frontmatter <lines> — return the lines of YAML frontmatter (between the
# first two '---' lines), or $null if the file has no frontmatter block.
function Get-Frontmatter {
    param([string[]]$Lines)

    if ($Lines.Count -eq 0 -or $Lines[0] -ne '---') { return $null }

    $end = -1
    for ($i = 1; $i -lt $Lines.Count; $i++) {
        if ($Lines[$i] -eq '---') { $end = $i; break }
    }
    if ($end -eq -1) { return $null }

    return $Lines[1..($end - 1)]
}

# Get-FieldValue <fmLines> <field> — value of a top-level field, stripped of
# surrounding whitespace and quotes. $null if the field is absent.
function Get-FieldValue {
    param([string[]]$FmLines, [string]$Field)

    $pattern = [regex]("^" + [regex]::Escape($Field) + ":\s*(.*)$")
    foreach ($line in $FmLines) {
        $m = $pattern.Match($line)
        if ($m.Success) {
            return $m.Groups[1].Value.Trim().Trim('"').Trim("'")
        }
    }
    return $null
}

# Test-HasField <fmLines> <field>
function Test-HasField {
    param([string[]]$FmLines, [string]$Field)

    $pattern = [regex]("^" + [regex]::Escape($Field) + ":")
    foreach ($line in $FmLines) {
        if ($pattern.IsMatch($line)) { return $true }
    }
    return $false
}

$results = [System.Collections.Generic.List[string]]::new()
$checked = 0

$allFiles = Get-ChildItem -Path $Wiki -Recurse -Filter "*.md" -ErrorAction SilentlyContinue |
    Sort-Object FullName

foreach ($page in $allFiles) {
    $content = @(Get-PreparedLines -Path $page.FullName)
    if ($content.Count -eq 0) { continue }
    $relpathEarly = ($page.FullName.Substring($Wiki.Length + 1)) -replace '\\', '/'
    if (-not (Test-FrontmatterClosed -Lines $content)) {
        $hasType = $false
        foreach ($line in $content) {
            if ($line -match '^type:') { $hasType = $true; break }
        }
        if ($hasType) {
            $checked++
            $results.Add("UNPARSED_FRONTMATTER $relpathEarly")
        }
        continue
    }

    $fm = Get-Frontmatter -Lines $content
    if (-not $fm) { continue }

    $type = Get-FieldValue -FmLines $fm -Field 'type'
    if (-not $type -or $pageTypes -notcontains $type) { continue }

    $checked++
    $relpath = ($page.FullName.Substring($Wiki.Length + 1)) -replace '\\', '/'

    foreach ($field in $requiredFields[$type]) {
        if (-not (Test-HasField -FmLines $fm -Field $field)) {
            $results.Add("MISSING_FIELD $field $relpath")
        }
    }

    if ($type -eq 'source') {
        if (-not (Test-HasField -FmLines $fm -Field 'project') -and -not (Test-HasField -FmLines $fm -Field 'area')) {
            $results.Add("MISSING_FIELD project $relpath")
        }
    }

    Add-TagFindings -FmLines $fm -RelPath $relpath
    Add-FilenameFindings -Path $page.FullName -RelPath $relpath

    $status = Get-FieldValue -FmLines $fm -Field 'status'
    if ($status -and ($validStatus[$type] -notcontains $status)) {
        $results.Add("BAD_FRONTMATTER status $status $relpath")
    }

    if ($type -eq 'source') {
        $sourceType = Get-FieldValue -FmLines $fm -Field 'source-type'
        if ($sourceType -and ($sourceTypes -notcontains $sourceType)) {
            $results.Add("BAD_FRONTMATTER source-type $sourceType $relpath")
        }

        $reliability = Get-FieldValue -FmLines $fm -Field 'reliability'
        if ($reliability -and ($reliabilities -notcontains $reliability)) {
            $results.Add("BAD_FRONTMATTER reliability $reliability $relpath")
        }
    }

    if ($type -eq 'entity') {
        $entityKind = Get-FieldValue -FmLines $fm -Field 'entity-kind'
        if ($entityKind -and ($entityKinds -notcontains $entityKind)) {
            $results.Add("BAD_FRONTMATTER entity-kind $entityKind $relpath")
        }
    }

    if ($type -eq 'person') {
        $relationship = Get-FieldValue -FmLines $fm -Field 'relationship'
        if ($relationship -and ($relationships -notcontains $relationship)) {
            $results.Add("BAD_FRONTMATTER relationship $relationship $relpath")
        }
    }

    if ($type -eq 'topic') {
        $decayRate = Get-FieldValue -FmLines $fm -Field 'decay-rate'
        if ($decayRate -and ($decayRates -notcontains $decayRate)) {
            $results.Add("BAD_FRONTMATTER decay-rate $decayRate $relpath")
        }
    }
}

$results | ForEach-Object { Write-Output $_ }

Write-Output "SUMMARY $checked $($results.Count)"

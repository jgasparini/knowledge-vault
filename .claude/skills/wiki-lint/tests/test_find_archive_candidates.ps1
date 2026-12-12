#Requires -Version 5.1
# test_find_archive_candidates.ps1 — fixture tests for find-archive-candidates.ps1

$Script = Join-Path $ScriptsDir "find-archive-candidates.ps1"

$base = Join-Path $env:TEMP ([System.Guid]::NewGuid().ToString())
$vault = Join-Path $base "audit vault"
$wiki = Join-Path $vault "wiki"
New-Item -ItemType Directory -Path (Join-Path $wiki "projects\done") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $wiki "resources\concepts") -Force | Out-Null

Set-Content -Path (Join-Path $vault "CHANGELOG.md") -Encoding UTF8 -Value @'
# Changelog
Mentioned mentioned-page during an earlier ingest.
'@

Set-Content -Path (Join-Path $wiki "projects\done\_overview.md") -Encoding UTF8 -Value @'
---
type: project
status: complete
created: 2026-01-01
updated: 2026-01-01
---
# Done
'@

Set-Content -Path (Join-Path $wiki "resources\concepts\old-unreferenced.md") -Encoding UTF8 -Value @'
---
type: concept
status: active
created: 2025-01-01
updated: 2025-01-01
---
# Old
'@

Set-Content -Path (Join-Path $wiki "resources\concepts\mentioned-page.md") -Encoding UTF8 -Value @'
---
type: concept
status: stub
created: 2025-01-01
updated: 2025-01-01
---
# Mentioned
'@

Set-Content -Path (Join-Path $wiki "resources\concepts\recent-page.md") -Encoding UTF8 -Value @'
---
type: concept
status: active
created: 2026-12-01
updated: 2026-12-01
---
# Recent
'@

$output = (& $Script $vault | Out-String)

Assert-LinePresent "ARCHIVE_CANDIDATE complete projects/done/_overview.md" $output `
  "find-archive-candidates: flags a project whose status is complete"

Assert-LinePresent "ARCHIVE_CANDIDATE unreferenced resources/concepts/old-unreferenced.md" $output `
  "find-archive-candidates: flags an old unreferenced resource page"

Assert-LineAbsent "mentioned-page.md" $output `
  "find-archive-candidates: a changelog mention counts as a reference"

Assert-LineAbsent "recent-page.md" $output `
  "find-archive-candidates: a recently updated page is not an archive candidate"

Assert-LinePresent "SUMMARY 4 2" $output `
  "find-archive-candidates: summary counts checked pages and candidates"

Remove-Item -Recurse -Force $base

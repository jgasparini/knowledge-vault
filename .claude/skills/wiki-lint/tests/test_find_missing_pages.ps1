#Requires -Version 5.1
# test_find_missing_pages.ps1 — fixture tests for find-missing-pages.ps1
#
# Fixture: two pages each link to [[existing-page]] (which exists) and
# [[ghost-page]] (which doesn't). Both links are referenced twice, so
# both clear the >=2 references threshold; only ghost-page is MISSING.
# Vault root contains a space (F1 mandatory case) — this script handles
# that correctly, so this is expected to PASS.

$Script = Join-Path $ScriptsDir "find-missing-pages.ps1"

$base = Join-Path $env:TEMP ([System.Guid]::NewGuid().ToString())
$wiki = Join-Path $base "audit vault\wiki"
New-Item -ItemType Directory -Path $wiki -Force | Out-Null

Set-Content -Path (Join-Path $wiki "page-a.md") -Encoding UTF8 -Value @'
# Page A

See [[existing-page]] and [[ghost-page]].
'@

Set-Content -Path (Join-Path $wiki "page-b.md") -Encoding UTF8 -Value @'
# Page B

Also [[existing-page]] and [[ghost-page]] again.
'@

Set-Content -Path (Join-Path $wiki "existing-page.md") -Encoding UTF8 -Value @'
# Existing Page
'@

$output = (& $Script $wiki | Out-String)

Assert-LinePresent "MISSING 2 [[ghost-page]]" $output `
  "find-missing-pages: flags a link referenced twice with no matching file"

Assert-LineAbsent "[[existing-page]]" $output `
  "find-missing-pages: does not flag a link that has a matching file"

Assert-LinePresent "SUMMARY 2 1" $output `
  "find-missing-pages: summary counts 2 unique links, 1 missing (vault path contains a space)"

Remove-Item -Recurse -Force $base

$base = Join-Path $env:TEMP ([System.Guid]::NewGuid().ToString())
$wiki = Join-Path $base "audit vault\wiki"
New-Item -ItemType Directory -Path (Join-Path $wiki "projects\alpha") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $wiki "projects\beta") -Force | Out-Null
New-Item -ItemType Directory -Path (Join-Path $wiki "resources\concepts") -Force | Out-Null

Set-Content -Path (Join-Path $wiki "projects\alpha\_overview.md") -Encoding UTF8 -Value @'
---
type: project
---
# Alpha
'@

Set-Content -Path (Join-Path $wiki "projects\beta\_overview.md") -Encoding UTF8 -Value @'
---
type: project
---
# Beta
'@

Set-Content -Path (Join-Path $wiki "resources\concepts\shared-name.md") -Encoding UTF8 -Value @'
---
type: concept
---
# Shared
'@

Set-Content -Path (Join-Path $wiki "projects\alpha\shared-name.md") -Encoding UTF8 -Value @'
---
type: source
---
# Shared again
'@

Set-Content -Path (Join-Path $wiki "resources\concepts\c++.md") -Encoding UTF8 -Value @'
---
type: concept
---
# C plus plus
'@

Set-Content -Path (Join-Path $wiki "page-a.md") -Encoding UTF8 -Value @'
See [[projects/alpha/_overview]], [[c++]], and [[missing/shared-name]].
Also [[once-missing]] and [[shared-name]].
'@

Set-Content -Path (Join-Path $wiki "page-b.md") -Encoding UTF8 -Value @'
See [[projects/alpha/_overview]], [[c++]], and [[missing/shared-name]] again.
Also [[shared-name]].
'@

$output = (& $Script $wiki | Out-String)

Assert-LineAbsent "[[projects/alpha/_overview]]" $output `
  "find-missing-pages: a path link to an existing overview resolves"

Assert-LineAbsent "[[c++]]" $output `
  "find-missing-pages: a unique basename containing regex characters resolves literally"

Assert-LinePresent "MISSING 2 [[missing/shared-name]]" $output `
  "find-missing-pages: a missing path link does not fall back to a matching basename"

Assert-LinePresent "MISSING 2 [[shared-name]]" $output `
  "find-missing-pages: a bare link is unresolved when the basename is not unique"

Assert-LinePresent "MISSING_ONCE 1 [[once-missing]]" $output `
  "find-missing-pages: a singly referenced missing page is reported as MISSING_ONCE"

Assert-LinePresent "SUMMARY 5 2" $output `
  "find-missing-pages: MISSING_ONCE lines do not change the missing count"

Remove-Item -Recurse -Force $base

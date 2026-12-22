# Proves the PSScriptAnalyzer lint can still fail. The module is not pinned: it
# comes with the runner image, or from PSGallery when the gallery has a newer one.
# A release that stops flagging, or a broken verdict in
# scripts/psscriptanalyzer-lint.ps1, looks exactly like a clean tree, so the lint
# script is run here on known inputs: a bad file between two good ones, a good
# file alone, a file with a syntax error, a bad file with a bracketed name, a bad
# file beside a settings file that excludes the rule, no paths and a missing path.
#
#   pwsh -NoProfile -File scripts/tests/psscriptanalyzer-canary.ps1
#
# PSSA_LINT=<file.ps1> tests another copy of the lint script -- that is how a
# mutant is checked (as LEAK_CHECK= does for the leak guard).

$ErrorActionPreference = 'Stop'

$lint = $env:PSSA_LINT
if (-not $lint) { $lint = Join-Path (Join-Path $PSScriptRoot '..') 'psscriptanalyzer-lint.ps1' }
$rule = 'PSAvoidUsingConvertToSecureStringWithPlainText' # Error severity

# Held in a here-string: to the analyzer it is only string data, so this file
# stays clean when the lint reads it.
$badSource = @'
$secret = ConvertTo-SecureString -String 'x' -AsPlainText -Force
$secret
'@
$goodSource = @'
Write-Output 'ok'
'@
# An unclosed brace: a ParseError, not an Error.
$syntaxSource = @'
function f {
'@

# A child process each, as the workflow runs the lint, so the exit code is the
# script's real one. No arguments means the lint is given no paths.
function Invoke-Lint {
  $out = & pwsh -NoProfile -File $lint @args 2>&1 | Out-String
  [pscustomobject]@{ Out = $out; Rc = $LASTEXITCODE }
}

$dir = Join-Path ([System.IO.Path]::GetTempPath()) ([System.IO.Path]::GetRandomFileName())
New-Item -ItemType Directory -Path $dir | Out-Null
try {
  $bad = Join-Path $dir 'bad.ps1'
  $good = Join-Path $dir 'good.ps1'
  $good2 = Join-Path $dir 'good2.ps1'
  $syntax = Join-Path $dir 'syntax.ps1'
  Set-Content -LiteralPath $bad -Value $badSource
  Set-Content -LiteralPath $good -Value $goodSource
  Set-Content -LiteralPath $good2 -Value $goodSource
  Set-Content -LiteralPath $syntax -Value $syntaxSource
  # To -Path a bracketed name is a wildcard pattern: unescaped, it does not match
  # this file, so nothing is linted and the exit code is 0.
  $bracket = Join-Path $dir 'bad[1].ps1'
  Set-Content -LiteralPath $bracket -Value $badSource
  # The analyzer discovers a settings file beside the linted file, so this pair
  # has a directory of its own and cannot mute the cases above. ExcludeRules
  # only: a CustomRulePath here would run code in CI.
  $muted = Join-Path $dir 'muted'
  New-Item -ItemType Directory -Path $muted | Out-Null
  $mutedBad = Join-Path $muted 'bad.ps1'
  Set-Content -LiteralPath $mutedBad -Value $badSource
  Set-Content -LiteralPath (Join-Path $muted 'PSScriptAnalyzerSettings.psd1') -Value "@{ ExcludeRules = @('$rule') }"

  # Bad in the middle: a lint that checks only its first or only its last path
  # sees a good file there and passes.
  $mixed = Invoke-Lint $good $bad $good2
  $alone = Invoke-Lint $good
  $broken = Invoke-Lint $syntax
  $bracketed = Invoke-Lint $bracket
  $excluded = Invoke-Lint $mutedBad
  $none = Invoke-Lint
  $absent = Invoke-Lint (Join-Path $dir 'absent.ps1')
}
finally {
  Remove-Item -LiteralPath $dir -Recurse -Force
}

# All are checked before exiting, each with its own message.
$script:failed = $false
function Fail($message, $run) {
  Write-Host "::error::psscriptanalyzer canary: $message"
  Write-Host "--- lint output (exit $($run.Rc)):"
  Write-Host $run.Out
  $script:failed = $true
}
if ($mixed.Rc -eq 0) {
  Fail 'the known-bad file, between two good ones, passed the lint (exit 0)' $mixed
}
if (-not $mixed.Out.Contains($rule)) {
  Fail "the lint output for the known-bad file does not name $rule" $mixed
}
if ($alone.Rc -ne 0) {
  Fail "the known-good file failed the lint (exit $($alone.Rc))" $alone
}
# A refused input must exit with its code and print its message.
function Assert-Refused($run, $rc, $text, $message) {
  if ($run.Rc -ne $rc -or -not $run.Out.Contains($text)) { Fail $message $run }
}
Assert-Refused $broken 1 'ParseError' "the file with a syntax error was not refused as one (want exit 1 and 'ParseError')"
Assert-Refused $bracketed 1 $rule "the known-bad file named bad[1].ps1 was not refused (want exit 1 and $rule)"
Assert-Refused $excluded 1 $rule "the known-bad file beside a PSScriptAnalyzerSettings.psd1 that excludes its rule was not refused (want exit 1 and $rule)"
Assert-Refused $none 2 'no paths given' "a lint given no paths was not refused (want exit 2 and 'no paths given')"
Assert-Refused $absent 2 'no such file' "a lint given a missing path was not refused (want exit 2 and 'no such file')"
if ($script:failed) { exit 1 }

# Asked of the command rather than of Get-Module -ListAvailable, which can list
# several installed versions: this is the one that loads.
$version = (Get-Command Invoke-ScriptAnalyzer -ErrorAction SilentlyContinue).Version
Write-Host "psscriptanalyzer canary: ok -- bad, syntax-error, bracketed-name and settings-excluded files refused, good file passed, no and missing paths refused (PSScriptAnalyzer $version)"
exit 0

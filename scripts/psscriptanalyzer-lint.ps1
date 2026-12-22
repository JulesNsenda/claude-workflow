# The verdict of ci.yml's psscriptanalyzer job, moved out of the workflow so that
# scripts/tests/psscriptanalyzer-canary.ps1 exercises the same code the real lint
# runs (the bad_utf8 precedent in ci.yml's UTF-8 step).
#
# Usage: pwsh -NoProfile -File scripts/psscriptanalyzer-lint.ps1 <path> [<path>...]
# Exit:  0 no Error or ParseError result (warnings are printed, they never fail),
#        1 at least one Error or ParseError (or the analyzer itself threw),
#        2 not checked: no paths, or a path that is not a file.

# The workflow's `shell: pwsh` wrapper set this for the inline block; `pwsh -File`
# does not. Without it a missing module is reported and then skipped over, leaving
# no results and exit 0.
$ErrorActionPreference = 'Stop'

# A lint of nothing must not pass. Every path is checked before the first is
# linted, so a typo cannot hide behind the files that are still there.
if ($args.Count -eq 0) {
  Write-Host '::error::psscriptanalyzer-lint: no paths given; a lint that checked nothing is not a pass'
  exit 2
}
foreach ($f in $args) {
  if (-not (Test-Path -LiteralPath $f -PathType Leaf)) {
    Write-Host "::error::psscriptanalyzer-lint: no such file: $f"
    exit 2
  }
}

$results = foreach ($f in $args) {
  # Unqualified on purpose: a stub function or module of the same name can then
  # shadow the cmdlet, so this script can be driven without the real analyzer. A
  # module-qualified name would bypass the stub.
  #
  # -Path, escaped: it is a wildcard pattern, so a name such as b[1].ps1 passes
  # the -LiteralPath check above and then matches no file: nothing linted, exit 0.
  # ParseError: it is a severity of its own, and leaving it out of -Severity
  # filters a syntax error away, so a file that cannot run passes.
  # -Settings @{}: without it the analyzer picks up a
  # PSScriptAnalyzerSettings.psd1 found beside the linted file, which can exclude
  # rules (muting this lint) or name a CustomRulePath, whose code then runs.
  Invoke-ScriptAnalyzer -Path ([WildcardPattern]::Escape($f)) -Severity Error, Warning, ParseError -Settings @{}
}
# -Width, because with no terminal attached pwsh can report a buffer width of -1
# and Out-String then renders blank lines (measured on 7.7.1): a red run that does
# not say which rule fired. The canary checks the rule name for this reason too.
if ($results) { $results | Format-Table -AutoSize | Out-String -Width 4096 | Write-Host }
# A ParseError result is not of severity Error, so it is named here too.
if ($results | Where-Object Severity -in 'Error', 'ParseError') { exit 1 }
exit 0

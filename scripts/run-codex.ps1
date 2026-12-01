[CmdletBinding(PositionalBinding = $false)]
param(
    [string]$Mode = "",
    [string]$WorkDir = "",
    [string]$TaskFile = "",
    [string]$SummaryFile = "",
    [string]$TraceFile = "",
    [string]$Sandbox = "",
    [string]$Model = "",
    [string]$ReasoningEffort = "",
    [switch]$ResumeLast,
    [string]$SessionId = "",
    [switch]$SkipGitCheck,
    [switch]$Ephemeral,
    [switch]$Persist,
    [string[]]$Image = @(),
    [Alias("h")]
    [switch]$Help
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

# Codex CLI headless runner for Antigravity (codex-orchestrator skill)
# Compatible with Windows PowerShell 5.1 (powershell.exe) and PowerShell 7+ (pwsh)
# - Pipes UTF-8 (no BOM) task brief via stdin (avoids quoting/encoding corruption)
# - Separates compact final summary (-o) from full trace log (Tier 1 / Tier 2 retrieval)
# - Enforces read-only / workspace-write sandboxes (never danger-full-access)
# - Verifies Git HEAD remained untouched (anti-commit safety invariant)

function Write-Stderr {
    param([string]$Message)
    [Console]::Error.WriteLine($Message)
}

function Show-Usage {
    $usageText = @"
Usage: run-codex.ps1 -Mode <plan|execute|review> -WorkDir <dir> -TaskFile <file> -SummaryFile <file> [options]

Options:
  -Mode <plan|execute|review>              Execution mode (required)
  -WorkDir <dir>                           Workspace root directory (required)
  -TaskFile <file>                         UTF-8 prompt/brief file (required)
  -SummaryFile <file>                      Output path for Codex final message (required)
  -TraceFile <file>                        Output path for full trace log (default: <summary-stem>-trace.log)
  -Sandbox <read-only|workspace-write>     Override mode default sandbox
  -Model <model>                           Override default Codex model
  -ReasoningEffort <level>                 Override model_reasoning_effort (minimal|low|medium|high|xhigh|max)
  -ResumeLast                              Resume most recent persisted session in WorkDir (execute mode)
  -SessionId <id>                          Resume specific session UUID (execute mode)
  -SkipGitCheck                            Pass --skip-git-repo-check (for non-Git directories)
  -Ephemeral                               Force ephemeral session (do not persist)
  -Persist                                 Force persisted session
  -Image <file[]>                          Attach image file(s)
  -Help / -h                               Show this help
"@
    Write-Stderr $usageText
}

function Resolve-FullPath {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$BaseDir
    )
    if ([System.IO.Path]::IsPathRooted($Path)) {
        return [System.IO.Path]::GetFullPath($Path)
    }
    return [System.IO.Path]::GetFullPath((Join-Path $BaseDir $Path))
}

function Format-ProcessArgument {
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Value,
        [switch]$ForCmd
    )
    if ($Value -match '[\r\n\0]') {
        throw "Disallowed control character in process argument."
    }
    if ($Value.Length -eq 0) {
        return '""'
    }
    $needsQuote = if ($ForCmd) {
        $Value -match '[\s"&|<>^()%!,;=]'
    } else {
        $Value -match '[\s"]'
    }
    if (-not $needsQuote) {
        return $Value
    }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('"')
    $backslashes = 0
    for ($i = 0; $i -lt $Value.Length; $i++) {
        $ch = $Value[$i]
        if ($ch -eq '\') {
            $backslashes++
        } elseif ($ch -eq '"') {
            [void]$sb.Append('\', ($backslashes * 2) + 1)
            [void]$sb.Append('"')
            $backslashes = 0
        } elseif ($ForCmd -and $ch -eq '%') {
            if ($backslashes -gt 0) {
                [void]$sb.Append('\', $backslashes)
                $backslashes = 0
            }
            [void]$sb.Append('"^%"')
        } else {
            if ($backslashes -gt 0) {
                [void]$sb.Append('\', $backslashes)
                $backslashes = 0
            }
            [void]$sb.Append($ch)
        }
    }
    if ($backslashes -gt 0) {
        [void]$sb.Append('\', $backslashes * 2)
    }
    [void]$sb.Append('"')
    return $sb.ToString()
}

function Invoke-NativeCapture {
    param(
        [Parameter(Mandatory = $true)][string]$FilePath,
        [Parameter(Mandatory = $true)][string[]]$ArgumentList,
        [string]$WorkingDirectory = "",
        [byte[]]$StdinBytes = $null
    )
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = ($null -ne $StdinBytes)
    $psi.StandardOutputEncoding = $utf8NoBom
    $psi.StandardErrorEncoding = $utf8NoBom
    if (-not [string]::IsNullOrEmpty($WorkingDirectory)) {
        $psi.WorkingDirectory = $WorkingDirectory
    }

    $isCmdShim = ($FilePath -match '\.(cmd|bat)$')
    $escapedArgs = @()
    foreach ($arg in $ArgumentList) {
        if ($isCmdShim) {
            $escapedArgs += (Format-ProcessArgument -Value $arg -ForCmd)
        } else {
            $escapedArgs += (Format-ProcessArgument -Value $arg)
        }
    }
    $joinedArgs = $escapedArgs -join " "

    if ($isCmdShim) {
        $comspec = if ($env:ComSpec) { $env:ComSpec } else { "cmd.exe" }
        $psi.FileName = $comspec
        $quotedTarget = Format-ProcessArgument -Value $FilePath -ForCmd
        if ([string]::IsNullOrEmpty($joinedArgs)) {
            $psi.Arguments = "/d /s /c `"$quotedTarget`""
        } else {
            $psi.Arguments = "/d /s /c `"$quotedTarget $joinedArgs`""
        }
    } else {
        $psi.FileName = $FilePath
        $psi.Arguments = $joinedArgs
    }

    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    [void]$proc.Start()

    $stdoutTask = $proc.StandardOutput.ReadToEndAsync()
    $stderrTask = $proc.StandardError.ReadToEndAsync()

    if ($null -ne $StdinBytes) {
        if ($StdinBytes.Length -gt 0) {
            $proc.StandardInput.BaseStream.Write($StdinBytes, 0, $StdinBytes.Length)
            $proc.StandardInput.BaseStream.Flush()
        }
        $proc.StandardInput.BaseStream.Close()
    }

    $proc.WaitForExit()
    $stdoutText = $stdoutTask.GetAwaiter().GetResult()
    $stderrText = $stderrTask.GetAwaiter().GetResult()
    $code = $proc.ExitCode
    $proc.Dispose()

    return [PSCustomObject]@{
        ExitCode = $code
        StdOut   = $stdoutText
        StdErr   = $stderrText
    }
}

function Get-CodexVersionInfo {
    param([Parameter(Mandatory = $true)][string]$BinaryPath)
    try {
        $res = Invoke-NativeCapture -FilePath $BinaryPath -ArgumentList @("--version")
        $combined = ($res.StdOut + "`n" + $res.StdErr).Trim()
        $firstLine = ($combined -split "`r?`n" | Where-Object { $_.Trim().Length -gt 0 } | Select-Object -First 1)
        if (-not $firstLine) {
            $firstLine = "unknown"
        }
        $sortKey = "000000.000000.000000.0"
        if ($firstLine -match '([0-9]+)\.([0-9]+)\.([0-9]+)(-[A-Za-z0-9.]+)?') {
            $maj = [int]$Matches[1]
            $min = [int]$Matches[2]
            $pat = [int]$Matches[3]
            $preRank = if ($Matches[4]) { "0" } else { "1" }
            $sortKey = ("{0:D6}.{1:D6}.{2:D6}.{3}" -f $maj, $min, $pat, $preRank)
        }
        $extRank = if ($BinaryPath -match '\.exe$' -or $BinaryPath -notmatch '\.(cmd|bat|ps1)$') { "1" } else { "0" }
        return [PSCustomObject]@{
            Version = $firstLine
            SortKey = "$sortKey.$extRank"
        }
    } catch {
        return [PSCustomObject]@{
            Version = "unknown"
            SortKey = "000000.000000.000000.0.0"
        }
    }
}

function Resolve-CodexBinary {
    if (-not [string]::IsNullOrEmpty($env:CODEX_BIN)) {
        if (Test-Path -LiteralPath $env:CODEX_BIN -PathType Leaf) {
            return (Resolve-Path -LiteralPath $env:CODEX_BIN).Path
        }
        Write-Stderr "[CODEX-ORCHESTRATOR] Configured CODEX_BIN does not exist: $($env:CODEX_BIN)"
        exit 127
    }

    $candidates = New-Object System.Collections.Generic.List[string]
    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)

    $addCandidate = {
        param([string]$CandidatePath)
        if ([string]::IsNullOrWhiteSpace($CandidatePath)) { return }
        if ($CandidatePath -match '\.ps1$') { return }
        if (Test-Path -LiteralPath $CandidatePath -PathType Leaf) {
            $full = (Resolve-Path -LiteralPath $CandidatePath).Path
            if ($seen.Add($full)) {
                [void]$candidates.Add($full)
            }
        }
    }

    $cmds = @(Get-Command -Name "codex" -All -ErrorAction SilentlyContinue)
    foreach ($cmd in $cmds) {
        if ($cmd.CommandType -eq "Application" -and $cmd.Source) {
            & $addCandidate $cmd.Source
        }
    }

    $homeDir = if ($env:USERPROFILE) { $env:USERPROFILE } elseif ($env:HOME) { $env:HOME } else { "" }
    if ($homeDir) {
        & $addCandidate (Join-Path $homeDir ".codex\packages\standalone\current\bin\codex.exe")
        & $addCandidate (Join-Path $homeDir ".codex\packages\standalone\current\bin\codex")
        & $addCandidate (Join-Path $homeDir ".local\bin\codex.exe")
        & $addCandidate (Join-Path $homeDir ".local\bin\codex")
    }
    if ($env:LOCALAPPDATA) {
        & $addCandidate (Join-Path $env:LOCALAPPDATA "Programs\codex\codex.exe")
        & $addCandidate (Join-Path $env:LOCALAPPDATA "OpenAI\Codex\codex.exe")
    }
    if ($env:APPDATA) {
        & $addCandidate (Join-Path $env:APPDATA "npm\codex.exe")
        & $addCandidate (Join-Path $env:APPDATA "npm\codex.cmd")
    }
    & $addCandidate "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"
    & $addCandidate "/Applications/Codex.app/Contents/Resources/codex"
    & $addCandidate "/opt/homebrew/bin/codex"
    & $addCandidate "/usr/local/bin/codex"

    $bestBin = ""
    $bestKey = ""
    foreach ($candidate in $candidates) {
        $info = Get-CodexVersionInfo -BinaryPath $candidate
        if ([string]::IsNullOrEmpty($bestBin) -or ([string]::CompareOrdinal($info.SortKey, $bestKey) -gt 0)) {
            $bestBin = $candidate
            $bestKey = $info.SortKey
        }
    }

    if ([string]::IsNullOrEmpty($bestBin)) {
        Write-Stderr "[CODEX-ORCHESTRATOR] Could not locate codex executable in PATH or standard install locations."
        exit 127
    }
    return $bestBin
}

if ($Help) {
    Show-Usage
    exit 0
}

# Validate required arguments
if ([string]::IsNullOrEmpty($Mode) -or [string]::IsNullOrEmpty($WorkDir) -or [string]::IsNullOrEmpty($TaskFile) -or [string]::IsNullOrEmpty($SummaryFile)) {
    Write-Stderr "[CODEX-ORCHESTRATOR] Missing required arguments: -Mode, -WorkDir, -TaskFile, -SummaryFile."
    Show-Usage
    exit 2
}

$defaultSandbox = ""
$ephemeralFlag = 0
switch ($Mode) {
    "plan" {
        $defaultSandbox = "read-only"
        $ephemeralFlag = 1
    }
    "execute" {
        $defaultSandbox = "workspace-write"
        $ephemeralFlag = 0
    }
    "review" {
        $defaultSandbox = "read-only"
        $ephemeralFlag = 1
    }
    default {
        Write-Stderr "[CODEX-ORCHESTRATOR] Invalid -Mode '$Mode'. Must be one of: plan, execute, review."
        exit 2
    }
}

if ([string]::IsNullOrEmpty($Sandbox)) {
    $Sandbox = $defaultSandbox
}

if ($Sandbox -ne "read-only" -and $Sandbox -ne "workspace-write") {
    Write-Stderr "[CODEX-ORCHESTRATOR] Disallowed -Sandbox '$Sandbox'. Only read-only or workspace-write is permitted."
    exit 2
}

if ($Ephemeral -and $Persist) {
    Write-Stderr "[CODEX-ORCHESTRATOR] Cannot combine -Ephemeral and -Persist."
    exit 2
}
if ($Ephemeral) {
    $ephemeralFlag = 1
} elseif ($Persist) {
    $ephemeralFlag = 0
}

if ($ResumeLast -and -not [string]::IsNullOrEmpty($SessionId)) {
    Write-Stderr "[CODEX-ORCHESTRATOR] Cannot combine -ResumeLast and -SessionId."
    exit 2
}

if (($ResumeLast -or -not [string]::IsNullOrEmpty($SessionId)) -and $Mode -ne "execute") {
    Write-Stderr "[CODEX-ORCHESTRATOR] Session resume is only supported in -Mode execute."
    exit 2
}

# Validate identifier-like options against safe character sets
if (-not [string]::IsNullOrEmpty($ReasoningEffort) -and $ReasoningEffort -notmatch '^[A-Za-z0-9_-]+$') {
    Write-Stderr "[CODEX-ORCHESTRATOR] Invalid -ReasoningEffort '$ReasoningEffort'."
    exit 2
}
if (-not [string]::IsNullOrEmpty($Model) -and $Model -notmatch '^[A-Za-z0-9._:/-]+$') {
    Write-Stderr "[CODEX-ORCHESTRATOR] Invalid -Model '$Model'."
    exit 2
}
if (-not [string]::IsNullOrEmpty($SessionId) -and $SessionId -notmatch '^[A-Za-z0-9._-]+$') {
    Write-Stderr "[CODEX-ORCHESTRATOR] Invalid -SessionId '$SessionId'."
    exit 2
}

$callerDir = (Get-Location).Path

$WorkDir = Resolve-FullPath -Path $WorkDir -BaseDir $callerDir
if (-not (Test-Path -LiteralPath $WorkDir -PathType Container)) {
    Write-Stderr "[CODEX-ORCHESTRATOR] Work directory does not exist: $WorkDir"
    exit 2
}

$TaskFile = Resolve-FullPath -Path $TaskFile -BaseDir $callerDir
if (-not (Test-Path -LiteralPath $TaskFile -PathType Leaf)) {
    Write-Stderr "[CODEX-ORCHESTRATOR] Task file missing: $TaskFile"
    exit 2
}
$taskItem = Get-Item -LiteralPath $TaskFile
if ($taskItem.Length -le 0) {
    Write-Stderr "[CODEX-ORCHESTRATOR] Task file is empty: $TaskFile"
    exit 2
}

$SummaryFile = Resolve-FullPath -Path $SummaryFile -BaseDir $callerDir

# Derive default trace log path beside normalized summary file
if ([string]::IsNullOrEmpty($TraceFile)) {
    if ($SummaryFile.EndsWith("-summary.md", [System.StringComparison]::OrdinalIgnoreCase)) {
        $TraceFile = $SummaryFile.Substring(0, $SummaryFile.Length - "-summary.md".Length) + "-trace.log"
    } elseif ($SummaryFile.EndsWith(".md", [System.StringComparison]::OrdinalIgnoreCase)) {
        $TraceFile = $SummaryFile.Substring(0, $SummaryFile.Length - ".md".Length) + "-trace.log"
    } else {
        $TraceFile = "$SummaryFile.trace.log"
    }
} else {
    $TraceFile = Resolve-FullPath -Path $TraceFile -BaseDir $callerDir
}

$normImages = New-Object System.Collections.Generic.List[string]
foreach ($img in $Image) {
    if (-not [string]::IsNullOrEmpty($img)) {
        [void]$normImages.Add((Resolve-FullPath -Path $img -BaseDir $callerDir))
    }
}

$codexBin = Resolve-CodexBinary
$codexVersion = (Get-CodexVersionInfo -BinaryPath $codexBin).Version

$summaryParent = Split-Path -Path $SummaryFile -Parent
$traceParent = Split-Path -Path $TraceFile -Parent
if ($summaryParent -and -not (Test-Path -LiteralPath $summaryParent)) {
    [void](New-Item -ItemType Directory -Path $summaryParent -Force)
}
if ($traceParent -and -not (Test-Path -LiteralPath $traceParent)) {
    [void](New-Item -ItemType Directory -Path $traceParent -Force)
}
if (Test-Path -LiteralPath $SummaryFile) {
    Remove-Item -LiteralPath $SummaryFile -Force
}
if (Test-Path -LiteralPath $TraceFile) {
    Remove-Item -LiteralPath $TraceFile -Force
}

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

# Detect Git repository, guard .codex-tasks/ in info/exclude, and record baseline HEAD
$isGitRepo = $false
$headBefore = "NOT_GIT"
$gitCmd = Get-Command -Name "git" -ErrorAction SilentlyContinue
if ($null -ne $gitCmd) {
    $gitCheck = Invoke-NativeCapture -FilePath $gitCmd.Source -ArgumentList @("-C", $WorkDir, "rev-parse", "--is-inside-work-tree")
    if ($gitCheck.ExitCode -eq 0 -and $gitCheck.StdOut.Trim() -eq "true") {
        $isGitRepo = $true
        $commonRes = Invoke-NativeCapture -FilePath $gitCmd.Source -ArgumentList @("-C", $WorkDir, "rev-parse", "--git-common-dir")
        $gitCommonDir = $commonRes.StdOut.Trim()
        if (-not [string]::IsNullOrEmpty($gitCommonDir)) {
            if (-not [System.IO.Path]::IsPathRooted($gitCommonDir)) {
                $gitCommonDir = Join-Path $WorkDir $gitCommonDir
            }
            $excludeDir = Join-Path $gitCommonDir "info"
            $excludeFile = Join-Path $excludeDir "exclude"
            if (-not (Test-Path -LiteralPath $excludeDir -PathType Container)) {
                [void](New-Item -ItemType Directory -Path $excludeDir -Force)
            }
            if (-not (Test-Path -LiteralPath $excludeFile -PathType Leaf)) {
                [System.IO.File]::WriteAllText($excludeFile, "", $utf8NoBom)
            }
            $existingLines = [System.IO.File]::ReadAllLines($excludeFile, $utf8NoBom)
            $hasEntry = $false
            foreach ($line in $existingLines) {
                if ($line -eq ".codex-tasks/") {
                    $hasEntry = $true
                    break
                }
            }
            if (-not $hasEntry) {
                [System.IO.File]::AppendAllText($excludeFile, "`n# Antigravity codex-orchestrator task artifacts`n.codex-tasks/`n", $utf8NoBom)
            }
        }
        $headRes = Invoke-NativeCapture -FilePath $gitCmd.Source -ArgumentList @("-C", $WorkDir, "rev-parse", "--verify", "HEAD")
        $headBefore = if ($headRes.ExitCode -eq 0) { $headRes.StdOut.Trim() } else { "NO_COMMITS" }
    }
}

if (-not $isGitRepo -and -not $SkipGitCheck) {
    Write-Stderr "[CODEX-ORCHESTRATOR] '$WorkDir' is not a Git repo. Pass -SkipGitCheck to run anyway."
    exit 2
}

# Build codex exec argument list (parent exec flags precede subcommand when resuming)
$codexArgs = New-Object System.Collections.Generic.List[string]
[void]$codexArgs.Add("exec")
[void]$codexArgs.Add("-C")
[void]$codexArgs.Add($WorkDir)
[void]$codexArgs.Add("--sandbox")
[void]$codexArgs.Add($Sandbox)
[void]$codexArgs.Add("--color")
[void]$codexArgs.Add("never")

$isResume = ($ResumeLast -or -not [string]::IsNullOrEmpty($SessionId))
if ($isResume) {
    [void]$codexArgs.Add("resume")
    if ($ResumeLast) {
        [void]$codexArgs.Add("--last")
    }
}

if ($SkipGitCheck) {
    [void]$codexArgs.Add("--skip-git-repo-check")
}
if ($ephemeralFlag -eq 1) {
    [void]$codexArgs.Add("--ephemeral")
}
if (-not [string]::IsNullOrEmpty($Model)) {
    [void]$codexArgs.Add("-m")
    [void]$codexArgs.Add($Model)
}
if (-not [string]::IsNullOrEmpty($ReasoningEffort)) {
    [void]$codexArgs.Add("-c")
    if ($codexBin -match '\.(cmd|bat)$') {
        [void]$codexArgs.Add("model_reasoning_effort=$ReasoningEffort")
    } else {
        [void]$codexArgs.Add("model_reasoning_effort=`"$ReasoningEffort`"")
    }
}
foreach ($img in $normImages) {
    [void]$codexArgs.Add("-i")
    [void]$codexArgs.Add($img)
}
[void]$codexArgs.Add("-o")
[void]$codexArgs.Add($SummaryFile)
if ($isResume -and -not [string]::IsNullOrEmpty($SessionId)) {
    [void]$codexArgs.Add($SessionId)
}
[void]$codexArgs.Add("-")

# Read UTF-8 task brief as raw bytes (stripping leading UTF-8 BOM if present)
$rawBytes = [System.IO.File]::ReadAllBytes($TaskFile)
if ($rawBytes.Length -ge 3 -and $rawBytes[0] -eq 0xEF -and $rawBytes[1] -eq 0xBB -and $rawBytes[2] -eq 0xBF) {
    $trimmed = New-Object byte[] ($rawBytes.Length - 3)
    [System.Array]::Copy($rawBytes, 3, $trimmed, 0, $trimmed.Length)
    $rawBytes = $trimmed
}

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$runRes = Invoke-NativeCapture -FilePath $codexBin -ArgumentList $codexArgs.ToArray() -WorkingDirectory $WorkDir -StdinBytes $rawBytes
$sw.Stop()
$exitCode = $runRes.ExitCode
$elapsed = [int][Math]::Floor($sw.Elapsed.TotalSeconds)

# Save full trace log (stdout + stderr) silently to disk
$traceCombined = ""
if (-not [string]::IsNullOrEmpty($runRes.StdOut) -and -not [string]::IsNullOrEmpty($runRes.StdErr)) {
    $sep = if ($runRes.StdOut.EndsWith("`n")) { "" } else { "`n" }
    $traceCombined = $runRes.StdOut + $sep + $runRes.StdErr
} elseif (-not [string]::IsNullOrEmpty($runRes.StdOut)) {
    $traceCombined = $runRes.StdOut
} else {
    $traceCombined = $runRes.StdErr
}
[System.IO.File]::WriteAllText($TraceFile, $traceCombined, $utf8NoBom)

# Extract session id if printed by codex header (e.g. "session id: <uuid>")
$capturedSessionId = "n/a"
$traceLinesArr = [System.IO.File]::ReadAllLines($TraceFile, $utf8NoBom)
foreach ($line in $traceLinesArr) {
    if ($line -match '^session id:\s*(.+)$') {
        $capturedSessionId = $Matches[1].Trim()
        break
    }
}

# Compute summary & trace stats
$summaryExists = 0
$summaryLines = 0
$summaryBytes = 0
if (Test-Path -LiteralPath $SummaryFile -PathType Leaf) {
    $sInfo = Get-Item -LiteralPath $SummaryFile
    if ($sInfo.Length -gt 0) {
        $summaryExists = 1
        $summaryBytes = $sInfo.Length
        $summaryLines = ([System.IO.File]::ReadAllLines($SummaryFile, $utf8NoBom)).Length
    }
}

$traceLines = $traceLinesArr.Length
$traceBytes = (Get-Item -LiteralPath $TraceFile).Length

# Verify Git HEAD invariant & changed file count
$gitHeadUnchanged = "n/a"
$gitCommitViolation = "false"
$gitChangedFiles = "n/a"
$headAfter = "NOT_GIT"
if ($isGitRepo -and $null -ne $gitCmd) {
    $headAfterRes = Invoke-NativeCapture -FilePath $gitCmd.Source -ArgumentList @("-C", $WorkDir, "rev-parse", "--verify", "HEAD")
    $headAfter = if ($headAfterRes.ExitCode -eq 0) { $headAfterRes.StdOut.Trim() } else { "NO_COMMITS" }
    if ($headBefore -eq $headAfter) {
        $gitHeadUnchanged = "true"
    } else {
        $gitHeadUnchanged = "false"
        $gitCommitViolation = "true"
    }
    $porcelainRes = Invoke-NativeCapture -FilePath $gitCmd.Source -ArgumentList @("-C", $WorkDir, "status", "--porcelain")
    $changedEntries = @($porcelainRes.StdOut -split "`r?`n" | Where-Object { $_.Length -gt 0 })
    $gitChangedFiles = [string]$changedEntries.Count
}

$modelLabel = if ([string]::IsNullOrEmpty($Model)) { "(default)" } else { $Model }
$effortLabel = if ([string]::IsNullOrEmpty($ReasoningEffort)) { "(default)" } else { $ReasoningEffort }

# Emit compact status block ONLY (protect main agent's context window)
Write-Output "[CODEX-ORCHESTRATOR]"
if ($gitCommitViolation -eq "true") {
    Write-Output "STATUS=GIT_COMMIT_VIOLATION (exit=${exitCode}, elapsed=${elapsed}s)"
} elseif ($exitCode -eq 0 -and $summaryExists -eq 1) {
    Write-Output "STATUS=OK (exit=0, elapsed=${elapsed}s)"
} elseif ($exitCode -eq 0 -and $summaryExists -eq 0) {
    Write-Output "STATUS=MISSING_SUMMARY (exit=0, elapsed=${elapsed}s)"
} else {
    Write-Output "STATUS=FAILED (exit=${exitCode}, elapsed=${elapsed}s)"
}
Write-Output "MODE=${Mode} | SANDBOX=${Sandbox} | EPHEMERAL=${ephemeralFlag} | MODEL=${modelLabel} | EFFORT=${effortLabel}"
Write-Output "CODEX=${codexVersion} (${codexBin})"
Write-Output "SESSION_ID=${capturedSessionId}"
Write-Output "SUMMARY_FILE=${SummaryFile} (exists=${summaryExists}, lines=${summaryLines}, bytes=${summaryBytes})"
Write-Output "TRACE_FILE=${TraceFile} (lines=${traceLines}, bytes=${traceBytes})"
Write-Output "GIT_HEAD_UNCHANGED=${gitHeadUnchanged} | GIT_COMMIT_VIOLATION=${gitCommitViolation} | GIT_CHANGED_FILES=${gitChangedFiles}"

if ($gitCommitViolation -eq "true") {
    Write-Stderr "[CODEX-ORCHESTRATOR] ALERT: Git HEAD changed from ${headBefore} to ${headAfter}! Sub-agent violated no-commit rule."
    exit 3
}

if ($exitCode -ne 0 -or $summaryExists -eq 0) {
    Write-Stderr "[CODEX-ORCHESTRATOR] Tail of trace log (${TraceFile}):"
    $tailStart = [Math]::Max(0, $traceLinesArr.Length - 40)
    for ($i = $tailStart; $i -lt $traceLinesArr.Length; $i++) {
        Write-Stderr $traceLinesArr[$i]
    }
    if ($exitCode -ne 0) {
        exit $exitCode
    }
    exit 1
}

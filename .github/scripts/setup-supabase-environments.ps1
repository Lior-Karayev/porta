<#
.SYNOPSIS
  Interactive, rerunnable setup of Porta's Supabase deployment credentials in GitHub (D-77, PR #122).

.DESCRIPTION
  Lior runs this once by hand. It configures the two GitHub environments used by
  .github/workflows/supabase-deploy.yml and stores their secrets there, and nowhere else:

    supabase-plan        mode=plan    secret SUPABASE_DB_URL (read-only role porta_plan)
                                      variable SUPABASE_PROJECT_REF
                                      no reviewer, no admin bypass; branch main only
    supabase-production  mode=deploy  secrets SUPABASE_DB_URL (postgres), SUPABASE_ACCESS_TOKEN,
                                      BACKUP_PASSPHRASE; variable SUPABASE_PROJECT_REF
                                      required reviewer Lior; no admin bypass; branch main only

  Safety rules this script follows:
  - Secret input is masked (Read-Host -AsSecureString) and goes to GitHub through the standard
    input of `gh secret set`, never on a command line, in a file, a log or the console.
  - Existing secrets are never overwritten unless their names are passed with -Replace.
  - Nothing is stored on this machine. Windows Credential Manager is not used: every Porta
    agent runs as this Windows user and could read it, and no local tool needs these values.
  - The read-only database password is generated here and only its SCRAM-SHA-256 verifier
    (a salted hash) is shown, for the SQL you run in the Supabase SQL editor.
  - It does not read or change any other Supabase credential on this machine (for example
    the user-level Claude Code configuration).

.PARAMETER Replace
  Secret names to overwrite, for example -Replace SUPABASE_DB_URL. Applies to both
  environments. Default: keep every existing secret.

.PARAMETER PreventSelfReview
  Set prevent_self_review on supabase-production to $true or $false. Default: keep the current
  value of the environment (false when it does not exist yet), so a rerun never undoes a setting
  Lior changed later (PR122-F26). It is on today (Lior, 22 Dec 2026); turning it off is a reserved
  change (PR120-R2-02): with Lior as the only reviewer, a deploy run dispatched from his account
  can never be approved while it is on.

.PARAMETER WaitTimer
  Minutes a deployment to supabase-production waits before it may run (0 to 43200). Default: keep
  the current value. Like -PreventSelfReview it applies to supabase-production only; supabase-plan
  keeps whatever it has.

.PARAMETER DryRun
  Read the current state from GitHub and walk through every prompt, but write nothing.

.PARAMETER TestAnswersFile
  Validation only: a JSON file with dummy answers instead of prompts. Allowed only with a
  -GhPath test double: the script refuses it when -GhPath resolves to the real GitHub CLI (a
  command named gh, or the same file as gh on the PATH), so it can never write real secrets. A
  test double therefore must not be named gh.

.PARAMETER GhPath
  The GitHub CLI to call. Default: gh. Validation uses a test double here.

.EXAMPLE
  powershell -NoProfile -ExecutionPolicy Bypass -File .github\scripts\setup-supabase-environments.ps1
#>
[CmdletBinding()]
param(
    [string]$Repo = 'Lior-Karayev/porta',
    [string[]]$Replace = @(),
    [Nullable[bool]]$PreventSelfReview = $null,
    [ValidateRange(0, 43200)][Nullable[int]]$WaitTimer = $null,
    [switch]$DryRun,
    [string]$TestAnswersFile,
    [string]$GhPath = 'gh'
)

Set-StrictMode -Version 2.0
$ErrorActionPreference = 'Stop'

$PlanEnv = 'supabase-plan'
$ProdEnv = 'supabase-production'
$Owner = $Repo.Split('/')[0]

# ---------------------------------------------------------------- answers (test mode only)

$script:TestAnswers = $null
if ($TestAnswersFile) {
    $ghCmd = Get-Command $GhPath -ErrorAction SilentlyContinue
    if (-not $ghCmd) { throw "-GhPath '$GhPath' was not found." }
    $realGh = Get-Command gh -ErrorAction SilentlyContinue
    $isRealGh = ([IO.Path]::GetFileNameWithoutExtension($ghCmd.Source) -ieq 'gh') -or ($realGh -and $ghCmd.Source -ieq $realGh.Source)
    if ($isRealGh) { throw '-TestAnswersFile never runs against the real GitHub CLI: pass a test double with -GhPath.' }
    $script:TestAnswers = Get-Content -Raw -LiteralPath $TestAnswersFile | ConvertFrom-Json
} elseif ([Console]::IsInputRedirected) {
    throw 'Run this script interactively in a terminal (input is redirected).'
}

function Get-TestAnswer([string]$Key) {
    $p = $script:TestAnswers.PSObject.Properties[$Key]
    if (-not $p) { throw "Test answers have no '$Key'." }
    return [string]$p.Value
}

# ---------------------------------------------------------------- GitHub CLI helpers

# Runs the GitHub CLI. -InputBytes go to its standard input, so a secret never appears on a
# command line (visible to other processes) or in PowerShell history. Output is returned, not printed.
function Invoke-Gh([string[]]$Arguments, [byte[]]$InputBytes = $null, [switch]$AllowFailure) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $GhPath
    $psi.Arguments = ($Arguments | ForEach-Object { if ($_ -match '[\s"]') { '"' + ($_ -replace '"', '\"') + '"' } else { $_ } }) -join ' '
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $p = [Diagnostics.Process]::Start($psi)
    $errTask = $p.StandardError.ReadToEndAsync()
    if ($InputBytes) { $p.StandardInput.BaseStream.Write($InputBytes, 0, $InputBytes.Length) }
    $p.StandardInput.Close()
    $out = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit()
    if ($p.ExitCode -ne 0 -and -not $AllowFailure) {
        throw "gh $($Arguments[0]) $($Arguments[1]) failed ($($p.ExitCode)): $($errTask.Result.Trim())"
    }
    return [pscustomobject]@{ ExitCode = $p.ExitCode; Out = $out; Err = $errTask.Result }
}

function Get-Json([string[]]$Arguments) {
    $r = Invoke-Gh $Arguments
    if (-not $r.Out.Trim()) { return $null }
    return $r.Out | ConvertFrom-Json
}

# Only HTTP 404 means the environment does not exist. Any other failure (network, rate limit,
# permissions) stops the script: treating it as "missing" would make existing secrets look absent.
function Get-Environment([string]$Name) {
    $r = Invoke-Gh @('api', "repos/$Repo/environments/$Name") -AllowFailure
    if ($r.ExitCode -ne 0) {
        if ($r.Err -match 'HTTP 404' -or $r.Out -match '"status"\s*:\s*"?404') { return $null }
        throw "Cannot read environment ${Name} ($($r.ExitCode)): $($r.Err.Trim())"
    }
    return $r.Out | ConvertFrom-Json
}

function Get-SecretNames([string]$EnvName) {
    if (-not (Get-Environment $EnvName)) { return @() }
    $list = Get-Json @('secret', 'list', '--env', $EnvName, '--repo', $Repo, '--json', 'name')
    return @($list | ForEach-Object { $_.name })
}

function Get-VariableValue([string]$EnvName, [string]$Name) {
    if (-not (Get-Environment $EnvName)) { return $null }
    $list = Get-Json @('variable', 'list', '--env', $EnvName, '--repo', $Repo, '--json', 'name,value')
    $v = @($list | Where-Object { $_.name -eq $Name })
    if ($v.Count) { return [string]$v[0].value } else { return $null }
}

function Set-Secret([string]$EnvName, [string]$Name, [string]$Value) {
    $bytes = (New-Object Text.UTF8Encoding $false).GetBytes($Value)
    if ($DryRun) { Write-Host "  [dry run] would store secret $Name in $EnvName ($($bytes.Length) bytes)"; return }
    try { Invoke-Gh @('secret', 'set', $Name, '--env', $EnvName, '--repo', $Repo) -InputBytes $bytes | Out-Null }
    finally { [Array]::Clear($bytes, 0, $bytes.Length) }
    Write-Host "  stored secret $Name in $EnvName"
}

function Set-Variable2([string]$EnvName, [string]$Name, [string]$Value) {
    if ($DryRun) { Write-Host "  [dry run] would set variable $Name=$Value in $EnvName"; return }
    Invoke-Gh @('variable', 'set', $Name, '--env', $EnvName, '--repo', $Repo, '--body', $Value) | Out-Null
    Write-Host "  set variable $Name in $EnvName"
}

# ---------------------------------------------------------------- input helpers

function ConvertFrom-Secure([Security.SecureString]$s) {
    $b = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
    try { return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($b) }
    finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b) }
}

# Masked prompt. -Confirm asks twice. Values are never echoed.
function Read-Secret([string]$Key, [string]$Prompt, [int]$MinLength = 1, [string]$Pattern = '', [switch]$Confirm) {
    while ($true) {
        if ($script:TestAnswers) { $v = Get-TestAnswer $Key; $v2 = $v }
        else {
            $v = ConvertFrom-Secure (Read-Host -AsSecureString $Prompt)
            $v2 = if ($Confirm) { ConvertFrom-Secure (Read-Host -AsSecureString '  Again, to confirm') } else { $v }
        }
        if ($v -ne $v2) { Write-Host '  The two entries differ. Try again.' -ForegroundColor Yellow; continue }
        if ($v.Length -lt $MinLength) { Write-Host "  Too short (at least $MinLength characters)." -ForegroundColor Yellow }
        elseif ($Pattern -and $v -notmatch $Pattern) { Write-Host '  That does not look right (format check failed).' -ForegroundColor Yellow }
        else { return $v }
        if ($script:TestAnswers) { throw "Test answer '$Key' is invalid." }
    }
}

function Read-Plain([string]$Key, [string]$Prompt, [string]$Pattern, [string]$Hint) {
    while ($true) {
        $v = if ($script:TestAnswers) { Get-TestAnswer $Key } else { (Read-Host $Prompt).Trim() }
        if ($v -match $Pattern) { return $v }
        Write-Host "  $Hint" -ForegroundColor Yellow
        if ($script:TestAnswers) { throw "Test answer '$Key' is invalid." }
    }
}

function Read-YesNo([string]$Key, [string]$Prompt, [bool]$Default) {
    if ($script:TestAnswers) { return (Get-TestAnswer $Key) -eq 'y' }
    $suffix = if ($Default) { '[Y/n]' } else { '[y/N]' }
    $a = (Read-Host "$Prompt $suffix").Trim().ToLowerInvariant()
    if (-not $a) { return $Default }
    return $a -in @('y', 'yes')
}

function New-RandomString([int]$Length) {
    $alphabet = 'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789'
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $buf = New-Object byte[] 1
    $sb = New-Object Text.StringBuilder
    while ($sb.Length -lt $Length) {
        $rng.GetBytes($buf)
        # Rejection sampling keeps every character equally likely (57 * 4 = 228 < 256).
        if ($buf[0] -lt 228) { [void]$sb.Append($alphabet[$buf[0] % 57]) }
    }
    return $sb.ToString()
}

# PostgreSQL SCRAM-SHA-256 verifier (RFC 5802/7677, the format of pg_authid.rolpassword).
# The role's password can be set from it without the password itself reaching the database
# or the SQL editor.
function New-ScramVerifier([string]$Password, [int]$Iterations = 4096, [byte[]]$Salt = $null) {
    # A fixed -Salt is only for checking this function against the RFC 7677 test vector.
    $salt = $Salt
    if (-not $salt) { $salt = New-Object byte[] 16; [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($salt) }
    $kdf = [Security.Cryptography.Rfc2898DeriveBytes]::new([Text.Encoding]::UTF8.GetBytes($Password), $salt, $Iterations, [Security.Cryptography.HashAlgorithmName]::SHA256)
    $salted = $kdf.GetBytes(32)
    $hmac = [Security.Cryptography.HMACSHA256]::new($salted)
    $clientKey = $hmac.ComputeHash([Text.Encoding]::ASCII.GetBytes('Client Key'))
    $serverKey = $hmac.ComputeHash([Text.Encoding]::ASCII.GetBytes('Server Key'))
    $storedKey = [Security.Cryptography.SHA256]::Create().ComputeHash($clientKey)
    return 'SCRAM-SHA-256$' + $Iterations + ':' + [Convert]::ToBase64String($salt) + '$' +
        [Convert]::ToBase64String($storedKey) + ':' + [Convert]::ToBase64String($serverKey)
}

function New-PoolerUrl([string]$User, [string]$Password, [string]$PoolerHost) {
    # Session pooler (port 5432): IPv4 for GitHub runners, and it supports migrations and dumps.
    return 'postgresql://' + [Uri]::EscapeDataString($User) + ':' + [Uri]::EscapeDataString($Password) +
        '@' + $PoolerHost + ':5432/postgres?sslmode=require'
}

function Test-Wanted([string]$EnvName, [string]$Name, [string[]]$Existing) {
    if ($Existing -contains $Name -and $Replace -notcontains $Name) {
        Write-Host "  $EnvName / $Name exists: kept (pass -Replace $Name to overwrite)"
        return $false
    }
    return $true
}

# ---------------------------------------------------------------- 0. preconditions

Write-Host "Porta: Supabase deployment environments for $Repo" -ForegroundColor Cyan
if ($DryRun) { Write-Host 'DRY RUN: nothing will be written.' -ForegroundColor Yellow }

$login = (Invoke-Gh @('api', 'user', '--jq', '.login')).Out.Trim()
$userId = [int64](Invoke-Gh @('api', 'user', '--jq', '.id')).Out.Trim()
$perm = (Invoke-Gh @('api', "repos/$Repo", '--jq', '.permissions.admin')).Out.Trim()
if ($login -ne $Owner -or $perm -ne 'true') { throw "gh is logged in as '$login' (admin: $perm). Log in as $Owner first: gh auth login" }
Write-Host "GitHub CLI: $login (admin)"

# ---------------------------------------------------------------- 1. current state (names only)

Write-Host "`n1. Current state (names only; values are never read)" -ForegroundColor Cyan
$state = @{}
foreach ($e in @($PlanEnv, $ProdEnv)) {
    $envObj = Get-Environment $e
    $names = @(Get-SecretNames $e)
    $ref = Get-VariableValue $e 'SUPABASE_PROJECT_REF'
    $state[$e] = @{ Exists = [bool]$envObj; Env = $envObj; Secrets = $names; Ref = $ref }
    $s = if ($names.Count) { $names -join ', ' } else { 'none' }
    Write-Host ("  {0}: {1}; secrets: {2}; SUPABASE_PROJECT_REF: {3}" -f $e, $(if ($envObj) { 'exists' } else { 'missing' }), $s, $(if ($ref) { $ref } else { 'unset' }))
}
$repoSecrets = @((Get-Json @('secret', 'list', '--repo', $Repo, '--json', 'name')) | ForEach-Object { $_.name })
$stray = @($repoSecrets | Where-Object { $_ -match 'SUPABASE|BACKUP' })
if ($stray.Count) {
    Write-Host "  WARNING: repository-level secrets $($stray -join ', ') are visible to every workflow. Move them into the environments and delete them in Settings > Secrets." -ForegroundColor Yellow
}

# ---------------------------------------------------------------- 2. environments

# The body of the environment PUT. A rerun keeps what is configured already (wait timer, prevent_self_review,
# the reviewers of supabase-production) unless a parameter changes it, so it never silently undoes later
# hardening (PR122-F26). The plan environment never has a reviewer (ENV-1). Admin bypass is always off.
function Get-EnvironmentBody($Cur, [bool]$Reviewer, [int64]$UserId, $PreventSelfReview, $WaitTimer) {
    $wait = 0; $prevent = $false; $kept = @()
    if ($Cur -and $Cur.PSObject.Properties['protection_rules']) {
        foreach ($rule in @($Cur.protection_rules)) {
            if ($rule.type -eq 'wait_timer' -and $rule.PSObject.Properties['wait_timer']) { $wait = [int]$rule.wait_timer }
            if ($rule.type -eq 'required_reviewers') {
                if ($rule.PSObject.Properties['prevent_self_review']) { $prevent = [bool]$rule.prevent_self_review }
                if ($rule.PSObject.Properties['reviewers']) {
                    foreach ($r in @($rule.reviewers)) { if ($r.reviewer) { $kept += @{ type = [string]$r.type; id = [int64]$r.reviewer.id } } }
                }
            }
        }
    }
    if ($null -ne $WaitTimer) { $wait = [int]$WaitTimer }
    if ($null -ne $PreventSelfReview) { $prevent = [bool]$PreventSelfReview }
    $body = @{ wait_timer = $wait; prevent_self_review = $prevent; can_admins_bypass = $false
        deployment_branch_policy = @{ protected_branches = $false; custom_branch_policies = $true } }
    if (-not $Reviewer) { $body.reviewers = @() }
    elseif ($kept.Count) { $body.reviewers = $kept }
    else { $body.reviewers = @(@{ type = 'User'; id = $UserId }) }
    return $body
}

function Set-EnvironmentConfig([string]$Name, [bool]$Reviewer) {
    $cur = $state[$Name].Env
    $want = if ($Reviewer) { "required reviewer $Owner (or the reviewers already set), no admin bypass, branch main only" } else { 'no reviewer, no admin bypass, branch main only' }
    Write-Host "  ${Name}: want $want"
    # Every Porta bot acts through the owner's admin login, so admin bypass is off for both environments.
    # -PreventSelfReview and -WaitTimer are about the deploy gate: supabase-production (the one with a reviewer) only.
    $psr = if ($Reviewer) { $PreventSelfReview } else { $null }
    $wait = if ($Reviewer) { $WaitTimer } else { $null }
    $body = Get-EnvironmentBody $cur $Reviewer $userId $psr $wait
    Write-Host ("  {0}: wait_timer {1}, prevent_self_review {2}, reviewer ids {3}" -f $Name, $body.wait_timer, $body.prevent_self_review, ((@($body.reviewers) | ForEach-Object { $_.id }) -join ', '))
    $json = $body | ConvertTo-Json -Depth 5 -Compress
    if ($DryRun) { Write-Host "  [dry run] would PUT environments/$Name $json" }
    else { Invoke-Gh @('api', '-X', 'PUT', "repos/$Repo/environments/$Name", '--input', '-') -InputBytes ([Text.Encoding]::UTF8.GetBytes($json)) | Out-Null }

    $policies = @()
    if ($cur -or -not $DryRun) {
        $r = Invoke-Gh @('api', "repos/$Repo/environments/$Name/deployment-branch-policies") -AllowFailure
        if ($r.ExitCode -eq 0) { $policies = @(($r.Out | ConvertFrom-Json).branch_policies) }
        elseif ($r.Err -notmatch 'HTTP 404') { throw "Cannot read the deployment branch policies of ${Name} ($($r.ExitCode)): $($r.Err.Trim())" }
    }
    if (-not ($policies | Where-Object { $_.name -eq 'main' -and $_.type -eq 'branch' })) {
        if ($DryRun) { Write-Host "  [dry run] would allow only branch main on $Name" }
        else { Invoke-Gh @('api', '-X', 'POST', "repos/$Repo/environments/$Name/deployment-branch-policies", '-f', 'name=main', '-f', 'type=branch') | Out-Null }
    }
    foreach ($p in @($policies | Where-Object { -not ($_.name -eq 'main' -and $_.type -eq 'branch') })) {
        if (Read-YesNo "remove-policy-$Name-$($p.name)" "  ${Name} also allows $($p.type) '$($p.name)'. Remove it (only main may deploy)?" $true) {
            if ($DryRun) { Write-Host "  [dry run] would remove $($p.type) '$($p.name)'" }
            else { Invoke-Gh @('api', '-X', 'DELETE', "repos/$Repo/environments/$Name/deployment-branch-policies/$($p.id)") | Out-Null }
        }
    }
    Write-Host "  ${Name}: configured"
}

Write-Host "`n2. Environments (ENV-1: plan and deploy separated; ENV-2: branch main only)" -ForegroundColor Cyan
Set-EnvironmentConfig $PlanEnv $false
Set-EnvironmentConfig $ProdEnv $true

# ---------------------------------------------------------------- 3. project reference and pooler host

Write-Host "`n3. Supabase project (not secret)" -ForegroundColor Cyan
$ref = $state[$ProdEnv].Ref
if (-not $ref) { $ref = $state[$PlanEnv].Ref }
if ($ref) { Write-Host "  SUPABASE_PROJECT_REF: $ref (from the environment variable)" }
else {
    Write-Host '  Dashboard of the Porta project (dedicated account) > Project Settings > General > Project ID.'
    $ref = Read-Plain 'project_ref' '  Project reference (20 lowercase letters)' '^[a-z]{20}$' 'Expected 20 lowercase letters.'
}
foreach ($e in @($PlanEnv, $ProdEnv)) { if ($state[$e].Ref -ne $ref) { Set-Variable2 $e 'SUPABASE_PROJECT_REF' $ref } }

$needProdUrl = Test-Wanted $ProdEnv 'SUPABASE_DB_URL' $state[$ProdEnv].Secrets
$needPlanUrl = Test-Wanted $PlanEnv 'SUPABASE_DB_URL' $state[$PlanEnv].Secrets
$poolerHost = $null
if ($needProdUrl -or $needPlanUrl) {
    Write-Host '  Dashboard > Connect (top bar) > Connection string > Method: Session pooler. Copy only the host,'
    Write-Host '  for example aws-0-eu-central-1.pooler.supabase.com (not db.<ref>.supabase.co: IPv6 only; not port 6543).'
    $poolerHost = Read-Plain 'pooler_host' '  Session pooler host' '^[a-z0-9-]+\.pooler\.supabase\.com$' 'Expected <something>.pooler.supabase.com (the session pooler host).'
}

# ---------------------------------------------------------------- 4. production secrets

Write-Host "`n4. $ProdEnv secrets (deploy mode; used only after your approval of each run)" -ForegroundColor Cyan

if (Test-Wanted $ProdEnv 'SUPABASE_ACCESS_TOKEN' $state[$ProdEnv].Secrets) {
    Write-Host '  Personal access token of the dedicated Porta Supabase account: supabase.com > Account > Access Tokens.'
    $v = Read-Secret 'access_token' '  SUPABASE_ACCESS_TOKEN (input hidden)' 40 '^sbp_[A-Za-z0-9_]+$'
    Set-Secret $ProdEnv 'SUPABASE_ACCESS_TOKEN' $v; $v = $null
}

if ($needProdUrl) {
    Write-Host '  Database password of the Porta project: Project Settings > Database > Reset database password'
    Write-Host '  (use a new, unique password; keep it in your password manager).'
    $pw = Read-Secret 'db_password' '  Database password for role postgres (input hidden)' 16 '' -Confirm
    $url = New-PoolerUrl "postgres.$ref" $pw $poolerHost
    Set-Secret $ProdEnv 'SUPABASE_DB_URL' $url; $pw = $null; $url = $null
}

if (Test-Wanted $ProdEnv 'BACKUP_PASSPHRASE' $state[$ProdEnv].Secrets) {
    Write-Host '  BACKUP_PASSPHRASE encrypts the pre-deploy backups. The repository is public, so the encrypted'
    Write-Host '  backup artifacts are downloadable by any GitHub user for 30 days (ENV-6): use 32+ random characters,'
    Write-Host '  and keep it in your password manager; without it no backup can be restored.'
    # Typed from the password manager only: this script never generates it and never uses the clipboard.
    $v = Read-Secret 'passphrase' '  BACKUP_PASSPHRASE (input hidden, 32+ characters)' 32 '' -Confirm
    Set-Secret $ProdEnv 'BACKUP_PASSPHRASE' $v; $v = $null
}

# ---------------------------------------------------------------- 5. read-only plan role

Write-Host "`n5. ${PlanEnv}: read-only database role porta_plan (ENV-1)" -ForegroundColor Cyan
if ($needPlanUrl) {
    $planPw = New-RandomString 40
    # A dry run discards the password, so a real verifier printed here would break a working plan secret
    # if someone ran the SQL: it shows a placeholder instead.
    $verifier = if ($DryRun) { 'SCRAM-SHA-256$4096:DRY-RUN-PLACEHOLDER$not-a-real-verifier:do-not-run-this' } else { New-ScramVerifier $planPw }
    if ($DryRun) { Write-Host '  DRY RUN: the SQL below contains a placeholder, not a real verifier. Do not run it.' -ForegroundColor Yellow }
    Write-Host '  Run this in the Supabase dashboard of the Porta project > SQL Editor (it contains only a salted'
    Write-Host '  hash of a password generated here, which is stored only in GitHub):'
    Write-Host ''
    $sql = @"
do `$`$ begin
  if not exists (select from pg_roles where rolname = 'porta_plan') then create role porta_plan; end if;
end `$`$;
-- Read-only by default is only a guard against accidents: any session can lift it
-- (SET default_transaction_read_only = off, or BEGIN READ WRITE). What limits the role is that it has no
-- grants beyond the history table below.
-- A new role has no superuser, createdb, createrole, replication or bypassrls attribute; Supabase's
-- postgres role may not name those attributes at all, so they are left at their defaults.
alter role porta_plan with login noinherit connection limit 3 password '$verifier';
alter role porta_plan set default_transaction_read_only = on;
do `$`$ begin
  if to_regclass('supabase_migrations.schema_migrations') is not null then
    grant usage on schema supabase_migrations to porta_plan;
    grant select on supabase_migrations.schema_migrations to porta_plan;
  end if;
end `$`$;
select rolname, rolcanlogin, rolsuper from pg_roles where rolname = 'porta_plan';
"@
    Write-Host $sql -ForegroundColor Gray
    Write-Host ''
    Write-Host '  Expected result: one row "porta_plan | true | false". (Before the first deploy the history table'
    Write-Host '  does not exist yet; each deploy then renews the grant itself.)'
    $ok = Read-YesNo 'plan_sql_done' '  Did the SQL run successfully?' $false
    if ($ok) {
        $url = New-PoolerUrl "porta_plan.$ref" $planPw $poolerHost
        Set-Secret $PlanEnv 'SUPABASE_DB_URL' $url; $url = $null
    } else {
        Write-Host '  Not stored. Rerun the script when you can run the SQL (a new password is generated each time).' -ForegroundColor Yellow
    }
    $planPw = $null
}

# ---------------------------------------------------------------- 6. summary (names only)

Write-Host "`n6. Result (names only)" -ForegroundColor Cyan
if ($DryRun) { Write-Host '  DRY RUN: nothing was written.' -ForegroundColor Yellow }
foreach ($e in @($PlanEnv, $ProdEnv)) {
    $names = @(Get-SecretNames $e)
    $envObj = Get-Environment $e
    $rules = if ($envObj) { (@($envObj.protection_rules) | ForEach-Object { $_.type }) -join ', ' } else { 'environment missing' }
    Write-Host ("  {0}: secrets [{1}]; rules [{2}]" -f $e, ($names -join ', '), $rules)
}
$want = @{ $PlanEnv = @('SUPABASE_DB_URL'); $ProdEnv = @('SUPABASE_DB_URL', 'SUPABASE_ACCESS_TOKEN', 'BACKUP_PASSPHRASE') }
if (-not $DryRun) {
    $missing = foreach ($e in $want.Keys) { $have = @(Get-SecretNames $e); foreach ($n in $want[$e]) { if ($have -notcontains $n) { "$e/$n" } } }
    if ($missing) { Write-Host "  Still missing: $($missing -join ', ')" -ForegroundColor Yellow }
    else { Write-Host '  All deployment credentials are in place. Nothing was stored on this machine.' -ForegroundColor Green }
}
[GC]::Collect()

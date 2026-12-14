param([int]$InactiveDays = 90)
$ErrorActionPreference = "Stop"
$Out = Join-Path $PSScriptRoot "../output"
New-Item -ItemType Directory -Force -Path $Out | Out-Null

if (-not (Get-MgContext)) {
    Connect-MgGraph -Scopes "User.Read.All","AuditLog.Read.All","Directory.Read.All","RoleManagement.Read.Directory","UserAuthenticationMethod.Read.All"
}

$cutoff = (Get-Date).ToUniversalTime().AddDays(-$InactiveDays)
$users = Get-MgUser -All -Property "id,displayName,userPrincipalName,accountEnabled,createdDateTime,signInActivity"

$userReport = foreach ($u in $users) {
    $lastSignIn = $u.SignInActivity.LastSignInDateTime
    [pscustomobject]@{
        DisplayName = $u.DisplayName
        UPN = $u.UserPrincipalName
        Enabled = $u.AccountEnabled
        Created = $u.CreatedDateTime
        LastSignIn = $lastSignIn
        Inactive = if ($u.AccountEnabled -and (!$lastSignIn -or ([datetime]$lastSignIn -lt $cutoff))) { $true } else { $false }
    }
}
$userReport | Export-Csv (Join-Path $Out "users.csv") -NoTypeInformation

$methodsReport = foreach ($u in $users) {
    try {
        $methods = Get-MgUserAuthenticationMethod -UserId $u.Id
        [pscustomobject]@{
            UPN = $u.UserPrincipalName
            MethodCount = @($methods).Count
            HasRegisteredMethod = (@($methods).Count -gt 1) # Password method is normally present.
        }
    } catch {
        [pscustomobject]@{ UPN=$u.UserPrincipalName; MethodCount="Unavailable"; HasRegisteredMethod="Unknown" }
    }
}
$methodsReport | Export-Csv (Join-Path $Out "authentication-methods.csv") -NoTypeInformation

$roles = Get-MgRoleManagementDirectoryRoleAssignment -All
$roleReport = foreach ($r in $roles) {
    [pscustomobject]@{
        RoleDefinitionId = $r.RoleDefinitionId
        PrincipalId = $r.PrincipalId
        DirectoryScopeId = $r.DirectoryScopeId
    }
}
$roleReport | Export-Csv (Join-Path $Out "role-assignments.csv") -NoTypeInformation

Write-Host "Audit complete. Reports saved to $Out" -ForegroundColor Green

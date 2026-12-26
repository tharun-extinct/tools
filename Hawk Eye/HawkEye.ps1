# Keep this terminal open while you want to prevent ordinary idle locking.
# No settings, policies, scheduled tasks, or startup entries are changed.
$ErrorActionPreference = 'Stop'
$shell = $null

try {
    $Host.UI.RawUI.WindowTitle = 'Keep unlocked - close this window to stop'
    $shell = New-Object -ComObject WScript.Shell

    Write-Host ''
    Write-Host 'Hawk Eye 🦅' -ForegroundColor Green
    Write-Host 'Sends an F15 keypress every 60 seconds to prevent ordinary idle locking.'
    # Write-Host 'You can minimize this terminal. Close it to stop immediately (Ctrl+C can take up to 30 seconds).'
    # Write-Host 'Normal idle timing resumes after it stops; no settings are changed.'
    Write-Host ''
    # Write-Host 'F15 may activate a shortcut if an app has assigned one.'
    # Write-Host 'Company-enforced locking or script restrictions may still apply.'
    Write-Host ''

    while ($true) {
        $shell.SendKeys('{F15}')
        # Block this thread between keypresses; no polling or pipeline work.
        [System.Threading.Thread]::Sleep(60000)
    }
}
catch {
    Write-Host ('Unable to continue: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
finally {
    if ($null -ne $shell) {
        [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
    }
}


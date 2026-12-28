param(
    [ValidateSet('Portrait', 'Perched', 'Flight')]
    [string]$Animation = 'Portrait'
)

# Keep this window open to prevent ordinary idle locking.
$ErrorActionPreference = 'Stop'
$shell = $null
$terminalModeChanged = $false
$alternateScreen = $false
$originalEncoding = $null
$escape = [string][char]27
$status = 'Sends an F15 keypress every 60 seconds to prevent ordinary idle locking.'

function Format-HawkFrame {
    param(
        [string[]]$Rows,
        [int]$WindowWidth,
        [int]$WindowHeight,
        [int]$HeaderHeight
    )

    # One terminal cell displays two vertical pixels. Leave the last column
    # free so drawing at the edge of the window never wraps the cursor.
    $spriteWidth = $Rows[0].Length
    $spriteHeight = [int][Math]::Ceiling($Rows.Count / 2.0)
    $cellWidth = [Math]::Min($spriteWidth, $WindowWidth - 1)
    $availableHeight = $WindowHeight - $HeaderHeight
    $cellHeight = [Math]::Min($spriteHeight, $availableHeight)
    if ($cellWidth -lt 1 -or $cellHeight -lt 1) {
        return ''
    }

    $left = 1 + [int][Math]::Floor(($WindowWidth - $cellWidth) / 2.0)
    $top = $HeaderHeight + 1 + [int][Math]::Floor(($availableHeight - $cellHeight) / 2.0)
    $left = [Math]::Min($left, $WindowWidth - $cellWidth)
    $cropX = [int][Math]::Floor(($spriteWidth - $cellWidth) / 2.0)
    $cropY = 2 * [int][Math]::Floor(($spriteHeight - $cellHeight) / 2.0)
    $halfBlock = [char]0x2580
    $output = New-Object System.Text.StringBuilder

    for ($row = 0; $row -lt $cellHeight; $row++) {
        $position = $top + $row
        [void]$output.Append("$escape[$position;$($left)H")
        $upper = $Rows[$cropY + 2 * $row]
        $lower = $transparentRow
        if ($cropY + 2 * $row + 1 -lt $Rows.Count) {
            $lower = $Rows[$cropY + 2 * $row + 1]
        }
        $lastUpper = $null
        $lastLower = $null
        for ($column = $cropX; $column -lt $cropX + $cellWidth; $column++) {
            $upperPixel = $upper[$column]
            $lowerPixel = $lower[$column]
            if ($upperPixel -cne $lastUpper -or $lowerPixel -cne $lastLower) {
                [void]$output.Append("$escape[$($foreground[$upperPixel]);$($background[$lowerPixel])m")
                $lastUpper = $upperPixel
                $lastLower = $lowerPixel
            }
            if ($upperPixel -eq [char]'.') {
                [void]$output.Append(' ')
            }
            else {
                [void]$output.Append($halfBlock)
            }
        }
    }
    [void]$output.Append("$escape[0m")
    return $output.ToString()
}

try {
    $Host.UI.RawUI.WindowTitle = 'Hawk Eye'
    $shell = New-Object -ComObject WScript.Shell
    $shell.SendKeys('{F15}')
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $nextKeypress = 60000

    if ($Host.Name -eq 'ConsoleHost' -and
        -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected) {

        if (-not ('HawkEyeConsole' -as [type])) {
            Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class HawkEyeConsole
{
    [DllImport("kernel32.dll")]
    public static extern IntPtr GetStdHandle(int standardHandle);

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool GetConsoleMode(IntPtr handle, out uint mode);

    [DllImport("kernel32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static extern bool SetConsoleMode(IntPtr handle, uint mode);
}
'@
        }
        $stdout = [HawkEyeConsole]::GetStdHandle(-11)
        [uint32]$originalMode = 0
        # Enable processed output and virtual terminal sequences.
        if ([HawkEyeConsole]::GetConsoleMode($stdout, [ref]$originalMode)) {
            $terminalModeChanged = [HawkEyeConsole]::SetConsoleMode($stdout, ($originalMode -bor 5))
        }
        if ($terminalModeChanged) {
            $sprites = Import-PowerShellDataFile -LiteralPath (Join-Path $PSScriptRoot 'HawkSprites.psd1')
            $foreground = New-Object 'System.Collections.Generic.Dictionary[char,string]'
            $background = New-Object 'System.Collections.Generic.Dictionary[char,string]'
            $foreground[[char]'.'] = '39'
            $background[[char]'.'] = '49'
            foreach ($entry in $sprites.Palette) {
                $red = [Convert]::ToInt32($entry.Color.Substring(0, 2), 16)
                $green = [Convert]::ToInt32($entry.Color.Substring(2, 2), 16)
                $blue = [Convert]::ToInt32($entry.Color.Substring(4, 2), 16)
                $foreground[[char]$entry.Symbol] = "38;2;$red;$green;$blue"
                $background[[char]$entry.Symbol] = "48;2;$red;$green;$blue"
            }

            $cursorWasVisible = [Console]::CursorVisible
            $originalEncoding = [Console]::OutputEncoding
            [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding($false)
            $alternateScreen = $true
            [Console]::Write("$escape[?1049h$escape[?25l")
        }
    }

    if (-not $alternateScreen) {
        Write-Host $status
    }

    $selectors = @{ '1' = 'Portrait'; '2' = 'Perched'; '3' = 'Flight' }
    $frameCache = @{}
    $activeAnimation = ''
    $windowWidth = 0
    $windowHeight = 0
    $lastFrame = -1

    while ($true) {
        $now = $clock.ElapsedMilliseconds
        if ($now -ge $nextKeypress) {
            $shell.SendKeys('{F15}')
            $nextKeypress = $clock.ElapsedMilliseconds + 60000
        }

        if ($alternateScreen) {
            if ([Console]::KeyAvailable) {
                $key = [string]([Console]::ReadKey($true).KeyChar)
                if ($selectors.ContainsKey($key)) {
                    $Animation = $selectors[$key]
                }
            }
            $newWidth = [Console]::WindowWidth
            $newHeight = [Console]::WindowHeight

            if ($activeAnimation -ne $Animation) {
                $activeAnimation = $Animation
                $sprite = $sprites.Animations[$activeAnimation]
                $transparentRow = '.' * $sprite.Frames[0].Rows[0].Length
                $pose = 0
                $nextFrame = $now + $sprite.Durations[0]
                $frameCache.Clear()
                $lastFrame = -1
            }
            elseif ($now -ge $nextFrame) {
                $pose = ($pose + 1) % $sprite.Order.Count
                $nextFrame = $now + $sprite.Durations[$pose]
            }

            if ($windowWidth -ne $newWidth -or $windowHeight -ne $newHeight) {
                $windowWidth = $newWidth
                $windowHeight = $newHeight
                $frameCache.Clear()
                $lastFrame = -1
            }
            if ($lastFrame -eq -1) {
                [Console]::Write("$escape[2J")
                $headerWidth = [Math]::Max(1, $windowWidth - 1)
                $headerLines = [regex]::Matches($status, ".{1,$headerWidth}(?:\s+|$)|.{1,$headerWidth}")
                $headerHeight = [Math]::Min($headerLines.Count, $windowHeight)
                for ($row = 0; $row -lt $headerHeight; $row++) {
                    [Console]::Write("$escape[$($row + 1);1H$($headerLines[$row].Value.TrimEnd())")
                }
            }
            $frame = $sprite.Order[$pose]
            if ($frame -ne $lastFrame) {
                if (-not $frameCache.ContainsKey($frame)) {
                    $frameCache[$frame] = Format-HawkFrame -Rows $sprite.Frames[$frame].Rows -WindowWidth $windowWidth -WindowHeight $windowHeight -HeaderHeight $headerHeight
                }
                [Console]::Write($frameCache[$frame])
                $lastFrame = $frame
            }
        }

        Start-Sleep -Milliseconds 35
    }
}
catch {
    if ($alternateScreen) {
        [Console]::Write("$escape[0m$escape[?1049l")
        if ($cursorWasVisible) {
            [Console]::Write("$escape[?25h")
        }
        $alternateScreen = $false
    }
    Write-Host ('Unable to continue: ' + $_.Exception.Message) -ForegroundColor Red
    exit 1
}
finally {
    try {
        if ($alternateScreen) {
            [Console]::Write("$escape[0m$escape[?1049l")
            if ($cursorWasVisible) {
                [Console]::Write("$escape[?25h")
            }
        }
        if ($null -ne $originalEncoding) {
            [Console]::OutputEncoding = $originalEncoding
        }
        if ($terminalModeChanged) {
            [void][HawkEyeConsole]::SetConsoleMode($stdout, $originalMode)
        }
    }
    finally {
        if ($null -ne $shell) {
            [void][System.Runtime.InteropServices.Marshal]::ReleaseComObject($shell)
        }
    }
}

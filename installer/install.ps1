[CmdletBinding()]
param(
    [string]$GameRoot = '',
    [string]$SteamRoot = '',
    [string]$PayloadDir = '',
    [switch]$NoUi,
    [switch]$DryRun
)

$ErrorActionPreference = 'Stop'

$script:UiEnabled = -not [bool]$NoUi
$script:NoUi = [bool]$NoUi
$script:StagingRoot = $null
$script:LogFile = $null
$script:DataRoot = $null
$script:WinFormsLoaded = $false
$script:Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

$script:Profile = @{
    GameName                 = 'Sunless Sea'
    AppId                    = '304650'
    ExeName                  = 'Sunless Sea.exe'
    DataDirName              = 'Sunless Sea_Data'
    ManagedGameDllRelative   = 'Sunless Sea_Data\Managed\Sunless.Game.dll'
    ManagedCoreDllRelative   = 'Sunless Sea_Data\Managed\Failbetter.Core.dll'
    PluginFolderName         = 'SunlessSeaChineseTranslation'
    BepInExZipName           = 'BepInEx_win_x64_5.4.23.5.zip'
    BepInExZipSha256         = '82f9878551030f54657792c0740d9d51a09500eeae1fba21106b0c441e6732c4'
    TranslationZipName       = 'SunlessSeaChineseTranslation_6.0.0.zip'
    TranslationZipSha256     = 'b368ef0329db4c52fb5efdc5f4b015ccff83a2f6d85ccd0d404d42d6143dd8ca'
    PluginDllRelative        = 'SunlessSeaChineseTranslation\SunlessSeaChineseTranslation.dll'
    PluginDllSha256          = '3cdb89106aacb9a73f9d863b1c113f392dcc5f7e04df5890426f2ab694346a8b'
    QualitiesJsonRelative    = 'SunlessSeaChineseTranslation\Data\qualities.json'
    QualitiesJsonSha256      = '94fd39df2cc41e5cd711304909020924052833c26e418a102d33b9dd1a9845f3'
    ImagesRelative           = 'SunlessSeaChineseTranslation\Images'
    ImageCount               = 15
}

function Get-DataRootPath {
    $base = ''
    try {
        $base = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    } catch {
        $base = ''
    }
    if ([string]::IsNullOrWhiteSpace($base)) {
        $base = [IO.Path]::GetTempPath()
    }
    $root = [IO.Path]::Combine($base, 'SunlessSeaCN')
    try {
        if (-not [IO.Directory]::Exists($root)) {
            [void][IO.Directory]::CreateDirectory($root)
        }
    } catch {
        $root = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'SunlessSeaCN')
        if (-not [IO.Directory]::Exists($root)) {
            [void][IO.Directory]::CreateDirectory($root)
        }
    }
    return $root
}

function Initialize-Log {
    $script:DataRoot = Get-DataRootPath
    $logDir = [IO.Path]::Combine($script:DataRoot, 'logs')
    if (-not [IO.Directory]::Exists($logDir)) {
        [void][IO.Directory]::CreateDirectory($logDir)
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $script:LogFile = [IO.Path]::Combine($logDir, "install-$stamp-$PID.log")
    if ($script:NoUi) {
        try {
            [Console]::OutputEncoding = $script:Utf8NoBom
        } catch {
        }
    }
}

function Write-Log {
    param([string]$Message)
    $line = '[{0}] {1}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Message
    try {
        if (-not [string]::IsNullOrWhiteSpace($script:LogFile)) {
            [IO.File]::AppendAllText($script:LogFile, $line + "`r`n", $script:Utf8NoBom)
        }
    } catch {
    }
    if ($script:NoUi) {
        Write-Host $Message
    }
}

function Initialize-WinForms {
    if (-not $script:WinFormsLoaded) {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -AssemblyName System.Drawing
        $script:WinFormsLoaded = $true
    }
}

function Show-UiInfo {
    param(
        [string]$Text,
        [string]$Title
    )
    Write-Log ("窗口[$Title]：" + ($Text -replace "`r?`n", ' / '))
    if (-not $script:UiEnabled) {
        return
    }
    Initialize-WinForms
    [void][System.Windows.Forms.MessageBox]::Show(
        $Text,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Information
    )
}

function Show-UiError {
    param(
        [string]$Text,
        [string]$Title
    )
    Write-Log ("错误窗口[$Title]：" + ($Text -replace "`r?`n", ' / '))
    if (-not $script:UiEnabled) {
        return
    }
    Initialize-WinForms
    [void][System.Windows.Forms.MessageBox]::Show(
        $Text,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::OK,
        [System.Windows.Forms.MessageBoxIcon]::Error
    )
}

function Show-UiConfirm {
    param(
        [string]$Text,
        [string]$Title,
        [bool]$DefaultYes = $true
    )
    if (-not $script:UiEnabled) {
        return $false
    }
    Initialize-WinForms
    $defaultButton = [System.Windows.Forms.MessageBoxDefaultButton]::Button1
    if (-not $DefaultYes) {
        $defaultButton = [System.Windows.Forms.MessageBoxDefaultButton]::Button2
    }
    $result = [System.Windows.Forms.MessageBox]::Show(
        $Text,
        $Title,
        [System.Windows.Forms.MessageBoxButtons]::YesNo,
        [System.Windows.Forms.MessageBoxIcon]::Question,
        $defaultButton
    )
    return ($result -eq [System.Windows.Forms.DialogResult]::Yes)
}

function Select-FolderDialog {
    param([string]$InitialPath = '')
    if (-not $script:UiEnabled) {
        return $null
    }
    Initialize-WinForms
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    try {
        $dialog.Description = '请选择《Sunless Sea》的游戏文件夹（文件夹里应有 Sunless Sea.exe 和 Sunless Sea_Data）'
        $dialog.ShowNewFolderButton = $false
        if (-not [string]::IsNullOrWhiteSpace($InitialPath) -and [IO.Directory]::Exists($InitialPath)) {
            $dialog.SelectedPath = $InitialPath
        }
        $result = $dialog.ShowDialog()
        if ($result -eq [System.Windows.Forms.DialogResult]::OK) {
            return $dialog.SelectedPath
        }
        return $null
    } finally {
        $dialog.Dispose()
    }
}

function Select-ItemDialog {
    param(
        [string]$Title,
        [string]$Message,
        [string[]]$Items
    )
    if (-not $script:UiEnabled) {
        return $null
    }
    Initialize-WinForms
    $form = New-Object System.Windows.Forms.Form
    try {
        $form.Text = $Title
        $form.ClientSize = New-Object System.Drawing.Size(720, 340)
        $form.StartPosition = [System.Windows.Forms.FormStartPosition]::CenterScreen
        $form.FormBorderStyle = [System.Windows.Forms.FormBorderStyle]::FixedDialog
        $form.MaximizeBox = $false
        $form.MinimizeBox = $false
        $form.TopMost = $true

        $label = New-Object System.Windows.Forms.Label
        $label.Text = $Message
        $label.Location = New-Object System.Drawing.Point(12, 12)
        $label.Size = New-Object System.Drawing.Size(696, 44)

        $list = New-Object System.Windows.Forms.ListBox
        $list.Location = New-Object System.Drawing.Point(12, 62)
        $list.Size = New-Object System.Drawing.Size(696, 228)
        $list.IntegralHeight = $false
        foreach ($item in $Items) {
            [void]$list.Items.Add($item)
        }
        if ($list.Items.Count -gt 0) {
            $list.SelectedIndex = 0
        }

        $okButton = New-Object System.Windows.Forms.Button
        $okButton.Text = '安装到这个游戏'
        $okButton.Location = New-Object System.Drawing.Point(568, 300)
        $okButton.Size = New-Object System.Drawing.Size(140, 30)
        $okButton.DialogResult = [System.Windows.Forms.DialogResult]::OK

        $cancelButton = New-Object System.Windows.Forms.Button
        $cancelButton.Text = '取消'
        $cancelButton.Location = New-Object System.Drawing.Point(470, 300)
        $cancelButton.Size = New-Object System.Drawing.Size(88, 30)
        $cancelButton.DialogResult = [System.Windows.Forms.DialogResult]::Cancel

        $form.AcceptButton = $okButton
        $form.CancelButton = $cancelButton
        $form.Controls.AddRange(@($label, $list, $okButton, $cancelButton))

        $result = $form.ShowDialog()
        if ($result -eq [System.Windows.Forms.DialogResult]::OK -and $null -ne $list.SelectedItem) {
            return [string]$list.SelectedItem
        }
        return $null
    } finally {
        $form.Dispose()
    }
}

function Get-NormalizedFullPath {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw '路径为空。'
    }
    $trimmed = $Path.Trim().Trim('"')
    $full = [IO.Path]::GetFullPath($trimmed)
    if ($full.Length -gt 3) {
        $full = $full.TrimEnd('\')
    }
    return $full
}

function Get-FileSha256 {
    param([string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        $hash = $sha.ComputeHash($stream)
        return ([BitConverter]::ToString($hash) -replace '-', '').ToLowerInvariant()
    } finally {
        $stream.Close()
        $sha.Dispose()
    }
}

function ConvertFrom-VdfEscapedString {
    param([string]$Raw)
    if ($null -eq $Raw) {
        return ''
    }
    $builder = New-Object System.Text.StringBuilder
    $i = 0
    while ($i -lt $Raw.Length) {
        $ch = $Raw[$i]
        if ($ch -eq '\' -and ($i + 1) -lt $Raw.Length) {
            $next = $Raw[$i + 1]
            $i += 2
            switch ($next) {
                'n' { [void]$builder.Append("`n") }
                't' { [void]$builder.Append("`t") }
                '\' { [void]$builder.Append('\') }
                '"' { [void]$builder.Append('"') }
                default { [void]$builder.Append($next) }
            }
        } else {
            [void]$builder.Append($ch)
            $i++
        }
    }
    return $builder.ToString()
}

function Get-VdfScalar {
    param(
        [string]$Text,
        [string]$Key
    )
    if ([string]::IsNullOrWhiteSpace($Text)) {
        return $null
    }
    $pattern = '(?im)^\s*"' + [regex]::Escape($Key) + '"\s+"((?:[^"\\]|\\.)*)"'
    $match = [regex]::Match($Text, $pattern)
    if ($match.Success) {
        return (ConvertFrom-VdfEscapedString $match.Groups[1].Value)
    }
    return $null
}

function Get-LibraryPathsFromVdf {
    param([string]$VdfPath)
    $result = New-Object System.Collections.ArrayList
    if (-not [IO.File]::Exists($VdfPath)) {
        return @()
    }
    $seen = @{}
    try {
        $text = [IO.File]::ReadAllText($VdfPath)
    } catch {
        return @()
    }
    $patterns = @(
        '(?im)^\s*"path"\s+"((?:[^"\\]|\\.)*)"',
        '(?im)^\s*"\d+"\s+"((?:[^"\\]|\\.)*)"'
    )
    foreach ($pattern in $patterns) {
        foreach ($match in [regex]::Matches($text, $pattern)) {
            $value = ConvertFrom-VdfEscapedString $match.Groups[1].Value
            if ($value -notmatch '^[A-Za-z]:[\\/]' -and $value -notmatch '^\\\\') {
                continue
            }
            try {
                $normalized = Get-NormalizedFullPath ($value -replace '/', '\')
            } catch {
                continue
            }
            $key = $normalized.ToLowerInvariant()
            if (-not $seen.ContainsKey($key)) {
                $seen[$key] = $true
                [void]$result.Add($normalized)
            }
        }
    }
    return @($result)
}

function Get-RegistryStringValue {
    param(
        [string]$KeyPath,
        [string]$ValueName
    )
    try {
        if (-not (Test-Path -LiteralPath $KeyPath)) {
            return $null
        }
        $item = Get-ItemProperty -LiteralPath $KeyPath -ErrorAction Stop
        $prop = $item.PSObject.Properties[$ValueName]
        if ($null -eq $prop) {
            return $null
        }
        return [string]$prop.Value
    } catch {
        return $null
    }
}

function Get-SteamRootCandidates {
    if (-not [string]::IsNullOrWhiteSpace($SteamRoot)) {
        $explicit = Get-NormalizedFullPath $SteamRoot
        if (-not [IO.Directory]::Exists($explicit)) {
            throw '指定的 Steam 文件夹不存在。'
        }
        return @($explicit)
    }

    $list = New-Object System.Collections.ArrayList
    $seen = @{}

    $addCandidate = {
        param([string]$PathValue)
        if ([string]::IsNullOrWhiteSpace($PathValue)) {
            return
        }
        try {
            $normalized = Get-NormalizedFullPath ($PathValue -replace '/', '\')
            if (-not [IO.Directory]::Exists($normalized)) {
                return
            }
            $key = $normalized.ToLowerInvariant()
            if (-not $seen.ContainsKey($key)) {
                $seen[$key] = $true
                [void]$list.Add($normalized)
            }
        } catch {
        }
    }

    & $addCandidate (Get-RegistryStringValue 'HKCU:\Software\Valve\Steam' 'SteamPath')
    $steamExe = Get-RegistryStringValue 'HKCU:\Software\Valve\Steam' 'SteamExe'
    if (-not [string]::IsNullOrWhiteSpace($steamExe)) {
        & $addCandidate ([IO.Path]::GetDirectoryName($steamExe))
    }
    & $addCandidate (Get-RegistryStringValue 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' 'InstallPath')
    & $addCandidate (Get-RegistryStringValue 'HKLM:\SOFTWARE\Valve\Steam' 'InstallPath')
    if (-not [string]::IsNullOrWhiteSpace($env:ProgramFiles)) {
        & $addCandidate ([IO.Path]::Combine($env:ProgramFiles, 'Steam'))
    }
    $pf86 = [Environment]::GetEnvironmentVariable('ProgramFiles(x86)')
    if (-not [string]::IsNullOrWhiteSpace($pf86)) {
        & $addCandidate ([IO.Path]::Combine($pf86, 'Steam'))
    }
    return @($list)
}

function Get-GameFolderError {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        return '没有选择游戏文件夹。'
    }
    try {
        $normalized = Get-NormalizedFullPath $Path
    } catch {
        return '文件夹路径无效。'
    }
    if (-not [IO.Directory]::Exists($normalized)) {
        return '所选文件夹不存在。'
    }
    $exePath = [IO.Path]::Combine($normalized, $script:Profile.ExeName)
    if (-not [IO.File]::Exists($exePath)) {
        return '这个文件夹里没有找到 Sunless Sea.exe。请选择《Sunless Sea》的游戏根目录。'
    }
    $dataPath = [IO.Path]::Combine($normalized, $script:Profile.DataDirName)
    if (-not [IO.Directory]::Exists($dataPath)) {
        return '这个文件夹里没有找到 Sunless Sea_Data 文件夹。请选择《Sunless Sea》的游戏根目录。'
    }
    $gameDll = [IO.Path]::Combine($normalized, $script:Profile.ManagedGameDllRelative)
    if (-not [IO.File]::Exists($gameDll)) {
        return '没有找到游戏核心文件 Sunless.Game.dll，所选文件夹可能不是完整的游戏目录。'
    }
    $coreDll = [IO.Path]::Combine($normalized, $script:Profile.ManagedCoreDllRelative)
    if (-not [IO.File]::Exists($coreDll)) {
        return '没有找到游戏核心文件 Failbetter.Core.dll，所选文件夹可能不是完整的游戏目录。'
    }
    return $null
}

function Resolve-GameFolderCandidate {
    param([string]$Path)
    if ([string]::IsNullOrWhiteSpace($Path)) {
        return $null
    }
    $errorText = Get-GameFolderError $Path
    if ($null -eq $errorText) {
        return (Get-NormalizedFullPath $Path)
    }
    if ([IO.Directory]::Exists($Path)) {
        foreach ($childName in @('SunlessSea', 'Sunless Sea')) {
            $childPath = [IO.Path]::Combine($Path, $childName)
            if ($null -eq (Get-GameFolderError $childPath)) {
                return (Get-NormalizedFullPath $childPath)
            }
        }
    }
    return $null
}

function New-GameCandidate {
    param(
        [string]$Path,
        [string]$BuildId,
        [string]$Source
    )
    return New-Object psobject -Property @{
        Path    = $Path
        BuildId = $BuildId
        Source  = $Source
    }
}

function Get-ExplicitGameCandidate {
    param([string]$Path)
    $resolved = Resolve-GameFolderCandidate $Path
    if ($null -eq $resolved) {
        $reason = Get-GameFolderError $Path
        if ([string]::IsNullOrWhiteSpace($reason)) {
            $reason = '所选文件夹不是《Sunless Sea》的游戏根目录。'
        }
        throw $reason
    }
    $buildId = $null
    try {
        $commonDir = [IO.Path]::GetDirectoryName($resolved)
        $steamAppsDir = $null
        if ($commonDir -and ([IO.Path]::GetFileName($commonDir) -ieq 'common')) {
            $steamAppsDir = [IO.Path]::GetDirectoryName($commonDir)
        }
        if ($steamAppsDir -and ([IO.Path]::GetFileName($steamAppsDir) -ieq 'steamapps')) {
            $manifest = [IO.Path]::Combine($steamAppsDir, 'appmanifest_304650.acf')
            if ([IO.File]::Exists($manifest)) {
                $text = [IO.File]::ReadAllText($manifest)
                $appId = Get-VdfScalar $text 'appid'
                if ([string]::IsNullOrWhiteSpace($appId) -or $appId -eq $script:Profile.AppId) {
                    $buildId = Get-VdfScalar $text 'buildid'
                }
            }
        }
    } catch {
        $buildId = $null
    }
    return (New-GameCandidate $resolved $buildId '手动指定')
}

function Find-SteamGameCandidates {
    $candidates = New-Object System.Collections.ArrayList
    $seen = @{}
    $libraries = New-Object System.Collections.ArrayList
    $librarySeen = @{}

    $roots = @(Get-SteamRootCandidates)
    foreach ($root in $roots) {
        $rootKey = $root.ToLowerInvariant()
        if (-not $librarySeen.ContainsKey($rootKey)) {
            $librarySeen[$rootKey] = $true
            [void]$libraries.Add($root)
        }
        $vdfPath = [IO.Path]::Combine($root, 'steamapps\libraryfolders.vdf')
        foreach ($libraryPath in @(Get-LibraryPathsFromVdf $vdfPath)) {
            $libraryKey = $libraryPath.ToLowerInvariant()
            if (-not $librarySeen.ContainsKey($libraryKey)) {
                $librarySeen[$libraryKey] = $true
                [void]$libraries.Add($libraryPath)
            }
        }
    }

    foreach ($library in $libraries) {
        $manifestPath = [IO.Path]::Combine($library, 'steamapps\appmanifest_304650.acf')
        if (-not [IO.File]::Exists($manifestPath)) {
            continue
        }
        try {
            $text = [IO.File]::ReadAllText($manifestPath)
            $appId = Get-VdfScalar $text 'appid'
            if (-not [string]::IsNullOrWhiteSpace($appId) -and $appId -ne $script:Profile.AppId) {
                continue
            }
            $installDir = Get-VdfScalar $text 'installdir'
            if ([string]::IsNullOrWhiteSpace($installDir)) {
                continue
            }
            $stateRaw = Get-VdfScalar $text 'StateFlags'
            $state = 0
            if (-not [string]::IsNullOrWhiteSpace($stateRaw)) {
                if ([int]::TryParse($stateRaw, [ref]$state)) {
                    if (($state -band 4) -eq 0) {
                        continue
                    }
                }
            }
            $buildId = Get-VdfScalar $text 'buildid'
            $gameDir = [IO.Path]::Combine($library, 'steamapps\common', $installDir)
            if ($null -ne (Get-GameFolderError $gameDir)) {
                continue
            }
            $normalized = Get-NormalizedFullPath $gameDir
            $key = $normalized.ToLowerInvariant()
            if (-not $seen.ContainsKey($key)) {
                $seen[$key] = $true
                [void]$candidates.Add((New-GameCandidate $normalized $buildId 'Steam 安装记录'))
            }
        } catch {
            continue
        }
    }
    return @($candidates)
}

function Resolve-Installation {
    if (-not [string]::IsNullOrWhiteSpace($GameRoot)) {
        if ($script:UiEnabled) {
            $explicit = Get-ExplicitGameCandidate $GameRoot
            return $explicit
        }
        return (Get-ExplicitGameCandidate $GameRoot)
    }

    $candidates = @(Find-SteamGameCandidates)
    if ($candidates.Count -eq 1) {
        $candidate = $candidates[0]
        if (-not $script:UiEnabled) {
            return $candidate
        }
        $message = "已找到《Sunless Sea》的游戏文件夹：`r`n`r`n$($candidate.Path)`r`n`r`n是否将汉化安装到这个游戏？`r`n`r`n如果不正确，请点「否」，然后手动选择正确的游戏文件夹。"
        if (Show-UiConfirm $message '确认游戏位置' $true) {
            return $candidate
        }
    } elseif ($candidates.Count -gt 1) {
        if (-not $script:UiEnabled) {
            throw '找到多个《Sunless Sea》安装，请在命令行使用 -GameRoot 指定游戏文件夹。'
        }
        $items = @($candidates | ForEach-Object { $_.Path })
        $picked = Select-ItemDialog '选择游戏副本' '这台电脑上找到了多个《Sunless Sea》文件夹，请选择要安装汉化的那一个：' $items
        if ([string]::IsNullOrWhiteSpace($picked)) {
            throw [System.OperationCanceledException]::new('用户未选择游戏文件夹。')
        }
        $match = $candidates | Where-Object { $_.Path -ieq $picked } | Select-Object -First 1
        if ($null -ne $match) {
            return $match
        }
        throw [System.OperationCanceledException]::new('用户未选择游戏文件夹。')
    }

    if (-not $script:UiEnabled) {
        throw '没有找到 Steam 安装的《Sunless Sea》，请确认游戏已安装，或使用 -GameRoot 指定游戏文件夹。'
    }

    $initialPath = ''
    foreach ($root in @(Get-SteamRootCandidates)) {
        $commonDir = [IO.Path]::Combine($root, 'steamapps\common')
        if ([IO.Directory]::Exists($commonDir)) {
            $initialPath = $commonDir
            break
        }
    }

    while ($true) {
        $picked = Select-FolderDialog $initialPath
        if ([string]::IsNullOrWhiteSpace($picked)) {
            throw [System.OperationCanceledException]::new('用户取消了选择游戏文件夹。')
        }
        $resolved = Resolve-GameFolderCandidate $picked
        if ($null -ne $resolved) {
            return (Get-ExplicitGameCandidate $resolved)
        }
        $reason = Get-GameFolderError $picked
        if ([string]::IsNullOrWhiteSpace($reason)) {
            $reason = '所选的文件夹不是《Sunless Sea》的游戏根目录。'
        }
        Show-UiError ("$reason`r`n`r`n提示：可以在 Steam 库中右键 Sunless Sea → 管理 → 浏览本地文件，打开游戏文件夹后再选择它。") '没有找到正确的游戏文件夹'
        $initialPath = $picked
    }
}

function Get-PeMachine {
    param([string]$ExePath)
    $stream = [IO.File]::Open($ExePath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    $reader = New-Object IO.BinaryReader($stream)
    try {
        if ($stream.Length -lt 64) {
            return $null
        }
        if ($reader.ReadUInt16() -ne 0x5A4D) {
            return $null
        }
        $stream.Position = 0x3C
        $peOffset = $reader.ReadInt32()
        if ($peOffset -le 0 -or ($peOffset + 6) -gt $stream.Length) {
            return $null
        }
        $stream.Position = $peOffset
        if ($reader.ReadUInt32() -ne 0x00004550) {
            return $null
        }
        return [int]$reader.ReadUInt16()
    } finally {
        $reader.Close()
        $stream.Close()
    }
}

function Invoke-GamePreflight {
    param([object]$Candidate)
    $gamePath = $Candidate.Path
    $exePath = [IO.Path]::Combine($gamePath, $script:Profile.ExeName)

    try {
        $machine = Get-PeMachine $exePath
    } catch {
        throw '无法读取 Sunless Sea.exe，游戏文件可能不完整，或正在被其他程序占用。'
    }
    if ($machine -ne 0x8664) {
        if ($machine -eq 0x014C) {
            throw '检测到这是旧版 32 位游戏。本安装包只支持 64 位的 Steam 版《Sunless Sea》，无法安装。'
        }
        throw '无法识别游戏程序的位数。本安装包只支持 64 位的 Steam 版《Sunless Sea》。'
    }

    $longestTarget = [IO.Path]::Combine($gamePath, 'BepInEx\plugins\SunlessSeaChineseTranslation\Images\legacy_header_redemption.png')
    if ($longestTarget.Length -gt 240) {
        throw '游戏文件夹的路径太长，Windows 可能无法写入汉化文件。请把游戏安装到路径更短的文件夹后重试。'
    }

    foreach ($relative in @('BepInEx', 'BepInEx\core', 'BepInEx\plugins', 'BepInEx\config')) {
        $target = [IO.Path]::Combine($gamePath, $relative)
        if ([IO.File]::Exists($target)) {
            throw "游戏目录中的 $relative 是一个文件，和汉化需要的文件夹冲突。请先检查游戏目录。"
        }
    }
    $pluginDest = [IO.Path]::Combine($gamePath, 'BepInEx\plugins', $script:Profile.PluginFolderName)
    if ([IO.File]::Exists($pluginDest)) {
        throw 'BepInEx\plugins 下存在同名的汉化插件文件，无法替换。请先手动处理这个文件。'
    }

    $probePath = [IO.Path]::Combine($gamePath, '.sunlesssea_write_test_' + [Guid]::NewGuid().ToString('N') + '.tmp')
    try {
        [IO.File]::WriteAllText($probePath, 'test')
        [IO.File]::Delete($probePath)
    } catch {
        throw '没有权限写入游戏文件夹。请先关闭游戏再重试；如果游戏安装在 Program Files 等受保护位置，请右键 Install.cmd，选择「以管理员身份运行」。'
    } finally {
        try {
            if ([IO.File]::Exists($probePath)) {
                [IO.File]::Delete($probePath)
            }
        } catch {
        }
    }

    if (@(Get-Process -Name 'Sunless Sea' -ErrorAction SilentlyContinue).Count -gt 0) {
        throw '《Sunless Sea》正在运行。请先关闭游戏，再重新运行安装程序。'
    }

    $checkFiles = New-Object System.Collections.ArrayList
    foreach ($name in @('winhttp.dll', 'doorstop_config.ini', '.doorstop_version')) {
        [void]$checkFiles.Add([IO.Path]::Combine($gamePath, $name))
    }
    $coreDest = [IO.Path]::Combine($gamePath, 'BepInEx\core')
    if ([IO.Directory]::Exists($coreDest)) {
        foreach ($file in @(Get-ChildItem -LiteralPath $coreDest -File -Recurse -ErrorAction SilentlyContinue)) {
            [void]$checkFiles.Add($file.FullName)
        }
    }
    if ([IO.Directory]::Exists($pluginDest)) {
        foreach ($file in @(Get-ChildItem -LiteralPath $pluginDest -File -Recurse -ErrorAction SilentlyContinue)) {
            [void]$checkFiles.Add($file.FullName)
        }
    }
    $configPath = [IO.Path]::Combine($gamePath, 'BepInEx\config\BepInEx.cfg')
    if ([IO.File]::Exists($configPath)) {
        [void]$checkFiles.Add($configPath)
    }

    foreach ($filePath in $checkFiles) {
        if (-not [IO.File]::Exists($filePath)) {
            continue
        }
        try {
            $stream = [IO.File]::Open($filePath, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::None)
            $stream.Close()
        } catch {
            $relativeName = $filePath
            if ($filePath.StartsWith($gamePath, [System.StringComparison]::OrdinalIgnoreCase)) {
                $relativeName = $filePath.Substring($gamePath.Length).TrimStart('\')
            }
            throw "文件正在被其他程序占用，无法替换：$relativeName。请关闭游戏或其他占用文件的程序后重试。"
        }
    }
}

function Get-PayloadFiles {
    $directory = $PayloadDir
    if ([string]::IsNullOrWhiteSpace($directory)) {
        $directory = [IO.Path]::Combine($PSScriptRoot, 'payload')
    }
    try {
        $directory = Get-NormalizedFullPath $directory
    } catch {
        throw '找不到安装包的数据文件夹 payload。请先把整个压缩包完整解压，再运行 Install.cmd。'
    }
    if (-not [IO.Directory]::Exists($directory)) {
        throw '找不到安装包的数据文件夹 payload。请先把整个压缩包完整解压，再运行 Install.cmd。'
    }
    $bepZip = [IO.Path]::Combine($directory, $script:Profile.BepInExZipName)
    $translationZip = [IO.Path]::Combine($directory, $script:Profile.TranslationZipName)
    if (-not [IO.File]::Exists($bepZip)) {
        throw '安装包缺少 BepInEx 文件，请重新解压完整的安装包。'
    }
    if (-not [IO.File]::Exists($translationZip)) {
        throw '安装包缺少汉化插件文件，请重新解压完整的安装包。'
    }
    return New-Object psobject -Property @{
        Directory      = $directory
        BepInExZip     = $bepZip
        TranslationZip = $translationZip
    }
}

function Test-PayloadIntegrity {
    param([object]$Payload)
    Write-Log '正在校验安装包组件...'
    $bepHash = Get-FileSha256 $Payload.BepInExZip
    if ($bepHash -ne $script:Profile.BepInExZipSha256) {
        throw 'BepInEx 组件校验失败：文件不完整或已被修改。请重新解压原始的完整安装包。'
    }
    $translationHash = Get-FileSha256 $Payload.TranslationZip
    if ($translationHash -ne $script:Profile.TranslationZipSha256) {
        throw '汉化插件组件校验失败：文件不完整或已被修改。请重新解压原始的完整安装包。'
    }
}

function New-StagingDirectory {
    $directory = [IO.Path]::Combine([IO.Path]::GetTempPath(), 'SunlessSeaCN-' + [Guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($directory)
    return $directory
}

function Expand-ZipSafely {
    param(
        [string]$ZipPath,
        [string]$DestinationDirectory
    )
    $destFull = [IO.Path]::GetFullPath($DestinationDirectory)
    if (-not $destFull.EndsWith('\')) {
        $destFull += '\'
    }
    $archive = [System.IO.Compression.ZipFile]::OpenRead($ZipPath)
    try {
        foreach ($entry in $archive.Entries) {
            $relative = $entry.FullName -replace '/', '\'
            if ([string]::IsNullOrEmpty($relative)) {
                continue
            }
            if ($relative.StartsWith('\') -or $relative -match '^[A-Za-z]:' -or $relative -match '(^|\\)\.\.(\\|$)') {
                throw '安装包内包含不安全的文件路径，已停止安装。'
            }
            $targetPath = [IO.Path]::GetFullPath([IO.Path]::Combine($destFull, $relative))
            if (-not $targetPath.StartsWith($destFull, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw '安装包内包含不安全的文件路径，已停止安装。'
            }
            if ($relative.EndsWith('\')) {
                [void][IO.Directory]::CreateDirectory($targetPath)
            } else {
                $parent = [IO.Path]::GetDirectoryName($targetPath)
                if (-not [IO.Directory]::Exists($parent)) {
                    [void][IO.Directory]::CreateDirectory($parent)
                }
                [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $targetPath, $true)
            }
        }
    } finally {
        $archive.Dispose()
    }
}

function Expand-PayloadToStaging {
    param([object]$Payload)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $staging = New-StagingDirectory
    $script:StagingRoot = $staging
    $bepDir = [IO.Path]::Combine($staging, 'bepinex')
    $translationDir = [IO.Path]::Combine($staging, 'translation')
    [void][IO.Directory]::CreateDirectory($bepDir)
    [void][IO.Directory]::CreateDirectory($translationDir)

    Expand-ZipSafely $Payload.BepInExZip $bepDir
    Expand-ZipSafely $Payload.TranslationZip $translationDir

    foreach ($relative in @(
            'winhttp.dll',
            'doorstop_config.ini',
            '.doorstop_version',
            'BepInEx\core\BepInEx.dll',
            'BepInEx\core\BepInEx.Preloader.dll',
            'BepInEx\core\0Harmony.dll'
        )) {
        $full = [IO.Path]::Combine($bepDir, $relative)
        if (-not [IO.File]::Exists($full)) {
            throw 'BepInEx 组件内容不完整，请重新解压完整的安装包。'
        }
    }

    $doorstopPath = [IO.Path]::Combine($bepDir, 'doorstop_config.ini')
    $doorstopText = [IO.File]::ReadAllText($doorstopPath)
    if ($doorstopText -notmatch '(?im)^\s*enabled\s*=\s*true\s*$') {
        throw 'BepInEx 组件配置不正确，请重新解压完整的安装包。'
    }
    if ($doorstopText -notmatch '(?im)^\s*target_assembly\s*=\s*BepInEx\\core\\BepInEx\.Preloader\.dll\s*$') {
        throw 'BepInEx 组件配置不正确，请重新解压完整的安装包。'
    }

    $pluginDir = [IO.Path]::Combine($translationDir, 'SunlessSeaChineseTranslation')
    $dllPath = [IO.Path]::Combine($translationDir, $script:Profile.PluginDllRelative)
    $jsonPath = [IO.Path]::Combine($translationDir, $script:Profile.QualitiesJsonRelative)
    $imagesDir = [IO.Path]::Combine($translationDir, $script:Profile.ImagesRelative)

    if (-not [IO.Directory]::Exists($pluginDir)) {
        throw '汉化插件文件夹缺失，请重新解压完整的安装包。'
    }
    if (-not [IO.File]::Exists($dllPath)) {
        throw '汉化插件 DLL 缺失，请重新解压完整的安装包。'
    }
    if ((Get-FileSha256 $dllPath) -ne $script:Profile.PluginDllSha256) {
        throw '汉化插件 DLL 校验失败，请重新解压完整的安装包。'
    }
    if (-not [IO.File]::Exists($jsonPath)) {
        throw '汉化插件数据文件缺失，请重新解压完整的安装包。'
    }
    if ((Get-FileSha256 $jsonPath) -ne $script:Profile.QualitiesJsonSha256) {
        throw '汉化插件数据文件校验失败，请重新解压完整的安装包。'
    }
    if (-not [IO.Directory]::Exists($imagesDir)) {
        throw '汉化插件图片文件夹缺失，请重新解压完整的安装包。'
    }
    $pngFiles = @(Get-ChildItem -LiteralPath $imagesDir -Filter '*.png' -File -ErrorAction Stop)
    if ($pngFiles.Count -ne $script:Profile.ImageCount) {
        throw '汉化插件图片数量不正确，请重新解压完整的安装包。'
    }
    foreach ($png in $pngFiles) {
        if ($png.Length -le 0) {
            throw '汉化插件图片文件损坏，请重新解压完整的安装包。'
        }
    }

    return New-Object psobject -Property @{
        Root           = $staging
        BepInExDir     = $bepDir
        TranslationDir = $translationDir
        PluginDir      = $pluginDir
    }
}

function Test-LegacyEntrypointConfig {
    param([string]$Path)
    if (-not [IO.File]::Exists($Path)) {
        return $false
    }
    $lines = [IO.File]::ReadAllLines($Path)
    $inSection = $false
    foreach ($line in $lines) {
        $trimmed = $line.Trim()
        if ($trimmed.StartsWith('[') -and $trimmed.EndsWith(']')) {
            $sectionName = $trimmed.Substring(1, $trimmed.Length - 2).Trim()
            $inSection = ($sectionName -ieq 'Preloader.Entrypoint')
            continue
        }
        if ($inSection -and $line -match '^\s*Type\s*=\s*Camera\s*$') {
            return $true
        }
    }
    return $false
}

function Repair-LegacyEntrypointConfig {
    param([string]$Path)
    if (-not [IO.File]::Exists($Path)) {
        return $false
    }
    $bytes = [IO.File]::ReadAllBytes($Path)
    $hasBom = ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)
    $text = [IO.File]::ReadAllText($Path)
    $newline = "`n"
    if ($text.Contains("`r`n")) {
        $newline = "`r`n"
    } elseif ($text.Contains("`r") -and -not $text.Contains("`n")) {
        $newline = "`r"
    }
    $lines = [regex]::Split($text, '\r\n|\n|\r')
    $inSection = $false
    $changed = $false
    $replacePattern = '^(\s*Type\s*=\s*)Camera(\s*)$'
    for ($i = 0; $i -lt $lines.Length; $i++) {
        $trimmed = $lines[$i].Trim()
        if ($trimmed.StartsWith('[') -and $trimmed.EndsWith(']')) {
            $sectionName = $trimmed.Substring(1, $trimmed.Length - 2).Trim()
            $inSection = ($sectionName -ieq 'Preloader.Entrypoint')
            continue
        }
        if ($inSection -and $lines[$i] -match $replacePattern) {
            $lines[$i] = [regex]::Replace($lines[$i], $replacePattern, '${1}Application${2}', [System.Text.RegularExpressions.RegexOptions]::IgnoreCase)
            $changed = $true
        }
    }
    if ($changed) {
        $newText = [string]::Join($newline, $lines)
        $encoding = New-Object System.Text.UTF8Encoding($hasBom)
        [IO.File]::WriteAllText($Path, $newText, $encoding)
    }
    return $changed
}

function New-InstallPlan {
    param(
        [string]$GamePath,
        [object]$Staging
    )
    $loaderFiles = New-Object System.Collections.ArrayList

    foreach ($name in @('winhttp.dll', 'doorstop_config.ini', '.doorstop_version')) {
        [void]$loaderFiles.Add((New-Object psobject -Property @{
            Relative = $name
            Source   = [IO.Path]::Combine($Staging.BepInExDir, $name)
        }))
    }
    $coreSource = [IO.Path]::Combine($Staging.BepInExDir, 'BepInEx\core')
    foreach ($file in @(Get-ChildItem -LiteralPath $coreSource -File -Recurse -ErrorAction Stop)) {
        $relative = $file.FullName.Substring($Staging.BepInExDir.Length).TrimStart('\')
        [void]$loaderFiles.Add((New-Object psobject -Property @{
            Relative = $relative
            Source   = $file.FullName
        }))
    }

    $pluginDest = [IO.Path]::Combine($GamePath, 'BepInEx\plugins', $script:Profile.PluginFolderName)
    $configPath = [IO.Path]::Combine($GamePath, 'BepInEx\config\BepInEx.cfg')
    $needsConfigRepair = $false
    if ([IO.File]::Exists($configPath)) {
        $needsConfigRepair = Test-LegacyEntrypointConfig $configPath
    }
    $coreBepInEx = [IO.Path]::Combine($coreSource, 'BepInEx.dll')
    $winHttp = [IO.Path]::Combine($Staging.BepInExDir, 'winhttp.dll')

    return New-Object psobject -Property @{
        LoaderFiles         = @($loaderFiles)
        PluginSource        = $Staging.PluginDir
        PluginDest          = $pluginDest
        PluginDllDest       = [IO.Path]::Combine($pluginDest, 'SunlessSeaChineseTranslation.dll')
        QualitiesJsonDest   = [IO.Path]::Combine($pluginDest, 'Data\qualities.json')
        NeedsConfigRepair   = $needsConfigRepair
        ConfigPath          = $configPath
        CoreBepInExDllHash  = (Get-FileSha256 $coreBepInEx)
        WinHttpDllHash      = (Get-FileSha256 $winHttp)
    }
}

function Copy-FileReplacing {
    param(
        [string]$SourcePath,
        [string]$DestinationPath
    )
    if ([IO.File]::Exists($DestinationPath)) {
        $attributes = [int][IO.File]::GetAttributes($DestinationPath)
        $readOnlyBit = [int][IO.FileAttributes]::ReadOnly
        if (($attributes -band $readOnlyBit) -ne 0) {
            [IO.File]::SetAttributes($DestinationPath, [IO.FileAttributes]($attributes -band (-bnot $readOnlyBit)))
        }
    }
    [IO.File]::Copy($SourcePath, $DestinationPath, $true)
    $newAttributes = [int][IO.File]::GetAttributes($DestinationPath)
    $readOnlyFlag = [int][IO.FileAttributes]::ReadOnly
    if (($newAttributes -band $readOnlyFlag) -ne 0) {
        [IO.File]::SetAttributes($DestinationPath, [IO.FileAttributes]($newAttributes -band (-bnot $readOnlyFlag)))
    }
}

function Restore-BackupFile {
    param(
        [string]$BackupPath,
        [string]$DestinationPath
    )
    Copy-FileReplacing $BackupPath $DestinationPath
    if ([IO.File]::Exists($BackupPath) -and [IO.File]::Exists($DestinationPath)) {
        [IO.File]::SetAttributes($DestinationPath, [IO.File]::GetAttributes($BackupPath))
    }
}

function Copy-DirectoryContents {
    param(
        [string]$SourceDirectory,
        [string]$DestinationDirectory
    )
    if (-not [IO.Directory]::Exists($DestinationDirectory)) {
        [void][IO.Directory]::CreateDirectory($DestinationDirectory)
    }
    foreach ($item in @(Get-ChildItem -LiteralPath $SourceDirectory -Force -ErrorAction Stop)) {
        $target = [IO.Path]::Combine($DestinationDirectory, $item.Name)
        if ($item.PSIsContainer) {
            Copy-DirectoryContents $item.FullName $target
        } else {
            Copy-FileReplacing $item.FullName $target
        }
    }
}

function New-Transaction {
    param([string]$GamePath)
    return New-Object psobject -Property @{
        GamePath       = $GamePath
        BackupRoot     = $null
        LoaderItems    = New-Object System.Collections.ArrayList
        PluginDest     = $null
        PluginExisted  = $false
        PluginBackup   = $null
        ConfigPath     = $null
        ConfigBackup   = $null
        ConfigModified = $false
        CreatedDirs    = New-Object System.Collections.ArrayList
        ApplyStarted   = $false
    }
}

function Initialize-BackupRoot {
    param([object]$Transaction)
    if (-not [string]::IsNullOrWhiteSpace($Transaction.BackupRoot)) {
        return
    }
    $stamp = Get-Date -Format 'yyyyMMdd-HHmmss'
    $root = [IO.Path]::Combine($script:DataRoot, 'backups', $stamp)
    $suffix = 2
    while ([IO.Directory]::Exists($root) -or [IO.File]::Exists($root)) {
        $root = [IO.Path]::Combine($script:DataRoot, 'backups', "$stamp-$suffix")
        $suffix++
    }
    [void][IO.Directory]::CreateDirectory($root)
    $Transaction.BackupRoot = $root
    Write-Log "将把被替换的旧文件备份到：$root"
}

function Backup-ExistingTargets {
    param(
        [object]$Transaction,
        [object]$Plan
    )
    foreach ($item in @($Plan.LoaderFiles)) {
        $dest = [IO.Path]::Combine($Transaction.GamePath, $item.Relative)
        if ([IO.Directory]::Exists($dest)) {
            throw "目标位置存在同名文件夹，无法安装：$($item.Relative)"
        }
        $existed = [IO.File]::Exists($dest)
        $backup = $null
        if ($existed) {
            Initialize-BackupRoot $Transaction
            $backup = [IO.Path]::Combine($Transaction.BackupRoot, $item.Relative)
            $parent = [IO.Path]::GetDirectoryName($backup)
            if (-not [IO.Directory]::Exists($parent)) {
                [void][IO.Directory]::CreateDirectory($parent)
            }
            Copy-FileReplacing $dest $backup
        }
        [void]$Transaction.LoaderItems.Add((New-Object psobject -Property @{
            Relative = $item.Relative
            Dest     = $dest
            Existed  = $existed
            Backup   = $backup
        }))
    }

    $Transaction.PluginDest = $Plan.PluginDest
    if ([IO.Directory]::Exists($Plan.PluginDest)) {
        Initialize-BackupRoot $Transaction
        $backupDir = [IO.Path]::Combine($Transaction.BackupRoot, 'BepInEx\plugins', $script:Profile.PluginFolderName)
        Copy-DirectoryContents $Plan.PluginDest $backupDir
        $Transaction.PluginExisted = $true
        $Transaction.PluginBackup = $backupDir
    }

    if ($Plan.NeedsConfigRepair -and [IO.File]::Exists($Plan.ConfigPath)) {
        Initialize-BackupRoot $Transaction
        $backupFile = [IO.Path]::Combine($Transaction.BackupRoot, 'BepInEx\config\BepInEx.cfg')
        $parent = [IO.Path]::GetDirectoryName($backupFile)
        if (-not [IO.Directory]::Exists($parent)) {
            [void][IO.Directory]::CreateDirectory($parent)
        }
        Copy-FileReplacing $Plan.ConfigPath $backupFile
        $Transaction.ConfigPath = $Plan.ConfigPath
        $Transaction.ConfigBackup = $backupFile
    }
}

function Ensure-TrackedDirectory {
    param(
        [object]$Transaction,
        [string]$DirectoryPath
    )
    if ([IO.File]::Exists($DirectoryPath)) {
        throw "目标位置存在同名文件，无法创建文件夹：$DirectoryPath"
    }
    if (-not [IO.Directory]::Exists($DirectoryPath)) {
        [void][IO.Directory]::CreateDirectory($DirectoryPath)
        [void]$Transaction.CreatedDirs.Add($DirectoryPath)
    }
}

function Assert-InstalledFileHash {
    param(
        [string]$Path,
        [string]$ExpectedHash
    )
    if (-not [IO.File]::Exists($Path)) {
        throw "安装后校验失败：缺少文件 $([IO.Path]::GetFileName($Path))。"
    }
    $actual = Get-FileSha256 $Path
    if ($actual -ne $ExpectedHash) {
        throw "安装后校验失败：文件内容不一致 $([IO.Path]::GetFileName($Path))。"
    }
}

function Invoke-InstallApply {
    param(
        [object]$Transaction,
        [object]$Plan
    )
    $gamePath = $Transaction.GamePath
    Ensure-TrackedDirectory $Transaction ([IO.Path]::Combine($gamePath, 'BepInEx'))
    Ensure-TrackedDirectory $Transaction ([IO.Path]::Combine($gamePath, 'BepInEx\core'))
    Ensure-TrackedDirectory $Transaction ([IO.Path]::Combine($gamePath, 'BepInEx\plugins'))

    foreach ($item in @($Plan.LoaderFiles)) {
        $dest = [IO.Path]::Combine($gamePath, $item.Relative)
        if ([IO.Directory]::Exists($dest)) {
            throw "目标位置存在同名文件夹，无法安装：$($item.Relative)"
        }
        Copy-FileReplacing $item.Source $dest
    }

    if ([IO.Directory]::Exists($Plan.PluginDest)) {
        Remove-Item -LiteralPath $Plan.PluginDest -Recurse -Force -ErrorAction Stop
    }
    Ensure-TrackedDirectory $Transaction $Plan.PluginDest
    foreach ($child in @(Get-ChildItem -LiteralPath $Plan.PluginSource -Force -ErrorAction Stop)) {
        if ($child.Name -ieq '说明.txt') {
            continue
        }
        $target = [IO.Path]::Combine($Plan.PluginDest, $child.Name)
        if ($child.PSIsContainer) {
            Copy-DirectoryContents $child.FullName $target
        } else {
            Copy-FileReplacing $child.FullName $target
        }
    }

    if ($Plan.NeedsConfigRepair) {
        $changed = Repair-LegacyEntrypointConfig $Plan.ConfigPath
        if ($changed) {
            $Transaction.ConfigModified = $true
            Write-Log '已修正旧版留下的 BepInEx 启动入口设置（Camera → Application）。'
        }
    }

    Assert-InstalledFileHash $Plan.PluginDllDest $script:Profile.PluginDllSha256
    Assert-InstalledFileHash $Plan.QualitiesJsonDest $script:Profile.QualitiesJsonSha256
    Assert-InstalledFileHash ([IO.Path]::Combine($gamePath, 'BepInEx\core\BepInEx.dll')) $Plan.CoreBepInExDllHash
    Assert-InstalledFileHash ([IO.Path]::Combine($gamePath, 'winhttp.dll')) $Plan.WinHttpDllHash

    $imagesDir = [IO.Path]::Combine($Plan.PluginDest, 'Images')
    if (-not [IO.Directory]::Exists($imagesDir)) {
        throw '安装后校验失败：图片文件夹不存在。'
    }
    $imageCount = @(Get-ChildItem -LiteralPath $imagesDir -Filter '*.png' -File -ErrorAction Stop).Count
    if ($imageCount -ne $script:Profile.ImageCount) {
        throw '安装后校验失败：图片文件数量不正确。'
    }
}

function Invoke-Rollback {
    param([object]$Transaction)
    Write-Log '正在回滚安装...'
    $ok = $true

    if ($Transaction.PluginDest) {
        try {
            if ([IO.Directory]::Exists($Transaction.PluginDest)) {
                [IO.Directory]::Delete($Transaction.PluginDest, $true)
            }
            if ($Transaction.PluginExisted -and $Transaction.PluginBackup -and [IO.Directory]::Exists($Transaction.PluginBackup)) {
                Copy-DirectoryContents $Transaction.PluginBackup $Transaction.PluginDest
            }
        } catch {
            $ok = $false
            Write-Log "回滚插件目录失败：$($_.Exception.Message)"
        }
    }

    foreach ($item in @($Transaction.LoaderItems)) {
        try {
            if ($item.Existed) {
                if ($item.Backup -and [IO.File]::Exists($item.Backup)) {
                    Restore-BackupFile $item.Backup $item.Dest
                } else {
                    $ok = $false
                    Write-Log "回滚失败，备份文件缺失：$($item.Relative)"
                }
            } else {
                if ([IO.File]::Exists($item.Dest)) {
                    [IO.File]::Delete($item.Dest)
                }
            }
        } catch {
            $ok = $false
            Write-Log "回滚文件失败：$($item.Relative) - $($_.Exception.Message)"
        }
    }

    if ($Transaction.ConfigPath -and $Transaction.ConfigBackup -and [IO.File]::Exists($Transaction.ConfigBackup)) {
        try {
            Restore-BackupFile $Transaction.ConfigBackup $Transaction.ConfigPath
        } catch {
            $ok = $false
            Write-Log "回滚配置文件失败：$($_.Exception.Message)"
        }
    }

    $createdDirs = @($Transaction.CreatedDirs | Sort-Object { $_.Length } -Descending)
    foreach ($dirPath in $createdDirs) {
        try {
            if ([IO.Directory]::Exists($dirPath)) {
                $entries = @(Get-ChildItem -LiteralPath $dirPath -Force -ErrorAction Stop)
                if ($entries.Count -eq 0) {
                    [IO.Directory]::Delete($dirPath)
                }
            }
        } catch {
        }
    }

    if ($ok) {
        Write-Log '回滚完成，游戏目录已恢复到安装前状态。'
    } else {
        Write-Log '回滚完成，但部分步骤失败，请查看日志。'
    }
    return $ok
}

$exitCode = 1
try {
    Initialize-Log
    Write-Log '开始运行《Sunless Sea》一键汉化安装程序。'

    $payload = Get-PayloadFiles
    Test-PayloadIntegrity $payload

    $candidate = Resolve-Installation
    Write-Log "游戏目录：$($candidate.Path)"

    Invoke-GamePreflight $candidate

    $staging = Expand-PayloadToStaging $payload
    $plan = New-InstallPlan $candidate.Path $staging

    if ($DryRun) {
        Write-Log '预览模式检查通过，没有修改任何文件。'
        if ($script:UiEnabled) {
            Show-UiInfo "检查通过，可以安装。`r`n`r`n游戏目录：`r`n$($candidate.Path)`r`n`r`n当前为预览模式，没有修改任何文件。" '检查通过'
        }
        $exitCode = 0
    } else {
        $transaction = New-Transaction $candidate.Path
        Backup-ExistingTargets $transaction $plan
        try {
            $transaction.ApplyStarted = $true
            Invoke-InstallApply $transaction $plan
        } catch {
            $applyError = $_.Exception.Message
            Write-Log "安装过程中出错：$applyError"
            Write-Log $_.ScriptStackTrace
            $rollbackOk = $true
            if ($transaction.ApplyStarted) {
                $rollbackOk = Invoke-Rollback $transaction
            }
            if (-not $rollbackOk) {
                throw "安装失败，并且自动恢复没有完全成功。原因：$applyError。备份位置：$($transaction.BackupRoot)"
            }
            throw "安装失败，已自动恢复到安装前的状态。原因：$applyError"
        }

        Write-Log '安装完成，文件校验通过。'
        if ($script:UiEnabled) {
            $successText = "汉化安装完成！`r`n`r`n请点击「确定」关闭本窗口，然后手动启动游戏：`r`n打开 Steam → 库 → 找到 Sunless Sea → 点击「开始游戏」。`r`n`r`n第一次启动游戏时汉化会自动生效，启动可能需要稍等片刻。`r`n详细说明请查看安装包里的「使用说明.txt」。"
            Show-UiInfo $successText '安装完成 - 无光之海汉化'
        } else {
            Write-Log 'SUCCESS: 汉化安装完成。'
        }
        $exitCode = 0
    }
} catch [System.OperationCanceledException] {
    Write-Log "用户取消：$($_.Exception.Message)"
    if ($script:UiEnabled) {
        Show-UiInfo "已取消安装，游戏目录没有被修改。`r`n`r`n需要安装时可以再次双击 Install.cmd。" '已取消安装'
    }
    $exitCode = 0
} catch {
    $errorMessage = $_.Exception.Message
    Write-Log "失败：$errorMessage"
    Write-Log $_.ScriptStackTrace
    if ($script:UiEnabled) {
        $logDisplay = $script:LogFile
        if ([string]::IsNullOrWhiteSpace($logDisplay)) {
            $logDisplay = '%LOCALAPPDATA%\SunlessSeaCN\logs'
        }
        $errorText = "安装没有完成。`r`n`r`n原因：$errorMessage`r`n`r`n可以尝试：`r`n1. 确认游戏已经完全关闭，再重新双击 Install.cmd；`r`n2. 如果提示没有权限，请右键 Install.cmd，选择「以管理员身份运行」；`r`n3. 查看安装包里的「使用说明.txt」。`r`n`r`n详细日志（仅保存在本机）：`r`n$logDisplay"
        Show-UiError $errorText '安装失败 - 无光之海汉化'
    }
    $exitCode = 1
} finally {
    if ($script:StagingRoot -and [IO.Directory]::Exists($script:StagingRoot)) {
        try {
            Remove-Item -LiteralPath $script:StagingRoot -Recurse -Force -ErrorAction SilentlyContinue
        } catch {
        }
    }
}

exit $exitCode

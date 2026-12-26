[CmdletBinding()]
param(
    [string]$Version = '6.0.0'
)

$ErrorActionPreference = 'Stop'

$workspace = $PSScriptRoot
$installerDir = [IO.Path]::Combine($workspace, 'installer')
$distRoot = [IO.Path]::Combine($workspace, 'dist')
$packageName = "SunlessSeaCN-OneClick-$Version"
$stageDir = [IO.Path]::Combine($distRoot, $packageName)
$zipPath = [IO.Path]::Combine($distRoot, "$packageName.zip")

$payloadFiles = @(
    @{
        Name   = 'BepInEx_win_x64_5.4.23.5.zip'
        Sha256 = '82f9878551030f54657792c0740d9d51a09500eeae1fba21106b0c441e6732c4'
        Url    = 'https://github.com/BepInEx/BepInEx/releases/download/v5.4.23.5/BepInEx_win_x64_5.4.23.5.zip'
    },
    @{
        Name   = 'SunlessSeaChineseTranslation_6.0.0.zip'
        Sha256 = 'b368ef0329db4c52fb5efdc5f4b015ccff83a2f6d85ccd0d404d42d6143dd8ca'
        Url    = 'https://github.com/tinygrox/SunlessSeaCN/releases/download/6.0.0/SunlessSeaChineseTranslation_6.0.0.zip'
    }
)
$payloadCacheDir = [IO.Path]::Combine($workspace, '.cache', 'payload')

$licenseFiles = @(
    'SunlessSeaCN-LICENSE.txt',
    'BepInEx-LICENSE.txt',
    'THIRD-PARTY-NOTICES.txt'
)
$textFiles = @('install.ps1', 'Install.cmd', '使用说明.txt', 'licenses\THIRD-PARTY-NOTICES.txt')
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

function Get-Sha256Lower {
    param([string]$Path)
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $stream = [IO.File]::Open($Path, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
    try {
        return ([BitConverter]::ToString($sha.ComputeHash($stream)) -replace '-', '').ToLowerInvariant()
    } finally {
        $stream.Close()
        $sha.Dispose()
    }
}

function Convert-ToCrlf {
    param([string]$Text)
    $normalized = $Text -replace "`r`n", "`n"
    $normalized = $normalized -replace "`r", "`n"
    return ($normalized -replace "`n", "`r`n")
}

function Assert-PrivateTextClean {
    param(
        [string]$FilePath,
        [string]$DisplayName
    )
    $text = [IO.File]::ReadAllText($FilePath)
    $forbidden = New-Object System.Collections.ArrayList

    $buildRootFull = [IO.Path]::GetFullPath($workspace).TrimEnd('\')
    if (-not [string]::IsNullOrWhiteSpace($buildRootFull)) {
        [void]$forbidden.Add(@{ Label = '构建工作目录'; Value = $buildRootFull })
        [void]$forbidden.Add(@{ Label = '构建工作目录（正斜杠）'; Value = ($buildRootFull -replace '\\', '/') })
    }
    $userProfile = [Environment]::GetFolderPath([Environment+SpecialFolder]::UserProfile)
    if (-not [string]::IsNullOrWhiteSpace($userProfile)) {
        [void]$forbidden.Add(@{ Label = '当前用户目录'; Value = $userProfile.TrimEnd('\') })
        [void]$forbidden.Add(@{ Label = '当前用户目录（正斜杠）'; Value = ($userProfile.TrimEnd('\') -replace '\\', '/') })
    }
    $localAppData = [Environment]::GetFolderPath([Environment+SpecialFolder]::LocalApplicationData)
    if (-not [string]::IsNullOrWhiteSpace($localAppData)) {
        [void]$forbidden.Add(@{ Label = '本机 AppData 路径'; Value = $localAppData.TrimEnd('\') })
    }
    $userName = [Environment]::UserName
    if (-not [string]::IsNullOrWhiteSpace($userName) -and $userName.Length -ge 4) {
        [void]$forbidden.Add(@{ Label = '当前用户名'; Value = $userName })
    }
    $computerName = [Environment]::MachineName
    if (-not [string]::IsNullOrWhiteSpace($computerName) -and $computerName.Length -ge 4) {
        [void]$forbidden.Add(@{ Label = '当前计算机名'; Value = $computerName })
    }

    $problems = New-Object System.Collections.ArrayList
    foreach ($entry in $forbidden) {
        if ($text.IndexOf($entry.Value, [System.StringComparison]::OrdinalIgnoreCase) -ge 0) {
            [void]$problems.Add("包含$($entry.Label)")
        }
    }
    if ($text -match '(?<![A-Za-z])[A-Za-z]:\\') {
        [void]$problems.Add('包含盘符绝对路径')
    }
    if ($text -match 'C:/Users/') {
        [void]$problems.Add('包含用户目录绝对路径')
    }

    if ($problems.Count -gt 0) {
        throw "隐私检查未通过：$DisplayName 出现 $($problems -join '、')。"
    }
}

function Write-Utf8TextFile {
    param(
        [string]$Path,
        [string]$Text,
        [bool]$WithBom
    )
    $encoding = New-Object System.Text.UTF8Encoding($WithBom)
    [IO.File]::WriteAllText($Path, $Text, $encoding)
}

Write-Host "准备发布包：$packageName"

foreach ($name in @('install.ps1', 'Install.cmd', '使用说明.txt')) {
    $sourcePath = [IO.Path]::Combine($installerDir, $name)
    if (-not [IO.File]::Exists($sourcePath)) {
        throw "缺少安装包源文件：$name"
    }
}

foreach ($name in $licenseFiles) {
    $licenseSource = [IO.Path]::Combine($installerDir, 'licenses', $name)
    if (-not [IO.File]::Exists($licenseSource)) {
        throw "缺少许可证文件：licenses\$name"
    }
}

foreach ($payload in $payloadFiles) {
    $rootZip = [IO.Path]::Combine($workspace, $payload.Name)
    $cacheZip = [IO.Path]::Combine($payloadCacheDir, $payload.Name)
    $sourceZip = $null
    if ([IO.File]::Exists($rootZip)) {
        $sourceZip = $rootZip
    } elseif ([IO.File]::Exists($cacheZip)) {
        $sourceZip = $cacheZip
    } else {
        if (-not [IO.Directory]::Exists($payloadCacheDir)) {
            [void][IO.Directory]::CreateDirectory($payloadCacheDir)
        }
        $partialZip = $cacheZip + '.part'
        try {
            try {
                [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
            } catch {
            }
            Write-Host "未找到 $($payload.Name)，正在从官方发布地址下载..."
            Invoke-WebRequest -UseBasicParsing -Uri $payload.Url -OutFile $partialZip -TimeoutSec 180 -ErrorAction Stop
            if ([IO.File]::Exists($cacheZip)) {
                [IO.File]::Delete($cacheZip)
            }
            [IO.File]::Move($partialZip, $cacheZip)
        } catch {
            if ([IO.File]::Exists($partialZip)) {
                try { [IO.File]::Delete($partialZip) } catch { }
            }
            throw "下载安装包组件失败：$($payload.Name)。请检查网络后重试，或手动把该文件放到 .cache\payload\ 目录。"
        }
        $sourceZip = $cacheZip
    }
    $actualHash = Get-Sha256Lower $sourceZip
    if ($actualHash -ne $payload.Sha256) {
        throw "安装包组件校验失败：$($payload.Name)"
    }
    $payload.SourcePath = $sourceZip
}

if ([IO.Directory]::Exists($stageDir)) {
    Remove-Item -LiteralPath $stageDir -Recurse -Force
}
if ([IO.File]::Exists($zipPath)) {
    [IO.File]::Delete($zipPath)
}
if (-not [IO.Directory]::Exists($distRoot)) {
    [void][IO.Directory]::CreateDirectory($distRoot)
}
[void][IO.Directory]::CreateDirectory($stageDir)
$stagePayload = [IO.Path]::Combine($stageDir, 'payload')
[void][IO.Directory]::CreateDirectory($stagePayload)
$stageLicenses = [IO.Path]::Combine($stageDir, 'licenses')
[void][IO.Directory]::CreateDirectory($stageLicenses)

$psSource = [IO.File]::ReadAllText([IO.Path]::Combine($installerDir, 'install.ps1'))
$psText = Convert-ToCrlf $psSource
Write-Utf8TextFile ([IO.Path]::Combine($stageDir, 'install.ps1')) $psText $true

$cmdSource = [IO.File]::ReadAllText([IO.Path]::Combine($installerDir, 'Install.cmd'))
if ($cmdSource -match '[^\x00-\x7F]') {
    throw 'Install.cmd 含有非 ASCII 字符，请保持为纯 ASCII 批处理入口。'
}
$cmdText = Convert-ToCrlf $cmdSource
Write-Utf8TextFile ([IO.Path]::Combine($stageDir, 'Install.cmd')) $cmdText $false

$guideSource = [IO.File]::ReadAllText([IO.Path]::Combine($installerDir, '使用说明.txt'))
$guideText = Convert-ToCrlf $guideSource
Write-Utf8TextFile ([IO.Path]::Combine($stageDir, '使用说明.txt')) $guideText $true

foreach ($payload in $payloadFiles) {
    [void][IO.File]::Copy(
        $payload.SourcePath,
        [IO.Path]::Combine($stagePayload, $payload.Name),
        $true
    )
}

foreach ($name in $licenseFiles) {
    $text = Convert-ToCrlf ([IO.File]::ReadAllText([IO.Path]::Combine($installerDir, 'licenses', $name)))
    $withBom = ($name -ieq 'THIRD-PARTY-NOTICES.txt')
    Write-Utf8TextFile ([IO.Path]::Combine($stageLicenses, $name)) $text $withBom
}

foreach ($name in $textFiles) {
    Assert-PrivateTextClean ([IO.Path]::Combine($stageDir, $name)) $name
}

Add-Type -AssemblyName System.IO.Compression.FileSystem
[System.IO.Compression.ZipFile]::CreateFromDirectory(
    $stageDir,
    $zipPath,
    [System.IO.Compression.CompressionLevel]::Optimal,
    $true
)

$archive = [System.IO.Compression.ZipFile]::OpenRead($zipPath)
try {
    $expectedEntries = @(
        "$packageName/Install.cmd",
        "$packageName/install.ps1",
        "$packageName/使用说明.txt",
        "$packageName/licenses/BepInEx-LICENSE.txt",
        "$packageName/licenses/SunlessSeaCN-LICENSE.txt",
        "$packageName/licenses/THIRD-PARTY-NOTICES.txt",
        "$packageName/payload/BepInEx_win_x64_5.4.23.5.zip",
        "$packageName/payload/SunlessSeaChineseTranslation_6.0.0.zip"
    )
    $actualEntries = @()
    foreach ($entry in $archive.Entries) {
        $normalized = $entry.FullName -replace '\\', '/'
        if ($normalized.EndsWith('/')) {
            continue
        }
        if ($normalized.Contains('..') -or $normalized -match '^[A-Za-z]:' -or $normalized.StartsWith('/')) {
            throw "压缩包包含不安全的路径：$normalized"
        }
        $actualEntries += $normalized
    }
    $actualEntries = @($actualEntries | Sort-Object)
    $expectedSorted = @($expectedEntries | Sort-Object)
    if (($actualEntries -join "`n") -ne ($expectedSorted -join "`n")) {
        throw '压缩包内容与预期不一致。'
    }
} finally {
    $archive.Dispose()
}

$zipHash = Get-Sha256Lower $zipPath
Write-Host "打包完成：$zipPath"
Write-Host "压缩包 SHA-256：$zipHash"

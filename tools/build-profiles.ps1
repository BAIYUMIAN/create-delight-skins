<#
  生成 CustomSkinLoader 的 CustomSkinAPI 目录结构

  输入（手工维护）：
    skins/<玩家名>/skin.png     64x64 或 64x32 的 PNG
    skins/<玩家名>/model.txt    default（粗臂）或 slim（细臂），缺省为 default

  输出（自动生成，不要手改）：
    csl/textures/<sha256>.png  文件名就是内容哈希，与 profile 同处一个 root 下
    csl/<玩家名>.json           CSL 实际拉取的 profile
    manifest.json               仅供人看的清单

  依据 CSL 源码 customskinloader/loader/jsonapi/CustomSkinAPI.java：
    toJsonUrl  = root + username + ".json"
    textureUrl = root + "textures/" + hash
    model key  = "default" / "slim"（ModelManager0.models）
    skins 里出现第二个皮肤模型会被 continue 跳过，故每人只写一个 key
#>
[CmdletBinding()]
param(
    [string]$RepoRoot = ''
)

$ErrorActionPreference = 'Stop'
# 5.1 里 param 默认值拿不到 $PSScriptRoot，统一在函数体外解析
if ([string]::IsNullOrWhiteSpace($RepoRoot)) { $RepoRoot = Split-Path -Parent $PSScriptRoot }

$skinsDir = Join-Path $RepoRoot 'skins'
$cslDir   = Join-Path $RepoRoot 'csl'
$texDir   = Join-Path $cslDir  'textures'
$legacyTexDir = Join-Path $RepoRoot 'textures'

if (-not (Test-Path -LiteralPath $skinsDir)) {
    throw "找不到 skins 目录：$skinsDir"
}

# 重建输出目录，避免旧哈希残留
foreach ($d in @($cslDir, $texDir, $legacyTexDir)) {
    if (Test-Path -LiteralPath $d) { Remove-Item -LiteralPath $d -Recurse -Force }
}
New-Item -ItemType Directory -Path $cslDir -Force | Out-Null
New-Item -ItemType Directory -Path $texDir -Force | Out-Null

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$manifest  = @()
$players   = Get-ChildItem -LiteralPath $skinsDir -Directory | Sort-Object Name

Write-Host ("共发现 " + $players.Count + " 个玩家目录") -ForegroundColor Cyan

foreach ($p in $players) {
    $name = $p.Name
    $png  = Join-Path $p.FullName 'skin.png'

    if (-not (Test-Path -LiteralPath $png)) {
        Write-Warning "跳过 $name：缺少 skin.png"
        continue
    }

    # 模型
    $model = 'default'
    $mf = Join-Path $p.FullName 'model.txt'
    if (Test-Path -LiteralPath $mf) {
        $model = (Get-Content -LiteralPath $mf -Raw).Trim().ToLower()
    }
    if ($model -ne 'default' -and $model -ne 'slim') {
        throw "$name 的 model.txt 只能是 default 或 slim，当前是 '$model'"
    }

    # 校验 PNG 签名与尺寸（直接读 IHDR，不依赖 System.Drawing，Actions 上也能跑）
    $bytes = [System.IO.File]::ReadAllBytes($png)
    if ($bytes.Length -lt 24 -or $bytes[0] -ne 0x89 -or $bytes[1] -ne 0x50 -or $bytes[2] -ne 0x4E -or $bytes[3] -ne 0x47) {
        throw "$name 的 skin.png 不是合法 PNG"
    }
    $w = ([int]$bytes[16] -shl 24) -bor ([int]$bytes[17] -shl 16) -bor ([int]$bytes[18] -shl 8) -bor [int]$bytes[19]
    $h = ([int]$bytes[20] -shl 24) -bor ([int]$bytes[21] -shl 16) -bor ([int]$bytes[22] -shl 8) -bor [int]$bytes[23]
    if (-not (($w -eq 64 -and $h -eq 64) -or ($w -eq 64 -and $h -eq 32))) {
        throw "$name 的皮肤尺寸是 ${w}x${h}，只接受 64x64 或 64x32"
    }

    # 哈希 + 落盘材质
    # 文件名带 .png 后缀：CSL 只是把 JSON 里的字符串拼到 textures/ 后面，
    # 带扩展名不影响解析，但能避开 CDN 对无扩展名路径的偶发 404
    $hash = (Get-FileHash -LiteralPath $png -Algorithm SHA256).Hash.ToLower()
    $texName = "$hash.png"
    Copy-Item -LiteralPath $png -Destination (Join-Path $texDir $texName) -Force

    # profile
    $profile = [ordered]@{
        username = $name
        skins    = [ordered]@{ $model = $texName }
    }
    $json = $profile | ConvertTo-Json -Depth 5
    [System.IO.File]::WriteAllText((Join-Path $cslDir "$name.json"), $json + "`n", $utf8NoBom)

    $manifest += [ordered]@{
        name   = $name
        model  = $model
        sha256 = $hash
        file   = $texName
        bytes  = $bytes.Length
    }

    Write-Host ("  {0,-14} {1,-8} {2}" -f $name, $model, $texName)
}

# 清单
$out = [ordered]@{
    note      = 'root 必须带结尾斜杠；profile = root + 名字 + .json，材质 = root + textures/ + 哈希'
    count     = $manifest.Count
    generated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    players   = $manifest
}
[System.IO.File]::WriteAllText((Join-Path $RepoRoot 'manifest.json'), ($out | ConvertTo-Json -Depth 6) + "`n", $utf8NoBom)

Write-Host ""
Write-Host ("完成：玩家 " + $manifest.Count + " 人，材质 " + (Get-ChildItem -LiteralPath $texDir -File).Count + " 份") -ForegroundColor Green

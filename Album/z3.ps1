# =================================================
# LOCALBUM - Offline Photo Album - Organizer
# =================================================

param(
    [string]$lang = ""
)

[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$PSDefaultParameterValues['*:Encoding'] = 'utf8'

# --- Garantir modo STA (necessário em Windows 11 para System.Drawing e Forms) ---
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    Write-Host "[INFO] Reiniciando o script em modo STA (necessario para W11)..."
    powershell.exe -STA -ExecutionPolicy Bypass -File "$PSCommandPath" -lang "$lang"
    exit $LASTEXITCODE   # passa ao Gestor o resultado do script relancado
}

try {
    Add-Type -AssemblyName System.Windows.Forms
    Add-Type -AssemblyName System.Drawing
} catch {
    Write-Host "[AVISO] Alguns componentes visuais nao puderam ser carregados." -ForegroundColor Yellow
}

$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$iniPath = Join-Path $root "config.ini"

# -------------------------------
# Determinar idioma
# -------------------------------
if (-not $lang) { $lang = "pt" }
# Os textos seguem o menu, mas as PASTAS seguem a lingua do album (config.ini): abrir o
# menu em ingles por engano criava "December" ao lado de "novembro"
$albumLang = $lang

if (Test-Path -LiteralPath $iniPath) {
    try {
        $cfg = Get-Content -LiteralPath $iniPath -Encoding UTF8 | Where-Object {$_ -match "="}
        foreach ($line in $cfg) {
            $kv = $line -split "=", 2
            if ($kv[0].Trim().ToLower() -eq "language") {
                $albumLang = $kv[1].Trim().ToLower()
            }
        }
    } catch { }
}

# -------------------------------
# Mensagens multilíngua
# -------------------------------
if ($lang -eq "en") {
    $msg_select_source = "Select the folder containing your photos to organize"
    $msg_select_dest   = "Select the destination folder for your photos (default: Album\Fotos)"
    $msg_cancel        = "No folder selected. Exiting..."
    $msg_done          = "[OK] Organization complete! Photos were grouped by year and month folders."
    $msg_reminder      = ">>> Next, the Manager will ask whether you want to update the album now (option 2)."
    $msg_no_exif       = "No EXIF or valid date - copied to the manual folder"
    $msg_start         = "[INFO] Starting photo organization..."
}
else {
    $msg_select_source = "Escolhe a pasta com as fotos a organizar"
    $msg_select_dest   = "Escolhe a pasta de destino (por defeito: Album\Fotos)"
    $msg_cancel        = "Nenhuma pasta selecionada. A sair..."
    $msg_done          = "[OK] Organizacao concluida! As fotos foram agrupadas por pastas de ano e mes."
    $msg_reminder      = ">>> A seguir, o Gestor pergunta se queres atualizar o album agora (opcao [2])."
    $msg_no_exif       = "Sem data (nome/EXIF) - copiado para a pasta manual"
    $msg_start         = "[INFO] A iniciar a organizacao das fotos..."
}

Write-Host ""
Write-Host $msg_start
Write-Host "-------------------------------------------"

# Verificar exiftool — primeiro na pasta local, depois no PATH
# NOTA: exiftool.exe sozinho é apenas um "lançador" — sem a pasta
# "exiftool_files" ao lado, ele existe mas falha sempre a correr.
# Por isso testamos se realmente funciona (-ver), não só se o ficheiro existe.
$exiftoolFilesDir = Join-Path $root "exiftool_files"
$exiftoolZip      = Join-Path $root "exiftool_files.zip"
if ((Test-Path -LiteralPath $exiftoolZip) -and (-not (Test-Path -LiteralPath $exiftoolFilesDir))) {
    # A pasta exiftool_files pode vir compactada num único .zip (o GitHub Web UI
    # não permite enviar de uma vez uma pasta com muitos ficheiros pequenos)
    try {
        Expand-Archive -LiteralPath $exiftoolZip -DestinationPath $root -Force
        # Esconde-a já, sem esperar pelo próximo arranque do .bat (que só
        # esconde ficheiros que já existiam no início da sessão)
        attrib +h "$exiftoolFilesDir" > $null 2>&1
    } catch { }
}

$exiftoolLocal = Join-Path $root "exiftool.exe"
if (Test-Path -LiteralPath $exiftoolLocal) {
    $env:PATH = "$root;$env:PATH"  # garante que o script o encontra
}

$exiftoolOK = $false
if (Get-Command exiftool -ErrorAction SilentlyContinue) {
    try {
        $verOutput = & exiftool -ver 2>$null
        if ($verOutput -match '^\d') { $exiftoolOK = $true }
    } catch { }
}

if (-not $exiftoolOK) {
    if ($lang -eq "en") {
        Write-Host "[WARNING] exiftool is missing or not working - dates for some videos/HEIC may be inaccurate"
        Write-Host "          Download the FULL package from https://exiftool.org (the .zip contains"
        Write-Host "          'exiftool(-k).exe' AND a folder called 'exiftool_files' - you need BOTH,"
        Write-Host "          the .exe alone will not run). Rename the exe to 'exiftool.exe' and place"
        Write-Host "          it together with the 'exiftool_files' folder in the Album folder."
        $open = Read-Host "Open download page now? (Y/N)"
        if ($open -eq "Y") { Start-Process "https://exiftool.org" }
    } else {
        Write-Host "[AVISO] exiftool esta em falta ou nao funciona - datas de alguns videos/HEIC podem ser imprecisas"
        Write-Host "        Descarrega o pacote COMPLETO em https://exiftool.org (o .zip contem o"
        Write-Host "        'exiftool(-k).exe' E uma pasta chamada 'exiftool_files' - precisas dos DOIS,"
        Write-Host "        o .exe sozinho nao funciona). Renomeia o exe para 'exiftool.exe' e coloca-o"
        Write-Host "        junto com a pasta 'exiftool_files' dentro da pasta Album."
        $open = Read-Host "Abrir pagina de download agora? (S/N)"
        if ($open -eq "S") { Start-Process "https://exiftool.org" }
    }
}

# -------------------------------
# Função: Escolher pasta (sempre no topo)
# -------------------------------
function Select-FolderDialog([string]$description,[string]$initialPath=$null){
    $d = New-Object System.Windows.Forms.FolderBrowserDialog
    $d.Description = $description
    $d.ShowNewFolderButton = $true
    if($initialPath -and (Test-Path -LiteralPath $initialPath)){
        try { $d.SelectedPath = (Resolve-Path -LiteralPath $initialPath) } catch {}
    }

    $top = New-Object System.Windows.Forms.Form
    $top.TopMost = $true
    $top.ShowInTaskbar = $false
    $top.StartPosition = "CenterScreen"

    $res = $d.ShowDialog($top)
    $top.Dispose()

    if($res -eq [System.Windows.Forms.DialogResult]::OK){
        return $d.SelectedPath
    } else {
        return $null
    }
}

# -------------------------------
# Seleção de pastas
# -------------------------------
$src = Select-FolderDialog $msg_select_source
if(-not $src){ Write-Host $msg_cancel; pause; exit }

$defaultDest = Join-Path $root "Fotos"
$dst = Select-FolderDialog $msg_select_dest $defaultDest
if(-not $dst){ Write-Host $msg_cancel; pause; exit }


# Nomes das pastas na lingua do album. Se ja existirem na outra lingua (ex: "agosto" num
# album que agora esta em ingles), usam-se essas, em vez de criar "August" ao lado e partir
# o mesmo mes em dois botoes no album
$ptNames = @("pt-PT", "__FICHEIROS_SEM_DATA - VERIFICAR_MANUALMENTE")
$enNames = @("en-GB", "__FILES_WITHOUT_DATE - CHECK_MANUALLY")
if ($albumLang -eq "en") { $mine = $enNames; $theirs = $ptNames } else { $mine = $ptNames; $theirs = $enNames }
$ci               = [System.Globalization.CultureInfo]::GetCultureInfo($mine[0])
$ciOther          = [System.Globalization.CultureInfo]::GetCultureInfo($theirs[0])
$noDateFolderName = $mine[1]
$noDateOther      = $theirs[1]
if (-not (Test-Path -LiteralPath (Join-Path $dst $noDateFolderName)) -and
    (Test-Path -LiteralPath (Join-Path $dst $noDateOther))) { $noDateFolderName = $noDateOther }

function Get-MonthFolder([datetime]$d) {
    $own   = "$($d.Year)\$($d.ToString('MMMM', $ci))"
    $other = "$($d.Year)\$($d.ToString('MMMM', $ciOther))"
    if (-not (Test-Path -LiteralPath (Join-Path $dst $own)) -and
        (Test-Path -LiteralPath (Join-Path $dst $other))) { return $other }
    return $own
}

# ✅ Inicializar Explorer Shell
$global:ShellApp = New-Object -ComObject Shell.Application

# -------------------------------
# Função: Obter data inteligente
# -------------------------------
# 1️⃣ Detecção por nome do ficheiro
function Get-DateFromName([string]$n){
    $pats = @(
        '(\d{4})(\d{2})(\d{2})[_-](\d{2})(\d{2})(\d{2})',
        '(\d{4})(\d{2})(\d{2})[_-]',
        '(\d{8})[_-]',
        '(\d{4})[-_](\d{2})[-_](\d{2})',
        'PXL_(\d{4})(\d{2})(\d{2})_',
        'IMG_(\d{4})(\d{2})(\d{2})',
        'MVIMG_(\d{4})(\d{2})(\d{2})',
        'Screenshot_(\d{4})(\d{2})(\d{2})',
        'VID_(\d{4})(\d{2})(\d{2})_WA',
        '202\d(\d{2})(\d{2})_(\d{6})',
        'IMG_(\d{4})(\d{2})(\d{2})_(\d{6})',
        'IMG-(\d{4})(\d{2})(\d{2})-WA',
        'GOPR(\d{4})(\d{2})(\d{2})',
        'GH(\d{4})(\d{2})(\d{2})',
        'DSC_(\d{4})(\d{2})(\d{2})',
        'DSC(\d{4})(\d{2})(\d{2})',
        'DSC\d+_(\d{4})(\d{2})(\d{2})',
        'IMG_(\d{4})(\d{2})(\d{2})_(?:\d{6})',
        '(\d{4})(\d{2})(\d{2})'
    )

    foreach($p in $pats){
        if($n -match $p){
            try {
                $y=[int]$matches[1]; $m=[int]$matches[2]; $day=[int]$matches[3]
                # Numeros que parecem datas mas nao sao (ex: FB_IMG_1512123456789
                # dava o ano 1512): ignorar e tentar a data EXIF a seguir
                if ($y -lt 1970 -or $y -gt ((Get-Date).Year + 1)) { continue }
                return (Get-Date -Year $y -Month $m -Day $day)
            } catch {}
        }
    }

    return $null
}

# 2️⃣ Datas via exiftool, lidas em blocos: arrancar o exiftool uma vez por foto custava
# uns 0,3 s cada (meia hora em 5000 fotos). A lista de ficheiros vai num .txt em UTF-8,
# por isso tambem funciona com emojis nos nomes.
# A ordem importa: nos videos do iPhone, CreationDate e a hora local em que se gravou;
# CreateDate esta em UTC e, se o video foi exportado ou cortado, e a data da exportacao.
$exifTags   = @('DateTimeOriginal','CreationDate','CreateDate','MediaCreateDate','TrackCreateDate')
$exifDateOf = @{}   # caminho completo -> data
function Read-ExifDates($list) {
    if (-not $exiftoolOK -or $list.Count -eq 0) { return }
    $tagArgs = @($exifTags | ForEach-Object { "-$_" })
    $argFile = Join-Path ([System.IO.Path]::GetTempPath()) ("localbum_" + [Guid]::NewGuid().ToString("N") + ".txt")
    try {
        for ($i = 0; $i -lt $list.Count; $i += 100) {
            $last = [Math]::Min($i + 99, $list.Count - 1)
            $pct  = [int][Math]::Floor(100 * $i / $list.Count)
            Write-Progress -Activity "$msg_exif ($pct%)" -Status "$i / $($list.Count)" -PercentComplete $pct
            $paths = [string[]]@($list[$i..$last] | ForEach-Object { $_.FullName })
            [System.IO.File]::WriteAllLines($argFile, $paths, (New-Object System.Text.UTF8Encoding($false)))
            $json = @(& exiftool -q -q -j -charset filename=utf8 $tagArgs -d "%Y-%m-%d %H:%M:%S" "-@" $argFile 2>$null) -join "`n"
            if (-not $json.Trim()) { continue }
            $objs = $json | ConvertFrom-Json
            foreach ($o in $objs) {
                foreach ($tag in $exifTags) {
                    $dt = [datetime]::MinValue
                    if ([datetime]::TryParseExact([string]$o.$tag, "yyyy-MM-dd HH:mm:ss",
                            [System.Globalization.CultureInfo]::InvariantCulture,
                            [System.Globalization.DateTimeStyles]::None, [ref]$dt) -and $dt.Year -ge 1970) {
                        $exifDateOf[([string]$o.SourceFile).Replace('/', '\')] = $dt
                        break
                    }
                }
            }
        }
    }
    catch { Write-Host "[AVISO] exiftool: $($_.Exception.Message)" -ForegroundColor Yellow }
    finally {
        if (Test-Path -LiteralPath $argFile) { Remove-Item -LiteralPath $argFile -Force -ErrorAction SilentlyContinue }
        Write-Progress -Activity $msg_exif -Completed
    }
}

function Get-DateSmart($f){
    $byName = Get-DateFromName $f.Name
    if ($byName) { return $byName }
    if ($exifDateOf.ContainsKey($f.FullName)) { return $exifDateOf[$f.FullName] }

# 3️⃣ Windows Date Taken
try {
    $folder = $global:ShellApp.Namespace($f.DirectoryName)
    $item   = $folder.ParseName($f.Name)

    # índices comuns para datas media
    $indexes = @(12,208,206,204)

    foreach ($idx in $indexes) {

        $raw = $folder.GetDetailsOf($item, $idx)

        if ($raw) {

            Write-Host "[WINDOWS RAW idx=$idx]" $raw

            # (o ponto e o traco tambem separam datas em varios paises: 06.08.2025, 6-8-2025)
            $clean = ($raw -replace '[^\d/:.\- ]','').Trim()
            if ($clean -notmatch '\d{4}') { continue }

            try {
                $culture = [System.Globalization.CultureInfo]::CurrentCulture
                $dt = [datetime]::Parse($clean, $culture)

                Write-Host "[WINDOWS DATE OK]" $dt
                return $dt
            }
            catch {}
        }
    }
}
catch {}



    # 4 Sem data válida
    return $null
}

# -------------------------------
# Processar ficheiros
# -------------------------------
# -LiteralPath + filtro pela extensao: funciona mesmo que a pasta de origem
# tenha [ ] no nome (com -Path/-Include, o PowerShell tratava-os como padrao
# de pesquisa e nao encontrava nenhuma foto).
$mediaExts = @('.jpg','.jpeg','.jfif','.png','.gif','.bmp','.webp','.avif','.tif','.tiff','.heic','.heif',
               '.mp4','.m4v','.mov','.webm','.mkv','.avi','.wmv','.mpg','.mpeg','.mts','.m2ts','.3gp','.hevc')
$readErrors = @()
$allSrc = @(Get-ChildItem -LiteralPath $src -Recurse -File -ErrorAction SilentlyContinue -ErrorVariable readErrors)
$files  = @($allSrc | Where-Object { $mediaExts -contains $_.Extension.ToLowerInvariant() })
# O que fica de fora por nao ser foto/video conhecido (mostrado no resumo)
$others = @($allSrc | Where-Object { $mediaExts -notcontains $_.Extension.ToLowerInvariant() })

$z3Total = $files.Count
$z3Done  = 0

$heicCount = ($files | Where-Object { $_.Extension -match '\.(heic|heif)$' }).Count
if ($heicCount -gt 0 -and -not (Get-Command exiftool -ErrorAction SilentlyContinue)) {
    if ($lang -eq "en") {
        Write-Host "[WARNING] $heicCount HEIC file(s) found. Without exiftool, dates may not be detected."
        Write-Host "          Also note: HEIC may not display in Chrome/Firefox on Windows."
    } else {
        Write-Host "[AVISO] $heicCount ficheiro(s) HEIC encontrado(s). Sem exiftool, datas podem nao ser detetadas."
        Write-Host "        Nota: HEIC pode nao exibir no Chrome/Firefox no Windows."
    }
    Write-Host ""
}

$msg_progress = if ($lang -eq "en") { "Organizing photos" } else { "A organizar fotos" }
$msg_exif     = if ($lang -eq "en") { "Reading photo dates" } else { "A ler as datas das fotos" }

# So precisam do exiftool os ficheiros que nao tem a data no nome
$needExif = @($files | Where-Object { -not (Get-DateFromName $_.Name) })
if ($needExif.Count -gt 0) {
    Write-Host "$msg_exif ($($needExif.Count))..."
    Read-ExifDates $needExif
}

# -------------------------------
# Função: copiar um ficheiro para uma pasta sem nunca perder fotos
# -------------------------------
# - conteudo ja existe na pasta (com qualquer nome) ou na quarentena -> salta
# - nome livre                                                       -> copia
# - mesmo nome, conteudo diferente           -> guarda como nome_DUP1, _DUP2...
# - falha (disco cheio, desligado)   -> apaga a copia incompleta e conta como erro
$z3Count = @{ OK = 0; DUP = 0; SKIP = 0; ERRO = 0; SEMDATA = 0 }
$quarantineDir = Join-Path $dst "_corrompidos-corrupted"

# Ficheiros de cada pasta, agrupados por tamanho. So se compara o conteudo quando o
# tamanho e igual, e cada pasta so e lida uma vez, por isso e rapido.
$dirIndex = @{}
function Get-FilesBySize([string]$dir) {
    if (-not $dirIndex.ContainsKey($dir)) {
        $bySize = @{}
        if (Test-Path -LiteralPath $dir) {
            foreach ($x in @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue)) {
                if (-not $bySize.ContainsKey($x.Length)) { $bySize[$x.Length] = New-Object System.Collections.ArrayList }
                [void]$bySize[$x.Length].Add($x.FullName)
            }
        }
        $dirIndex[$dir] = $bySize
    }
    return $dirIndex[$dir]
}

function Copy-MediaSafe($f, [string]$dir) {
    $result = @{ Status = "OK"; Name = $f.Name; Error = "" }
    $newTarget = $null
    try {
        if (!(Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -Force -ErrorAction Stop | Out-Null }

        # Ja existe um ficheiro com exatamente o mesmo conteudo?
        $size = $f.Length
        $same = @()
        foreach ($place in @($dir, $quarantineDir)) {
            $bySize = Get-FilesBySize $place
            if ($bySize.ContainsKey($size)) { $same += @($bySize[$size]) }
        }
        if ($same.Count -gt 0) {
            $hashSrc = (Get-FileHash -Algorithm SHA1 -LiteralPath $f.FullName -ErrorAction Stop).Hash
            foreach ($c in $same) {
                if ((Test-Path -LiteralPath $c) -and
                    (Get-FileHash -Algorithm SHA1 -LiteralPath $c -ErrorAction Stop).Hash -eq $hashSrc) {
                    $result.Status = "SKIP"
                    $result.Name   = [System.IO.Path]::GetFileName($c)
                    return $result
                }
            }
        }

        # Nome livre (ou nome_DUPn, se o nome ja estiver ocupado por outra foto)
        $target   = Join-Path $dir $f.Name
        $dupIndex = 1
        while (Test-Path -LiteralPath $target) {
            $result.Status = "DUP"
            $result.Name   = "{0}_DUP{1}{2}" -f [System.IO.Path]::GetFileNameWithoutExtension($f.Name), $dupIndex, $f.Extension
            $target        = Join-Path $dir $result.Name
            $dupIndex++
        }
        $newTarget = $target
        Copy-Item -LiteralPath $f.FullName -Destination $newTarget -ErrorAction Stop

        $bySize = Get-FilesBySize $dir
        if (-not $bySize.ContainsKey($size)) { $bySize[$size] = New-Object System.Collections.ArrayList }
        [void]$bySize[$size].Add($newTarget)

        # Descongelar pasta de destino
        $frozenFlag = Join-Path $dir "_frozen.flag"
        if (Test-Path -LiteralPath $frozenFlag) { Remove-Item -LiteralPath $frozenFlag -Force -ErrorAction SilentlyContinue }
    }
    catch {
        $result.Status = "ERRO"
        $result.Error  = $_.Exception.Message
        # So se apaga a copia que acabou de falhar, nunca um ficheiro que ja existia
        if ($newTarget -and (Test-Path -LiteralPath $newTarget)) {
            Remove-Item -LiteralPath $newTarget -Force -ErrorAction SilentlyContinue
        }
    }
    return $result
}

foreach($f in $files){
    # Progresso: conta TODOS os ficheiros (copiados, saltados e sem data),
    # para a percentagem chegar sempre aos 100%
    $z3Done++
    $z3Pct = if ($z3Total -gt 0) { [int][Math]::Floor(100 * $z3Done / $z3Total) } else { 100 }
    Write-Progress -Activity "$msg_progress ($z3Pct%)" `
                   -Status "$z3Done / $z3Total ($z3Pct%)" `
                   -CurrentOperation $f.Name `
                   -PercentComplete $z3Pct
    $tag = "[{0}/{1} {2}%]" -f $z3Done, $z3Total, $z3Pct

    $dt = Get-DateSmart $f

    # Sem data, ou data impossivel -> pasta de verificacao manual
    if (-not $dt -or $dt -gt (Get-Date).AddYears(1) -or $dt.Year -lt 1970) {
        $folder = $noDateFolderName
        $noDate = $true
    } else {
        $folder = Get-MonthFolder $dt
        $noDate = $false
    }

    $r = Copy-MediaSafe $f (Join-Path $dst $folder)
    $z3Count[$r.Status]++
    if ($noDate -and ($r.Status -eq "OK" -or $r.Status -eq "DUP")) { $z3Count.SEMDATA++ }
    switch ($r.Status) {
        "OK" {
            if ($noDate) { Write-Host "$tag [WARN] $msg_no_exif : $($f.Name)" }
            else         { Write-Host "$tag [OK] $($f.Name) -> $folder" -ForegroundColor Green }
        }
        "DUP"  { Write-Host "$tag [COPIADO] $($f.Name) (conteudo diferente, guardado como $($r.Name))" }
        "SKIP" { Write-Host "$tag [SKIP] $($f.Name) (duplicado exato de $($r.Name))" }
        "ERRO" {
            Write-Host "$tag [ERRO] $($f.Name): $($r.Error)" -ForegroundColor Red
        }
    }
}
Write-Progress -Activity $msg_progress -Completed

Write-Host ""
Write-Host "-------------------------------------------"
# --- Resumo: tudo o que estava na origem tem de aparecer aqui ---
$otherList = (@($others | Group-Object { $_.Extension.ToLowerInvariant() } | Sort-Object Count -Descending |
               ForEach-Object { "{0} ({1})" -f $(if ($_.Name) { $_.Name } else { "?" }), $_.Count }) -join ", ")
$copied    = $z3Count.OK + $z3Count.DUP

if ($lang -eq "en") {
    Write-Host "  Photos/videos found:      $z3Total"
    Write-Host "  Copied:                   $copied  (without date: $($z3Count.SEMDATA))"
    Write-Host "  Already there (identical): $($z3Count.SKIP)"
    if ($others.Count -gt 0)     { Write-Host "  Other files left out:     $($others.Count) -> $otherList" -ForegroundColor Yellow }
    if ($z3Count.ERRO -gt 0)     { Write-Host "  NOT copied (errors):      $($z3Count.ERRO)" -ForegroundColor Red }
    if ($readErrors.Count -gt 0) { Write-Host "  Folders that could not be read: $($readErrors.Count) -> $($readErrors[0].TargetObject)" -ForegroundColor Red }
} else {
    Write-Host "  Fotos/videos encontrados: $z3Total"
    Write-Host "  Copiados:                 $copied  (sem data: $($z3Count.SEMDATA))"
    Write-Host "  Ja existiam (iguais):     $($z3Count.SKIP)"
    if ($others.Count -gt 0)     { Write-Host "  Outros ficheiros, deixados de fora: $($others.Count) -> $otherList" -ForegroundColor Yellow }
    if ($z3Count.ERRO -gt 0)     { Write-Host "  NAO copiados (erro):      $($z3Count.ERRO)" -ForegroundColor Red }
    if ($readErrors.Count -gt 0) { Write-Host "  Pastas que nao se conseguiram ler: $($readErrors.Count) -> $($readErrors[0].TargetObject)" -ForegroundColor Red }
}
Write-Host ""

if ($z3Count.ERRO -gt 0 -or $readErrors.Count -gt 0) {
    if ($lang -eq "en") {
        Write-Host "[ATTENTION] Some files were NOT copied. Do NOT delete the originals. Fix the cause (free space, disk disconnected...) and run option 1 again." -ForegroundColor Red
    } else {
        Write-Host "[ATENCAO] Houve ficheiros que NAO foram copiados. NAO apagues os originais. Resolve a causa (espaco livre, disco desligado...) e corre a opcao 1 outra vez." -ForegroundColor Red
    }
} elseif ($z3Total -eq 0) {
    if ($lang -eq "en") { Write-Host "[WARNING] No photos or videos were found in the folder you chose." -ForegroundColor Yellow }
    else                { Write-Host "[AVISO] Nao foi encontrada nenhuma foto ou video na pasta escolhida." -ForegroundColor Yellow }
} else {
    Write-Host $msg_done -ForegroundColor Green
}
Write-Host $msg_reminder
Write-Host ""
# Codigo 10 = organizacao concluida. O Gestor (.bat) usa-o para perguntar
# se queres atualizar o album logo a seguir (em vez de pedir "prima uma tecla").
exit 10

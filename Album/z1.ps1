# =================================================
# LOCAlbum - Offline Photo Album - Generator (2025)
# =================================================
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
$PSDefaultParameterValues['*:Encoding'] = 'utf8'

# --- Garantir modo STA (necessário em Windows 11 para System.Drawing) ---
if ([Threading.Thread]::CurrentThread.ApartmentState -ne 'STA') {
    Write-Host "[INFO] Reiniciando o script em modo STA..."
    powershell.exe -STA -ExecutionPolicy Bypass -File "$PSCommandPath" @args
    exit
}

# --- Datas sempre AAAA-MM-DD HH:MM:SS, seja qual for o pais do Windows ---
# (na Dinamarca/Finlandia a hora saia 10.05.07 e na Tailandia saia o ano 2568)
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture

# --- Assemblies base ---
Add-Type -AssemblyName System.Drawing

# =================================================
# Caminhos base
# =================================================
$root         = Split-Path -Parent $MyInvocation.MyCommand.Path
$base         = Join-Path $root "Fotos"
$templatePath = Join-Path $root "template.html"
$iniPath      = Join-Path $root "config.ini"
$cachePath    = Join-Path $root "localbum-cache.json"
$albumRoot    = Split-Path $root -Parent
$thumbRoot    = Join-Path $albumRoot "Album\Thumbnails"
$convertedRoot = Join-Path $albumRoot "Album\Converted"

Write-Host ""
Write-Host "====================================================="
Write-Host "           LOCALBUM - OFFLINE PHOTO ALBUM            "
Write-Host "====================================================="
Write-Host ""
Write-Host "Lendo fotos em: $base"
Write-Host ""

# =================================================
# Tiny INI Reader + criação interactiva (versão antiga)
# =================================================
# Pede a data de nascimento ate ser valida (ou vazia). Aceita 2024-11-29 e 29/11/2024.
# Antes, uma data noutro formato era aceite sem aviso e a idade nunca aparecia.
function Read-Birthdate([string]$Prompt, [string]$MsgInvalid) {
    while ($true) {
        $txt = ([string](Read-Host $Prompt)).Trim()
        if (-not $txt) { return "" }
        $y = 0; $m = 0; $d = 0
        if     ($txt -match '^(\d{4})[-/. ](\d{1,2})[-/. ](\d{1,2})$') { $y = [int]$matches[1]; $m = [int]$matches[2]; $d = [int]$matches[3] }
        elseif ($txt -match '^(\d{1,2})[-/. ](\d{1,2})[-/. ](\d{4})$') { $y = [int]$matches[3]; $m = [int]$matches[2]; $d = [int]$matches[1] }
        try {
            $bd = [datetime]::new($y, $m, $d)
            Write-Host "    -> $($bd.ToString('yyyy-MM-dd'))" -ForegroundColor Green
            return $bd.ToString('yyyy-MM-dd')
        } catch {
            Write-Host "    $MsgInvalid" -ForegroundColor Yellow
        }
    }
}

$cfg = @{}
if (Test-Path -LiteralPath $iniPath) {
    Get-Content -LiteralPath $iniPath -Encoding UTF8 | ForEach-Object {
        $line = $_.Trim()
        if ($line -match '^\s*#') { return }
        if ($line -match '^\[')   { return }
        if ($line -match '^\s*$') { return }
        $kv = $line -split '=', 2
        if ($kv.Count -eq 2) {
            $k = $kv[0].Trim().ToLower()
            $v = $kv[1].Trim()
            $cfg[$k] = $v
        }
    }
}
else {
    Write-Host "Nenhum ficheiro config.ini foi encontrado."
    Write-Host "Vamos criar um album novo com as tuas preferencias:"
    Write-Host ""

    $cfg = @{}

    Write-Host ""
    Write-Host "====================================================="
    Write-Host "Escolhe o idioma / Choose language:"
    Write-Host "[1] Portugues"
    Write-Host "[2] English"
    Write-Host "====================================================="
    $choice = Read-Host "Seleciona uma opcao [1-2]"
    switch ($choice) {
        "2" { $lang = "en" }
        default { $lang = "pt" }
    }
    $cfg['language'] = $lang
    Write-Host ""

    if ($cfg['language'] -eq 'en') {
        Write-Host ""
        Write-Host "Please enter two quick details to create your new album:"
        Write-Host ""

        # Show example screenshot (help)
        $screenshot = Join-Path $root "ajuda_album.png"
        if (Test-Path -LiteralPath $screenshot) {
            try {
                Add-Type -AssemblyName System.Windows.Forms
                Add-Type -AssemblyName System.Drawing

                $form = New-Object System.Windows.Forms.Form
                $form.Text = "Help - LOCALBUM"
                $form.StartPosition = "Manual"
                $form.Left = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Width - 840
                $form.Top  = 100
                $form.Width = 700
                $form.Height = 600
                $form.FormBorderStyle = 'FixedSingle'
                $form.MaximizeBox = $false
                $form.MinimizeBox = $false
                $form.TopMost = $true

                $pic = New-Object System.Windows.Forms.PictureBox
                $pic.Image = [System.Drawing.Image]::FromFile($screenshot)
                $pic.SizeMode = 'Zoom'
                $pic.Dock = 'Fill'

                $form.Controls.Add($pic)
                $form.Add_Shown({$form.Activate()})
                $null = $form.ShowDialog()
            } catch {
                # fallback
                Start-Process $screenshot
            }

            Write-Host ">>> An example image was opened to show where the title and age appear."
            Write-Host "Close the image window and continue here."
            Write-Host ""
        }

        $cfg['display_name'] = Read-Host "1/2 - Album name to show as Album title (ex: Ines Memories)"
        $cfg['birthdate']    = Read-Birthdate "2/2 - Birthdate (OPTIONAL), ideal for albums with photos from birth onwards (YYYY-MM-DD)" "Invalid date. Use YYYY-MM-DD, for example 2024-11-29 (or just press Enter to skip)."
        $cfg['theme']        = "dark"
        $cfg['page_title']   = "LOCALBUM - Offline Photo Album"
        $cfg['donate_url']   = "https://www.paypal.me/rubsil"
        $cfg['author']       = "Ruben Silva"
        $cfg['project_name'] = "LOCALBUM - Offline Photo Album"
        Write-Host ""
        Write-Host "Configuration saved to config.ini"
    }
    else {
        Write-Host ""
        Write-Host "Introduz 2 dados rapidos para criar o teu novo album:"
        Write-Host ""

        # Mostrar screenshot explicativo
        $screenshot = Join-Path $root "ajuda_album.png"
        if (Test-Path -LiteralPath $screenshot) {
            try {
                Add-Type -AssemblyName System.Windows.Forms
                Add-Type -AssemblyName System.Drawing

                $form = New-Object System.Windows.Forms.Form
                $form.Text = "Ajuda - LOCALBUM"
                $form.StartPosition = "Manual"
                $form.Left = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea.Width - 840
                $form.Top  = 100
                $form.Width = 700
                $form.Height = 600
                $form.FormBorderStyle = 'FixedSingle'
                $form.MaximizeBox = $false
                $form.MinimizeBox = $false
                $form.TopMost = $true

                $pic = New-Object System.Windows.Forms.PictureBox
                $pic.Image = [System.Drawing.Image]::FromFile($screenshot)
                $pic.SizeMode = 'Zoom'
                $pic.Dock = 'Fill'

                $form.Controls.Add($pic)
                $form.Add_Shown({$form.Activate()})
                $null = $form.ShowDialog()
            } catch {
                Start-Process $screenshot
            }

            Write-Host ">>> Uma imagem de exemplo foi aberta para mostrar onde o titulo e a idade aparecem."
            Write-Host "Fecha a imagem e continua aqui."
            Write-Host ""
        }

        $cfg['display_name'] = Read-Host "1/2 - Nome do album para mostrar como titulo (ex: Memorias da Ines)"
        $cfg['birthdate']    = Read-Birthdate "2/2 - Data de nascimento (OPCIONAL), ideal para albuns com fotos desde a nascenca para mostrar a idade do bebe/crianca nas fotos (AAAA-MM-DD)" "Data invalida. Usa AAAA-MM-DD, por exemplo 2024-11-29 (ou so Enter para saltar)."
        $cfg['theme']        = "dark"
        $cfg['page_title']   = "LOCALBUM - Offline Photo Album"
        $cfg['donate_url']   = "https://www.paypal.me/rubsil"
        $cfg['author']       = "Ruben Silva"
        $cfg['project_name'] = "LOCALBUM - Offline Photo Album"
        Write-Host ""
        Write-Host "Ficheiro config.ini criado com sucesso!"
    }

    # Gravar config.ini e ocultar
    $lines = @()
    foreach ($k in $cfg.Keys) { $lines += "$k=$($cfg[$k])" }
    Set-Content -LiteralPath $iniPath -Value $lines -Encoding UTF8
    attrib +h "$iniPath" > $null 2>&1
    Write-Host ""
    Write-Host "Ficheiro config.ini guardado e ocultado em:"
    Write-Host "  $iniPath"
    Write-Host ""
}

# =================================================
# Defaults finais (garantir tudo definido)
# =================================================
function Sanitize($val, $def) {
    if ([string]::IsNullOrWhiteSpace($val)) { return $def }
    # Remove apenas quebras de linha (que partiriam o config.ini).
    # Antes removia ':' e '=', o que partia o URL dos donativos (https//...).
    return ($val -replace '[\r\n]+',' ').Trim()
}

# =================================================
# Gravar ficheiros OCULTOS (caches do LOCAlbum)
# =================================================
# Regra do proprio Windows: substituir um ficheiro oculto com Set-Content /
# WriteAllText falha com "Acesso negado". Antes, isto fazia com que as caches
# nunca fossem actualizadas depois da primeira vez. Aqui tira-se primeiro o
# atributo oculto, grava-se, e volta-se a ocultar.
function Write-HiddenFile([string]$Path, [string]$Text) {
    if (Test-Path -LiteralPath $Path) {
        try { [System.IO.File]::SetAttributes($Path, [System.IO.FileAttributes]::Normal) } catch { }
    }
    [System.IO.File]::WriteAllText($Path, [string]$Text, (New-Object System.Text.UTF8Encoding($true)))
    try { [System.IO.File]::SetAttributes($Path, [System.IO.FileAttributes]::Hidden) } catch { }
}

$cfg['language']     = Sanitize $cfg['language']     'pt'
$cfg['display_name'] = Sanitize $cfg['display_name'] 'Memórias'
$cfg['page_title']   = Sanitize $cfg['page_title']   'LOCALBUM - Offline Photo Album'
$cfg['birthdate']    = Sanitize $cfg['birthdate']    ''
$cfg['theme']        = Sanitize $cfg['theme']        'dark'
$cfg['donate_url']   = Sanitize $cfg['donate_url']   'https://www.paypal.me/rubsil'
$cfg['author']       = Sanitize $cfg['author']       'Ruben Silva'
$cfg['project_name'] = Sanitize $cfg['project_name'] 'LOCALBUM - Offline Photo Album'

# =================================================
# Verificar exiftool — sempre pelo caminho local, nunca pelo PATH do sistema
# (evita depender de o exiftool ter sido encontrado antes numa outra sessão)
# =================================================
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

$exiftoolExe = $null
$exiftoolLocal = Join-Path $root "exiftool.exe"
if (Test-Path -LiteralPath $exiftoolLocal) {
    try {
        $verOutput = & $exiftoolLocal -ver 2>$null
        if ($verOutput -match '^\d') { $exiftoolExe = $exiftoolLocal }
    } catch { }
}
if ($exiftoolExe) {
    Write-Host "[OK] exiftool encontrado e funcional" -ForegroundColor Green
} else {
    if ($cfg['language'] -eq 'en') {
        Write-Host "[INFO] exiftool not working - dates for some HEIC/videos may be inaccurate"
    } else {
        Write-Host "[INFO] exiftool nao esta a funcionar - datas de alguns HEIC/videos podem ser imprecisas"
    }
}

# =================================================
# Verificar FFmpeg — sempre pelo caminho local, nunca pelo PATH do sistema
# =================================================
$ffmpegCmd = $null
$ffmpegLocal = Join-Path $root "ffmpeg.exe"
if (Test-Path -LiteralPath $ffmpegLocal) {
    $ffmpegCmd = $ffmpegLocal
    Write-Host "[OK] ffmpeg.exe encontrado na pasta Album" -ForegroundColor Green
} else {
    if ($cfg['language'] -eq 'en') {
        Write-Host "[INFO] ffmpeg.exe not found - video thumbnails will not be generated"
        Write-Host "       Download static build from https://ffmpeg.org (Windows > gyan.dev > ffmpeg-release-essentials)"
        Write-Host "       Place ffmpeg.exe in the Album folder alongside exiftool.exe"
    } else {
        Write-Host "[INFO] ffmpeg.exe nao encontrado - thumbnails de video nao serao gerados"
        Write-Host "       Descarrega a versao estatica em https://ffmpeg.org (Windows > gyan.dev > ffmpeg-release-essentials)"
        Write-Host "       Coloca o ffmpeg.exe na pasta Album ao lado do exiftool.exe"
    }
}

# Nome da página de saída
if ($cfg['language'] -eq 'en') { $outName = "View album.html" }
else                            { $outName = "Ver album.html" }

$out = Join-Path (Split-Path $root -Parent) $outName
Write-Host "Gerando HTML em: $out"
Write-Host ""

# =================================================
# Traduções PT / EN para mensagens do modo incremental
# =================================================
if ($cfg['language'] -eq 'en') {
    $msg_processing  = "Processing photos..."
    $msg_scanning    = "Scanning folders..."
    $msg_using_cache = "Using cache (previously processed files)..."
    $msg_cache_saved = "Cache updated."
} else {
    $msg_processing  = "Processando fotos..."
    $msg_scanning    = "A analisar pastas..."
    $msg_using_cache = "A usar cache (ficheiros já processados)..."
    $msg_cache_saved = "Cache atualizado."
}

# =================================================
# Carregar cache incremental
# =================================================
$cache = @{}
if (Test-Path -LiteralPath $cachePath) {
    try {
        $json = Get-Content -LiteralPath $cachePath -Raw -Encoding UTF8
        if ($json) {
            ($json | ConvertFrom-Json) | ForEach-Object {
                if ($_.key) { $cache[$_.key] = $_ }
            }
        }
    } catch {
        Write-Host "Aviso: cache inválida → será reconstruída."
        $cache = @{}
    }
}

# Versao das regras de analise. Quando o LOCALBUM melhora (ex: datas dos videos do
# iPhone), muda-se este numero e o album e todo re-analisado UMA vez, sem ser preciso
# escolher a opcao [B]. As miniaturas que ja existem sao aproveitadas.
$cacheVersion = "2"
$forceRescan  = -not ($cache.ContainsKey("__versao") -and $cache["__versao"].date -eq $cacheVersion)
if ($forceRescan) {
    $cache = @{}
    Write-Host $msg_scanning
} else {
    Write-Host "$msg_using_cache ($($cache.Count) entradas)"
}

# =================================================
# Formatos aceites (manter igual a lista do z3.ps1)
# =================================================
$videoExts = @(".mp4", ".m4v", ".mov", ".webm", ".mkv", ".avi", ".wmv", ".mpg", ".mpeg", ".mts", ".m2ts", ".3gp", ".hevc")
$mediaExts = $videoExts + @(".jpg", ".jpeg", ".jfif", ".png", ".gif", ".bmp", ".webp", ".avif", ".tif", ".tiff", ".heic", ".heif")

# So fotos e videos: um .txt ou .json esquecido numa pasta aparecia no album como foto vazia
function Get-MediaFiles([string]$Dir) {
    return @(Get-ChildItem -LiteralPath $Dir -File | Where-Object { $mediaExts -contains $_.Extension.ToLower() })
}

# =================================================
# Função: data pelo nome do ficheiro (é sempre a primeira a ser tentada)
# =================================================
$namePatterns = @(
    # Com hora (prioridade máxima)
    'PXL_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})',
    'MVIMG_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})',
    'PANO_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})',
    'Screenshot_(\d{4})(\d{2})(\d{2})[_-](\d{2})(\d{2})(\d{2})',
    'IMG_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})',
    'VID_(\d{4})(\d{2})(\d{2})_(\d{2})(\d{2})(\d{2})',
    '(\d{4})(\d{2})(\d{2})[_-](\d{2})(\d{2})(\d{2})',
    # "WhatsApp Image 2025-08-06 at 14.23.11", "Captura de ecra 2025-08-06 142311"
    '(\d{4})-(\d{2})-(\d{2})(?: at | às | as |[ _-])(\d{2})[.-]?(\d{2})[.-]?(\d{2})(?!\d)',
    # Sem hora (fallback)
    'PXL_(\d{4})(\d{2})(\d{2})_',
    'MVIMG_(\d{4})(\d{2})(\d{2})',
    'PANO_(\d{4})(\d{2})(\d{2})',
    'Screenshot_(\d{4})(\d{2})(\d{2})',
    'IMG_(\d{4})(\d{2})(\d{2})',
    'IMG-(\d{4})(\d{2})(\d{2})-WA',
    'IMG-(\d{4})(\d{2})(\d{2})',
    'VID_(\d{4})(\d{2})(\d{2})',
    'VID-(\d{4})(\d{2})(\d{2})-WA',
    'VID-(\d{4})(\d{2})(\d{2})',
    'PTT-(\d{4})(\d{2})(\d{2})-WA',
    'GOPR(\d{4})(\d{2})(\d{2})',
    'GH(\d{4})(\d{2})(\d{2})',
    'DSC_(\d{4})(\d{2})(\d{2})',
    'DSC\d+_(\d{4})(\d{2})(\d{2})',
    'photo_(\d{4})-(\d{2})-(\d{2})',
    'video_(\d{4})-(\d{2})-(\d{2})',
    'signal-(\d{4})-(\d{2})-(\d{2})',
    '(\d{4})(\d{2})(\d{2})[_-]',
    '(\d{4})[-_](\d{2})[-_](\d{2})',
    '(\d{4})(\d{2})(\d{2})'
)
function Get-DateFromName([string]$FileName) {
    $nameNoExt = [IO.Path]::GetFileNameWithoutExtension($FileName)
    foreach ($pat in $namePatterns) {
        if ($nameNoExt -match $pat) {
            try {
                $yr=[int]$matches[1]; $mo=[int]$matches[2]; $dy=[int]$matches[3]
                if ($yr -ge 1970 -and $yr -le 2100 -and $mo -ge 1 -and $mo -le 12 -and $dy -ge 1 -and $dy -le 31) {
                    if ($matches[4] -and $matches[5] -and $matches[6]) {
                        $hh=[int]$matches[4]; $mm=[int]$matches[5]; $ss=[int]$matches[6]
                        if ($hh -le 23 -and $mm -le 59 -and $ss -le 59) {
                            return (Get-Date -Year $yr -Month $mo -Day $dy -Hour $hh -Minute $mm -Second $ss).ToString("yyyy-MM-dd HH:mm:ss")
                        }
                    }
                    return (Get-Date -Year $yr -Month $mo -Day $dy).ToString("yyyy-MM-dd")
                }
            } catch {}
        }
    }
    return $null
}

# =================================================
# Função: barra de progresso
# =================================================
# Actualiza por tempo (4 vezes por segundo) e nao por numero de fotos: assim anda sempre
# de seguida, quer as fotos sejam rapidas ou lentas, sem atrasar a analise.
$barClock = [System.Diagnostics.Stopwatch]::StartNew()
$barLast  = -1000
function Show-Bar([int]$Done, [int]$Total, [string]$FileName) {
    if ($Total -le 0 -or ($barClock.ElapsedMilliseconds - $script:barLast) -lt 250) { return }
    $pct = [int][Math]::Min(100, [Math]::Floor(100 * $Done / $Total))
    Write-Progress -Activity "$msg_processing ($pct%)" -Status "$Done / $Total ($pct%)" `
                   -CurrentOperation $FileName -PercentComplete $pct
    $script:barLast = $barClock.ElapsedMilliseconds
}

# =================================================
# Função: data pelo exiftool
# =================================================
# O caminho vai num .txt em UTF-8 para funcionar com emojis nos nomes. A ordem importa:
# nos videos do iPhone, CreationDate e a hora local em que se gravou; CreateDate esta em
# UTC e, se o video foi exportado ou cortado, e a data da exportacao.
$exifArgFile = Join-Path ([System.IO.Path]::GetTempPath()) ("localbum_" + [Guid]::NewGuid().ToString("N") + ".txt")
function Get-ExifToolDate([string]$Path) {
    try {
        [System.IO.File]::WriteAllText($exifArgFile, $Path, (New-Object System.Text.UTF8Encoding($false)))
        $found = & $exiftoolExe -charset filename=utf8 -DateTimeOriginal -CreationDate -CreateDate `
                    -MediaCreateDate -TrackCreateDate -s -s -s `
                    -d "%Y-%m-%d %H:%M:%S" "-@" $exifArgFile 2>$null |
                    Where-Object { $_ -match '^(19[7-9]|2\d\d)\d-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$' } |
                    Select-Object -First 1
        if ($found) { return ([string]$found).Trim() }
    } catch {}
    return $null
}

# So e usado quando nem o nome nem a propria foto dizem a data. Arrancar o exiftool custa
# muito mais do que ler um ficheiro, por isso le logo as 50 seguintes na mesma situacao.
$exifDateOf = @{}    # caminho completo -> data ("" = o exiftool nao encontrou nenhuma)
function Get-ExifToolDateFast([string]$Path, $Queue) {
    if (-not $exifDateOf.ContainsKey($Path)) {
        $block = New-Object System.Collections.Generic.List[string]
        $block.Add($Path)
        foreach ($q in $Queue) {
            if ($block.Count -ge 50) { break }
            if ($q -ne $Path -and -not $exifDateOf.ContainsKey($q)) { $block.Add($q) }
        }
        try {
            [System.IO.File]::WriteAllLines($exifArgFile, $block.ToArray(), (New-Object System.Text.UTF8Encoding($false)))
            $json = @(& $exiftoolExe -q -q -j -charset filename=utf8 -DateTimeOriginal -CreationDate -CreateDate `
                        -MediaCreateDate -TrackCreateDate -d "%Y-%m-%d %H:%M:%S" "-@" $exifArgFile 2>$null) -join "`n"
            $objs = $json | ConvertFrom-Json
            foreach ($o in $objs) {
                $found = ""
                foreach ($tag in @('DateTimeOriginal','CreationDate','CreateDate','MediaCreateDate','TrackCreateDate')) {
                    if ([string]$o.$tag -match '^(19[7-9]|2\d\d)\d-\d{2}-\d{2} \d{2}:\d{2}:\d{2}$') { $found = [string]$o.$tag; break }
                }
                $exifDateOf[([string]$o.SourceFile).Replace('/', '\')] = $found
            }
        } catch {}
        # Se o bloco falhou para esta foto, tenta-se so com ela
        if (-not $exifDateOf.ContainsKey($Path)) { $exifDateOf[$Path] = [string](Get-ExifToolDate $Path) }
    }
    if ($exifDateOf[$Path]) { return $exifDateOf[$Path] }
    return $null
}

# =================================================
# Função: apagar a miniatura de uma foto que foi substituida por outra com o mesmo nome
# =================================================
# (ex: apagaste a IMG_1 e deste esse nome a IMG_1_DUP1). A miniatura antiga e mais recente
# do que a foto, por isso parecia valida e ficava a mostrar a foto apagada.
function Remove-OldCopy([bool]$Replaced, [string]$Path) {
    if ($Replaced -and (Test-Path -LiteralPath $Path)) {
        Remove-Item -LiteralPath $Path -Force -ErrorAction SilentlyContinue
    }
}

# =================================================
# Função: gerar thumbnail (250px, qualidade 70)
# =================================================
function New-Thumbnail {
    param(
        [string]$SourcePath,
        [string]$ThumbPath,
        [long]$SourceTicks
    )

    # Se a thumbnail existe e é mais recente → skip
    if (Test-Path -LiteralPath $ThumbPath) {
        if ( (Get-Item -LiteralPath $ThumbPath -Force).LastWriteTimeUtc.Ticks -ge $SourceTicks ) {
            return
        }
    }

    $img = $null; $bmp = $null; $g = $null
    try {
        # Criar pasta se não existir
        $dir = Split-Path $ThumbPath -Parent
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }

        $img = [System.Drawing.Image]::FromFile($SourcePath)

        # ── Corrigir orientação EXIF (tag 0x0112) antes de redimensionar ──
        # Sem isto, fotos verticais (ex: iPhone) ficam de lado na miniatura,
        # embora apareçam corretas no visualizador grande (o browser já roda
        # o ficheiro original sozinho).
        try {
            $ORIENTATION_ID = 0x0112
            if ($img.PropertyIdList -contains $ORIENTATION_ID) {
                $orientation = [byte]($img.GetPropertyItem($ORIENTATION_ID).Value[0])
                switch ($orientation) {
                    2 { $img.RotateFlip([System.Drawing.RotateFlipType]::RotateNoneFlipX) }
                    3 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipNone) }
                    4 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate180FlipX) }
                    5 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipX) }
                    6 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate90FlipNone) }
                    7 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipX) }
                    8 { $img.RotateFlip([System.Drawing.RotateFlipType]::Rotate270FlipNone) }
                    default { } # 1 = normal, nada a fazer
                }
            }
        } catch { }

        $maxW = 250
        $maxH = 250
        $ratio = [Math]::Min($maxW / $img.Width, $maxH / $img.Height)
        if ($ratio -gt 1) { $ratio = 1 }

        $newW = [int]($img.Width  * $ratio)
        $newH = [int]($img.Height * $ratio)

        $bmp = New-Object System.Drawing.Bitmap($newW, $newH)
        $g = [System.Drawing.Graphics]::FromImage($bmp)
        $g.InterpolationMode = 7
        $g.SmoothingMode     = 2
        $g.PixelOffsetMode   = 2
        $g.CompositingQuality= 2
        $g.DrawImage($img, 0, 0, $newW, $newH)

        # JPEG encoder 70%
        $codec = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() |
                 Where-Object { $_.MimeType -eq "image/jpeg" } |
                 Select-Object -First 1

        $params = New-Object System.Drawing.Imaging.EncoderParameters(1)
        $params.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter(
            [System.Drawing.Imaging.Encoder]::Quality, 70L
        )

        $bmp.Save($ThumbPath, $codec, $params)

    } catch {
        # Evitar letras vermelhas → ignorar erros, mas sem deixar uma miniatura a meio
        # (ex: disco cheio), que depois passava por boa
        if (Test-Path -LiteralPath $ThumbPath) { Remove-Item -LiteralPath $ThumbPath -Force -ErrorAction SilentlyContinue }
    } finally {
        if ($g)   { $g.Dispose() }
        if ($bmp) { $bmp.Dispose() }
        if ($img) { $img.Dispose() }
    }
}

function New-VideoThumbnail {
    param(
        [string]$SourcePath,
        [string]$ThumbPath,
        [long]$SourceTicks
    )

    if (-not $ffmpegCmd) { return }

    if (Test-Path -LiteralPath $ThumbPath) {
        if ((Get-Item -LiteralPath $ThumbPath -Force).LastWriteTimeUtc.Ticks -ge $SourceTicks) { return }
    }

    try {
        $dir = Split-Path $ThumbPath -Parent
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }

        # Tenta extrair o frame no 1º segundo; se falhar (vídeo muito curto), faz fallback para o frame 0
        & $ffmpegCmd -i "$SourcePath" -ss 00:00:01 -vframes 1 `
            -vf "scale=250:-1" -q:v 3 "$ThumbPath" -y 2>$null

        if (-not (Test-Path -LiteralPath $ThumbPath) -or (Get-Item -LiteralPath $ThumbPath -Force).Length -lt 512) {
            & $ffmpegCmd -i "$SourcePath" -ss 00:00:00 -vframes 1 `
                -vf "scale=250:-1" -q:v 3 "$ThumbPath" -y 2>$null
        }

        # Se mesmo assim falhar, apaga para não guardar lixo corrompido
        if ((Test-Path -LiteralPath $ThumbPath) -and (Get-Item -LiteralPath $ThumbPath -Force).Length -lt 512) {
            Remove-Item -LiteralPath $ThumbPath -Force
        }
    } catch {
        # Falha silenciosa
    }
}

# =================================================
# Função: copia corrigida de um HEIC que o ffmpeg recusa
# =================================================
# Alguns Samsung (ex: Galaxy S24) deixam indices a zero ("sem propriedade") na tabela
# "ipma" do HEIC. Outros programas ignoram-nos, mas o ffmpeg recusa a foto inteira.
# Aqui faz-se uma COPIA com esses indices a repetir uma propriedade que a imagem ja tem.
# O original nunca e alterado.
function New-FixedHeicCopy([string]$SourcePath, [string]$CopyPath) {
    try {
        $b    = [System.IO.File]::ReadAllBytes($SourcePath)
        $head = [System.Text.Encoding]::GetEncoding(28591).GetString($b, 0, [Math]::Min($b.Length, 262144))
        $i    = $head.IndexOf("ipma", [System.StringComparison]::Ordinal)
        if ($i -lt 4) { return $false }
        $version = $b[$i + 4]
        $wide    = ($b[$i + 7] -band 1) -eq 1
        $items   = [int]$b[$i + 10] * 256 + [int]$b[$i + 11]
        $p       = $i + 12
        $fixed   = 0
        for ($n = 0; $n -lt $items; $n++) {
            if ($version -lt 1) { $p += 2 } else { $p += 4 }
            $count = $b[$p]; $p++
            $first = 0
            for ($k = 0; $k -lt $count; $k++) {
                if ($wide) { $lo = $p + 1; $idx = ([int]($b[$p] -band 0x7F)) * 256 + [int]$b[$lo]; $p += 2 }
                else       { $lo = $p;     $idx = [int]($b[$p] -band 0x7F);                         $p += 1 }
                if     ($idx -ne 0) { if ($first -eq 0 -and $idx -lt 128) { $first = $idx } }
                elseif ($first -ne 0) { $b[$lo] = [byte]$first; $fixed++ }
            }
        }
        if ($fixed -eq 0) { return $false }
        [System.IO.File]::WriteAllBytes($CopyPath, $b)
        return $true
    } catch { return $false }
}

# =================================================
# Função: converter para JPG o que o browser não mostra (via ffmpeg)
# =================================================
# Chrome/Firefox não mostram .heic nem .tif diretamente, e o GDI+ (usado nas miniaturas)
# também pode falhar sem o codec HEIF opcional da Microsoft Store instalado.
# Convertemos para uma cópia JPG e usamos essa cópia para tudo — o ficheiro
# original em Fotos/ nunca é tocado nem apagado.
function Convert-ToJpg {
    param(
        [string]$SourcePath,
        [string]$JpgPath,
        [long]$SourceTicks
    )

    if (-not $ffmpegCmd) { return $false }

    if (Test-Path -LiteralPath $JpgPath) {
        if ((Get-Item -LiteralPath $JpgPath -Force).LastWriteTimeUtc.Ticks -ge $SourceTicks) { return $true }
    }

    $tmpCopy = "$JpgPath.tmp.heic"
    try {
        $dir = Split-Path $JpgPath -Parent
        if (-not (Test-Path -LiteralPath $dir)) {
            New-Item -ItemType Directory -Path $dir -Force | Out-Null
        }

        & $ffmpegCmd -i "$SourcePath" -q:v 3 "$JpgPath" -y 2>$null
        $ok = (Test-Path -LiteralPath $JpgPath) -and (Get-Item -LiteralPath $JpgPath -Force).Length -ge 512

        if (-not $ok -and (New-FixedHeicCopy $SourcePath $tmpCopy)) {
            & $ffmpegCmd -i "$tmpCopy" -q:v 3 "$JpgPath" -y 2>$null
            $ok = (Test-Path -LiteralPath $JpgPath) -and (Get-Item -LiteralPath $JpgPath -Force).Length -ge 512
        }
    } catch { $ok = $false }

    if (Test-Path -LiteralPath $tmpCopy) { Remove-Item -LiteralPath $tmpCopy -Force -ErrorAction SilentlyContinue }
    if (-not $ok -and (Test-Path -LiteralPath $JpgPath)) { Remove-Item -LiteralPath $JpgPath -Force -ErrorAction SilentlyContinue }
    return $ok
}

# =================================================
# Função: formato real de uma imagem (pelos primeiros bytes)
# =================================================
# Muitas fotos chegam com a extensao errada (ex: um WebP ou HEIC chamado .jpg).
# O System.Drawing nao as abre, mas NAO estao corrompidas. Devolve "" se o formato e
# desconhecido e "ilegivel" se nem se conseguiu abrir (em uso, OneDrive sem ligacao...).
function Get-RealImageType([string]$Path) {
    try {
        $fs = [System.IO.File]::OpenRead($Path)
        try {
            $buf = New-Object byte[] 12
            $n = $fs.Read($buf, 0, 12)
        } finally { $fs.Dispose() }
        if ($n -lt 12) { return "" }
        $h = [System.Text.Encoding]::ASCII.GetString($buf)
        if ($h.Substring(0,4) -ceq "RIFF" -and $h.Substring(8,4) -ceq "WEBP") { return "webp" }
        if ($h.Substring(4,4) -ceq "ftyp") {
            if (@("avif","avis") -ccontains $h.Substring(8,4)) { return "avif" }
            if (@("heic","heix","hevc","heim","heis","mif1","msf1") -ccontains $h.Substring(8,4)) { return "heic" }
        }
        return ""
    } catch { return "ilegivel" }
}

# =================================================
# Função: nome da miniatura
# =================================================
# So os .jpg ficam com o nome simples; os outros levam a extensao
# (IMG_1.HEIC.jpg), senao IMG_1.JPG e IMG_1.HEIC partilhavam a miniatura
function Get-ThumbName([string]$FileName) {
    if ([IO.Path]::GetExtension($FileName) -eq ".jpg") { return [IO.Path]::GetFileNameWithoutExtension($FileName) + ".jpg" }
    return $FileName + ".jpg"
}

# =================================================
# Função: normalizar pastas (remover acentos)
# =================================================
function Normalize-Name($name) {
    $name = $name.ToLower()
    $name = $name.Normalize("FormD") -replace '[\p{Mn}]',''
    return $name
}

# =================================================
# Construção do MANIFEST (com cache + thumbnails)
# =================================================
$manifest = @{}

if (-not (Test-Path -LiteralPath $base)) {
    New-Item -ItemType Directory -Path $base | Out-Null
}

# Pastas a ignorar (PT e EN)
$foldersToIgnore = @(
    "__FICHEIROS_SEM_DATA - VERIFICAR_MANUALMENTE",
    "__FILES_WITHOUT_DATE - CHECK_MANUALLY"
    "_corrompidos-corrupted"
    "_versoes_anteriores-old_versions"
)

# Contar ficheiros totais (resumo) e os que vao mesmo ser analisados (barra).
# As pastas congeladas sao saltadas, por isso nao contam para a percentagem;
# se uma delas tiver de ser re-analisada, os ficheiros sao somados nessa altura.
$allFiles   = @(Get-ChildItem -LiteralPath $base -Recurse -File)
$totalAll   = $allFiles.Count
$totalFiles = 0
foreach ($yDir in @(Get-ChildItem -LiteralPath $base -Directory)) {
    if ($foldersToIgnore -contains $yDir.Name.Trim()) { continue }
    foreach ($mDir in @(Get-ChildItem -LiteralPath $yDir.FullName -Directory)) {
        if ($forceRescan -or -not (Test-Path -LiteralPath (Join-Path $mDir.FullName "_frozen.flag"))) {
            $totalFiles += @(Get-MediaFiles $mDir.FullName).Count
        }
    }
}

# Fotos fora da estrutura Fotos\Ano\Mes nao aparecem no album: juntar para avisar no fim
$baseLen = (Get-Item -LiteralPath $base).FullName.TrimEnd('\').Length + 1
$stray   = @()
foreach ($af in $allFiles) {
    if ($mediaExts -notcontains $af.Extension.ToLower()) { continue }
    $rel   = $af.FullName.Substring($baseLen)
    $parts = $rel.Split([char]'\')
    if ($parts.Count -ne 3 -and $foldersToIgnore -notcontains $parts[0].Trim()) { $stray += $rel }
}
$processed  = 0
$fromCache  = 0
$recomputed = 0
$fromFrozen = 0
$quarantined = 0
$startUtc   = [DateTime]::UtcNow

# Loop: ano → mês → ficheiros
Get-ChildItem -LiteralPath $base -Directory |
    Where-Object { $foldersToIgnore -notcontains $_.Name.Trim() } |
    Sort-Object Name | ForEach-Object {

    $yearFolder = $_.Name
    if (-not $manifest.ContainsKey($yearFolder)) {
        $manifest[$yearFolder] = @{}
    }

Get-ChildItem -LiteralPath $_.FullName -Directory | Sort-Object Name | ForEach-Object {

        $monthFolder = $_.Name
        $monthDir    = $_.FullName
        $monthOk     = $true    # passa a falso se alguma foto nao se conseguiu ler agora
        $manifest[$yearFolder][$monthFolder] = [System.Collections.Generic.List[object]]::new()
        $normMonth = Normalize-Name $monthFolder

        $frozenFlag = Join-Path $_.FullName "_frozen.flag"
        $cacheMonth = Join-Path $_.FullName "_cache_mes.json"

        # ── PASTA CONGELADA → carregar cache e saltar scan ──
        if (-not $forceRescan -and (Test-Path -LiteralPath $frozenFlag)) {
            try {
                $cachedJson = Get-Content -LiteralPath $cacheMonth -Raw -Encoding UTF8
                $cached = if ($cachedJson) { $cachedJson | ConvertFrom-Json } else { @() }   # (mes vazio)
                $cachedList = [System.Collections.Generic.List[object]]::new()
                foreach ($entry in $cached) {
                    $cachedList.Add([pscustomobject]$entry)
                }

                # Se as miniaturas desta pasta desapareceram (ex: depois de um Reset),
                # a cache nao serve: re-analisar para as voltar a criar.
                $thumbsOk = $true
                foreach ($entry in $cachedList) {
                    if ($entry.thumb) {
                        $thumbCheck = Join-Path $albumRoot (([string]$entry.thumb).Replace('/', [string][System.IO.Path]::DirectorySeparatorChar))
                        if (-not (Test-Path -LiteralPath $thumbCheck)) { $thumbsOk = $false }
                        break
                    }
                }

                # A pasta mudou desde que foi congelada? (fotos acrescentadas,
                # apagadas, renomeadas ou editadas a mao no Explorador). Verificacoes
                # rapidas, sem abrir nenhuma foto:
                #  - o numero de ficheiros ou os nomes sao diferentes dos da cache;
                #  - a pasta, ou alguma foto, foi modificada depois de ter sido congelada.
                $changed  = $false
                $flagTime = (Get-Item -LiteralPath $frozenFlag -Force).LastWriteTimeUtc.AddSeconds(5)
                $filesNow = @(Get-MediaFiles $monthDir)
                if ($filesNow.Count -ne $cachedList.Count) {
                    $changed = $true
                } else {
                    # Mesmos nomes? (apanha renomeacoes mesmo em pens/discos exFAT/FAT32,
                    # onde a data da pasta pode nao mudar quando se renomeia um ficheiro)
                    $cachedNames = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
                    foreach ($entry in $cachedList) { [void]$cachedNames.Add([string]$entry.name) }
                    foreach ($fn in $filesNow) {
                        # (datas no futuro nao contam, senao a pasta era re-analisada sempre)
                        $edited = $fn.LastWriteTimeUtc -gt $flagTime -and $fn.LastWriteTimeUtc -le $startUtc
                        if ($edited -or -not $cachedNames.Contains($fn.Name)) { $changed = $true; break }
                    }
                }
                if (-not $changed) {
                    $dirTime = (Get-Item -LiteralPath $monthDir -Force).LastWriteTimeUtc
                    if ($dirTime -gt $flagTime) { $changed = $true }
                }

                if ($thumbsOk -and -not $changed) {
                    foreach ($entry in $cachedList) {
                        $manifest[$yearFolder][$monthFolder].Add($entry)
                    }
                    $fromFrozen++
                    Write-Host "  [✓ FROZEN] $yearFolder\$monthFolder" -ForegroundColor Green
                    [System.Console]::Out.Flush()
                    return  # continua para o próximo mês
                }
                if ($changed) {
                    Write-Host "  [INFO] Pasta alterada desde a ultima vez, a re-analisar: $yearFolder\$monthFolder" -ForegroundColor Yellow
                } else {
                    Write-Host "  [INFO] Miniaturas em falta, a recriar: $yearFolder\$monthFolder" -ForegroundColor Yellow
                }
            }
            catch {
                Write-Host "  [AVISO] Cache corrompida, re-escanear: $monthFolder"
                # falha → cai no scan normal
            }
            # Esta pasta vai ser analisada afinal: somar os ficheiros ao total da barra
            $totalFiles += @(Get-MediaFiles $monthDir).Count
        }

        # ── SCAN NORMAL ──────────────────────────────────────
        $exifQueue  = $null
        $monthFiles = @(Get-MediaFiles $monthDir | Sort-Object Name)
        foreach ($file in $monthFiles) {

            $processed++
            $name      = $file.Name
            Show-Bar $processed $totalFiles $name
            $fileKey   = "$yearFolder/$monthFolder/$name"
            $lastWrite = $file.LastWriteTimeUtc.Ticks
            $ext       = $file.Extension.ToLower()
            # Ja analisado antes e nao mudou? Entao tambem ja se sabe que nao esta estragado
            $known     = $cache.ContainsKey($fileKey) -and $cache[$fileKey].lastWrite -eq $lastWrite
            # Mesmo nome, mas outro ficheiro?
            $replaced  = $cache.ContainsKey($fileKey) -and -not $known

            # === SISTEMA DE QUARENTENA PARA FICHEIROS CORROMPIDOS / VAZIOS ===
            $isCorrupted = $false
            $quarantineReason = ""
            $realType = ""

            if ($file.Length -eq 0) {
                $isCorrupted = $true
                $quarantineReason = "Ficheiro com tamanho de 0 KB (Vazio)"
            } elseif (-not $known) {
                # Testa se o ficheiro é uma imagem e se consegue ser lido sem dar erro.
                # NOTA: .webp NAO entra aqui: o System.Drawing do Windows nao sabe ler
                # WebP, por isso todas as .webp (validas) iam parar a quarentena.
                $thumbItem = $null
                if ($ext -in @(".jpg", ".jpeg", ".jfif", ".png", ".bmp", ".gif")) {
                    $thumbItem = Get-Item -LiteralPath (Join-Path $thumbRoot "$yearFolder\$normMonth\$(Get-ThumbName $name)") -Force -ErrorAction SilentlyContinue
                }
                if ($thumbItem -and $thumbItem.LastWriteTimeUtc.Ticks -ge $lastWrite) {
                    # Ja tem miniatura actual, logo ja se conseguiu abrir: basta ver o tipo
                    # (abrir a foto inteira outra vez e o que mais demorava na re-analise)
                    $realType = Get-RealImageType $file.FullName
                    if ($realType -eq "ilegivel") {
                        $monthOk = $false
                        Write-Host "  [AVISO] Nao foi possivel ler agora (aberta noutro programa?): $($file.Name)" -ForegroundColor Yellow
                    }
                }
                elseif ($ext -in @(".jpg", ".jpeg", ".jfif", ".png", ".bmp", ".gif")) {
                    try {
                        $testImg = [System.Drawing.Image]::FromFile($file.FullName)
                        $testImg.Dispose()
                    } catch {
                        # Extensao errada mas imagem valida -> fica no album
                        $realType = Get-RealImageType $file.FullName
                        if ($realType -eq "ilegivel") {
                            $monthOk = $false
                            Write-Host "  [AVISO] Nao foi possivel ler agora (aberta noutro programa?): $($file.Name)" -ForegroundColor Yellow
                        } elseif (-not $realType) {
                            $isCorrupted = $true
                            $quarantineReason = "Ficheiro de imagem corrompido / truncado"
                        }
                    }
                }
            }

            if ($isCorrupted) {
                $quarantineDir = Join-Path $base "_corrompidos-corrupted"
                if (-not (Test-Path -LiteralPath $quarantineDir)) {
                    New-Item -ItemType Directory -Path $quarantineDir -Force | Out-Null
                }
                $destPath = Join-Path $quarantineDir $file.Name
                # Se já existir um ficheiro com o mesmo nome na quarentena, gera um nome único
                if (Test-Path -LiteralPath $destPath) {
                    $destPath = Join-Path $quarantineDir "$([IO.Path]::GetFileNameWithoutExtension($file.Name))_$([Guid]::NewGuid().ToString().Substring(0,8))$($file.Extension)"
                }
                try {
                    Move-Item -LiteralPath $file.FullName -Destination $destPath -Force -ErrorAction Stop
                    $quarantined++
                    $logFile = Join-Path $quarantineDir "erros_leitura.txt"
                    "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') - Movido: $($file.FullName) -> Motivo: $quarantineReason" | Out-File -LiteralPath $logFile -Append -Encoding utf8
                    Write-Host "  [QUARENTENA] Ficheiro corrompido movido: $($file.Name) ($quarantineReason)" -ForegroundColor Yellow
                } catch {
                    Write-Host "  [ERRO] Falha ao mover o ficheiro corrompido: $($file.Name)" -ForegroundColor Red
                }
                continue # Salta este ficheiro e continua para o próximo do loop
            }
            # ==================================================================

            $photoDate = $null
            if ($known) {
                $photoDate = $cache[$fileKey].date
                $realType  = [string]$cache[$fileKey].type
                $fromCache++
            }
            else {
                $photoDate = Get-DateFromName $name

                if (-not $photoDate -and $videoExts -notcontains $ext) {
                    # (fechar sempre a foto: antes ficava bloqueada quando nao tinha data EXIF)
                    $img = $null; $stream = $null
                    try {
                        # ($false,$false = so le o cabecalho, sem descodificar a foto toda)
                        $stream = [System.IO.File]::OpenRead($file.FullName)
                        $img = [System.Drawing.Image]::FromStream($stream, $false, $false)
                        foreach ($propId in @(36867, 36868, 306)) {
                            try {
                                $prop = $img.GetPropertyItem($propId)
                                $dateTaken = [System.Text.Encoding]::ASCII.GetString($prop.Value).Trim([char]0)
                                $dt = [datetime]::ParseExact($dateTaken, "yyyy:MM:dd HH:mm:ss", $null)
                                if ($dt.Year -ge 1970) { $photoDate = $dt.ToString("yyyy-MM-dd HH:mm:ss"); break }
                            } catch {}
                        }
                    } catch {} finally {
                        if ($img)    { $img.Dispose() }
                        if ($stream) { $stream.Dispose() }
                    }
                }

                if (-not $photoDate -and $exiftoolExe) { 
                    if ($null -eq $exifQueue) {
                        # Fotos e videos deste mes que tambem nao tem data no nome
                        $exifQueue = @($monthFiles | Where-Object {
                            $k = "$yearFolder/$monthFolder/$($_.Name)"
                            -not ($cache.ContainsKey($k) -and $cache[$k].lastWrite -eq $_.LastWriteTimeUtc.Ticks) -and
                            -not (Get-DateFromName $_.Name)
                        } | ForEach-Object { $_.FullName })
                    }
                    $photoDate = Get-ExifToolDateFast $file.FullName $exifQueue
                }

                if (-not $photoDate) {
                    $monthMap = @{
    "janeiro"="01"; "fevereiro"="02"; "marco"="03"; "abril"="04"
    "maio"="05"; "junho"="06"; "julho"="07"; "agosto"="08"
    "setembro"="09"; "outubro"="10"; "novembro"="11"; "dezembro"="12"
    "january"="01"; "february"="02"; "march"="03"; "april"="04"
    "may"="05"; "june"="06"; "july"="07"; "august"="08"
    "september"="09"; "october"="10"; "november"="11"; "december"="12"
}
$normM = $monthFolder.ToLower().Normalize("FormD") -replace '[\p{Mn}]',''
$monthNum = if ($monthMap[$normM]) { $monthMap[$normM] } else { "01" }
$photoDate = "$yearFolder-$monthNum-01"
                }

                if ($realType -ne "ilegivel") {
                    $cache[$fileKey] = [pscustomobject]@{
                        key       = $fileKey
                        lastWrite = $lastWrite
                        date      = $photoDate
                        type      = $realType
                    }
                }
                $recomputed++
            }

            $thumbDir  = Join-Path $thumbRoot "$yearFolder\$normMonth"
            $thumbName = Get-ThumbName $name
            $thumbFull = Join-Path $thumbDir $thumbName
            $thumbRel  = "Album/Thumbnails/$yearFolder/$normMonth/$thumbName"

            $displayPath = "Album/Fotos/$yearFolder/$monthFolder/$name"
            $thumbSource = $file.FullName

            if ($ext -in ".heic", ".heif", ".tif", ".tiff" -or $realType -eq "heic") {
                $convDir  = Join-Path $convertedRoot "$yearFolder\$normMonth"
                $convFull = Join-Path $convDir $thumbName
                Remove-OldCopy $replaced $convFull
                if (Convert-ToJpg -SourcePath $file.FullName -JpgPath $convFull -SourceTicks $lastWrite) {
                    $thumbSource = $convFull
                    $displayPath = "Album/Converted/$yearFolder/$normMonth/$thumbName"
                }
            }

            if ($videoExts -contains $ext) {
                # Os videos tem miniatura propria, com a extensao no nome
                # (IMG_1234.MOV -> IMG_1234.MOV.jpg). Sem isto, nas Live Photos do
                # iPhone (IMG_1234.HEIC + IMG_1234.MOV) o video ficava com a
                # miniatura da foto, porque ambos davam "IMG_1234.jpg".
                $thumbName = $name + ".jpg"
                $thumbFull = Join-Path $thumbDir $thumbName
                $thumbRel  = "Album/Thumbnails/$yearFolder/$normMonth/$thumbName"
                Remove-OldCopy $replaced $thumbFull
                if ($ffmpegCmd) {
                    New-VideoThumbnail -SourcePath $file.FullName -ThumbPath $thumbFull -SourceTicks $lastWrite
                    if (-not (Test-Path -LiteralPath $thumbFull)) { $thumbRel = $null }
                } else {
                    $thumbRel = $null
                }
            } else {
                Remove-OldCopy $replaced $thumbFull
                New-Thumbnail -SourcePath $thumbSource -ThumbPath $thumbFull -SourceTicks $lastWrite
                # Imagens que o System.Drawing nao le (ex: .webp): tentar com o ffmpeg
                if (-not (Test-Path -LiteralPath $thumbFull) -and $ffmpegCmd) {
                    New-VideoThumbnail -SourcePath $thumbSource -ThumbPath $thumbFull -SourceTicks $lastWrite
                }
                # Sem miniatura → o album usa a propria imagem (em vez de um icone partido)
                if (-not (Test-Path -LiteralPath $thumbFull)) { $thumbRel = $null }
            }

            $manifest[$yearFolder][$monthFolder].Add([pscustomobject]@{
                name  = $name
                path  = $displayPath
                thumb = $thumbRel
                date  = $photoDate
            })
        }

        # ── GUARDAR CACHE DO MÊS E CONGELAR ─────────────────
        # (a cache e gravada ANTES da flag, para a flag ficar sempre mais recente)
        $monthJson = [string]($manifest[$yearFolder][$monthFolder] | ConvertTo-Json -Depth 5)
        Write-HiddenFile $cacheMonth $monthJson
        if ($monthOk) {
            Write-HiddenFile $frozenFlag ""
        } elseif (Test-Path -LiteralPath $frozenFlag) {
            # Nao congelar: na proxima vez tenta-se outra vez a foto que falhou
            Remove-Item -LiteralPath $frozenFlag -Force -ErrorAction SilentlyContinue
        }
    }
}

if (Test-Path -LiteralPath $exifArgFile) { Remove-Item -LiteralPath $exifArgFile -Force -ErrorAction SilentlyContinue }

# =================================================
# Processar pasta sem data (Fotos Diversas com Divisão Automática)
# =================================================
$noDatePT = "__FICHEIROS_SEM_DATA - VERIFICAR_MANUALMENTE"
$noDateEN = "__FILES_WITHOUT_DATE - CHECK_MANUALLY"
# As DUAS pastas podem existir (se ja usaste o menu em PT e em EN):
# antes so se mostrava a primeira e as fotos da outra ficavam invisiveis
$noDateDirs = @()
foreach ($ndName in @($noDatePT, $noDateEN)) {
    $p = Join-Path $base $ndName
    if (Test-Path -LiteralPath $p) { $noDateDirs += $p }
}

if ($noDateDirs.Count -gt 0) {
    $specialYear = "9999"
    if (-not $manifest.ContainsKey($specialYear)) {
        $manifest[$specialYear] = @{}
    }

    # 1. Obter todos os ficheiros da pasta sem data
    $noDateFiles = @($noDateDirs | ForEach-Object { Get-MediaFiles $_ | Sort-Object Name })
    
    # --- CONFIGURAÇÃO DO LIMITE ---
    $photoLimit  = 500  # <--- Altera aqui o limite de fotos por bloco (500 é o ideal para performance)
    # ------------------------------

    $chunkIndex  = 1
    $fileCounter = 0

    # Determinar o nome base do idioma para os blocos
    $baseMonthName = if ($cfg['language'] -eq 'en') { "Part" } else { "Parte" }
    
    # Formata como "Parte 01" (o zero à esquerda garante que a ordenação no ecrã fica correta: 01, 02... em vez de 1, 10, 2)
    $chunkStr     = "{0:D2}" -f $chunkIndex
    $specialMonth = "$baseMonthName $chunkStr"
    $normSpecial  = Normalize-Name $specialMonth

    $manifest[$specialYear][$specialMonth] = [System.Collections.Generic.List[object]]::new()

    $noDateDone = 0
    foreach ($file in $noDateFiles) {
        $noDateDone++
        Show-Bar $noDateDone $noDateFiles.Count $file.Name
        
        # 2. Se atingir o limite de fotos (ou passar para a outra pasta sem data, que pode
        #    ter nomes repetidos), fecha este bloco e abre a "Parte" seguinte
        $noDateFolderLeaf = $file.Directory.Name
        if ($fileCounter -ge $photoLimit -or ($fileCounter -gt 0 -and $noDateFolderLeaf -ne $lastLeaf)) {
            $chunkIndex++
            $fileCounter  = 0
            $chunkStr     = "{0:D2}" -f $chunkIndex
            $specialMonth = "$baseMonthName $chunkStr"
            $normSpecial  = Normalize-Name $specialMonth
            $manifest[$specialYear][$specialMonth] = [System.Collections.Generic.List[object]]::new()
        }

        $name = $file.Name
        $ext  = $file.Extension.ToLower()
        $lastLeaf = $noDateFolderLeaf
        $fileKey   = "$specialYear/$noDateFolderLeaf/$name"
        $lastWrite = $file.LastWriteTimeUtc.Ticks
        $replaced  = $cache.ContainsKey($fileKey) -and $cache[$fileKey].lastWrite -ne $lastWrite
        $cache[$fileKey] = [pscustomobject]@{ key = $fileKey; lastWrite = $lastWrite; date = ""; type = "" }

        $thumbRel = $null
        $displayPath = "Album/Fotos/$noDateFolderLeaf/$name"

        if ($videoExts -contains $ext) {
            $thumbName = $name + ".jpg"
            $thumbFull = Join-Path (Join-Path $thumbRoot "$specialYear\$normSpecial") $thumbName
            Remove-OldCopy $replaced $thumbFull
            New-VideoThumbnail -SourcePath $file.FullName -ThumbPath $thumbFull -SourceTicks $lastWrite
            if (Test-Path -LiteralPath $thumbFull) { $thumbRel = "Album/Thumbnails/$specialYear/$normSpecial/$thumbName" }
        } else {
            $thumbDir  = Join-Path $thumbRoot "$specialYear\$normSpecial"
            $thumbName = if ($ext -eq ".jpg") { [IO.Path]::GetFileNameWithoutExtension($name) + ".jpg" } else { $name + ".jpg" }
            $thumbFull = Join-Path $thumbDir $thumbName
            $thumbRel  = "Album/Thumbnails/$specialYear/$normSpecial/$thumbName"
            $thumbSource = $file.FullName

            if ($ext -in ".heic", ".heif", ".tif", ".tiff" -or
                ($ext -in ".jpg", ".jpeg" -and (Get-RealImageType $file.FullName) -eq "heic")) {
                $convDir  = Join-Path $convertedRoot "$specialYear\$normSpecial"
                $convFull = Join-Path $convDir $thumbName
                Remove-OldCopy $replaced $convFull
                if (Convert-ToJpg -SourcePath $file.FullName -JpgPath $convFull -SourceTicks $lastWrite) {
                    $thumbSource = $convFull
                    $displayPath = "Album/Converted/$specialYear/$normSpecial/$thumbName"
                }
            }

            Remove-OldCopy $replaced $thumbFull
            New-Thumbnail -SourcePath $thumbSource -ThumbPath $thumbFull -SourceTicks $lastWrite
            if (-not (Test-Path -LiteralPath $thumbFull) -and $ffmpegCmd) {
                New-VideoThumbnail -SourcePath $thumbSource -ThumbPath $thumbFull -SourceTicks $lastWrite
            }
            if (-not (Test-Path -LiteralPath $thumbFull)) { $thumbRel = $null }
        }

        $manifest[$specialYear][$specialMonth].Add([pscustomobject]@{
            name  = $name
            path  = $displayPath
            thumb = $thumbRel
            date  = ""
        })

        $fileCounter++
    }
    Write-Host "  [SEM DATA] Dividido automaticamente em $chunkIndex parte(s) dentro de '$specialYear'"
}

Write-Progress -Activity $msg_processing -Completed

# =================================================
# Finalizar processamento → guardar cache
# =================================================
$cache["__versao"] = [pscustomobject]@{ key = "__versao"; lastWrite = 0; date = $cacheVersion; type = "" }
$cacheArray = @($cache.Values)

# (Write-HiddenFile tambem a deixa oculta)
Write-HiddenFile $cachePath ([string]($cacheArray | ConvertTo-Json -Depth 5))

# Tornar a pasta Thumbnails invisível também
if (Test-Path -LiteralPath $thumbRoot) {
    attrib +h "$thumbRoot" > $null 2>&1
}

# Tornar a pasta Converted invisível também (cópias JPG dos HEIC)
if (Test-Path -LiteralPath $convertedRoot) {
    attrib +h "$convertedRoot" > $null 2>&1
}

Write-Host ""
Write-Host "Resumo processamento:" -ForegroundColor Cyan
Write-Host "  Total de ficheiros:           $totalAll"
Write-Host "  Pastas congeladas (skip):     $fromFrozen"
Write-Host "  Reutilizados do cache:        $fromCache"
Write-Host "  Novos/alterados (scan EXIF):  $recomputed"
if ($quarantined -gt 0) {
    if ($cfg['language'] -eq 'en') { Write-Host "  [WARNING] $quarantined damaged file(s) moved to Fotos\_corrompidos-corrupted" -ForegroundColor Yellow }
    else                           { Write-Host "  [AVISO] $quarantined ficheiro(s) estragado(s) movido(s) para Fotos\_corrompidos-corrupted" -ForegroundColor Yellow }
}
if ($stray.Count -gt 0) {
    if ($cfg['language'] -eq 'en') { Write-Host "  [WARNING] $($stray.Count) photo(s)/video(s) are outside Fotos\Year\Month and do NOT show in the album:" -ForegroundColor Yellow }
    else                           { Write-Host "  [AVISO] $($stray.Count) foto(s)/video(s) estao fora de Fotos\Ano\Mes e NAO aparecem no album:" -ForegroundColor Yellow }
    $stray | Select-Object -First 5 | ForEach-Object { Write-Host "          $_" -ForegroundColor Yellow }
    if ($stray.Count -gt 5) { Write-Host "          ..." -ForegroundColor Yellow }
}
Write-Host ""

# =================================================
# INJETAR CONFIG + MANIFEST NO TEMPLATE.HTML
# =================================================

if (-not (Test-Path -LiteralPath $templatePath)) {
    Write-Host "ERRO: template.html NÃO encontrado em:"
    Write-Host "  $templatePath"
    pause
    exit
}

# Config a embutir no HTML
$configObj = [ordered]@{
    language     = $cfg['language']
    displayName  = $cfg['display_name']
    pageTitle    = $cfg['page_title']
    birthdate    = $cfg['birthdate']
    theme        = $cfg['theme']
    donateURL    = $cfg['donate_url']
    author       = $cfg['author']
    projectName  = $cfg['project_name']
}

$CONFIG   = "const CONFIG = "   + (ConvertTo-Json $configObj -Compress) + ";"
$MANIFEST = "const manifest = " + (ConvertTo-Json $manifest -Depth 6 -Compress) + ";"

# Ler template
$template  = Get-Content -LiteralPath $templatePath -Raw -Encoding UTF8

# Inject
$htmlFinal = $template.Replace('<!--CONFIG-->', $CONFIG).Replace('<!--MANIFEST-->', $MANIFEST)

# Favicon com TAG de versão (força refresh no navegador)
$versionTag = (Get-Date).ToString("yyyyMMddHHmmss")
$favicon = "<link rel='icon' type='image/png' href='Album/favicon.png?v=$versionTag'/>"

$htmlFinal = $htmlFinal -replace '(<title>LOCAlbum - Offline Photo Album</title>)',
                           "`$1`r`n  $favicon"

# Escrever ficheiro final
try {
    Set-Content -LiteralPath $out -Value $htmlFinal -Encoding UTF8 -ErrorAction Stop
} catch {
    $outDir = Split-Path $out -Parent
    $isRoot = ([System.IO.Path]::GetPathRoot($out) -eq $outDir)
    Write-Host ""
    if ($cfg['language'] -eq 'en') {
        Write-Host "[ERROR] Could not save the album in: $out" -ForegroundColor Red
        Write-Host "        $($_.Exception.Message)" -ForegroundColor Red
        if ($isRoot) { Write-Host "        Windows does not let programs create files directly in $outDir. Move the Album folder into another folder (e.g. ${outDir}LOCAlbum\Album) and run option 2 again." -ForegroundColor Yellow }
        Write-Host ""
        Write-Host "Press Enter to close..."
    } else {
        Write-Host "[ERRO] Nao foi possivel gravar o album em: $out" -ForegroundColor Red
        Write-Host "       $($_.Exception.Message)" -ForegroundColor Red
        if ($isRoot) { Write-Host "       O Windows nao deixa criar ficheiros diretamente em $outDir. Muda a pasta Album para dentro de outra pasta (ex.: ${outDir}LOCAlbum\Album) e corre a opcao 2 outra vez." -ForegroundColor Yellow }
        Write-Host ""
        Write-Host "Pressiona Enter para fechar..."
    }
    pause > $null
    exit
}

Write-Host ""
Write-Host $msg_cache_saved
Write-Host ""
Write-Host "LOCALBUM gerou com sucesso:"
Write-Host "  $out"
Write-Host ""
Write-Host "Pressiona Enter para fechar..."
pause > $null

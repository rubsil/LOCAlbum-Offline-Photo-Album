@echo off
chcp 65001 >nul
title LOCALBUM Manager - Offline Photo Album

:: =====================================================
::  VERIFICAR O CAMINHO DA PASTA (antes de tudo)
:: =====================================================
:: O Windows PowerShell nao consegue arrancar scripts a partir de uma pasta
:: cujo caminho tenha [ ou ] (trata-os como caracteres especiais), e o !
:: estraga este .bat. Em vez de falhar sem explicacao, avisa-se logo.
set "LB_CHECK=%~dp0"
set "LB_BAD="
if not "%LB_CHECK:[=%"=="%LB_CHECK%" set "LB_BAD=1"
if not "%LB_CHECK:]=%"=="%LB_CHECK%" set "LB_BAD=1"
if not "%LB_CHECK:!=%"=="%LB_CHECK%" set "LB_BAD=1"
if defined LB_BAD goto BAD_PATH

setlocal EnableDelayedExpansion EnableExtensions

:: =====================================================
::  LOCALBUM - OFFLINE PHOTO ALBUM (versão 2025.11)
::  Autor: Rúben Silva
:: =====================================================

set "ROOT=%~dp0"
if "%ROOT:~-1%"=="\" set "ROOT=%ROOT:~0,-1%"
set "INI=%ROOT%\config.ini"
set "PWSH=%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe"
if not exist "%PWSH%" set "PWSH=powershell.exe"

:: =====================================================
::  OCULTAR ficheiros técnicos logo ao arrancar
:: =====================================================
for %%A in (z1.ps1 z3.ps1 z-backup.ps1 template.html favicon.png ajuda_album.png exiftool.exe exiftool_files exiftool_files.zip ffmpeg.exe) do (
    if exist "%ROOT%\%%A" (
        attrib +h "%ROOT%\%%A" >nul 2>&1
    )
)

:: =====================================================
::  SELECIONAR LÍNGUA
:: =====================================================
cls
echo =====================================================
echo               LOCALBUM - OFFLINE PHOTO ALBUM
echo =====================================================
echo.
echo 🌍 Escolhe o idioma / Choose language:
echo [1] PT  → Português
echo [2] EN  → English
echo.
set "LANG_CHOICE="
set /p LANG_CHOICE="Seleciona uma opção / Choose (1 / 2): "
if "%LANG_CHOICE%"=="2" (
    set "LANG=en"
) else (
    set "LANG=pt"
)

cls
if "%LANG%"=="pt" (
    goto MENU_PT
) else (
    goto MENU_EN
)

:: =====================================================
::  MENU PORTUGUÊS
:: =====================================================
:MENU_PT
cls
echo =====================================================
echo        LOCALBUM - Gestor do Álbum Offline
echo =====================================================
echo.
echo [1] Organizar fotos automaticamente - (ideal para centenas/milhares de fotos)
echo [2] Atualizar / Criar álbum (HTML)  - (cria ou atualiza o Ver album.html)
echo [3] Repor / Resetar o álbum         - (repõe as definições do Álbum, NÃO apaga fotos)
echo [4] Fazer Cópia de Segurança        - (Backup incremental das tuas fotos e vídeos)
echo [i] Informações / Ajuda             - (explicações gerais)
echo [0] Sair
echo.
echo =====================================================
set "op="
set /p op="Escolhe uma opção: "

if /i "%op%"=="1" goto ORGANIZE
if /i "%op%"=="2" goto GENERATE
if /i "%op%"=="3" goto RESET
if /i "%op%"=="4" goto BACKUP
if /i "%op%"=="i" goto INFO
if "%op%"=="0" exit
goto MENU_PT

:: =====================================================
::  MENU INGLÊS
:: =====================================================
:MENU_EN
cls
echo =====================================================
echo        LOCALBUM - Offline Album Manager
echo =====================================================
echo.
echo [1] Auto-organize photos          - (ideal for hundreds/thousands of photos)
echo [2] Update / Create album (HTML)  - (creates or updates "View album.html")
echo [3] Reset album                   - (resets album settings, keeps all photos)
echo [4] Create Backup (Incremental)   - (Safeguard your photos and videos)
echo [i] Information / Help            - (how it all works)
echo [0] Exit
echo.
echo =====================================================
set "op="
set /p op="Choose an option: "

if /i "%op%"=="1" goto ORGANIZE
if /i "%op%"=="2" goto GENERATE
if /i "%op%"=="3" goto RESET
if /i "%op%"=="4" goto BACKUP
if /i "%op%"=="i" goto INFO
if "%op%"=="0" exit
goto MENU_EN


:: =====================================================
::  INFO / AJUDA DETALHADA
:: =====================================================
:INFO
cls
if "%LANG%"=="pt" goto INFO_PT
goto INFO_EN

:INFO_PT
echo =====================================================
echo 📘 INFORMAÇÕES / AJUDA - LOCALBUM
echo =====================================================
echo Versão 2025.11 — Rúben Silva
echo =====================================================
echo.
echo LOCALBUM organiza as tuas fotos por ano e mês automaticamente e cria um álbum HTML offline
echo que pode ser aberto/visto em PCs, Smart TVs (com navegador compatível) ou em macOS/Linux.
echo.
echo ================== EXPLICAÇÃO DE CADA OPÇÃO ==================
echo.
echo ► [1] ORGANIZAR FOTOS AUTOMATICAMENTE
echo        - Escolhe a pasta com as tuas fotos (podem estar também em subpastas) e define "Album\Fotos"
echo          como pasta de destino para que fiquem disponíveis para o LOCALBUM as visualizar.
echo        - Cria automaticamente as subpastas por ANO e MÊS.
echo        - Se encontrar ficheiros exatamente iguais, estes são ignorados.
echo        - Primeiro, esta ferramenta tenta detetar a data de cada foto pelo nome do ficheiro original;
echo          caso contrário, usa a data em que a foto foi tirada (guardada nas propriedades do ficheiro).
echo          Este último método pode tornar o processo um pouco mais demorado, mas é automático.
echo        - Mais tarde, se o utilizador quiser adicionar mais fotos a "Album\Fotos", pode fazê-lo
echo          manualmente (mantendo sempre a estrutura Ano\Mês) ou voltar a usar esta opção se forem muitas.
echo.
echo ► [2] ATUALIZAR / CRIAR ÁLBUM
echo        - Esta opção cria ou atualiza o "Ver album.html" com as fotos previamente organizadas
echo          dentro da pasta "Album\Fotos".
echo        - Caso não exista configuração (primeira utilização), será pedido ao utilizador que
echo          responda a duas perguntas para criar automaticamente o álbum.
echo        - Depois da primeira utilização, sempre que adicionar mais fotos em Album\Fotos,
echo          deve correr novamente esta opção para que o LOCALBUM detete as novas fotos e atualize
echo          o ficheiro "Ver album.html". Por isso, esta opção faz as duas funções (Atualizar e Criar).
echo        - Ao correr, escolhes o modo:
echo            [A] Rápida   - analisa só as pastas que mudaram. Deteta sozinha fotos novas,
echo                           apagadas ou renomeadas, mesmo que mexas à mão no Explorador. Usa sempre esta.
echo            [B] Completa - volta a analisar todas as fotos. Só é preciso se algo parecer errado no álbum.
echo.
echo ► [3] REPOR / RESETAR O ÁLBUM
echo        - Apaga os ficheiros HTML antigos e a configuração criada pela opção [2].
echo          Esta opção NÃO apaga as tuas fotos nem vídeos da pasta "Album\Fotos".
echo          Serve apenas para repor o LOCALBUM ao estado original, como se fosse novo.
echo          Depois, basta voltar a correr a opção [2] para criar tudo novamente.
echo.
echo ► [4] FAZER CÓPIA DE SEGURANÇA (BACKUP INCREMENTAL)
echo.
echo        Qual é a diferença entre LOCALBUM e Backup?
echo.
echo        LOCALBUM é uma FERRAMENTA que organiza e visualiza as tuas fotos
echo        num álbum bonito e interactivo — como um "visualizador inteligente".
echo.
echo        MAS e se perderes o disco? E se o PC falhar? E se tiveres um acidente?
echo        Por isso existe a opção [4]: para PROTEGER as tuas fotos e álbum.
echo.
echo        Esta opção cria uma cópia INCREMENTAL de todas as tuas fotos e vídeos:
echo        ✓ Todas as pastas de Ano/Mês (Album/Fotos)
echo        ✓ Fotos sem data e pasta de quarentena
echo        ✓ Qualquer outra subpasta dentro de Album/Fotos
echo        ✓ Título e data de nascimento do álbum (config.ini)
echo        As miniaturas e o "Ver album.html" não são copiados: recriam-se com a opção [2].
echo        Se uma foto mudar, a versão antiga fica em "_versoes_anteriores-old_versions".
echo.
echo        Para RESTAURAR: copia as pastas do backup para "Album\Fotos", o config.ini para
echo        "Album", e corre a opção [2].
echo        A cópia fica numa pasta "LOCAlbum-Backup" dentro do destino que escolheres.
echo.
echo        Podes guardar num disco externo, pen USB, ou até nuvem local.
echo.
echo        ⚠️  SEGURANÇA 3-2-1 (recomendado):
echo.
echo        3 CÓPIAS      = Original (PC) + Backup 1 (disco externo) + Backup 2 (outro local)
echo        2 TIPOS       = Disco rígido + Armazenamento portátil
echo        1 OFFSITE     = Pelo menos uma cópia num local físico diferente
echo.
echo        Assim garantas que, MESMO que algo aconteça ao PC principal,
echo        as tuas fotografias estão seguras noutro(s) lado(s).
echo.
echo        ➤ Como funciona?
echo        - Corre a opção [1] para organizar fotos
echo        - Corre a opção [2] para gerar o álbum
echo        - Corre a opção [4] regularmente (mensal/trimestral)
echo        - Guarda a pasta de destino num sítio seguro
echo.
echo        Cada vez que corre [4], atualiza APENAS os ficheiros novos/alterados
echo        — não recopia tudo, economizando tempo e espaço.
echo.
echo ► [i] INFORMAÇÕES / AJUDA
echo        - Mostra esta explicação. Tudo é offline — nada é enviado/recebido da Internet.
echo.
echo =====================================================
echo NOTA:
echo O ficheiro "Ver album.html" (ou "View album.html" in English) é criado na pasta
echo diretamente acima da pasta "Album".
echo =====================================================
echo.
echo Prima qualquer tecla para voltar ao menu...
pause >nul
goto MENU_PT


:INFO_EN
echo =====================================================
echo 📘 INFORMATION / HELP - LOCALBUM
echo =====================================================
echo Version 2025.11 — Ruben Silva
echo =====================================================
echo.
echo LOCALBUM automatically organizes your photos by year and month and creates an offline HTML album
echo that can be opened/viewed on PCs, Smart TVs (with a compatible browser), or macOS/Linux systems.
echo.
echo ================== EXPLANATION OF EACH OPTION ==================
echo.
echo ► [1] AUTO-ORGANIZE PHOTOS
echo        - Choose the folder containing your photos (they can also be inside subfolders) and set
echo          "Album\Fotos" as the destination so that LOCALBUM can access and display them.
echo        - It automatically creates subfolders by YEAR and MONTH.
echo        - If it finds files with exactly the same content, they are ignored.
echo        - This tool first detects each photo’s date from its filename if possible; otherwise,
echo          it uses the date when the photo was actually taken (from file metadata).
echo          The latter method may take a bit longer, but LOCALBUM handles this automatically.
echo        - Later, if you add more photos to "Album\Fotos", you can do it manually (keeping the
echo          correct Year\Month folder structure) or rerun this tool again if there are many.
echo.
echo ► [2] UPDATE / CREATE ALBUM
echo        - This option creates or updates the "View album.html" file using all the photos
echo          organized inside the "Album\Fotos" folder.
echo        - If no configuration exists (first-time use), it will ask you two quick questions
echo          to automatically generate your personalized album.
echo        - After the first creation, whenever you add more photos to Album\Fotos, you must
echo          run this option again so LOCALBUM detects the new photos and updates the album.
echo          That’s why this option performs both functions (Create + Update).
echo        - When you run it, you choose the mode:
echo            [A] Quick - only analyses the folders that changed. It detects new, deleted or
echo                        renamed photos by itself, even if you change them by hand. Always use this one.
echo            [B] Full  - analyses all photos again. Only needed if something looks wrong in the album.
echo.
echo ► [3] RESET ALBUM
echo        - Deletes old HTML files and configuration created by option [2].
echo          It does NOT delete your photos or videos in "Album\Fotos".
echo          This simply resets LOCALBUM to its original state, as if it was never used.
echo          After using this option, run [2] again to re-enter your information.
echo.
echo ► [4] CREATE BACKUP - INCREMENTAL SAFETY COPY
echo.
echo        What's the difference between LOCALBUM and Backup?
echo.
echo        LOCALBUM is a TOOL that organizes and displays your photos
echo        in a beautiful, interactive album — like a "smart viewer".
echo.
echo        BUT what if you lose the disk? What if your PC fails? What if disaster strikes?
echo        That's why option [4] exists: to PROTECT your photos and album.
echo.
echo        This option creates an INCREMENTAL copy of all your photos and videos:
echo        ✓ All Year/Month folders (Album/Fotos)
echo        ✓ Photos without date and the quarantine folder
echo        ✓ Any other subfolder inside Album/Fotos
echo        ✓ Album title and birthdate (config.ini)
echo        Thumbnails and "View album.html" are not copied: option [2] recreates them.
echo        If a photo changes, the old version is kept in "_versoes_anteriores-old_versions".
echo.
echo        To RESTORE: copy the backup folders into "Album\Fotos", config.ini into
echo        "Album", and run option [2].
echo        The copy goes into a "LOCAlbum-Backup" folder inside the destination you choose.
echo.
echo        You can save to an external drive, USB pen, or local cloud storage.
echo.
echo        ⚠️  RECOMMENDED 3-2-1 SECURITY STRATEGY:
echo.
echo        3 COPIES      = Original (PC) + Backup 1 (external drive) + Backup 2 (other location)
echo        2 TYPES       = Hard drive + Portable storage
echo        1 OFFSITE     = At least one copy in a different physical location
echo.
echo        This ensures that, EVEN if your main PC fails or suffers an accident,
echo        your precious photographs remain safe elsewhere.
echo.
echo        ➤ How does it work?
echo        - Run option [1] to organize your photos
echo        - Run option [2] to generate the album
echo        - Run option [4] regularly (monthly/quarterly)
echo        - Store the backup folder in a safe place
echo.
echo        Each time you run [4], it updates ONLY new/modified files
echo        — it doesn't recopy everything, saving time and space.
echo.
echo ► [i] INFORMATION / HELP
echo        - Displays this explanation window.
echo          Everything all runs offline — nothing is sent to or received from the Internet.
echo =====================================================
echo NOTE:
echo The generated album file "View album.html" (or "Ver album.html" in Portuguese)
echo is created in the folder directly above the "Album" folder.
echo =====================================================
echo.
echo Press any key to return to the menu...
pause >nul
goto MENU_EN


:: =====================================================
::  ORGANIZE PHOTOS
:: =====================================================
:ORGANIZE
cls
if "%LANG%"=="pt" (
    echo [INFO] A iniciar o organizador de fotos...
) else (
    echo [INFO] Starting photo organizer...
)
echo.
if not exist "%ROOT%\z3.ps1" (
    echo [ERRO] Ficheiro z3.ps1 nao encontrado!
    pause
    if "%LANG%"=="pt" (goto MENU_PT) else (goto MENU_EN)
)
"%PWSH%" -ExecutionPolicy Bypass -NoProfile -File "%ROOT%\z3.ps1" -lang %LANG%
:: O z3 sai com o codigo 10 quando a organizacao terminou (0 se cancelado)
if errorlevel 10 goto ORGANIZE_DONE
:: Outro codigo = o PowerShell falhou: parar para se poder ler o erro (o menu limpa o ecra)
if not "!ERRORLEVEL!"=="0" pause
if "%LANG%"=="pt" (goto MENU_PT) else (goto MENU_EN)

:ORGANIZE_DONE
echo.
if "%LANG%"=="pt" (
    choice /c SN /m "Queres atualizar o album agora (opcao 2)?"
) else (
    choice /c YN /m "Do you want to update the album now (option 2)?"
)
if errorlevel 2 (
    if "%LANG%"=="pt" (goto MENU_PT) else (goto MENU_EN)
)
goto GENERATE


:: =====================================================
::  GENERATE / UPDATE ALBUM
:: =====================================================
:GENERATE
cls
echo [INFO] A gerar / atualizar o album...
echo.
if not exist "%ROOT%\z1.ps1" (
    echo [ERRO] Ficheiro z1.ps1 nao encontrado!
    pause
    if "%LANG%"=="pt" (goto MENU_PT) else (goto MENU_EN)
)

if "%LANG%"=="pt" (
    echo Como queres atualizar o album?
    echo.
    echo [A] Rapida   - deteta sozinha as pastas alteradas ^(recomendado, Enter^)
    echo [B] Completa - volta a analisar tudo ^(so se algo parecer errado no album^)
    echo.
) else (
    echo How do you want to update the album?
    echo.
    echo [A] Quick - detects changed folders by itself ^(recommended, Enter^)
    echo [B] Full  - rescans everything ^(only if something looks wrong in the album^)
    echo.
)

set "UPDATE_MODE="
set /p UPDATE_MODE="[A/B]: "

if /i "!UPDATE_MODE!"=="B" (
    if exist "%ROOT%\localbum-cache.json" (
        attrib -h "%ROOT%\localbum-cache.json" >nul 2>&1
        del /f /q "%ROOT%\localbum-cache.json" >nul 2>&1
    )
    if exist "%ROOT%\Fotos" (
        for /r "%ROOT%\Fotos" %%F in (_frozen.flag) do (
            if exist "%%F" (
                attrib -h "%%F" >nul 2>&1
                del /f /q "%%F" >nul 2>&1
            )
        )
    )
    if "!LANG!"=="pt" (
        echo [INFO] Cache de pastas limpo. A fazer scan completo...
    ) else (
        echo [INFO] Folder cache cleared. Running full scan...
    )
)

"%PWSH%" -ExecutionPolicy Bypass -NoProfile -File "%ROOT%\z1.ps1"
if not "!ERRORLEVEL!"=="0" pause
if "%LANG%"=="pt" (goto MENU_PT) else (goto MENU_EN)


:: =====================================================
::  RESET / REINICIAR
:: =====================================================
:RESET
cls
if "%LANG%"=="pt" (
    echo [INFO] A repor o álbum LOCALBUM...
    echo Este processo irá apagar o ficheiro de configuração e os ficheiros HTML.
    echo As tuas fotos em "Album/Fotos" NÃO serão apagadas.
    echo.
    choice /c SN /m "Queres continuar?"
    if errorlevel 2 (echo Operacao cancelada.&timeout /t 2 >nul&goto MENU_PT)

    attrib -h "%INI%" >nul 2>&1
    del /f /q "%INI%" >nul 2>&1

    del /f /q "%ROOT%\..\Ver album.html" >nul 2>&1
    del /f /q "%ROOT%\..\View album.html" >nul 2>&1

    if exist "%ROOT%\localbum-cache.json" (
        attrib -h "%ROOT%\localbum-cache.json" >nul 2>&1
        del /f /q "%ROOT%\localbum-cache.json" >nul 2>&1
    )

    if exist "%ROOT%\Thumbnails\" (
        attrib -h "%ROOT%\Thumbnails" >nul 2>&1
        rmdir /s /q "%ROOT%\Thumbnails" >nul 2>&1
    )

    if exist "%ROOT%\Converted\" (
        attrib -h "%ROOT%\Converted" >nul 2>&1
        rmdir /s /q "%ROOT%\Converted" >nul 2>&1
    )

    if exist "%ROOT%\Fotos" (
        for /r "%ROOT%\Fotos" %%F in (_frozen.flag _cache_mes.json) do (
            if exist "%%F" (
                attrib -h "%%F" >nul 2>&1
                del /f /q "%%F" >nul 2>&1
            )
        )
    )

    echo [OK] Reset concluido com sucesso!
    pause
    goto MENU_PT

) else (

    echo [INFO] Resetting LOCALBUM...
    echo This will delete configuration and HTML files.
    echo Your photos in "Album/Fotos" will remain untouched.
    echo.
    choice /c YN /m "Do you want to continue?"
    if errorlevel 2 (echo Operation cancelled.&timeout /t 2 >nul&goto MENU_EN)

    attrib -h "%INI%" >nul 2>&1
    del /f /q "%INI%" >nul 2>&1

    del /f /q "%ROOT%\..\Ver album.html" >nul 2>&1
    del /f /q "%ROOT%\..\View album.html" >nul 2>&1

    if exist "%ROOT%\localbum-cache.json" (
        attrib -h "%ROOT%\localbum-cache.json" >nul 2>&1
        del /f /q "%ROOT%\localbum-cache.json" >nul 2>&1
    )

    if exist "%ROOT%\Thumbnails\" (
        attrib -h "%ROOT%\Thumbnails" >nul 2>&1
        rmdir /s /q "%ROOT%\Thumbnails" >nul 2>&1
    )

    if exist "%ROOT%\Converted\" (
        attrib -h "%ROOT%\Converted" >nul 2>&1
        rmdir /s /q "%ROOT%\Converted" >nul 2>&1
    )

    if exist "%ROOT%\Fotos" (
        for /r "%ROOT%\Fotos" %%F in (_frozen.flag _cache_mes.json) do (
            if exist "%%F" (
                attrib -h "%%F" >nul 2>&1
                del /f /q "%%F" >nul 2>&1
            )
        )
    )

    echo [OK] Reset completed successfully!
    pause
    goto MENU_EN
)


:: =====================================================
::  BACKUP / CÓPIA DE SEGURANÇA
:: =====================================================
:BACKUP
cls
if "%LANG%"=="pt" (
    echo [INFO] A iniciar a copia de seguranca incremental...
) else (
    echo [INFO] Starting incremental backup...
)
echo.
if not exist "%ROOT%\z-backup.ps1" (
    if "%LANG%"=="pt" (
        echo [ERRO] Ficheiro z-backup.ps1 nao encontrado!
    ) else (
        echo [ERROR] File z-backup.ps1 not found!
    )
    pause
    if "%LANG%"=="pt" (goto MENU_PT) else (goto MENU_EN)
)
"%PWSH%" -ExecutionPolicy Bypass -NoProfile -File "%ROOT%\z-backup.ps1" -lang %LANG%
if not "!ERRORLEVEL!"=="0" pause
if "%LANG%"=="pt" (goto MENU_PT) else (goto MENU_EN)


:: =====================================================
::  CAMINHO NAO SUPORTADO (tem [ ] ou !)
:: =====================================================
:BAD_PATH
echo.
echo =====================================================
echo  [ERRO] Pasta nao suportada / Unsupported folder
echo =====================================================
echo.
echo  O LOCALBUM esta numa pasta cujo caminho tem [ ] ou ! :
echo    "%LB_CHECK%"
echo  O Windows PowerShell nao consegue correr os scripts a partir daqui.
echo  Muda o nome da pasta - ou das pastas acima - para tirar esses
echo  caracteres, e abre este ficheiro outra vez. As fotos nao sao afetadas.
echo.
echo  LOCALBUM is in a folder whose path contains [ ] or ! :
echo  Windows PowerShell cannot run the scripts from here.
echo  Rename the folder - or the folders above it - to remove those
echo  characters, and open this file again. Your photos are not affected.
echo.
pause
exit /b

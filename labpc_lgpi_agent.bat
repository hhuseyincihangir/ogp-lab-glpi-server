@echo off
chcp 65001 >nul
setlocal EnableDelayedExpansion

:: =============================================================================
:: 1. AYARLAR - SADECE BU BOLUMU DUZENLEYIN
:: =============================================================================
set "DEBUG=true"
set "GLPI_SERVER=http://155.223.34.82:8080/front/inventory.php"
set "RR_USER=administrator"
set "RR_PASS=REBOOT_RESTORE_SIFRENIZ"
set "GLPI_AGENT_URL=https://github.com/glpi-project/glpi-agent/releases/download/1.10/GLPI-Agent-1.10-x64.msi"

set "SCRIPT_DIR=%~dp0"
set "LOG_FILE=%SCRIPT_DIR%GLPI_OtoKurulum_%COMPUTERNAME%.log"
set "MSI_LOG=%SCRIPT_DIR%GLPI_MSI_Install_%COMPUTERNAME%.log"
set "LOCAL_MSI=%SCRIPT_DIR%GLPI-Agent.msi"
set "TEMP_MSI=%TEMP%\GLPI-Agent.msi"
set "INSTALL_MSI="
set "RR_PATH="
set "RC=0"
set "MSI_ERR=0"

if /i not "%DEBUG%"=="true" goto :log_ready
> "%LOG_FILE%" echo ==================================================
>>"%LOG_FILE%" echo [%DATE% %TIME%] Kurulum Basladi - PC: %COMPUTERNAME%
>>"%LOG_FILE%" echo ==================================================
:log_ready

:: =============================================================================
:: 2. YONETICI YETKISI KONTROLU
:: =============================================================================
net session >nul 2>&1
if errorlevel 1 goto :elevate
echo [1/6] Yonetici yetkisi dogrulandi.
if /i "%DEBUG%"=="true" echo [OK] Yonetici yetkisi dogrulandi.>>"%LOG_FILE%"
goto :find_rr

:elevate
echo [HATA] Yonetici yetkisi yok, UAC isteniyor...
if /i "%DEBUG%"=="true" echo [HATA] Yonetici yetkisi yok, UAC istendi.>>"%LOG_FILE%"
powershell -NoProfile -Command "Start-Process -FilePath '%~f0' -Verb RunAs"
exit /b 1

:: =============================================================================
:: 3. REBOOT RESTORE RX PRO - ShdCmd.exe YOLUNU BUL
:: =============================================================================
:find_rr
for %%P in ("C:\Program Files\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe" "C:\Program Files (x86)\Horizon DataSys\Reboot Restore Rx Pro\ShdCmd.exe" "C:\Program Files\Shield\ShdCmd.exe" "C:\Program Files (x86)\Shield\ShdCmd.exe") do if exist %%P set "RR_PATH=%%~P"
if defined RR_PATH goto :rr_found
echo [UYARI] ShdCmd.exe standart yollarda bulunamadi, diskte araniyor...
if /i "%DEBUG%"=="true" echo [UYARI] ShdCmd.exe standart yollarda yok, arama yapiliyor...>>"%LOG_FILE%"
for /f "delims=" %%F in ('dir /s /b "C:\Program Files\*ShdCmd*.exe" "C:\Program Files (x86)\*ShdCmd*.exe" 2^>nul') do set "RR_PATH=%%F"
if not defined RR_PATH goto :fail_early
:rr_found
echo [2/6] Reboot Restore Rx Pro bulundu: "%RR_PATH%"
if /i "%DEBUG%"=="true" echo [OK] ShdCmd.exe yolu: %RR_PATH%>>"%LOG_FILE%"

:: =============================================================================
:: 4. KORUMAYI KAPAT
:: =============================================================================
echo [3/6] Reboot Restore Rx Pro korumasi kapatiliyor...
"%RR_PATH%" /protect disable /u "%RR_USER%" /p "%RR_PASS%" >>"%LOG_FILE%" 2>&1
set "RC=%ERRORLEVEL%"
if !RC! equ 0 goto :protect_off
echo [HATA] Koruma kapatilamadi, hata kodu: !RC!
if /i "%DEBUG%"=="true" echo [HATA] /protect disable hata kodu: !RC!>>"%LOG_FILE%"
goto :fail_reenable
:protect_off
if /i "%DEBUG%"=="true" echo [OK] Reboot Restore Rx Pro korumasi devre disi birakildi.>>"%LOG_FILE%"

:: =============================================================================
:: 5. GLPI AGENT MSI HAZIRLA - YEREL VARSA ONU KULLAN
:: =============================================================================
echo [4/6] GLPI Agent kurulum dosyasi hazirlaniyor...
if exist "%LOCAL_MSI%" goto :use_local_msi
echo [UYARI] Yerel GLPI-Agent.msi bulunamadi, indiriliyor...
powershell -NoProfile -Command "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest -Uri '%GLPI_AGENT_URL%' -OutFile '%TEMP_MSI%' -ErrorAction Stop } catch { exit 1 }"
set "RC=%ERRORLEVEL%"
if !RC! neq 0 goto :fail_reenable
if not exist "%TEMP_MSI%" goto :fail_reenable
set "INSTALL_MSI=%TEMP_MSI%"
if /i "%DEBUG%"=="true" echo [OK] MSI basariyla indirildi.>>"%LOG_FILE%"
goto :install_agent

:use_local_msi
echo [OK] Yerel GLPI-Agent.msi kullanilacak.
set "INSTALL_MSI=%LOCAL_MSI%"
if /i "%DEBUG%"=="true" echo [OK] Yerel MSI kullanilacak: %LOCAL_MSI%>>"%LOG_FILE%"

:: =============================================================================
:: 6. GLPI AGENT SESSIZ KUR VE ILK ENVANTERI GONDER
:: =============================================================================
:install_agent
echo [5/6] GLPI Agent sessizce kuruluyor...
msiexec.exe /i "%INSTALL_MSI%" /quiet /norestart SERVER="%GLPI_SERVER%" RUNNOW=1 /L*v "%MSI_LOG%"
set "MSI_ERR=%ERRORLEVEL%"
if !MSI_ERR! equ 0 goto :installed
if !MSI_ERR! equ 3010 goto :installed
echo [HATA] GLPI Agent kurulumu basarisiz, hata kodu: !MSI_ERR!
if /i "%DEBUG%"=="true" echo [HATA] msiexec hata kodu: !MSI_ERR!>>"%LOG_FILE%"
goto :fail_reenable

:installed
timeout /t 15 /nobreak >nul 2>&1
sc query "glpi-agent" | find "RUNNING" >nul
if not errorlevel 1 goto :service_ok
net start "glpi-agent" >>"%LOG_FILE%" 2>&1
:service_ok
if /i "%DEBUG%"=="true" echo [OK] GLPI Agent kuruldu ve servis aktif edildi.>>"%LOG_FILE%"

:: =============================================================================
:: 7. GECICI DOSYA VE LOGLARI TEMIZLE
:: =============================================================================
echo [6/6] Gecici dosyalar temizleniyor, snapshot aliniyor ve koruma aciliyor...
if exist "%TEMP_MSI%" del /f /q "%TEMP_MSI%" >nul 2>&1
if exist "%MSI_LOG%" del /f /q "%MSI_LOG%" >nul 2>&1
if exist "%LOG_FILE%" del /f /q "%LOG_FILE%" >nul 2>&1

:: =============================================================================
:: 8. SNAPSHOT AL, KORUMAYI AC, YENIDEN BASLAT
:: =============================================================================
"%RR_PATH%" /update /u "%RR_USER%" /p "%RR_PASS%" >nul 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 goto :fail_no_reboot
"%RR_PATH%" /protect enable /u "%RR_USER%" /p "%RR_PASS%" >nul 2>&1
set "RC=%ERRORLEVEL%"
if !RC! neq 0 goto :fail_no_reboot

echo [TAMAM] Tum islemler basarili. Bilgisayar 10 saniye icinde yeniden baslatilacak.
shutdown /r /t 10 /c "GLPI Agent kurulumu tamamlandi. Sistem yeniden baslatiliyor."
powershell -NoProfile -Command "Start-Sleep -Seconds 3; Remove-Item -LiteralPath '%~f0' -Force -ErrorAction SilentlyContinue" >nul 2>&1
exit /b 0

:: =============================================================================
:: HATA DURUMLARI
:: =============================================================================
:fail_reenable
echo [GUVENLIK] Hata olustugu icin Reboot Restore Rx Pro korumasi tekrar aciliyor...
"%RR_PATH%" /protect enable /u "%RR_USER%" /p "%RR_PASS%" >>"%LOG_FILE%" 2>&1
goto :fail_common

:fail_no_reboot
echo [HATA] Snapshot veya koruma acma adiminda hata olustu.
echo [HATA] Koruma durumu belirsiz, manuel kontrol edin.
goto :fail_common

:fail_early
echo [HATA] Reboot Restore Rx Pro ShdCmd.exe bulunamadi.
goto :fail_common

:fail_common
echo.
echo [ISLEM DURDURULDU] Betik ve log dosyalari silinmedi.
if /i "%DEBUG%"=="true" echo Log dosyasi: %LOG_FILE%
pause
exit /b 1
